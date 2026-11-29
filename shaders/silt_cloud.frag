#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform float uIntensity; // 0.0 (cleared) .. 1.0 (full 65% sediment mudslide)

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(234.34, 435.345));
  p += dot(p, p + 34.23);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  float a = hash(i);
  float b = hash(i + vec2(1.0, 0.0));
  float c = hash(i + vec2(0.0, 1.0));
  float d = hash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / max(uResolution, vec2(1.0));
  float n1 = noise(uv * 7.5 + vec2(uTime * 0.35, -uTime * 0.65));
  float n2 = noise(uv * 15.0 + vec2(-uTime * 0.5, -uTime * 1.1));
  float sediment = clamp(n1 * 0.65 + n2 * 0.35, 0.0, 1.0);

  // Obscures ~65% of viewport with dense swirling abyssal silt
  float mask = smoothstep(0.28, 0.72, sediment) * uIntensity;
  vec3 siltColor = mix(vec3(0.05, 0.07, 0.08), vec3(0.14, 0.12, 0.09), sediment);

  fragColor = vec4(siltColor, mask * 0.92);
}
