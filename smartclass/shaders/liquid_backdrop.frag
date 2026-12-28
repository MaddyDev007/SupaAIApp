#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;    // backdrop size, set by Flutter
uniform vec2 uOrigin;  // glass top-left on screen (physical px)
uniform vec2 uRect;    // glass size (physical px)
uniform float uDpr;
uniform float uDark;
uniform float uTint;   // 0..1
uniform float uBend;   // logical px
uniform float uFrost;  // 0 = clear bubble, 1 = frosted bar
uniform sampler2D uTexture;  // set by Flutter

out vec4 fragColor;

vec3 pick(vec2 pos) {
  return texture(uTexture, clamp(pos / uSize, 0.0, 1.0)).rgb;
}

void main() {
  vec2 pos = FlutterFragCoord().xy;
  vec2 halfSize = uRect * 0.5;
  vec2 p = pos - uOrigin - halfSize;
  float r = halfSize.y;
  float ax = max(halfSize.x - r, 0.0);
  vec2 v = p - vec2(clamp(p.x, -ax, ax), 0.0);
  float len = length(v);
  float d = len - r;
  if (d > 0.0) {
    fragColor = vec4(pick(pos), 1.0);
    return;
  }
  vec2 n = len > 0.001 ? v / len : vec2(0.0);

  // Flat centre, strongly curved rim.
  float edge = 1.0 - clamp(-d / (mix(20.0, 14.0, uFrost) * uDpr), 0.0, 1.0);
  vec2 at = pos + n * edge * edge * uBend * uDpr;

  // The bar is blurred before this shader runs.
  vec3 color = pick(at);

  float grey = dot(color, vec3(0.213, 0.715, 0.072));
  color = clamp(mix(vec3(grey), color, mix(1.35, 1.8, uFrost)), 0.0, 1.0);
  color = mix(color, mix(vec3(1.0), vec3(0.11), uDark), uTint);

  // Edge thickness, then light from the top-left and its echo.
  color *= 1.0 - 0.07 * edge * edge * edge;
  float facing = abs(dot(n, normalize(vec2(-0.5, -1.0))));
  float lip = smoothstep(-2.0 * uDpr, -0.3 * uDpr, d);
  float shine = lip * (0.25 + 0.75 * pow(facing, 3.0)) * mix(1.0, 0.45, uDark) * mix(1.0, 0.6, uFrost);
  color = mix(color, vec3(1.0), shine);

  fragColor = vec4(color, 1.0);
}