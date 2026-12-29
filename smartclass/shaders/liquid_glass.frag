#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;    // backdrop size, set by Flutter
uniform vec2 uCenter;  // glass centre on screen (physical px)
uniform vec2 uHalf;    // half size (physical px)
uniform float uRadius; // corner radius (physical px)
uniform float uDpr;
uniform sampler2D uTexture;  // screen behind, set by Flutter

out vec4 fragColor;

void main() {
  vec2 pos = FlutterFragCoord().xy;
  vec2 p = pos - uCenter;

  vec2 q = abs(p) - uHalf + uRadius;
  float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uRadius;

  vec2 at = pos;
  if (d < 0.0) {
    vec2 g = max(q, 0.0);
    if (g.x + g.y <= 0.0) g = q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    vec2 n = normalize(g) * sign(p + 0.0001);

    // Clear in the middle, bending only near the edge.
    float t = clamp(1.0 + d / (16.0 * uDpr), 0.0, 1.0);
    float curve = 1.0 - sqrt(1.0 - t * t * 0.98);
    at = uCenter + p * 0.95 + n * curve * 42.0 * uDpr;
  }

  fragColor = vec4(texture(uTexture, clamp(at / uSize, 0.0, 1.0)).rgb, 1.0);
}
