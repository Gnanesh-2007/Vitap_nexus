#version 460 core
#include <flutter/runtime_effect.glsl>

// A slow, flowing nebula. Three colours are mixed through layers of warped noise.
// uEnergy (0..1) sets how fast and how contrasty it is; uTouch makes a ripple where you press.

uniform vec2 uSize;
uniform float uTime;
uniform float uEnergy;
uniform vec3 uTouch;   // x, y in pixels, strength 0..1
uniform vec3 uC1;
uniform vec3 uC2;
uniform vec3 uC3;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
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

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  for (int i = 0; i < 4; i++) {
    v += a * noise(p);
    p = p * 2.02 + vec2(1.7, 9.2);
    a *= 0.5;
  }
  return v;
}

void main() {
  vec2 fc = FlutterFragCoord().xy;
  vec2 uv = fc / uSize;
  float aspect = uSize.x / uSize.y;
  vec2 p = vec2(uv.x * aspect, uv.y);
  float t = uTime * (0.04 + 0.09 * uEnergy);

  // ripple from the touch point
  vec2 tp = vec2(uTouch.x / uSize.x * aspect, uTouch.y / uSize.y);
  float d = distance(p, tp);
  float ripple = uTouch.z * sin(d * 20.0 - uTime * 7.0) * exp(-d * 3.2);
  p += vec2(ripple * 0.035);

  vec2 q = vec2(fbm(p * 1.6 + vec2(t, 0.0)), fbm(p * 1.6 + vec2(5.2, 1.3) - vec2(t)));
  vec2 r = vec2(
    fbm(p * 1.6 + 2.0 * q + vec2(1.7, 9.2) + vec2(t * 1.3)),
    fbm(p * 1.6 + 2.0 * q + vec2(8.3, 2.8) - vec2(t * 1.1))
  );
  float f = fbm(p * 1.6 + 2.5 * r);

  vec3 col = mix(uC1, uC2, clamp(f * 1.45, 0.0, 1.0));
  col = mix(col, uC3, clamp(length(q) * 0.9 * (0.35 + uEnergy), 0.0, 1.0) * 0.55);
  col += vec3(ripple * 0.16);

  // keep the left side (where the text sits) a little calmer
  float left = smoothstep(0.0, 0.75, 1.0 - uv.x);
  col *= 1.0 - 0.2 * left;

  fragColor = vec4(col, 1.0);
}
