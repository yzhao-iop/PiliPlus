import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:material_ui/material_ui.dart';

/// The blur is constant, so build the filter once instead of on every frame.
final ui.ImageFilter _coverBadgeBlur = ui.ImageFilter.blur(
  sigmaX: 8,
  sigmaY: 8,
  tileMode: ui.TileMode.clamp,
);

class PBadge extends StatelessWidget {
  final String? text;

  final bool isStack;
  final double? top;
  final double? right;
  final double? bottom;
  final double? left;
  final EdgeInsets? padding;

  final PBadgeType type;
  final PBadgeSize size;

  final double fontSize;
  final bool isBold;
  final double? textScaleFactor;

  const PBadge({
    super.key,
    required this.text,
    this.top,
    this.right,
    this.bottom,
    this.left,
    this.type = PBadgeType.primary,
    this.size = PBadgeSize.medium,
    this.isStack = true,
    this.fontSize = 11,
    this.isBold = true,
    this.textScaleFactor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    if (text.isNullOrEmpty) {
      return const SizedBox.shrink();
    }

    final colorScheme = ColorScheme.of(context);

    final Color bgColor;
    final Color color;
    Color borderColor = Colors.transparent;

    switch (type) {
      case PBadgeType.primary:
        bgColor = colorScheme.primary;
        color = colorScheme.onPrimary;
      case PBadgeType.secondary:
        bgColor = colorScheme.secondaryContainer.withValues(alpha: 0.5);
        color = colorScheme.onSecondaryContainer;
      case PBadgeType.gray:
        bgColor = Colors.black45;
        color = Colors.white;
      case PBadgeType.error:
        if (colorScheme.isDark) {
          bgColor = colorScheme.errorContainer;
          color = colorScheme.onErrorContainer;
        } else {
          bgColor = colorScheme.error;
          color = colorScheme.onError;
        }
      case PBadgeType.line_primary:
        color = colorScheme.primary;
        bgColor = Colors.transparent;
        borderColor = colorScheme.primary;
      case PBadgeType.line_secondary:
        color = colorScheme.secondary;
        bgColor = Colors.transparent;
        borderColor = colorScheme.secondary;
      case PBadgeType.free:
        bgColor = colorScheme.freeColor;
        color = Colors.white;
      case PBadgeType.shop:
        bgColor = colorScheme.secondaryContainer.withValues(alpha: 0.5);
        color = colorScheme.onSurfaceVariant;
    }

    const defPaddingStyle = EdgeInsets.symmetric(vertical: 2, horizontal: 3);
    final BorderRadius br = size == .small
        ? const .all(.circular(3))
        : const .all(.circular(4));

    Widget content = Container(
      padding: padding ?? defPaddingStyle,
      decoration: BoxDecoration(
        borderRadius: br,
        color: bgColor,
        border: .all(color: borderColor),
      ),
      child: Text(
        text!,
        textScaler: textScaleFactor != null ? .linear(textScaleFactor!) : null,
        style: TextStyle(
          height: 1,
          fontSize: fontSize,
          color: color,
          fontWeight: isBold ? FontWeight.bold : null,
        ),
        strutStyle: StrutStyle(
          leading: 0,
          height: 1,
          fontSize: fontSize,
          fontWeight: isBold ? FontWeight.bold : null,
        ),
      ),
    );
    if (isStack) {
      return Positioned(
        top: top,
        left: left,
        right: right,
        bottom: bottom,
        child: content,
      );
    } else {
      return content;
    }
  }
}

/// The frosted counterpart of [PBadge]'s gray style, for labels drawn on a
/// video cover.
///
/// It keeps the same 11sp bold label, but sits on a blurred, black-veiled
/// capsule with a white hairline, so the duration belongs to the glass
/// language and stays readable over a bright thumbnail. With the effect off it
/// renders the original [PBadge] unchanged.
///
/// When the cover (src and size) is supplied and the badge is anchored with
/// [right] and [bottom], the frost is taken from a local copy of the cover's
/// already-decoded image. A [BackdropFilter] shared through a [BackdropGroup]
/// would capture the backdrop when the first badge paints, so later cards'
/// badges would blur the wrong pixels while scrolling; an ungrouped one would
/// force a full-screen backdrop copy per badge. The local copy keeps each
/// badge's frost tied to its own cover at badge size. Without cover geometry
/// the widget still falls back to an ungrouped backdrop blur.
class GlassCoverBadge extends StatefulWidget {
  const GlassCoverBadge({
    super.key,
    required this.text,
    this.top,
    this.right,
    this.bottom,
    this.left,
    this.size = PBadgeSize.medium,
    this.isStack = true,
    this.coverSrc,
    this.coverWidth,
    this.coverHeight,
    this.coverQuality = 1,
    this.coverImage,
  });

  final String? text;

  final double? top;
  final double? right;
  final double? bottom;
  final double? left;

  final PBadgeSize size;
  final bool isStack;

  /// The cover drawn behind this badge; its decoded image is reused for the
  /// badge's local frost.
  final String? coverSrc;
  final double? coverWidth;
  final double? coverHeight;
  final int coverQuality;

  /// Overrides the cover provider, mainly for tests.
  final ImageProvider? coverImage;

  @override
  State<GlassCoverBadge> createState() => _GlassCoverBadgeState();
}

class _GlassCoverBadgeState extends State<GlassCoverBadge> {
  ui.Image? _image;
  ImageStream? _imageStream;
  ImageStreamListener? _imageListener;
  Object? _coverSignature;

