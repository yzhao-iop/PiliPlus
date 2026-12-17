// Glass droplet lens for the floating bottom navigation bar.
//
// Ported from the KernelSU DampedDragAnimation lens used by
// liuran001/WeChat-LiquidGlass (AGSL): rounded-rect SDF refraction with
// seven-tap spectral dispersion over a blurred, saturated backdrop.
//
// Applied through a BackdropFilter's ImageFilter.shader. On that path the
// engine binds the full compositor-pass backdrop: FlutterFragCoord() is in
// screen-space physical pixels and u_size is the full-screen physical size
// (see Flutter's ImageFilter.shader contract and the reference package's
// liquid_glass_render.frag). The shader therefore maps screen pixels back to
// logical screen coordinates before evaluating the droplet SDF, and draws
// nothing outside the droplet so the unclipped filter output stays invisible.

#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

// Flutter < 3.46 on OpenGL ES stores backdrop textures bottom-up; 3.46+
// exposes IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED and needs no manual flip.
#if defined(IMPELLER_TARGET_OPENGLES) && \
    !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
#define DROPLET_FLIP_SAMPLE_Y 1
#endif

// Slots 0-1: bound backdrop texture size in physical pixels, set by the engine.
uniform vec2 u_size;
// Slots 2-3: full screen logical size.
uniform vec2 u_viewLogical;
// Slots 4-7: droplet centre (xy) and base half size (zw) in screen logical
// coordinates, before the droplet scale is applied.
uniform vec4 u_capsule;
// Slots 8-9: current droplet scale (x, y), including host growth.
uniform vec2 u_dropletScale;
// Slots 10-11: refraction band height and displacement amount in unscaled
// droplet-local logical pixels.
uniform vec2 u_refract;
// Slot 12: chromatic dispersion strength.
uniform float u_aberration;
// Slot 13: backdrop saturation multiplier.
uniform float u_saturation;

uniform sampler2D u_texture;

out vec4 fragColor;

float sdRoundedRect(vec2 coord, vec2 halfSize, float radius) {
  vec2 cornerCoord = abs(coord) - (halfSize - vec2(radius));
  float outside = length(max(cornerCoord, vec2(0.0))) - radius;
  float inside = min(max(cornerCoord.x, cornerCoord.y), 0.0);
  return outside + inside;
}

vec2 gradSdRoundedRect(vec2 coord, vec2 halfSize, float radius) {
  vec2 cornerCoord = abs(coord) - (halfSize - vec2(radius));
  if (cornerCoord.x >= 0.0 || cornerCoord.y >= 0.0) {
    return sign(coord) * normalize(max(cornerCoord, vec2(0.0)) + vec2(1e-6));
  } else {
    float gradX = step(cornerCoord.y, cornerCoord.x);
    return sign(coord) * vec2(gradX, 1.0 - gradX);
  }
}

vec2 uvForLogical(vec2 logicalPos) {
  vec2 uv = logicalPos / max(u_viewLogical, vec2(1.0));
#ifdef DROPLET_FLIP_SAMPLE_Y
  uv.y = 1.0 - uv.y;
#endif
  return clamp(uv, vec2(0.0), vec2(1.0));
}

vec4 surfaceAt(vec2 localPos) {
  vec2 logicalPos = u_capsule.xy + localPos * u_dropletScale;
  return texture(u_texture, uvForLogical(logicalPos));
}

vec3 applySaturation(vec3 color) {
  float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
  return mix(vec3(luma), color, u_saturation);
}

void main() {
  vec2 screenUV = FlutterFragCoord().xy / max(u_size, vec2(1.0));
#ifdef DROPLET_FLIP_SAMPLE_Y
  screenUV.y = 1.0 - screenUV.y;
#endif
  vec2 screenLogical = screenUV * u_viewLogical;

  vec2 centeredLogical = screenLogical - u_capsule.xy;
  vec2 invScale = 1.0 / max(u_dropletScale, vec2(0.0001));
  vec2 local = centeredLogical * invScale;

  vec2 halfSize = max(u_capsule.zw, vec2(0.5));
  float radius = min(halfSize.x, halfSize.y);
  float sd = sdRoundedRect(local, halfSize, radius);

  vec2 physicalPerLogical = max(
    u_size / max(u_viewLogical, vec2(1.0)),
    vec2(1.0)
  );
  float logicalPerPixel = 1.0 / max(
    min(physicalPerLogical.x, physicalPerLogical.y),
    1.0
  );
  float minScale = min(u_dropletScale.x, u_dropletScale.y);
  float coverage = clamp(
    0.5 - (sd * minScale) / max(logicalPerPixel, 1e-4),
    0.0,
    1.0
  );

  vec4 result = vec4(0.0);
  if (coverage > 0.0) {
    vec2 refractedLocal = local;
    vec2 grad = vec2(0.0, 1.0);
    float refractionHeight = u_refract.x;
    if (refractionHeight > 0.001 && -sd < refractionHeight) {
      float inside = -min(sd, 0.0);
      float t = clamp(1.0 - inside / refractionHeight, 0.0, 1.0);
      float circle = 1.0 - sqrt(max(0.0, 1.0 - t * t));
      float d = circle * u_refract.y;
      float gradRadius = min(radius * 1.5, min(halfSize.x, halfSize.y));
      grad = normalize(
        gradSdRoundedRect(local, halfSize, gradRadius) + vec2(1e-5)
      );
      refractedLocal = local + d * grad;

      float dispersion =
        u_aberration *
        ((local.x * local.y) / max(halfSize.x * halfSize.y, 1.0));
      vec2 dispersed = d * grad * dispersion;

      vec4 color = vec4(0.0);
      vec4 tap;
      tap = surfaceAt(refractedLocal + dispersed);
      color.r += tap.r / 3.5;
      color.a += tap.a / 7.0;
      tap = surfaceAt(refractedLocal + dispersed * (2.0 / 3.0));
      color.r += tap.r / 3.5;
      color.g += tap.g / 7.0;
      color.a += tap.a / 7.0;
      tap = surfaceAt(refractedLocal + dispersed * (1.0 / 3.0));
      color.r += tap.r / 3.5;
      color.g += tap.g / 3.5;
      color.a += tap.a / 7.0;
      tap = surfaceAt(refractedLocal);
      color.g += tap.g / 3.5;
      color.a += tap.a / 7.0;
      tap = surfaceAt(refractedLocal - dispersed * (1.0 / 3.0));
      color.g += tap.g / 3.5;
      color.b += tap.b / 3.0;
      color.a += tap.a / 7.0;
      tap = surfaceAt(refractedLocal - dispersed * (2.0 / 3.0));
      color.b += tap.b / 3.0;
      color.a += tap.a / 7.0;
      tap = surfaceAt(refractedLocal - dispersed);
      color.r += tap.r / 7.0;
      color.b += tap.b / 3.0;
      color.a += tap.a / 7.0;

      vec3 rgb = applySaturation(color.rgb);
      result = vec4(rgb, max(color.a, coverage));
    } else {
      vec4 centerSample = surfaceAt(local);
      vec3 rgb = applySaturation(centerSample.rgb);
      result = vec4(rgb, max(centerSample.a, coverage));
    }
    result *= coverage;
  }
  fragColor = result;
}
