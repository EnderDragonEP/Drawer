#version 460 core

// Liquid Glass over the picture of the wallpaper: the picture, already blurred, bent near
// the surface's edge as a lens bends it, under the glass's own tint and a rim of light.
//
// The lens (how far, and which way, a point near the edge of the rounded rectangle is moved)
// is adapted from the refraction shader of Kyant0/backdrop, https://github.com/Kyant0/backdrop
//
//   Copyright 2025 Kyant
//   Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0
//
// Changed for Flutter: one pass that samples a picture, with the tint and the rim in it,
// where backdrop runs a chain of effects over a recorded layer.

#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;       // the surface, in its own logical pixels
uniform float uRadius;    // its corner radius
uniform vec4 uPicture;    // the picture's left, top, width and height, in the surface's pixels
uniform float uLensDepth; // how far in from the edge the glass bends what is behind it
uniform float uLensBend;  // how far it moves it, at the edge
uniform vec4 uTint;       // the glass's own colour over the picture (not premultiplied)
uniform float uRim;       // how bright the rim of light is, 0 to 1
uniform float uPixel;     // a screen pixel, in logical pixels: the edge is smoothed over one
uniform float uOpacity;   // of the whole surface, 0 to 1
uniform sampler2D uBackdrop;

out vec4 fragColor;

float roundedRect(vec2 p, vec2 halfSize, float radius) {
  vec2 corner = abs(p) - (halfSize - vec2(radius));
  return length(max(corner, 0.0)) - radius + min(max(corner.x, corner.y), 0.0);
}

// Which way is out, at p: the distance field's gradient.
vec2 outward(vec2 p, vec2 halfSize, float radius) {
  vec2 corner = abs(p) - (halfSize - vec2(radius));
  vec2 s = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
  if (corner.x >= 0.0 || corner.y >= 0.0) {
    vec2 m = max(corner, 0.0);
    return s * m / max(length(m), 1e-4);
  }
  return corner.x > corner.y ? vec2(s.x, 0.0) : vec2(0.0, s.y);
}

void main() {
  vec2 at = FlutterFragCoord().xy;
  vec2 halfSize = uSize * 0.5;
  vec2 p = at - halfSize;
  float radius = min(uRadius, min(halfSize.x, halfSize.y));
  float distance = roundedRect(p, halfSize, radius);
  float cover = clamp(0.5 - distance / uPixel, 0.0, 1.0);
  if (cover <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  float inside = max(-distance, 0.0);

  // The lens: within uLensDepth of the edge, what shows is taken from further in, more so
  // the nearer the edge, along a quarter circle, as through the rounded edge of a pane.
  vec2 from = at;
  vec2 normal = outward(p, halfSize, min(radius * 1.5, min(halfSize.x, halfSize.y)));
  if (uLensDepth > 0.0 && inside < uLensDepth) {
    float x = 1.0 - inside / uLensDepth;
    float bend = (1.0 - sqrt(max(1.0 - x * x, 0.0))) * uLensBend;
    vec2 toCentre = length(p) > 1e-3 ? normalize(p) : vec2(0.0);
    vec2 way = normal + toCentre;
    way = length(way) > 1e-3 ? normalize(way) : normal;
    from = at - bend * way;
  }

  vec2 uv = clamp((from - uPicture.xy) / uPicture.zw, 0.0, 1.0);
  vec3 colour = texture(uBackdrop, uv).rgb;
  colour = mix(colour, uTint.rgb, uTint.a);

  // The rim: a hairline of light just inside the edge, brightest where the edge faces the
  // light (from the top left) or away from it, as the edge of real glass.
  float rim = 1.0 - smoothstep(0.0, max(1.25, uPixel * 2.0), inside);
  float facing = abs(dot(normal, vec2(-0.7071, -0.7071)));
  colour += vec3(rim * uRim * (0.25 + 0.75 * facing));

  float alpha = cover * uOpacity;
  fragColor = vec4(clamp(colour, 0.0, 1.0) * alpha, alpha);
}
