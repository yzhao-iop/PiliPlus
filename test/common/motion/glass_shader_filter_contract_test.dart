import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The popover glass regression of candidate 6020-6022 was a native-renderer
/// lifetime bug: `RenderLiquidGlassLayer` started caching the
/// `ui.ImageFilter.shader(renderShader)` object, but the engine snapshots the
/// fragment shader's uniforms when that filter is created. Uniforms (pass
/// rect, platter bounds, tint, frost) are overwritten in place every paint, so
/// the cached filter kept the first frame's trigger-sized geometry. A settled
/// settings popover only showed glass in its top band and the lower half was
/// see-through.
///
/// flutter_tester does not run Impeller's native shader image filter, so a
/// widget golden cannot observe that snapshot behaviour. Keep this explicit
/// source contract next to the motion tests: the shader filter must be built
/// per paint and must not be stored/reused. Gaussian blur/frost filters have
/// no mutable uniforms and may stay cached.
///
/// Candidate 6024 then exposed a second native-only regression: fusing the
/// frost ImageFilter into the shader ImageFilter (for a "single backdrop read"
/// popover transition) drew a thin dark fringe around the glass while the
/// morph spring was moving. That fused path has been withdrawn; frost and
/// refraction must remain separate clipped passes, and the popover must keep
/// its ramped optics during motion instead of switching to full-cloud frost.
void main() {
  final layerSource = File(
    'third_party/liquid_glass_widgets/lib/src/engine/liquid_glass_layer.dart',
  ).readAsStringSync();
  final popoverSource = File(
    'third_party/liquid_glass_widgets/lib/widgets/overlays/shared/'
    'glass_popover_internal.dart',
  ).readAsStringSync();

  test('liquid glass never reuses a shader ImageFilter across paints', () {
    expect(
      layerSource,
      isNot(contains('_cachedShaderFilter')),
      reason:
          'ImageFilter.shader snapshots mutable FragmentShader uniforms; '
          'caching it freezes popover glass at its first trigger-sized frame.',
    );
    expect(
      layerSource,
      isNot(contains('_cachedFusedFrost')),
      reason:
          'The fused motion compose also wraps the shader filter and must '
          'be rebuilt for each frame.',
    );
    expect(
      RegExp(
        r'ui\.ImageFilter _shaderFilter\(\)\s*=>\s*createShaderImageFilter\(',
      ).hasMatch(layerSource),
      isTrue,
      reason: '_shaderFilter() must construct a fresh filter on every call.',
    );
  });

  test(
    'liquid glass keeps frost and refraction in separate clipped passes',
    () {
      for (final retired in <String>[
        '_fusedFrostFilter',
        'fusedFrostShader',
        'canFuseFrostIntoShader',
        'motionFusion',
        'forceFullFrostCloud',
      ]) {
        expect(
          layerSource,
          isNot(contains(retired)),
          reason:
              '$retired belongs to the fused motion path that drew a dark rim '
              'around animating popovers.',
        );
      }
      final normalized = layerSource.replaceAll(RegExp(r'\s+'), ' ');
      expect(
        normalized,
        contains('..filter = _shaderFilter();'),
        reason: 'The shader pass must never wrap or replace its fresh filter.',
      );
    },
  );

  test('glass popover keeps ramped optics through motion and rest', () {
    expect(
      popoverSource,
      isNot(contains('motionFusion')),
      reason:
          'Optics must not switch to a motion-only fused path between frames.',
    );
    expect(
      popoverSource,
      isNot(contains('renderedSettings')),
      reason: 'The popover must feed the same ramped settings in every frame.',
    );
    expect(
      popoverSource,
      isNot(contains('copyWith(frostOpacity: 1.0)')),
      reason: 'Do not request a full-cloud frost only while the spring moves.',
    );
    final normalized = popoverSource.replaceAll(RegExp(r'\s+'), ' ');
    expect(normalized, contains('settings: rampedSettings,'));
    expect(
      normalized,
      contains('effectiveSettings: rampedSettings,'),
      reason: 'The morph content must match the layer settings while moving.',
    );
  });
}
