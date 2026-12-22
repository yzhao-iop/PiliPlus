import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class SearchText extends StatelessWidget {
  final String text;
  final ValueChanged<String>? onTap;
  final ValueChanged<String>? onLongPress;
  final double? fontSize;
  final Color? bgColor;
  final Color? textColor;
  final TextAlign? textAlign;
  final double? height;
  final EdgeInsets padding;
  final BorderRadius borderRadius;
  final int? maxLines;
  final TextOverflow? overflow;

  /// Draws the chip on an ancestor [Material]'s ink surface instead of
  /// mounting a [Material] of its own.
  ///
  /// Every [Material] owns an animated text style, an ink feature renderer
  /// and an implicit animation controller. A wall of search-history chips
  /// would otherwise mount one of each per chip; painting the rounded fill and
  /// ripple on one shared transparent [Material] behind the chip wall keeps
  /// the same pixels while removing that per-chip framework work. The host
  /// must keep a [Material] ancestor above the page's opaque background (for
  /// example a `MaterialType.transparency` wrapper around the scroll view).
  final bool useInk;

  const SearchText({
    super.key,
    required this.text,
    this.onTap,
    this.onLongPress,
    this.fontSize,
    this.bgColor,
    this.textColor,
    this.textAlign,
    this.height,
    this.padding = const .symmetric(horizontal: 11, vertical: 5),
    this.borderRadius = const .all(.circular(6)),
    this.maxLines,
    this.overflow,
    this.useInk = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    final hasLongPress = onLongPress != null;
    final inkWell = InkWell(
      onTap: () => onTap?.call(text),
      onLongPress: hasLongPress ? () => onLongPress!(text) : null,
      onSecondaryTap: hasLongPress && !PlatformUtils.isMobile
          ? () => onLongPress!(text)
          : null,
      borderRadius: borderRadius,
      child: Padding(
        padding: padding,
        child: Text(
          text,
          maxLines: maxLines,
          overflow: overflow,
          textAlign: textAlign,
          style: TextStyle(
            fontSize: fontSize,
            height: height,
            color: textColor ?? colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
    final background = bgColor ?? colorScheme.onInverseSurface;
    if (useInk) {
      return Ink(
        decoration: BoxDecoration(
          color: background,
          borderRadius: borderRadius,
        ),
        child: inkWell,
      );
    }
    return Material(
      color: background,
      borderRadius: borderRadius,
      child: inkWell,
    );
  }
}
