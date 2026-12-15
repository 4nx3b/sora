/// The queue's reorder control.
///
/// Split out of the queue screen so the row stays readable. Disabled at the
/// ends of the list rather than hidden, so the control does not move around
/// under the finger.
library;

import 'package:flutter/widgets.dart';

import '../design/motion.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import '../ui/icons.dart';

class QueueMoveButton extends StatelessWidget {
  const QueueMoveButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final SoraIconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = SoraTheme.of(context).colors;
    final enabled = onPressed != null;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed?.call();
              return null;
            },
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Pressable(
              onTap: onPressed,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: Radii.mdAll,
                  border:
                      focused ? Border.all(color: c.focus, width: 2) : null,
                ),
                child: Center(
                  child: SoraIcon(
                    icon,
                    size: 18,
                    // Disabled is still a 3:1 border/icon against the surface.
                    color: enabled ? c.text3 : c.border,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