  bool get _hasCoverGeometry {
    final width = widget.coverWidth;
    final height = widget.coverHeight;
    return widget.coverSrc?.isNotEmpty == true &&
        width != null &&
        width > 0 &&
        height != null &&
        height > 0 &&
        widget.right != null &&
        widget.bottom != null;
  }

  Object? get _nextCoverSignature {
    if (!_hasCoverGeometry) return null;
    final override = widget.coverImage;
    if (override != null) return override;
    return (
      widget.coverSrc,
      widget.coverQuality,
      widget.coverWidth,
      widget.coverHeight,
      MediaQuery.devicePixelRatioOf(context),
    );
  }

  @override
  void initState() {
    super.initState();
    GlassEffect.activeRevision.addListener(_onGlassActiveChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GlassEffect.isActive) {
      _resolveCoverImage();
    }
  }

  @override
  void didUpdateWidget(covariant GlassCoverBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (GlassEffect.isActive) {
      _resolveCoverImage();
    }
  }

  @override
  void dispose() {
    GlassEffect.activeRevision.removeListener(_onGlassActiveChanged);
    _detachCoverImage();
    super.dispose();
  }

  void _onGlassActiveChanged() {
    if (!mounted) return;
    if (GlassEffect.isActive) {
      _resolveCoverImage();
    } else {
      _detachCoverImage();
    }
    setState(() {});
  }

  void _detachCoverImage() {
    final stream = _imageStream;
    final listener = _imageListener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    _imageStream = null;
    _imageListener = null;
    _image = null;
    _coverSignature = null;
  }

  void _resolveCoverImage() {
    final signature = _nextCoverSignature;
    if (signature == null) {
      _detachCoverImage();
      return;
    }
    if (signature == _coverSignature) return;
    _detachCoverImage();
    _coverSignature = signature;
    final provider =
        widget.coverImage ??
        NetworkImgLayer.coverImageProvider(
          context,
          src: widget.coverSrc,
          width: widget.coverWidth!,
          height: widget.coverHeight!,
          quality: widget.coverQuality,
        );
    final stream = provider.resolve(createLocalImageConfiguration(context));
    _imageStream = stream;
    final listener = ImageStreamListener(
      (info, synchronousCall) {
        if (!mounted || !identical(_imageStream, stream)) return;
        if (synchronousCall) {
          _image = info.image;
        } else {
          setState(() => _image = info.image);
        }
      },
      // Keep the plain tinted capsule if the cover copy cannot be resolved;
      // the cover widget itself owns reporting load errors.
      onError: (_, _) {},
    );
    _imageListener = listener;
    stream.addListener(listener);
  }

  @override
  Widget build(BuildContext context) {
    if (!GlassEffect.isActive || widget.text.isNullOrEmpty) {
      return PBadge(
        text: widget.text,
        top: widget.top,
        right: widget.right,
        bottom: widget.bottom,
        left: widget.left,
        size: widget.size,
        type: PBadgeType.gray,
        isStack: widget.isStack,
      );
    }
    final radius = BorderRadius.circular(GlassRadii.chip);
    final inner = Container(
      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: Colors.black.withValues(alpha: .28),
        border: Border.all(color: Colors.white.withValues(alpha: .18), width: .5),
      ),
      child: Text(
        widget.text!,
        style: const TextStyle(
          height: 1,
          fontSize: 11,
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
        strutStyle: const StrutStyle(
          leading: 0,
          height: 1,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    final Widget content;
    if (_hasCoverGeometry) {
      content = ClipRRect(
        borderRadius: radius,
        child: CustomPaint(
          painter: _CoverFrostPainter(
            image: _image,
            coverSize: Size(widget.coverWidth!, widget.coverHeight!),
            right: widget.right!,
            bottom: widget.bottom!,
            color: NetworkImgLayer.reduce
                ? NetworkImgLayer.reduceLuxColor
                : null,
          ),
          child: inner,
        ),
      );
    } else {
      content = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(filter: _coverBadgeBlur, child: inner),
      );
    }
    if (!widget.isStack) {
      return content;
    }
    return Positioned(
      top: widget.top,
      left: widget.left,
      right: widget.right,
      bottom: widget.bottom,
      child: content,
    );
  }
}

class _CoverFrostPainter extends CustomPainter {
  const _CoverFrostPainter({
    required this.image,
    required this.coverSize,
    required this.right,
    required this.bottom,
    required this.color,
  });

  final ui.Image? image;
  final Size coverSize;
  final double right;
  final double bottom;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final image = this.image;
    if (image == null || size.isEmpty) return;
    final badgeRect = Offset.zero & size;
    // Position of this badge within the cover, in logical pixels.
    final origin = Offset(
      coverSize.width - right - size.width,
      coverSize.height - bottom - size.height,
    );
    // Blur only a badge-sized layer containing the cover pixels beneath the
    // pill. The outer ClipRRect rounds the result like the foreground pill.
    canvas
      ..save()
      ..clipRect(badgeRect)
      ..saveLayer(badgeRect, Paint()..imageFilter = _coverBadgeBlur)
      ..translate(-origin.dx, -origin.dy);
    final imageSize = Size(image.width.toDouble(), image.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, imageSize, coverSize);
    final src = Alignment.center.inscribe(
      fitted.source,
      Offset.zero & imageSize,
    );
    final dst = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & coverSize,
    );
    final paint = Paint()..filterQuality = FilterQuality.low;
    final color = this.color;
    if (color != null) {
      paint.colorFilter = ColorFilter.mode(color, BlendMode.modulate);
    }
    canvas
      ..drawImageRect(image, src, dst, paint)
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_CoverFrostPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.coverSize != coverSize ||
      oldDelegate.right != right ||
      oldDelegate.bottom != bottom ||
      oldDelegate.color != color;
}
