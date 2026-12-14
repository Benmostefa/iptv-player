import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Touche Menu de la télécommande (= appui long / clic droit).
class TvMenuIntent extends Intent {
  const TvMenuIntent();
}

/// Comme GestureDetector, mais aussi atteignable à la télécommande :
/// les flèches le sélectionnent, OK l'ouvre, la touche Menu fait l'appui long.
class TvTap extends StatelessWidget {
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<bool>? onFocusChange;
  final HitTestBehavior? behavior;
  final bool autofocus;
  final Widget child;

  const TvTap({
    super.key,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.onFocusChange,
    this.behavior,
    this.autofocus = false,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final menu = onLongPress ?? onSecondaryTap;
    return FocusableActionDetector(
      enabled: onTap != null,
      autofocus: autofocus,
      onFocusChange: onFocusChange,
      mouseCursor: MouseCursor.defer,
      shortcuts: menu == null
          ? null
          : const {SingleActivator(LogicalKeyboardKey.contextMenu): TvMenuIntent()},
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          onTap?.call();
          return null;
        }),
        if (menu != null)
          TvMenuIntent: CallbackAction<TvMenuIntent>(onInvoke: (_) {
            menu();
            return null;
          }),
      },
      child: GestureDetector(
        behavior: behavior,
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTap: onSecondaryTap,
        child: child,
      ),
    );
  }
}
