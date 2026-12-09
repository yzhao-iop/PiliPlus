import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show
        BackdropFilterLayer,
        ClipRRectLayer,
        LayerHandle,
        PaintingContext,
        RenderProxyBox;
import 'package:material_ui/material_ui.dart';

/// ColorOS 风格液态玻璃的着色器程序.
///
/// 折射算法移植自 Kyant0/Backdrop (Apache-2.0) 的 RoundedRect 折射
/// 着色器: 逐角圆角 SDF, circleMap 倒角剖面, 向内折射与边缘高光.
/// Android 上 Backdrop 采样的是 RenderNode, Flutter 无法访问, 这里
/// 改用 `BackdropFilterLayer` 的滤镜: 采样器 0 是整屏背景纹理,
/// `FlutterFragCoord` 为屏幕物理像素坐标.
abstract final class ColorOsGlassProgram {
  static ui.FragmentProgram? _program;

  /// 着色器已就绪且当前渲染后端支持着色器滤镜.
  static bool get isAvailable =>
      _program != null && ui.ImageFilter.isShaderFilterSupported;

  /// 预加载着色器, 应在 `runApp` 前调用.
  static Future<void> initialize() async {
    if (_program != null || !ui.ImageFilter.isShaderFilterSupported) {
      return;
    }
    try {
      _program = await ui.FragmentProgram.fromAsset(
        'shaders/coloros_glass.frag',
      );
    } catch (e) {
      debugPrint('ColorOsGlass shader error: $e');
    }
  }

  static ui.FragmentShader? createShader() => _program?.fragmentShader();
}

/// ColorOS 风格玻璃的参数.
class ColorOsGlassStyle {
  const ColorOsGlassStyle({
    required this.tint,
    required this.blurSigma,
    required this.refractionHeight,
    required this.refractionAmount,
    required this.rimWidth,
    required this.rimLight,
    required this.rimShade,
    required this.lightAngle,
    required this.saturation,
    required this.bodyShade,
  });

  /// 玻璃体着色, 直通 alpha.
  final Color tint;

  /// 背景高斯模糊半径, 逻辑像素.
  final double blurSigma;

  /// 倒角宽度, 逻辑像素.
  final double refractionHeight;

  /// 边缘最大折射位移, 逻辑像素, 方向向内.
  final double refractionAmount;

  /// 边缘光影宽度, 逻辑像素.
  final double rimWidth;

  /// 受光侧高光强度.
  final double rimLight;

  /// 背光侧阴影强度.
  final double rimShade;

  /// 光照方向, 弧度, 默认从上方打光.
  final double lightAngle;

  /// 背景饱和度增益.
  final double saturation;

  /// 高亮背景的压暗程度.
  final double bodyShade;

  /// 浅色模式: 白纱加去饱和, 背景只留下柔和的雾状色彩, 文字清晰可读.
  static const light = ColorOsGlassStyle(
    tint: Color(0xADFFFFFF),
    blurSigma: 16,
    refractionHeight: 26,
    refractionAmount: 18,
    rimWidth: 2.5,
    rimLight: 0.60,
    rimShade: 0.30,
    lightAngle: -1.5708,
    saturation: 0.55,
    bodyShade: 0.04,
  );

  /// 深色模式: 黑纱加去饱和, 保持背景层次但不刺眼.
  static const dark = ColorOsGlassStyle(
    tint: Color(0xA6000000),
    blurSigma: 16,
    refractionHeight: 26,
    refractionAmount: 18,
    rimWidth: 2.5,
    rimLight: 0.45,
    rimShade: 0.45,
    lightAngle: -1.5708,
    saturation: 0.60,
    bodyShade: 0.10,
  );
}

/// 在 [child] 背后绘制一层 ColorOS 风格液态玻璃.
///
/// 背景先由一层 `BackdropFilterLayer` 做高斯模糊, 再由第二层执行
/// 折射, 饱和, 白纱与边缘光影的着色器. 着色器不可用时退化为
/// 模糊加半透明底色.
class ColorOsGlass extends StatefulWidget {
  const ColorOsGlass({
    super.key,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.tint,
    this.blurSigma,
  });

