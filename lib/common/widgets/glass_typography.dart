import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

/// The weights and colours every glass surface draws its text with.
///
/// Glass is not an opaque card. What sits behind it changes from frame to
/// frame, the frost blurs glyph edges, and the tint lifts the background in
/// light mode and deepens it in dark mode. The Material text theme is tuned
/// for a flat surface, so on glass:
///
/// * The primary label is one weight step above the theme (w500 for rows,
///   w600 for a platter's own title). At w400 the frost eats the thin
///   strokes and a row title reads as disabled next to the same title on an
///   opaque card.
/// * Secondary text drops `outline` for `onSurfaceVariant`. `outline` is a
///   border token: on a light tint it lands around 3:1, under the 4.5:1
///   body text needs, and on dark glass it turns into a grey smudge.
/// * Neither pure black nor pure white is used. The specular highlight
///   blooms against white in dark mode, and the white veil swallows black in
///   light mode, so the tones stay at 88-96% of the theme's own ink.
/// * The accent tone is w600, so the value a row carries reads as its
///   answer rather than as one more label.
///
/// The user's own weight setting always wins: someone who picked w300 for
/// the whole app asked for thin text, and glass must not quietly thicken it.
abstract final class GlassTypography {
  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  /// The weight glass asks for, unless the user picked one for the app.
  static FontWeight _weight(FontWeight glass) {
    final pref = Pref.appFontWeight;
    return pref == FontWeight.normal ? glass : pref;
  }

  static Color _primaryColor(BuildContext context) {
    final dark = _isDark(context);
    return ColorScheme.of(
      context,
    ).onSurface.withValues(alpha: dark ? .96 : .92);
  }

  /// A primary label: a menu row, a settings popover row, a dialog title.
  static TextStyle primary(BuildContext context, [TextStyle? base]) {
    return (base ?? const TextStyle()).copyWith(
      color: _primaryColor(context),
      fontWeight: _weight(FontWeight.w500),
    );
  }

  /// A platter's own title, one step above [primary].
  static TextStyle platterTitle(BuildContext context, [TextStyle? base]) {
    return (base ?? const TextStyle()).copyWith(
      color: _primaryColor(context),
      fontWeight: _weight(FontWeight.w600),
    );
  }

  /// Running text on a platter: a description, a help paragraph.
  static TextStyle body(BuildContext context, [TextStyle? base]) {
    return (base ?? const TextStyle()).copyWith(
      color: _primaryColor(context),
      fontWeight: _weight(FontWeight.w400),
    );
  }

  /// The tone [secondary] draws its text in, for a glyph that pairs with it.
  static Color secondaryColor(BuildContext context) {
    final dark = _isDark(context);
    return ColorScheme.of(
      context,
    ).onSurfaceVariant.withValues(alpha: dark ? .88 : .80);
  }

  /// The secondary line under a title: a subtitle, a description, a hint.
  static TextStyle secondary(BuildContext context, [TextStyle? base]) {
    return (base ?? const TextStyle()).copyWith(
      color: secondaryColor(context),
      fontWeight: _weight(FontWeight.w400),
    );
  }

  /// The value a row carries, in the accent colour.
  static TextStyle accent(BuildContext context, [TextStyle? base]) {
    return (base ?? const TextStyle()).copyWith(
      color: ColorScheme.of(context).primary,
      fontWeight: _weight(FontWeight.w600),
    );
  }

  /// The glyph colour that pairs with [primary].
  static Color iconColor(BuildContext context) {
    final dark = _isDark(context);
    return ColorScheme.of(
      context,
    ).onSurface.withValues(alpha: dark ? .92 : .88);
  }
}
