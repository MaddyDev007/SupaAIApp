#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;      // sampled area
uniform vec2 uCenter;    // droplet centre
uniform vec2 uHalf;      // droplet half width, half height
uniform float uStrength; // 0 = flat, 1 = full lens
uniform float uDark;     // 0 = light theme, 1 = dark
uniform sampler2D uTexture;

out vec4 fragColor;

void main() {
  vec2 pos = FlutterFragCoord().xy;
  vec2 p = pos - uCenter;

  // Distance to the pill edge, and the outward direction.
  float r = uHalf.y;
  float ax = max(uHalf.x - r, 0.0);
  vec2 v = p - vec2(clamp(p.x, -ax, ax), 0.0);
  float len = length(v);
  float d = len - r;

  if (d > 0.0 || uStrength <= 0.0) {
    fragColor = texture(uTexture, pos / uSize);
    return;
  }

  vec2 n = len > 0.001 ? v / len : vec2(0.0);
  float edge = 1.0 - clamp(-d / 20.0, 0.0, 1.0);

  // Centre magnifies a little; the rim bends strongly.
  vec2 lensPos = uCenter + p * (1.0 - 0.08 * uStrength);
  float bend = pow(edge, 2.5) * 16.0 * uStrength;
  vec2 at = lensPos + n * bend;

  // Tiny 4-point blur at the rim, so the bend looks fluid.
  float soft = edge * edge * 1.2 * uStrength;
  vec4 color = 0.25 * (
      texture(uTexture, (at + vec2(soft, 0.0)) / uSize) +
      texture(uTexture, (at - vec2(soft, 0.0)) / uSize) +
      texture(uTexture, (at + vec2(0.0, soft)) / uSize) +
      texture(uTexture, (at - vec2(0.0, soft)) / uSize));

  // Glass thickness: dark rim on light theme, pale rim on dark.
  float shade = pow(edge, 3.0) * mix(0.18, 0.22, uDark) * uStrength;
  color = color * (1.0 - shade) + vec4(vec3(uDark) * shade, shade);

  // Bright lip facing the light, plus a fainter full outline.
  float facing = abs(dot(n, normalize(vec2(-0.5, -1.0))));
  float lip = smoothstep(-3.5, -0.8, d);
  float shine = lip * (0.15 + 0.85 * pow(facing, 4.0)) *
      mix(1.0, 0.7, uDark) * uStrength;
  color = color * (1.0 - shine) + vec4(shine);

  fragColor = color;
}
