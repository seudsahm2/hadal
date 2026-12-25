"""Pictures of a hull from its true shape, drawn on the graphics card.

`Look` draws exactly what the game draws (paint over a reflection layer, light
per vertex) but with a depth buffer, so it also shows what sorting must reach.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'build' / 'pylib'))
import moderngl  # noqa: E402  pip install --target build/pylib moderngl

NET = Path(__file__).resolve().parents[2] / 'build' / 'shipyard' / 'net.png'


def net():
    """The net of light, worked out once and kept with the work files."""
    if not NET.exists():
        NET.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray((web() * 255 + .5).astype('u1')).save(NET)
    return np.asarray(Image.open(NET), 'f4') / 255


_ctx = None


def ctx():
    global _ctx
    if _ctx is None:
        _ctx = moderngl.create_standalone_context()
    return _ctx


def assemble(surfaces, level, skip=()):
    """All surfaces with their mirrored copies as one triangle soup."""
    P, N, T, F, I = [], [], [], [], []
    base = 0
    for k, s in enumerate(surfaces):
        if s.name in skip:
            continue
        p, n, t, f = s.grid(level)
        for sx in s.sides:
            m = np.array([sx, 1, 1.])
            P.append(p * m), N.append(n * m), T.append(t), F.append((f if sx > 0 else f[:, ::-1]) + base), I.append(np.full(len(p), k))
            base += len(p)
    return tuple(map(np.concatenate, (P, N, T, F, I)))


def pinhole(R, t, f, cx, cy, w, h, near=1., far=60.):
    """Clip matrix of a camera given in picture pixels (x right, y down)."""
    M = np.zeros((4, 4))
    V = np.eye(4)
    V[:3, :3], V[:3, 3] = R, t
    M[0] = [2 * f / w, 0, 2 * cx / w - 1, 0]
    M[1] = [0, -2 * f / h, 1 - 2 * cy / h, 0]
    M[2] = [0, 0, (far + near) / (far - near), -2 * far * near / (far - near)]
    M[3] = [0, 0, 1, 0]
    return M @ V


VS = '''
#version 330
uniform mat4 mvp;
in vec3 pos; in vec3 nrm; in vec2 uv; in float id;
out vec3 P; out vec3 N; out vec2 T; flat out float K;
void main(){ P=pos; N=nrm; T=uv; K=id; gl_Position=mvp*vec4(pos,1.); }
'''


class Picture:
    def __init__(self, fragment, w, h, samples=8, vertex=VS):
        c = ctx()
        self.w, self.h = w, h
        self.prog = c.program(vertex_shader=vertex, fragment_shader=fragment)
        self.ms = c.framebuffer(c.renderbuffer((w, h), 4, samples=samples), c.depth_renderbuffer((w, h), samples=samples))
        self.out = c.framebuffer(c.renderbuffer((w, h), 4))

    def draw(self, mesh, mvp, clear=(0, 0, 0, 0), cull=None, **uniforms):
        c = ctx()
        P, N, T, F, I = mesh
        data = np.concatenate([P, N, T, I[:, None]], 1).astype('f4')
        fmt = [(n, s) for n, s in (('pos', '3f'), ('nrm', '3f'), ('uv', '2f'), ('id', '1f'))]
        used = [(n, s) if n in self.prog else (None, s) for n, s in fmt]
        layout = ' '.join(s if n else s[0] + 'x4' for n, s in used)
        vao = c.vertex_array(self.prog, [(c.buffer(data.tobytes()), layout, *[n for n, _ in used if n])], c.buffer(F.astype('i4').tobytes()))
        self.prog['mvp'].write(mvp.T.astype('f4').tobytes())
        for k, v in uniforms.items():
            if k in self.prog:
                self.prog[k] = v
        self.ms.use()
        c.enable(moderngl.DEPTH_TEST)
        if clear is not None:
            self.ms.clear(*clear)
        self.ms.depth_mask = clear is not None  # a second pass only looks at the depth
        vao.render()
        self.ms.depth_mask = True
        c.copy_framebuffer(self.out, self.ms)
        a = np.frombuffer(self.out.read(components=4), 'u1').reshape(self.h, self.w, 4)[::-1]
        return a.copy()


CLAY = '''
#version 330
uniform vec3 eye; uniform float mode;
in vec3 P; in vec3 N; in vec2 T; flat in float K; out vec4 c;
vec3 hue(float h){ return .5+.5*cos(6.2831*(h+vec3(0,.33,.67))); }
void main(){
  vec3 n=normalize(N), v=normalize(eye-P); float d=dot(n,v);
  float l=.35+.65*max(0.,dot(n,normalize(vec3(.3,.9,.4))));
  vec3 b=mix(vec3(.75),hue(K*.137),.45);
  if(d<0.) b=vec3(1,0,1);
  float s=pow(max(0.,dot(reflect(-v,n),normalize(vec3(.3,.9,.4)))),24.)*.5;
  c=vec4(b*l+s,1);
}
'''


# ---------------------------------------------------------------- open sky map
DEPTH = '''
#version 330
in vec3 P; in vec3 N; in vec2 T; flat in float K; out vec4 c;
void main(){ c=vec4(gl_FragCoord.z,0,0,1); }
'''


RANGE = '''
#version 330
in vec3 P; in vec3 N; in vec2 T; flat in float K; uniform vec4 axis; out vec4 c;
void main(){ c=vec4(dot(vec4(P,1.),axis),0,0,1); }
'''


def distance(mesh, R, t, f, cx, cy, w, h, near=2., empty=99.):
    """Distance along the view of what a camera sees in every pixel."""
    c = ctx()
    P, N, T, F, I = mesh
    data = np.concatenate([P, N, T, I[:, None]], 1).astype('f4')
    prog = c.program(vertex_shader=VS, fragment_shader=RANGE)
    vao = c.vertex_array(prog, [(c.buffer(data.tobytes()), '3f 12x 8x 4x', 'pos')], c.buffer(F.astype('i4').tobytes()))
    tex = c.texture((w, h), 1, dtype='f4')
    fb = c.framebuffer([tex], c.depth_renderbuffer((w, h)))
    fb.use()
    c.enable(moderngl.DEPTH_TEST)
    fb.clear(empty, 0, 0, 1)
    prog['mvp'].write(pinhole(R, t, f, cx, cy, w, h, near=near).T.astype('f4').tobytes())
    prog['axis'] = tuple(np.r_[R[2], t[2]])
    vao.render()
    a = np.frombuffer(tex.read(), 'f4').reshape(h, w)[::-1].copy()
    for o in (vao, tex, fb, prog):
        o.release()
    return a


def sky(n=72):
    """Even directions over the sphere, more weight from above."""
    k = np.arange(n) + .5
    y = 1 - 2 * k / n
    a = np.pi * (1 + 5 ** .5) * k
    r = np.sqrt(1 - y * y)
    d = np.stack([np.cos(a) * r, y, np.sin(a) * r], 1)
    return d, .55 + .45 * y


def openness(points, normals, mesh, centre, radius, n=72, size=900, bias=.035):
    """How much of the water around each point is not hidden by the ship."""
    c = ctx()
    P, N, T, F, I = mesh
    data = np.concatenate([P, N, T, I[:, None]], 1).astype('f4')
    prog = c.program(vertex_shader=VS, fragment_shader=DEPTH)
    vao = c.vertex_array(prog, [(c.buffer(data.tobytes()), '3f 12x 8x 4x', 'pos')], c.buffer(F.astype('i4').tobytes()))
    tex = c.texture((size, size), 1, dtype='f4')
    fb = c.framebuffer([tex], c.depth_renderbuffer((size, size)))
    fb.use()
    c.enable(moderngl.DEPTH_TEST)
    q = (points + normals * bias - centre).astype('f4')
    lit, full = np.zeros(len(q), 'f4'), np.zeros(len(q), 'f4')
    for d, w in zip(*sky(n)):
        up = np.array([0, 0, 1.]) if abs(d[1]) > .9 else np.array([0, 1., 0])
        x = np.cross(up, d)
        x /= np.linalg.norm(x)
        y = np.cross(d, x)
        M = np.eye(4)
        M[0, :3], M[1, :3], M[2, :3] = x / radius, y / radius, -d / radius
        M[:3, 3] = -M[:3, :3] @ centre
        prog['mvp'].write(M.T.astype('f4').tobytes())
        fb.clear(1, 1, 1, 1)
        vao.render()
        z = np.frombuffer(tex.read(), 'f4').reshape(size, size)
        k = np.maximum(normals @ d.astype('f4'), 0) * w
        on = k > 0
        a = q[on] @ M[:3, :3].T.astype('f4')
        i = np.clip(((a[:, 0] * .5 + .5) * size).astype(int), 0, size - 1)
        j = np.clip(((a[:, 1] * .5 + .5) * size).astype(int), 0, size - 1)
        free = (a[:, 2] * .5 + .5) < z[j, i] + .0012
        lit[on] += k[on] * free
        full[on] += k[on]
    for o in (vao, tex, fb, prog):
        o.release()
    return lit / np.maximum(full, 1e-6)


# ------------------------------------------------------------------- the light
WEB = 1.0, .86, .66
WEB_SIZE = 2.9  # ship units covered by one picture of the net


def web(n=384, seed=5, focus=.0150):
    """Net of light under small waves: rays bent by a swell, counted where they
    land. Repeats at its edges."""
    r = np.random.default_rng(seed)
    m = n * 4
    a = np.arange(m, dtype='f4') / m * 2 * np.pi
    dx, dy = np.zeros((m, m), 'f4'), np.zeros((m, m), 'f4')
    for kx in range(-11, 12):
        for ky in range(0, 12):
            k = np.hypot(kx, ky)
            if not 3 < k < 11.5 or (ky == 0 and kx < 0):
                continue
            g, f = np.exp(-((k - 6.6) / 2.4) ** 2) * r.standard_normal() / k, r.uniform(0, 2 * np.pi)
            # sin(kx x + ky y + f) from one row and one column: no big trigonometry
            s = g * (np.outer(np.sin(ky * a + f), np.cos(kx * a)) + np.outer(np.cos(ky * a + f), np.sin(kx * a)))
            dx += s * kx
            dy += s * ky
    q = focus / np.sqrt((dx ** 2 + dy ** 2).mean()) * n
    t = np.arange(m, dtype='f4') / 4
    i = (t[None] + dx * q).astype(int) % n
    j = (t[:, None] + dy * q).astype(int) % n
    c = np.bincount((j * n + i).ravel(), minlength=n * n).reshape(n, n) / 16.0
    from scipy.ndimage import gaussian_filter
    c = gaussian_filter(c, .8, mode='wrap')
    return np.clip((c - 1.2) / 4.2, 0, 1) ** .8


LOOK_VS = '''
#version 330
uniform mat4 mvp; uniform vec3 eye; uniform mat3 view; uniform vec3 light[9];
uniform float kind[90]; uniform float lit[90];
in vec3 pos; in vec3 nrm; in vec2 uv; in float id;
out vec2 T; out vec2 M; out vec3 L; out vec3 W; flat out float K; flat out float B;
void main(){
  vec3 n=normalize(nrm), m=view*n;
  L=light[0]+light[1]*m.x+light[2]*m.y+light[3]*m.z+light[4]*m.x*m.y+light[5]*m.y*m.z+light[6]*m.x*m.z+light[7]*(m.x*m.x-m.y*m.y)+light[8]*(3.*m.z*m.z-1.);
  L=clamp(L,vec3(.02),vec3(1.));
  T=uv; M=m.xy/1.04*.5+.5; K=kind[int(id)]; B=step(15.5,K); K-=16.*B;
  W=vec3(pos.x/2.9, (pos.z*.78-pos.y*.62)/2.9, lit[int(id)]*smoothstep(-.10,.60,n.y*.78+n.z*.40));
  gl_Position=mvp*vec4(pos,1.);
  // Bloom lies over the parts just in front of it.
  if(K>7.5){ vec4 q=mvp*vec4(pos+normalize(eye-pos)*lit[int(id)],1.); gl_Position.z=q.z/q.w*gl_Position.w; }
}
'''
LOOK = '''
#version 330
uniform sampler2D atlas; uniform sampler2D net; uniform vec2 size; uniform vec4 coat, metal; uniform float webs; uniform vec3 webc; uniform vec2 drift; uniform float pass_;
in vec2 T; in vec2 M; in vec3 L; in vec3 W; flat in float K; flat in float B; out vec4 c;
// kind: 1 coat, 2 metal, +4 glow, +8 see-through, +16 seen from both sides
void main(){
  if(B<.5 && !gl_FrontFacing) discard;
  bool soft=K>7.5; float k=soft?K-8.:K; bool glow=k>3.5; float e=glow?k-4.:k;
  if((pass_>.5)!=soft) discard;
  vec4 t=texture(atlas,T/size);
  vec3 l=glow?vec3(1.):L;
  if(soft){ c=vec4(t.rgb*l,t.a); return; }
  vec3 o=t.rgb*l;
  if(e>.5){ vec4 r=e<1.5?coat:metal; vec2 q=(r.xy+vec2(M.x,1.-M.y)*r.zw)/size; vec3 under=textureLod(atlas,q,0.).rgb; o=o*t.a+under*(1.-t.a); }
  if(!glow) o+=webs*webc*W.z*texture(net,W.xy+drift).r*dot(L,vec3(.333));
  c=vec4(o,1.);
}
'''


class Look:
    """The ship as the game draws it."""

    def __init__(self, surfaces, islands, atlas, light, level='show', w=1254, h=1254, samples=8):
        c = ctx()
        self.mesh, self.w, self.h = assemble(surfaces, level), w, h
        self.kinds = [{None: 0, 'coat': 1, 'metal': 2}[s.env] + 4 * s.glow + 8 * bool(s.soft) + 16 * s.both for s in surfaces]
        self.lit = [float(s.soft or s.web) for s in surfaces]
        self.light = [tuple(map(float, k)) for k in light]  # nine colours, see logo.basis
        self.pic = Picture(LOOK, w, h, samples, LOOK_VS)
        H, W = atlas.shape[:2]
        self.tex = c.texture((W, H), 4, atlas.tobytes())
        self.tex.build_mipmaps()
        self.tex.filter = (moderngl.LINEAR_MIPMAP_LINEAR, moderngl.LINEAR)
        self.tex.anisotropy = 4.0
        n = net()
        self.net = c.texture((n.shape[1], n.shape[0]), 1, (n * 255).astype('u1').tobytes())
        self.net.build_mipmaps()
        self.net.filter = (moderngl.LINEAR_MIPMAP_LINEAR, moderngl.LINEAR)
        self.size = (2048., 1024.)
        self.env = [tuple(map(float, (islands[k].x + 1, islands[k].y + 1, islands[k].w - 2, islands[k].h - 2))) for k in ('coat', 'metal')]

    def draw(self, R, t, f, cx, cy, eye, webs=0., drift=(.13, .37), clear=(0, 0, 0, 0), near=2., view=None):
        p = self.pic.prog
        view = np.stack([R[0], -R[1], -R[2]]) if view is None else view
        p['view'].write(view.T.astype('f4').tobytes())
        self.tex.use(0), self.net.use(1)
        u = dict(eye=tuple(eye), light=self.light, webc=WEB,
                 atlas=0, net=1, size=self.size, coat=self.env[0], metal=self.env[1], webs=webs, drift=drift, kind=self.kinds + [0.] * (90 - len(self.kinds)), lit=self.lit + [0.] * (90 - len(self.lit)))
        c = ctx()
        c.enable(moderngl.BLEND)
        c.blend_func = moderngl.SRC_ALPHA, moderngl.ONE_MINUS_SRC_ALPHA, moderngl.ONE, moderngl.ONE_MINUS_SRC_ALPHA
        M = pinhole(R, t, f, cx, cy, self.w, self.h, near=near)
        self.pic.draw(self.mesh, M, clear=clear, pass_=0., **u)
        a = self.pic.draw(self.mesh, M, clear=None, pass_=1., **u)
        c.disable(moderngl.BLEND)
        return a
