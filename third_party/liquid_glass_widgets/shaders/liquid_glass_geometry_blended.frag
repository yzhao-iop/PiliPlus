// Copyright 2025, Tim Lehmann for whynotmake.it
// Copyright 2026, Sebastian Degenaar for pixel-innovations.com (liquid_glass_widgets)
//
// SPDX-License-Identifier: MIT
//
// Originally: Geometry precomputation shader using displacement-based encoding
// Modifications (2026):
//   - Migrated from displacement encoding to true surface normal encoding (V1).
//   - Switched precision from mediump to highp to fix ~1.5px banding on mobile.
//   - Added Windows/SkSL SPIR-V compatibility (literal-only indexing).
//   - Normal computed via dFdx/dFdy on the SDF field for accurate blend zones.
//   - MAX_SHAPES reduced from 64 to 16 to fit Impeller uniform buffer limits.
//   - Native iOS 27 edge (uNativeEdge) under a rim outline.
//
// Geometry precomputation shader for blended liquid glass shapes
// This shader pre-computes the surface normal and encodes it into a texture.
// Only needs to be re-run when shape geometry or layout changes.
//
// Texture layout (slots → displacement_encoding.glsl):
//   R: normal.x  [-1, 1] → [0, 1]
//   G: normal.y  [-1, 1] → [0, 1]
//   B: height    normalized to thickness
//   A: foreground alpha (SDF anti-aliasing)

#version 460 core
precision highp float; // mediump caused ~1.5px displacement banding on mobile (10-bit mantissa)

#include <flutter/runtime_effect.glsl>

// MAX_SHAPES must be defined before uShapeData so the array size is known.
// sdf.glsl uses an #ifndef guard so this definition takes precedence.
#define MAX_SHAPES 16

layout(location = 0) uniform vec2 uSize;
layout(location = 1) uniform vec4 uOpticalProps;
layout(location = 2) uniform vec2 uShapeSettings; // x = numShapes, y = dpr
layout(location = 3) uniform float uShapeData[MAX_SHAPES * 7];
// 1 with a rim outline or a frost (LiquidGlassSettings.rimShade or frost
// above 0): the native edge below. 0 leaves the geometry exactly as it was. Location 3 + MAX_SHAPES * 7,
// each element of uShapeData taking one.
layout(location = 115) uniform float uNativeEdge;

// sdf.glsl functions access uShapeData as a global (no array-by-value parameters,
// which are rejected by glslang on Windows/Vulkan SPIR-V compilation).
#include "sdf.glsl"
#include "displacement_encoding.glsl"

layout(location = 0) out vec4 fragColor;

// Distance of the second shape slot without its gradient. Used only to bound
// the two-shape (trigger ghost + platter) morph, the one shape count every
// popover and menu plays on open and close. Literal indices keep the SkSL
// SPIR-V backend happy (see sdf.glsl).
float sdfSecondShape(vec2 p) {
    return getShapeSDF(
        uShapeData[7],
        p,
        vec2(uShapeData[8], uShapeData[9]),
        vec2(uShapeData[10], uShapeData[11]),
        uShapeData[12],
        uShapeData[13]
    );
}

// Smooth-union distance of the two-shape morph from the two plain shape
// distances [d0] / [d1]. Once the shapes differ by at least the blend radius
// the normal-weighted blend adds nothing (e = 0), so min(d0, d1) is identical
// to sceneSDF and the two gradient SDFs are skipped; only the narrow band
// where the shapes merge falls back to the full evaluation.
float sceneSDFTwo(vec2 p, float k, float d0, float d1) {
    if (k <= 0.0 || abs(d0 - d1) >= k) return min(d0, d1);
    return sceneSDF(p, 2, k);
}

