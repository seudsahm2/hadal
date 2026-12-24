"""Bake original periodic Sunlit materials. Run with Python, numpy and Pillow."""
from pathlib import Path
import numpy as np
from PIL import Image

out = Path(__file__).resolve().parents[1] / 'assets' / 'ocean'
rng = np.random.default_rng(1048)
n = 512
y, x = np.mgrid[:n, :n]
u, v = x * 2*np.pi/n, y * 2*np.pi/n
kx, ky = np.meshgrid(np.fft.fftfreq(n)*n, np.fft.fftfreq(n)*n)


def noise(f, stretch=1):
    power = np.exp(-((kx/f)**2+(ky*stretch/f)**2))
    z = np.fft.ifft2(np.fft.fft2(rng.normal(size=x.shape))*power).real
    return z / z.std()


def save(name, value, tint):
    a = value[..., None] * np.array(tint)
    Image.fromarray(np.clip(a, 0, 255).astype('uint8')).save(out/f'shelf_{name}.webp', quality=92)


def slope(z, axis):
    return (np.roll(z, -1, axis)-np.roll(z, 1, axis))/2


# Periodic, refracted photon density. Interpolate into neighbouring texels.
wave = noise(10, 0.74) + 0.09*noise(28)
a = x + 37*slope(wave, 1)
b = y + 37*slope(wave, 0)
light = np.zeros_like(wave)
for i in range(2):
    for j in range(2):
        ax, by = np.floor(a)+i, np.floor(b)+j
        np.add.at(light, (by.astype(int)%n, ax.astype(int)%n),
                  (1-abs(a-ax))*(1-abs(b-by)))
light = np.fft.ifft2(np.fft.fft2(light)*np.exp(-(kx*kx+ky*ky)/3400)).real
save('light', 50*np.log1p(light**1.8), [0.72, 0.94, 1])
save('surface', 171 + 43*wave + 136*slope(wave, 0) + 17*noise(39, 2)
     + 58*(slope(wave, 0) > 0.13), [0.8, 1, 1.05])
sand = np.sin(23*v+1.7*np.sin(3*u+2*v)+1.1*noise(5)+0.22*noise(13))
save('sand', 197+14*noise(5)+11*sand-19*sand**4+11*noise(160)
     + 4*noise(34), [1.04, 1, 0.91])
z = noise(4)+0.46*noise(11)+0.25*noise(28)+0.12*noise(65)+0.05*noise(180)
beds = np.sin(8*v+2*np.sin(u)+1.3*z)
stone = z - 0.45*np.exp(-14*(beds+0.9)**2) - 0.25*np.exp(-60*(z-0.3)**2)
save('karst', 176+17*z+9*noise(125)-150*slope(stone, 0)
     - 95*slope(stone, 1) - 45*(stone < -1.6), [0.98, 1, 0.94])
