import 'dart:async';

import 'package:PiliPlus/common/widgets/glass_context_menu.dart';
import 'package:PiliPlus/common/widgets/glass_surface.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a single-choice list as a glass menu growing out of the tapped row.
///
/// Call sites keep the [SelectDialog] shape: the value comes back through the
/// returned future, and with the glass effect off the original dialog is
/// shown unchanged. [context] must be the row's own context, not the page's,
/// so the menu morphs out of the row the user pressed.
Future<T?> showGlassSelectMenu<T>({
  required BuildContext context,
  required String title,
  required List<(T, String)> values,
  T? value,
  bool toggleable = false,
}) {
  if (!GlassEffect.isActive) {
    return showDialog<T>(
      context: context,
      builder: (_) => SelectDialog<T>(
        title: title,
        value: value,
        values: values,
        toggleable: toggleable,
      ),
    );
  }
  final completer = Completer<T?>();
  showAppContextMenu(
    context: context,
    targetRect: _anchorRect(context),
    items: [
      for (final item in values)
        AppContextMenuItem(
          item.$2,
          isSelected: item.$1 == value,
          onPressed: () => completer.complete(
            toggleable && item.$1 == value ? null : item.$1,
          ),
        ),
    ],
  ).then((_) {
    // A row completes the future itself; this covers a tap outside the menu.
    if (!completer.isCompleted) {
      completer.complete(null);
    }
  });
  return completer.future;
}

/// The pressed row's rect in global coordinates, which the menu morphs from.
///
/// Falls back to a one-pixel rect at the screen centre if the context has no
/// render box yet, so the menu still opens rather than throwing.
Rect _anchorRect(BuildContext context) {
  final renderObject = context.findRenderObject();
  if (renderObject is RenderBox && renderObject.hasSize) {
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }
  final size = MediaQuery.sizeOf(context);
  return Rect.fromCenter(
    center: Offset(size.width / 2, size.height / 2),
    width: 1,
    height: 1,
  );
}