void main() {
    // Unpacked here rather than at global scope: global non-constant initialisers
    // (e.g. float x = uniform.y) are valid in desktop GLSL 4.6 but rejected by
    // SkSL / glslang on Windows (SPIR-V path).
    float uThickness = uOpticalProps.z;
    float uBlend = uOpticalProps.w;

    float uNumShapes = uShapeSettings.x;
    float uDpr = uShapeSettings.y;

    vec2 fragCoord = FlutterFragCoord().xy;

    int numShapes = int(uNumShapes);

    float smoothing = 1.5 * max(1.0, uDpr);
    float edgePad = 0.0;
    if (uNativeEdge > 1.5) {
        // Clear interactive lens (e.g. ios27Indicator): keep a ~1.25 logical-pixel
        // AA ramp so the curved shoulders survive jelly Transform scaling without
        // stair-stepping, while still expanding by 1 physical pixel at 3x for the
        // native hairline outline.
        smoothing = max(1.5, 1.25 * uDpr);
        edgePad = max(1.0, uDpr / 3.0);
    } else if (uNativeEdge > 0.5) {
        // Frosted native platter: ends in a crisp anti-aliased edge while
        // keeping enough ramp width to avoid diagonal/shoulder stair-stepping.
        smoothing = max(1.5, 0.85 * uDpr);
        edgePad = max(1.0, uDpr / 3.0);
    }

    // Two-shape morph fast path. The full sceneSDF below tracks both nearest
    // shapes with analytical gradients and the gradient is then sampled with
    // four more sceneSDF calls, so every pixel of a two-shape morph paid ten
    // gradient SDF evaluations - even the ~90% deep inside the platter that
    // resolve to a flat normal and full rim distance. Two plain (non-gradient)
    // shape distances bound the smooth union (it lies in [min - uBlend/4,
    // min]), so deep interior and far exterior pixels can take the same
    // encodings the single-shape early-out already uses without evaluating the
    // scene at all. The interior margin assumes |grad sd| <= 1, the same
    // assumption the single-shape path makes, with 10% headroom for the
    // normal-weighted blend radius.
    bool twoShapeFastIn = false;
    bool twoShapeFastOut = false;
    bool twoShapePath = numShapes == 2 && uThickness > 0.0;
    float twoD0 = 0.0;
    float twoD1 = 0.0;
    float sd = 0.0;
    if (twoShapePath) {
        twoD0 = sdf0(fragCoord);
        twoD1 = sdfSecondShape(fragCoord);
        float dMin = min(twoD0, twoD1);
        float blendLift = max(uBlend, 0.0) * 0.25;
        if (dMin < -(uThickness + 2.0 * edgePad + smoothing) * 1.1) {
            twoShapeFastIn = true;
        } else if (dMin - blendLift - edgePad > smoothing + 4.0) {
            twoShapeFastOut = true;
        } else {
            sd = sceneSDFTwo(fragCoord, uBlend, twoD0, twoD1);
        }
    } else {
        sd = sceneSDF(fragCoord, numShapes, uBlend);
    }

    // For single symmetric non-ellipse shapes (sdfSquircle / sdfRRect), |∇sd| <= 1
    // everywhere, so sd / gradMag <= sd for sd < 0. Skip the 4 finite-difference
    // sceneSDF() evaluations in the deep flat interior (where normal.xy == 0 and
    // rimDist == uThickness) and far exterior (> 2 px outside AA rim).
    bool unitGradBound = (numShapes == 1) && (uShapeData[0] != 2.0) &&
                         (uShapeData[5] == uShapeData[6]);
    if (twoShapeFastIn ||
        (unitGradBound && uThickness > 0.0 && sd < -(uThickness + edgePad + smoothing))) {
        fragColor = encodeGeometryData(vec2(0.0), uThickness, uThickness, 1.0);
    } else if (twoShapeFastOut ||
               (unitGradBound && sd > (smoothing + edgePad + 2.0))) {
        fragColor = encodeGeometryData(vec2(0.0), 0.0, uThickness, 0.0);
    } else {
    // Compute the SDF gradient for surface normal generation.
    //
    // The tap spacing acts as a spatial low-pass filter. To ensure the normal
    // is smoothed identically on all devices regardless of pixel density, the
    // physical tap distance must scale with DPR. Since the baseline tuning was
    // done on a 3x Retina display with a 1.0px tap, the universal tap step
    // is (uDpr / 3.0).
    float stepDist = uDpr / 3.0;
    float sdPX;
    float sdMX;
    float sdPY;
    float sdMY;
    if (twoShapePath) {
        vec2 pPX = fragCoord + vec2(stepDist, 0.0);
        vec2 pMX = fragCoord - vec2(stepDist, 0.0);
        vec2 pPY = fragCoord + vec2(0.0, stepDist);
        vec2 pMY = fragCoord - vec2(0.0, stepDist);
        sdPX = sceneSDFTwo(pPX, uBlend, sdf0(pPX), sdfSecondShape(pPX));
        sdMX = sceneSDFTwo(pMX, uBlend, sdf0(pMX), sdfSecondShape(pMX));
        sdPY = sceneSDFTwo(pPY, uBlend, sdf0(pPY), sdfSecondShape(pPY));
        sdMY = sceneSDFTwo(pMY, uBlend, sdf0(pMY), sdfSecondShape(pMY));
    } else {
        sdPX = sceneSDF(fragCoord + vec2(stepDist, 0.0), numShapes, uBlend);
        sdMX = sceneSDF(fragCoord - vec2(stepDist, 0.0), numShapes, uBlend);
        sdPY = sceneSDF(fragCoord + vec2(0.0, stepDist), numShapes, uBlend);
        sdMY = sceneSDF(fragCoord - vec2(0.0, stepDist), numShapes, uBlend);
    }

    // Span is 2.0 * stepDist, so divide by it for the unit gradient.
    float dx = (sdPX - sdMX) / (2.0 * stepDist);
    float dy = (sdPY - sdMY) / (2.0 * stepDist);

    float gradMag = sqrt(dx * dx + dy * dy);
    // Normalize the SDF using the gradient magnitude. In multi-shape metaball
    // saddle regions gradMag -> 0, so clamp the divisor below 0.85 to prevent
    // distance spikes and preserve seam-free unnormalized saddle refraction.
    float safeGrad = (numShapes > 1) ? max(gradMag, 0.85) : gradMag;
    float sdN = (safeGrad > 0.1) ? sd / safeGrad : sd;
    sdN -= edgePad;

    vec2 gradUnit = (gradMag > 1e-4) ? vec2(dx, dy) / gradMag : vec2(0.0);
    // For single native frosted platters (uNativeEdge == 1, squircle or
    // roundrect), preserve exact silhouette distance sdN while computing the
    // surface normal direction from CoreAnimation's rounder 5/3 * r box + 0.5
    // gradientOvalization above 64..72 pt. Classic, custom, clear lenses
    // (uNativeEdge == 2), and multi-shape metaball necks keep exact gradUnit.
    bool useNativePlatterGrad = (numShapes == 1) &&
                                (uNativeEdge > 0.5 && uNativeEdge < 1.5) &&
                                (uShapeData[0] == 1.0 || uShapeData[0] == 3.0);
    vec2 surfaceDir = useNativePlatterGrad
        ? nativePlatterNormal(
              fragCoord,
              vec2(uShapeData[1], uShapeData[2]),
              vec2(uShapeData[3], uShapeData[4]),
              uShapeData[5],
              uShapeData[6],
              uDpr)
        : gradUnit;
    float foregroundAlpha = smoothstep(smoothing * 0.5, -smoothing * 0.5, sdN);
    if (foregroundAlpha < 0.01) {
        // Store the continuous outward normal in RG even when alpha == 0 so
        // hardware bilinear filtering (FilterQuality.medium) across the outer
        // edge never blends valid normals with RG=(0,0) (which decodes to (-1,-1)).
        fragColor = encodeGeometryData(surfaceDir, 0.0, uThickness, 0.0);
    } else if (uThickness <= 0.0) {
        fragColor = encodeGeometryData(surfaceDir, 0.0, 1.0, 0.0);
    } else {
        float n_cos = max(uThickness + sdN, 0.0) / uThickness;
        float n_sin = sqrt(max(0.0, 1.0 - n_cos * n_cos));

        // True surface normal from the SDF gradient — this is what we store.
        // In blend-group neck zones the displacement vector diverges from this
        // normal, which is why storing the normal (not displacement) fixes lighting.
        vec2 normalXY = useNativePlatterGrad
            ? (surfaceDir * n_cos)
            : vec2(dx * n_cos, dy * n_cos);
        vec3 normal = normalize(vec3(normalXY, n_sin));

        // Fragments just outside the silhouette (0 <= sdN < smoothing * 0.5)
        // still carry the outer half of the smoothstep's AA coverage. The dome
        // meets the ground plane there — rimDist is 0 and the surface normal is
        // horizontal along the gradient (the n_sin == 0 limit of the same
        // profile), so the texel stays continuous with the rim while alpha
        // ramps to 0. Clearing alpha at the SDF edge instead truncates the band
        // at its midpoint — a hard ~0.5 → 0 step that stair-steps the rounded
        // silhouette, most visibly when the matte is resampled under the
        // indicator's drag/stretch transform.
        if (sdN >= 0.0) {
            vec2 edgeNormal = length(normal.xy) > 1e-4 ? normal.xy : surfaceDir;
            fragColor =
                encodeGeometryData(edgeNormal, 0.0, uThickness, foregroundAlpha);
        } else {
            float rimDist = clamp(-sdN, 0.0, uThickness);

            // Encode normal.xy + linear rimDist progression + alpha.
            // The render pass recomputes displacement = refract(incident, normal, 1/n)
            // and circular-arc height from linear rimDist/uThickness with zero 8-bit
            // sqrt() quantization stepping near the rim.
            fragColor = encodeGeometryData(normal.xy, rimDist, uThickness, foregroundAlpha);
        }
    }
    } // end unitGradBound early-out
}
