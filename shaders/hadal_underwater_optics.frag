// HADAL v3 underwater lens (designer: art_source/v3_masters/ocean_water).
// Used as a full-screen ImageFilter.shader over the race (Impeller only);
// only change from the designer copy: the GLES y-flip.
#include <flutter/runtime_effect.glsl>

uniform vec2  uResolution;       // Viewport width, height in px
uniform float uTime;             // Elapsed seconds
uniform float uSpeedNorm;        // 0.0 cruise -> 1.0 boost / slipwarp
uniform float uDepthNorm;        // 0.0 sunlit shallow -> 1.0 abyssal trench
uniform float uHeatShimmer;      // 0.0 normal -> 1.0 near magma vents / thermal jets
uniform vec3  uBiomeTint;        // Beer-Lambert biome tint RGB (from ocean_water_integration_manifest.json)
uniform sampler2D uSceneTex;     // Rendered 3D scene frame
uniform sampler2D uCausticTex;   // Seamless 1K ocean_caustics_voronoi_1k.png

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / uResolution;
#ifdef IMPELLER_TARGET_OPENGLES
    // ImageFilter.shader input is y-flipped on the GLES backend.
    uv.y = 1.0 - uv.y;
#endif
    vec2 centered = uv - 0.5;
    float edgeDist = length(centered * vec2(uResolution.x / uResolution.y, 1.0));

    // 1. Subtle Fluid Refraction Warp (1.5-3.0 px organic underwater wave bend + magma shimmer)
    float waveAmt = (0.0016 + 0.0038 * uHeatShimmer) * (0.65 + 0.35 * edgeDist);
    vec2 refractOff = vec2(
        sin(uv.y * 16.0 + uTime * 2.4) + 0.5 * cos(uv.x * 11.0 - uTime * 1.7),
        cos(uv.x * 14.0 + uTime * 2.1) + 0.5 * sin(uv.y * 19.0 + uTime * 2.9)
    ) * waveAmt;
    vec2 uvRef = clamp(uv + refractOff, vec2(0.002), vec2(0.998));

    // 2. Underwater Pressurized Dive-Lens Edge Chromatic Aberration (amplified during Boost/Warp!)
    float caStrength = (0.0014 + 0.0046 * uSpeedNorm) * pow(edgeDist, 1.8);
    vec2 caDir = normalize(centered + vec2(1e-5)) * caStrength;
    float r = texture(uSceneTex, clamp(uvRef + caDir, vec2(0.0), vec2(1.0))).r;
    float g = texture(uSceneTex, uvRef).g;
    float b = texture(uSceneTex, clamp(uvRef - caDir, vec2(0.0), vec2(1.0))).b;
    vec3 col = vec3(r, g, b);

    // 3. Dual-Scrolling Screen-Space Ambient Caustics Wash (strongest near upper screen / shallow tiers)
    vec2 cUv1 = uvRef * vec2(1.8, 1.1) + vec2(uTime * 0.032, uTime * 0.021);
    vec2 cUv2 = uvRef * vec2(2.3, 1.4) + vec2(-uTime * 0.026, uTime * 0.035);
    vec3 caust = texture(uCausticTex, fract(cUv1)).rgb * 0.55 + texture(uCausticTex, fract(cUv2)).rgb * 0.45;
    float causticMask = (1.0 - uDepthNorm * 0.78) * smoothstep(0.95, 0.15, uv.y);
    col += caust * uBiomeTint * (0.14 * causticMask);

    // 4. Beer-Lambert Wavelength Absorption & Deep Vignette Backscatter
    vec3 absorb = mix(vec3(0.96, 1.00, 1.02), uBiomeTint * 1.15, 0.22 + 0.26 * uDepthNorm);
    col *= absorb;
    float vig = smoothstep(0.45, 1.18, edgeDist);
    col = mix(col, uBiomeTint * 0.22, vig * (0.28 + 0.20 * uDepthNorm));

    // 5. Speed-Reactive Radial Water-Shear Streaks along lens periphery during Boost/Warp!
    if (uSpeedNorm > 0.05) {
        float ang = atan(centered.y, centered.x);
        float streak = pow(0.5 + 0.5 * sin(ang * 42.0 + uTime * 18.0), 6.0);
        float shearMask = smoothstep(0.38, 0.92, edgeDist) * uSpeedNorm;
        col += vec3(0.48, 0.94, 1.0) * streak * shearMask * 0.28;
    }

    fragColor = vec4(col, 1.0);
}
