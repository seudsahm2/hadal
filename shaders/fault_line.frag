#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform float uBendAmplitude; // + bends up into rival half, - bends down into player half

out vec4 fragColor;

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = fragCoord / max(uResolution, vec2(1.0));

  float centerY = uResolution.y * 0.5;
  float arch = sin(uv.x * 3.14159265) * uBendAmplitude;
  float jitter = sin(uv.x * 38.0 + uTime * 9.0) * 1.8
               + sin(uv.x * 84.0 - uTime * 14.0) * 0.9;

  float seamY = centerY + arch + jitter;
  float dist = abs(fragCoord.y - seamY);

  float core = smoothstep(3.2, 0.0, dist);
  float glow = smoothstep(14.0, 0.0, dist);

  vec3 sonarGold = vec3(0.961, 0.690, 0.255); // #F5B041
  vec3 specular = vec3(1.0, 0.820, 0.400);    // #FFD166
  vec3 col = mix(sonarGold * glow, specular, core);

  fragColor = vec4(col, clamp(glow * 0.75 + core, 0.0, 1.0));
}
