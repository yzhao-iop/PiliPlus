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
void main() {
  final source = File(
    'third_party/liquid_glass_widgets/lib/src/engine/liquid_glass_layer.dart',
  ).readAsStringSync();

  test('liquid glass never reuses a shader ImageFilter across paints', () {
    expect(
      source,
      isNot(contains('_cachedShaderFilter')),
      reason:
          'ImageFilter.shader snapshots mutable FragmentShader uniforms; '
          'caching it freezes popover glass at its first trigger-sized frame.',
    );
    expect(
      source,
      isNot(contains('_cachedFusedFrost')),
      reason:
          'The fused motion compose also wraps the shader filter and must '
          'be rebuilt for each frame.',
    );
    expect(
      RegExp(
        r'ui\.ImageFilter _shaderFilter\(\)\s*=>\s*createShaderImageFilter\(',
      ).hasMatch(source),
      isTrue,
      reason: '_shaderFilter() must construct a fresh filter on every call.',
    );
    final normalized = source.replaceAll(RegExp(r'\s+'), ' ');
    expect(
      normalized,
      contains(
        'ui.ImageFilter _fusedFrostFilter(ui.ImageFilter frost) => '
        'ImageFilter.compose( outer: _shaderFilter(), inner: frost, );',
      ),
      reason: 'Motion fusion must compose a freshly built shader filter.',
    );
  });
}
