import 'dart:ui' as ui;

import 'package:PiliPlus/common/widgets/glass_surface.dart';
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
class GlassCoverBadge extends StatelessWidget {
  const GlassCoverBadge({
    super.key,
    required this.text,
    this.top,
    this.right,
    this.bottom,
    this.left,
    this.size = PBadgeSize.medium,
    this.isStack = true,
  });

  final String? text;

  final double? top;
  final double? right;
  final double? bottom;
  final double? left;

  final PBadgeSize size;
  final bool isStack;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: GlassEffect.activeRevision,
      builder: (context, _, _) {
        if (!GlassEffect.isActive || text.isNullOrEmpty) {
          return PBadge(
            text: text,
            top: top,
            right: right,
            bottom: bottom,
            left: left,
            size: size,
            type: PBadgeType.gray,
            isStack: isStack,
          );
        }
        final radius = BorderRadius.circular(GlassRadii.chip);
        // Cover badges never overlap each other on a grid, so they share one
        // backdrop blur per frame through the enclosing route's BackdropGroup
        // instead of running a full-screen backdrop copy each. The filter
        // instance is shared too, which is what lets the engine merge them.
        final content = ClipRRect(
          borderRadius: radius,
          child: BackdropFilter.grouped(
            filter: _coverBadgeBlur,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
              decoration: BoxDecoration(
                borderRadius: radius,
                color: Colors.black.withValues(alpha: .28),
                border: Border.all(
                  color: Colors.white.withValues(alpha: .18),
                  width: .5,
                ),
              ),
              child: Text(
                text!,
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
            ),
          ),
        );
        if (!isStack) {
          return content;
        }
        return Positioned(
          top: top,
          left: left,
          right: right,
          bottom: bottom,
          child: content,
        );
      },
    );
  }
}