  final Widget child;

  /// 表面圆角, 同时用于裁剪与折射形状.
  final BorderRadius borderRadius;

  /// 玻璃体着色, 为空时按明暗模式取 [ColorOsGlassStyle].
  final Color? tint;

  /// 模糊半径, 为空时按明暗模式取 [ColorOsGlassStyle].
  final double? blurSigma;

  @override
  State<ColorOsGlass> createState() => _ColorOsGlassState();
}

class _ColorOsGlassState extends State<ColorOsGlass> {
  final ui.FragmentShader? _shader = ColorOsGlassProgram.createShader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).brightness == .dark
        ? ColorOsGlassStyle.dark
        : ColorOsGlassStyle.light;
    final shader = _shader;
    if (shader == null) {
      return _buildPlain(style);
    }
    // 屏幕物理像素尺寸, 随旋转与窗口缩放重建.
    final screenSize =
        MediaQuery.sizeOf(context) * MediaQuery.devicePixelRatioOf(context);
    return _ColorOsGlassRender(
      shader: shader,
      screenSize: screenSize,
      borderRadius: widget.borderRadius,
      blurSigma: widget.blurSigma ?? style.blurSigma,
      tint: widget.tint ?? style.tint,
      style: style,
      child: widget.child,
    );
  }

  /// 着色器不可用时的退化路径: 真实模糊加半透明底色.
  Widget _buildPlain(ColorOsGlassStyle style) {
    final sigma = widget.blurSigma ?? style.blurSigma;
    final surface = BackdropFilter(
      filter: ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.mirror,
      ),
      child: ColoredBox(
        color: widget.tint ?? style.tint,
        child: widget.child,
      ),
    );
    if (widget.borderRadius == BorderRadius.zero) {
      return surface;
    }
    return ClipRRect(borderRadius: widget.borderRadius, child: surface);
  }
}

class _ColorOsGlassRender extends SingleChildRenderObjectWidget {
  const _ColorOsGlassRender({
    required this.shader,
    required this.screenSize,
    required this.borderRadius,
    required this.blurSigma,
    required this.tint,
    required this.style,
    required super.child,
  });

  final ui.FragmentShader shader;
  final Size screenSize;
  final BorderRadius borderRadius;
  final double blurSigma;
  final Color tint;
  final ColorOsGlassStyle style;

  @override
  _RenderColorOsGlass createRenderObject(BuildContext context) {
    return _RenderColorOsGlass(
      shader: shader,
      screenSize: screenSize,
      borderRadius: borderRadius,
      blurSigma: blurSigma,
      tint: tint,
      style: style,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderColorOsGlass renderObject,
  ) {
    renderObject
      ..screenSize = screenSize
      ..borderRadius = borderRadius
      ..blurSigma = blurSigma
      ..tint = tint
      ..style = style;
  }
}

class _RenderColorOsGlass extends RenderProxyBox {
  _RenderColorOsGlass({
    required ui.FragmentShader shader,
    required Size screenSize,
    required BorderRadius borderRadius,
    required double blurSigma,
    required Color tint,
    required ColorOsGlassStyle style,
  }) : _shader = shader,
       _screenSize = screenSize,
       _borderRadius = borderRadius,
       _blurSigma = blurSigma,
       _tint = tint,
       _style = style;

  final ui.FragmentShader _shader;

  Size _screenSize;
  set screenSize(Size value) {
    if (_screenSize == value) return;
    _screenSize = value;
    markNeedsPaint();
  }

  BorderRadius _borderRadius;
  set borderRadius(BorderRadius value) {
    if (_borderRadius == value) return;
    _borderRadius = value;
    markNeedsPaint();
  }

  double _blurSigma;
  set blurSigma(double value) {
    if (_blurSigma == value) return;
    _blurSigma = value;
    markNeedsPaint();
  }

