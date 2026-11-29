#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform vec2 uPodScreenPos;
uniform float uPodAngle;
uniform float uHalfConeRad;
uniform float uTime;
uniform vec2 uSonarOrigin;
uniform float uSonarRadius;
uniform float uSonarAlpha;
uniform float uScale;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float causticNoise(vec2 uv, float t) {
  vec2 i = floor(uv);
  vec2 f = fract(uv);
  f = f * f * (3.0 - 2.0 * f);
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0));
  float c = hash21(i + vec2(0.0, 1.0));
  float d = hash21(i + vec2(1.0, 1.0));
  float n = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
  return 0.5 + 0.5 * sin(n * 6.2831 + t * 2.1);
}

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  float invScale = 1.0 / max(uScale, 0.001);

  // Convert physical delta into logical viewport pixels so cone range is DPR-independent
  vec2 delta = (fragCoord - uPodScreenPos) * invScale;
  float dist = length(delta);

  // Forward direction points downward (+Y), rotated by pod bank angle
  vec2 forward = vec2(-sin(uPodAngle), cos(uPodAngle));
  vec2 dir = dist > 0.001 ? delta / dist : forward;

  float cosAngle = clamp(dot(dir, forward), -1.0, 1.0);
  float angle = acos(cosAngle);

  // Soft angular and radial falloff for volumetric floodlight cone (#FFD166)
  float coneEdge = smoothstep(uHalfConeRad + 0.10, max(0.0, uHalfConeRad - 0.12), angle);
  float rangeFalloff = smoothstep(340.0, 28.0, dist);
  float beam = coneEdge * rangeFalloff;

  // Floating underwater dust motes illuminated inside the cone
  vec2 logicalCoord = fragCoord * invScale;
  vec2 moteGrid = logicalCoord * 0.065 + vec2(sin(uTime * 0.5) * 0.6, uTime * 1.6);
  float moteSeed = hash21(floor(moteGrid));
  float moteSpark = step(0.965, moteSeed) * smoothstep(0.45, 0.05, length(fract(moteGrid) - 0.5));

  // Subtle animated underwater caustics inside the beam
  float caustic = causticNoise(logicalCoord * 0.045 + vec2(0.0, uTime * 1.4), uTime);
  float beamGlow = beam * (0.16 + 0.08 * caustic + moteSpark * 0.45);

  // Sonar Ping concentric refractive ring illumination (#F5B041)
  float sonarDist = length((fragCoord - uSonarOrigin) * invScale);
  float ringBand = smoothstep(22.0, 0.0, abs(sonarDist - uSonarRadius)) * uSonarAlpha;
  float revealedInterior = step(sonarDist, uSonarRadius) * uSonarAlpha * 0.22;

  // 58% deep-sea darkness outside the cone (keeps walls/ore readable on mobile)
  float shadowAlpha = 0.58 * (1.0 - clamp(beam * 0.92 + revealedInterior, 0.0, 0.92));

  vec3 shadowColor = vec3(0.004, 0.008, 0.016);    // #010204
  vec3 specularGold = vec3(1.000, 0.820, 0.400);   // #FFD166
  vec3 sonarGold = vec3(0.961, 0.690, 0.255);      // #F5B041

  vec3 finalRgb = shadowColor + specularGold * beamGlow + sonarGold * (ringBand * 0.65);
  float finalAlpha = clamp(shadowAlpha + beamGlow * 0.42 + ringBand * 0.55, 0.0, 0.90);

  fragColor = vec4(finalRgb, finalAlpha);
}
