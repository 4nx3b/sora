/// Frosted surfaces.
///
/// A backdrop blur is the most expensive thing this app draws, so it is
/// centralised: three tiers (header / sheet / veil), each clipped to its own
/// shape, each behind a RepaintBoundary, and all of them collapsing to a flat
/// tint when the device asks for it. `BackdropFilter` costs a full-screen
/// readback per unclipped use, which is why every one here is clipped.
///
/// The iOS style does not use these at all — its glass is liquidum's own
/// (lib/design/ios_glass.dart), whose standing surfaces read the constant
/// band the shell paints for them (lib/app.dart) — so FrostPane itself
/// defers when that style is up.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'ios_glass.dart';
import 'motion.dart';
import 'theme.dart';
import 'tokens.dart';

enum FrostTier { header, sheet, veil }

extension on FrostTier {
  double get sigma => switch (this) {
        FrostTier.header => Frost.header,
        FrostTier.sheet => Frost.sheet,
        FrostTier.veil => Frost.veil,
      };

  double get tint => switch (this) {
        FrostTier.header => Frost.headerTint,
        FrostTier.sheet => Frost.sheetTint,
        FrostTier.veil => Frost.veilTint,
      };
}

/// The quality of the frost, set at the app root. `blurEnabled` false swaps
/// every blur for an opaque tint. One switch, whole app.
class FrostQuality extends InheritedWidget {
  const FrostQuality({
    super.key,
    required this.blurEnabled,
    required super.child,
  });

  final bool blurEnabled;

  static FrostQuality of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FrostQuality>() ??
      const FrostQuality(blurEnabled: true, child: SizedBox());

  @override
  bool updateShouldNotify(FrostQuality oldWidget) =>
      oldWidget.blurEnabled != blurEnabled;
}

/// A frosted pane: blurred backdrop, tinted scrim, hairline border and the 1px
/// top highlight that makes glass read as glass rather than as a grey box.
class FrostPane extends StatelessWidget {
  const FrostPane({
    super.key,
    required this.child,
    this.tier = FrostTier.sheet,
    this.borderRadius = Radii.xlAll,
    this.border = true,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final FrostTier tier;
  final BorderRadius borderRadius;
  final bool border;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    // The iOS style's glass is liquidum's own, drawn from its own material
    // with its own corner radius; the frost does not layer under it.
    final theme = SoraTheme.of(context);
    if (theme.isIos) {
      return IosGlassPanel(
        radius: _cornerRadius(borderRadius),
        padding: padding,
        child: child,
      );
    }
    final c = theme.colors;
    final quality = FrostQuality.of(context);
    final blur = quality.blurEnabled;

    // Without blur the tint has to carry the separation on its own, so it goes
    // nearly opaque (the site does exactly this in its @supports fallback).
    final tint = blur ? tier.tint : 0.96;

    final Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceRaised.withValues(alpha: tint),
        borderRadius: borderRadius,
        border: border ? Border.all(color: c.border, width: 1) : null,
      ),
      child: Stack(
        children: [
          // The top highlight: a 1px lighter line inside the upper edge.
          Positioned(
            left: 1,
            right: 1,
            top: 0,
            child: IgnorePointer(
              child: Container(
                height: 1,
                color: c.text.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );

    if (!blur) return RepaintBoundary(child: surface);

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: tier.sigma, sigmaY: tier.sigma),
          child: surface,
        ),
      ),
    );
  }
}

/// The single corner radius of a pane, for glass that takes a number.
double _cornerRadius(BorderRadius r) {
  final v = r.topLeft.x > 0 ? r.topLeft.x : r.bottomLeft.x;
  return v > 0 ? v : 18;
}

/// The scrim behind an open sheet: a 3px blur and a wash, as `.scrim` does.
class FrostScrim extends StatelessWidget {
  const FrostScrim({super.key, required this.opacity, this.onDismiss});

  /// 0–1, driven by the sheet's own animation so the two move together.
  final double opacity;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0.01) return const SizedBox.shrink();
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    // In the iOS style the scrim is a plain dim: the sheet above it is
    // liquidum's own glass, and a second BackdropFilter underneath would make
    // every drag frame blur the whole screen *twice*.
    final blur = !theme.isIos && FrostQuality.of(context).blurEnabled;

    Widget layer = ColoredBox(
      color: c.surface.withValues(alpha: 0.55 * opacity),
      child: const SizedBox.expand(),
    );
    if (blur) {
      layer = BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: Frost.scrim * opacity,
          sigmaY: Frost.scrim * opacity,
        ),
        child: layer,
      );
    }

    return RepaintBoundary(
      child: Semantics(
        button: onDismiss != null,
        label: onDismiss != null ? 'Close' : null,
        child: Pressable(onTap: onDismiss, child: layer),
      ),
    );
  }
}

/// A glass card with a reflection that passes once when it appears or is
/// pressed — not a loop, and not on hover of every card.
class GlassCard extends StatefulWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.borderRadius = Radii.lgAll,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final BorderRadius borderRadius;

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> with SingleTickerProviderStateMixin {
  // Created on first use, and nullable on purpose: a `late final` initialiser
  // would run inside dispose() for a card that was never tapped, building a
  // Ticker from a deactivated element ("looking up a deactivated widget's
  // ancestor is unsafe").
  AnimationController? _sheenController;

  AnimationController get _sheen => _sheenController ??= AnimationController(
        vsync: this,
        duration: Motion.reveal,
      );

  @override
  void dispose() {
    _sheenController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return Semantics(
      label: widget.semanticLabel,
      button: widget.onTap != null,
      child: Pressable(
        onTap: () {
          if (!theme.reducedMotion) _sheen.forward(from: 0);
          widget.onTap?.call();
        },
        child: FrostPane(
          borderRadius: widget.borderRadius,
          child: Stack(
            children: [
              widget.child,
              // The reflection. Repaint-isolated and pointer-transparent, so
              // it never costs a layout pass. Not in the iOS style: its
              // surfaces are Glass, and a ShaderMask over glass is one of the
              // things liquidum forbids — glass must paint into the root
              // layer to read what is behind it — and the glass carries its
              // own light already.
              if (!theme.reducedMotion && !theme.isIos)
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _sheen,
                        builder: (context, _) {
                          if (_sheen.value == 0 || _sheen.isDismissed) {
                            return const SizedBox.shrink();
                          }
                          final t = Motion.ease.transform(_sheen.value);
                          return ShaderMask(
                            blendMode: BlendMode.srcATop,
                            shaderCallback: (rect) => ui.Gradient.linear(
                              Offset(rect.width * (t * 2 - 1), 0),
                              Offset(rect.width * (t * 2 - 0.4), rect.height),
                              [
                                c.text.withValues(alpha: 0),
                                c.text.withValues(alpha: 0.10),
                                c.text.withValues(alpha: 0),
                              ],
                              [0.0, 0.5, 1.0],
                            ),
                            child: const SizedBox.expand(),
                          );
                        },
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
