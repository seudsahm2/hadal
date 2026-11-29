#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform vec2 uOrigin;
uniform float uRadius;
uniform float uAlpha;
uniform float uTime;
uniform float uScale;

out vec4 fragColor;

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  float invScale = 1.0 / max(uScale, 0.001);
  float dist = length((fragCoord - uOrigin) * invScale);

  float outerBand = smoothstep(10.0, 0.0, abs(dist - uRadius));
  float innerEcho = smoothstep(6.0, 0.0, abs(dist - max(0.0, uRadius - 22.0))) * 0.55;
  float band = clamp(outerBand + innerEcho, 0.0, 1.0);
  float pulse = 0.88 + 0.12 * sin(dist * 0.22 - uTime * 10.0);

  vec3 gold = vec3(0.961, 0.690, 0.255);     // #F5B041
  vec3 specular = vec3(1.0, 0.820, 0.400);   // #FFD166
  vec3 col = mix(gold, specular, outerBand) * band * pulse;

  fragColor = vec4(col, band * uAlpha * 0.90);
}
