#include <flutter/runtime_effect.glsl>

// The engine binds the input size and live backdrop for ImageFilter.shader.
uniform vec2 uSize;
uniform float uRadius;
uniform float uPixelRatio;
uniform sampler2D uBackdrop;
out vec4 fragColor;

vec4 sampleAt(vec2 p) {
  vec2 uv = clamp(p / uSize, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop, uv);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  vec2 halfSize = uSize * 0.5;
  float radius = min(uRadius, min(halfSize.x, halfSize.y));
  vec2 point = p - halfSize;
  vec2 nearest = clamp(point, radius - halfSize, halfSize - radius);
  vec2 outward = point - nearest;
  float depth = max(0.0, radius - length(outward));
  vec2 normal = outward / max(0.001, length(outward));

  // Trace the rounded lip into the surface. The steep part of the lens
  // compresses the reflection, leaving the centre optically flat.
  float lipWidth = min(radius, 12.0 * uPixelRatio);
  float lip = 1.0 - smoothstep(0.0, lipWidth, depth);
  vec2 q = p - normal * lip * lip * lipWidth * 0.84;
  float blur = mix(6.5, 0.9, lip) * uPixelRatio;

  // Two rotated rings soften fine detail without blurring the controls.
  vec4 color = sampleAt(q) * 0.16;
  for (int i = 0; i < 6; i++) {
    float a = float(i) * 1.04719755;
    vec2 axis = vec2(cos(a), sin(a));
    vec2 rotated = mat2(0.8660254, 0.5, -0.5, 0.8660254) * axis;
    color += sampleAt(q + axis * blur * 0.56) * 0.09;
    color += sampleAt(q + rotated * blur * 1.23) * 0.05;
  }
  float light = dot(normal, vec2(-0.53, -0.848));
  color.rgb = mix(color.rgb, vec3(color.a), lip * pow(abs(light), 4.0) * 0.34);
  fragColor = color;
}
