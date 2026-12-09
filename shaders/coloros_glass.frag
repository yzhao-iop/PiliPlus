// ColorOS 17 style liquid glass.
//
// The refraction stage is ported from Kyant0/Backdrop (Apache-2.0):
// RoundedRectSDF + circleMap bevel + normalized SDF gradient, the same
// math its AGSL shader applies to a captured RenderNode on Android.
// Flutter cannot sample sibling views, so this runs as the filter of a
// BackdropFilterLayer instead: sampler 0 is the full-screen backdrop
// texture and FlutterFragCoord() is screen-space physical pixels.
// A blur layer is painted into the backdrop before this pass, so the
// shader only bends, saturates, tints and lights the blurred image.
//
// Uniform slots (float index in declaration order):
//   0,1    uSize        surface size, logical px
//   2,3    uOrigin      surface top-left, physical px
//   4,5    uScale       physical px per logical px
//   6,7    uScreenSize  full-screen physical px
//   8..11  uRadii       corner radii (tl, tr, br, bl), logical px
//   12..15 uTint        straight RGBA
//   16..19 uOptics      refraction height, refraction amount, rim width,
//                       rim light
//   20..23 uShade       rim shade, light angle (rad), saturation, body shade

#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec2 uOrigin;
uniform vec2 uScale;
uniform vec2 uScreenSize;
uniform vec4 uRadii;
uniform vec4 uTint;
uniform vec4 uOptics;
uniform vec4 uShade;

uniform sampler2D uBackdrop;

out vec4 fragColor;

const float kEps = 0.5;

float sdRoundedRect(vec2 p, vec2 halfSize, float r) {
  r = min(r, min(halfSize.x, halfSize.y));
  vec2 q = abs(p) - halfSize + r;
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float cornerRadius(vec2 p) {
  if (p.x >= 0.0) {
    return p.y <= 0.0 ? uRadii.y : uRadii.z;
  }
  return p.y <= 0.0 ? uRadii.x : uRadii.w;
}

float sdShape(vec2 p, vec2 halfSize) {
  return sdRoundedRect(p, halfSize, cornerRadius(p));
}

// Normalized gradient of the shape SDF, pointing outward.
vec2 gradShape(vec2 p, vec2 halfSize) {
  vec2 g = vec2(
    sdShape(p + vec2(kEps, 0.0), halfSize) -
        sdShape(p - vec2(kEps, 0.0), halfSize),
    sdShape(p + vec2(0.0, kEps), halfSize) -
        sdShape(p - vec2(0.0, kEps), halfSize)
  );
  float len = length(g);
  return len > 0.00001 ? g / len : vec2(0.0);
}

// Backdrop's bevel depth profile: steep at the rim, flat inside.
float circleMap(float x) {
  x = clamp(x, 0.0, 1.0);
  return 1.0 - sqrt(1.0 - x * x);
}

// Impeller binds the implicit backdrop sampler as Nearest-Neighbor, so a
// plain texture() snaps the lens to whole texels and stair-steps the
// refraction. Four taps restore bilinear.
vec4 sampleBackdrop(vec2 uv) {
  vec2 invSize = 1.0 / uScreenSize;
  vec2 px = clamp(uv, vec2(0.0), vec2(1.0)) * uScreenSize - 0.5;
  vec2 f = fract(px);
  vec2 p0 = floor(px);
  vec4 c0 = texture(
      uBackdrop, clamp((p0 + vec2(0.5, 0.5)) * invSize, vec2(0.0), vec2(1.0)));
  vec4 c1 = texture(
      uBackdrop, clamp((p0 + vec2(1.5, 0.5)) * invSize, vec2(0.0), vec2(1.0)));
  vec4 c2 = texture(
      uBackdrop, clamp((p0 + vec2(0.5, 1.5)) * invSize, vec2(0.0), vec2(1.0)));
  vec4 c3 = texture(
      uBackdrop, clamp((p0 + vec2(1.5, 1.5)) * invSize, vec2(0.0), vec2(1.0)));
  return mix(mix(c0, c1, f.x), mix(c2, c3, f.x), f.y);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 local = (frag - uOrigin) / uScale;
  vec2 halfSize = uSize * 0.5;
  vec2 p = local - halfSize;

  float sd = sdShape(p, halfSize);
  vec2 grad = gradShape(p, halfSize);

  // Lens bevel: displacement is strongest at the rim and fades to zero
  // one refraction height inside, matching Backdrop's refraction shader.
  float band = max(uOptics.x, 0.5);
  float inside = clamp(-sd / band, 0.0, 1.0);
  float lens = circleMap(1.0 - inside);
  float amount = lens * uOptics.y;

  vec2 uv = frag / uScreenSize;
  // grad points outward, so subtracting bends the sample inward.
  vec2 bend = grad * amount * uScale / uScreenSize;
  // Chromatic dispersion: a slight R/B split along the lens gradient.
  vec2 split = grad * (amount * 0.08) * uScale / uScreenSize;

  vec3 color;
  if (lens > 0.002) {
    color = vec3(
        sampleBackdrop(uv - bend + split).r,
        sampleBackdrop(uv - bend).g,
        sampleBackdrop(uv - bend - split).b);
  } else {
    color = sampleBackdrop(uv).rgb;
  }

  // Vibrancy: ColorOS glass keeps the backdrop's hues strong.
  float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
  color = mix(vec3(luma), color, uShade.z);

  // Milky veil, which is what keeps text readable on the glass.
  color = color * (1.0 - uTint.a) + uTint.rgb * uTint.a;

  // Pull bright backdrops down a touch so dark glass stays calm.
  float body = dot(color, vec3(0.2126, 0.7152, 0.0722));
  color *= 1.0 - uShade.w * smoothstep(0.30, 1.0, body);

  // Directional rim: bright where the light hits, shaded on the far side.
  float rimWidth = max(uOptics.z, 0.5);
  float rim = 1.0 - smoothstep(0.0, rimWidth, -sd);
  vec2 lightDir = vec2(cos(uShade.y), sin(uShade.y));
  float ndl = dot(grad, lightDir);
  color += vec3(pow(max(ndl, 0.0), 2.0) * rim * uOptics.w);
  color *= 1.0 - pow(max(-ndl, 0.0), 2.0) * rim * uShade.x;

  // Crisp hairline, strongest where the light hits.
  float hair = 1.0 - smoothstep(0.0, 0.9, -sd);
  color = mix(color, vec3(1.0), hair * (0.10 + 0.22 * max(ndl, 0.0)));

  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