  Color _tint;
  set tint(Color value) {
    if (_tint == value) return;
    _tint = value;
    markNeedsPaint();
  }

  ColorOsGlassStyle _style;
  set style(ColorOsGlassStyle value) {
    if (_style == value) return;
    _style = value;
    markNeedsPaint();
  }

  final LayerHandle<ClipRRectLayer> _clipHandle = LayerHandle<ClipRRectLayer>();
  final LayerHandle<BackdropFilterLayer> _blurHandle =
      LayerHandle<BackdropFilterLayer>();
  final LayerHandle<BackdropFilterLayer> _shaderHandle =
      LayerHandle<BackdropFilterLayer>();

  ui.ImageFilter? _blurFilter;
  double _blurFilterSigma = -1;

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) {
      _releaseLayers();
      return;
    }
    final localBounds = Offset.zero & size;
    final rrect = _borderRadius.toRRect(localBounds);

    final matrix = context.canvas.getTransform();
    final scaleX = matrix[0];
    final scaleY = matrix[5];
    final originX = matrix[12] + offset.dx * scaleX;
    final originY = matrix[13] + offset.dy * scaleY;
    _writeUniforms(originX, originY, scaleX, scaleY);

    final sigma = _blurSigma;
    final blurLayer = sigma > 0
        ? (_blurHandle.layer ??= BackdropFilterLayer())
        : null;
    if (blurLayer != null) {
      if (_blurFilter == null || _blurFilterSigma != sigma) {
        _blurFilter = ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.mirror,
        );
        _blurFilterSigma = sigma;
      }
      blurLayer.filter = _blurFilter!;
    } else {
      _blurHandle.layer = null;
    }

    final shaderLayer = (_shaderHandle.layer ??= BackdropFilterLayer())
      ..filter = ui.ImageFilter.shader(_shader);

    _clipHandle.layer = context.pushClipRRect(
      true,
      offset,
      localBounds,
      rrect,
      (context, offset) {
        if (blurLayer != null) {
          context.pushLayer(blurLayer, _paintBounds, offset);
        }
        context.pushLayer(
          shaderLayer,
          (context, offset) {
            _paintBounds(context, offset);
            super.paint(context, offset);
          },
          offset,
        );
      },
      oldLayer: _clipHandle.layer,
    );
  }

  /// 画一个近乎透明的矩形, 让背景滤镜层的绘制范围覆盖整个表面.
  void _paintBounds(PaintingContext context, Offset offset) {
    context.canvas.drawRect(
      offset & size,
      Paint()..color = const Color(0x01000000),
    );
  }

  void _writeUniforms(
    double originX,
    double originY,
    double scaleX,
    double scaleY,
  ) {
    final shader = _shader;
    final tint = _tint;
    final style = _style;
    final radius = _borderRadius;

    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, originX)
      ..setFloat(3, originY)
      ..setFloat(4, scaleX)
      ..setFloat(5, scaleY)
      ..setFloat(6, _screenSize.width)
      ..setFloat(7, _screenSize.height)
      ..setFloat(8, radius.topLeft.x)
      ..setFloat(9, radius.topRight.x)
      ..setFloat(10, radius.bottomRight.x)
      ..setFloat(11, radius.bottomLeft.x)
      ..setFloat(12, tint.r)
      ..setFloat(13, tint.g)
      ..setFloat(14, tint.b)
      ..setFloat(15, tint.a)
      ..setFloat(16, style.refractionHeight)
      ..setFloat(17, style.refractionAmount)
      ..setFloat(18, style.rimWidth)
      ..setFloat(19, style.rimLight)
      ..setFloat(20, style.rimShade)
      ..setFloat(21, style.lightAngle)
      ..setFloat(22, style.saturation)
      ..setFloat(23, style.bodyShade);
  }

  void _releaseLayers() {
    _clipHandle.layer = null;
    _blurHandle.layer = null;
    _shaderHandle.layer = null;
  }

  @override
  void dispose() {
    _releaseLayers();
    super.dispose();
  }
}
