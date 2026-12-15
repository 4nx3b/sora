/// The bottom navigation: four destinations, frosted, outside the scroll area.
///
/// The current destination is shown by weight, an accent rule and
/// `aria-current`'s Flutter equivalent (`Semantics.selected`) — never colour
/// alone.
library;

import 'package:flutter/widgets.dart';

import '../design/motion.dart';

import '../design/frost.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import 'icons.dart';
import 'icons_extra.dart';

class SoraNavBar extends StatelessWidget {
  const SoraNavBar({super.key, required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static final _items = [
    (SoraIcons.home, 'Home'),
    (SoraIcons.search, 'Search'),
    (SoraIcons.library, 'Library'),
    (SoraIconsExtra.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Space.x3),
      child: FrostPane(
        tier: FrostTier.header,
        borderRadius: Radii.pillAll,
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavItem(
                    icon: _items[i].$1,
                    label: _items[i].$2,
                    selected: i == index,
                    onTap: () => onChanged(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final SoraIconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onTap();
              return null;
            },
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Pressable(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                // At least 56px (over the 44px touch minimum) and free to grow
                // with the system text scale instead of overflowing.
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(vertical: Space.x1),
                decoration: BoxDecoration(
                  borderRadius: Radii.pillAll,
                  border: focused
                      ? Border.all(color: c.focus, width: 2)
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SoraIcon(
                      icon,
                      size: 20,
                      color: selected ? c.text : c.text3,
                    ),
                    const SizedBox(height: Space.x1),
                    Text(
                      label,
                      style: theme.type.xs.copyWith(
                        color: selected ? c.text : c.text3,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    // The accent rule marks the current destination.
                    AnimatedContainer(
                      duration: theme.motion(Motion.d2),
                      curve: Motion.ease,
                      margin: const EdgeInsets.only(top: Space.x1),
                      height: 2,
                      width: selected ? 18 : 0,
                      color: c.accent,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
