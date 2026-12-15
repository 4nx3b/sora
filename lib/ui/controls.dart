/// Shared controls for the settings and detail pages.
///
/// Rows, switches and segmented choices, all built from the design tokens so
/// they match the rest of the app rather than looking like a form. Every one
/// has a visible label, a 44px minimum target and a focus-visible ring. In the
/// iOS style each control is UIKit's own instead — GlassSwitch,
/// GlassSegmentedControl — exactly as liquidum draws them.
library;

import 'package:flutter/widgets.dart';
import 'package:liquidum/liquidum.dart';

import '../design/motion.dart';

import '../design/theme.dart';
import '../design/tokens.dart';
import 'icons.dart';

/// A tappable settings row: label, optional description, optional trailing.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    this.description,
    this.trailing,
    this.onTap,
    this.icon,
  });

  final String label;
  final String? description;
  final Widget? trailing;
  final VoidCallback? onTap;
  final SoraIconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.x4,
        vertical: Space.x3,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            SoraIcon(icon!, size: 18, color: c.text3),
            const SizedBox(width: Space.x3),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: theme.type.md),
                if (description != null) ...[
                  const SizedBox(height: Space.x1),
                  Text(
                    description!,
                    style: theme.type.sm.copyWith(color: c.text3),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: Space.x3),
            trailing!,
          ],
          if (onTap != null && trailing == null) ...[
            const SizedBox(width: Space.x3),
            SoraIcon(SoraIcons.chevronRight, size: 18, color: c.text3),
          ],
        ],
      ),
    );

    if (onTap == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: content,
      );
    }

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onTap!();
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
                constraints: const BoxConstraints(minHeight: 44),
                decoration: BoxDecoration(
                  borderRadius: Radii.mdAll,
                  border: focused
                      ? Border.all(color: c.focus, width: 2)
                      : null,
                ),
                child: content,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A switch in the design's own language: a pill that slides, no Material.
class SoraSwitch extends StatelessWidget {
  const SoraSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);

    // UIKit's switch, whose thumb lifts into a liquid lens.
    if (theme.isIos) {
      return GlassSwitch(
        value: value,
        onChanged: (v) => onChanged(v),
        activeColor: theme.colors.accent,
      );
    }
    final c = theme.colors;

    return Semantics(
      toggled: value,
      label: semanticLabel,
      excludeSemantics: true,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onChanged(!value);
              return null;
            },
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Pressable(
              onTap: () => onChanged(!value),
              behavior: HitTestBehavior.opaque,
              // 44px target around a 28px control.
              child: SizedBox(
                width: 60,
                height: 44,
                child: Center(
                  child: AnimatedContainer(
                    duration: theme.motion(Motion.d2),
                    curve: Motion.ease,
                    width: 48,
                    height: 28,
                    decoration: BoxDecoration(
                      color: value ? c.accent : c.surfaceSunk,
                      borderRadius: Radii.pillAll,
                      border: Border.all(
                        color: focused
                            ? c.focus
                            : (value ? c.accent : c.borderStrong),
                        width: focused ? 2 : 1,
                      ),
                    ),
                    child: AnimatedAlign(
                      duration: theme.motion(Motion.d2),
                      curve: Motion.ease,
                      alignment:
                          value ? Alignment.centerRight : Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: value ? c.surfaceRaised : c.text3,
                            borderRadius: Radii.pillAll,
                          ),
                        ),
                      ),
                    ),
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

/// A small set of mutually exclusive choices (audio quality, sort order).
class SegmentedChoice<T extends Object> extends StatelessWidget {
  const SegmentedChoice({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.semanticLabel,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);

    // UIKit's segmented control, whose glass selection slides across.
    if (theme.isIos) {
      return GlassSegmentedControl<T>(
        children: {
          for (final (option, label) in options) option: Text(label),
        },
        groupValue: value,
        onValueChanged: onChanged,
        tint: theme.colors.accent,
      );
    }
    final c = theme.colors;

    return Semantics(
      label: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceSunk,
          borderRadius: Radii.pillAll,
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (option, label) in options)
              _Segment(
                label: label,
                selected: option == value,
                onTap: () => onChanged(option),
              ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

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
              child: AnimatedContainer(
                duration: theme.motion(Motion.d2),
                curve: Motion.ease,
                constraints: const BoxConstraints(minHeight: 44, minWidth: 64),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                decoration: BoxDecoration(
                  color: selected ? c.text : null,
                  borderRadius: Radii.pillAll,
                  border: focused ? Border.all(color: c.focus, width: 2) : null,
                ),
                child: Text(
                  label,
                  style: theme.type.sm.copyWith(
                    color: selected ? c.surface : c.text2,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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

/// A titled group of rows on a raised surface.
class SettingGroup extends StatelessWidget {
  const SettingGroup({
    super.key,
    required this.title,
    required this.children,
    this.note,
  });

  final String title;
  final List<Widget> children;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    // In the iOS style the group is the old settings layout's glass card,
    // drawn as it looked but not as it cost: no backdrop glass under the
    // list (a frosted panel per group re-blurred the whole settings page on
    // every scroll frame, and behind a settings list the blur was not
    // visible anyway) — instead the card is opaque, carrying the Liquid
    // Glass look itself: the style's own corners (the corner-radius setting
    // still shapes it) and, when the glow is on, the luminous rim and soft
    // outer light that glass casts. Glow off is the plain flat card.
    Widget Function(Widget) frame = (Widget body) => DecoratedBox(
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: Radii.lgAll,
            border: Border.all(color: c.border),
          ),
          child: body,
        );
    if (theme.isIos) {
      final radius =
          (Radii.lg.x * theme.glassRadiusScale).clamp(0.0, 36.0);
      frame = (Widget body) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.x2),
            child: DecoratedBox(
              // The glow, when up: a soft light the card casts outward —
              // light in the light theme, the moonlit edge in the dark —
              // plus the hairline rim that lights the glass's own edge.
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: theme.glassGlow
                      ? c.text.withValues(alpha: theme.dark ? 0.22 : 0.14)
                      : c.border,
                ),
                boxShadow: theme.glassGlow
                    ? [
                        BoxShadow(
                          color: c.text.withValues(alpha: theme.dark ? 0.18 : 0.10),
                          blurRadius: 18,
                          spreadRadius: 0.5,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: body,
            ),
          );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.x3, left: Space.x1),
          child: Text(
            title.toUpperCase(),
            style: theme.type.kicker.copyWith(color: c.text3),
          ),
        ),
        frame(
          Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.x4),
                    child: Container(height: 1, color: c.border),
                  ),
                children[i],
              ],
            ],
          ),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.x2, left: Space.x1),
            child: Text(
              note!,
              style: theme.type.xs.copyWith(color: c.text3),
            ),
          ),
      ],
    );
  }
}

/// The page header used by every pushed route: back button and a title.
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, Space.x6),
      child: Row(
        children: [
          _BackButton(),
          const SizedBox(width: Space.x3),
          Expanded(
            child: Text(
              title,
              style: theme.type.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = SoraTheme.of(context).colors;
    return Semantics(
      button: true,
      label: 'Back',
      excludeSemantics: true,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              Navigator.of(context).maybePop();
              return null;
            },
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Pressable(
              onTap: () => Navigator.of(context).maybePop(),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  borderRadius: Radii.mdAll,
                  border:
                      focused ? Border.all(color: c.focus, width: 2) : null,
                ),
                child: SoraIcon(SoraIcons.chevronLeft, size: 22, color: c.text),
              ),
            );
          },
        ),
      ),
    );
  }
}
