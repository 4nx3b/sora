/// Frosted surfaces.
///
/// A backdrop blur is the most expensive thing this app draws, so it is
/// centralised: three tiers (header / sheet / veil), each clipped to its own
/// shape, each behind a RepaintBoundary, and all of them collapsing to a flat
/// tint when the device asks for it. `BackdropFilter` costs a full-screen
/// readback per unclipped use, which is why every one here is clipped.
///
/// The optional liquid-glass treatment (Settings > Appearance > Liquid glass,
/// from al1h3n/liquid-rust) layers a squircle bevel, lit rim and specular arc
/// over the same blur.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../design/motion.dart';

import 'liquid_glass.dart';
import 'theme.dart';
import 'tokens.dart';

enum FrostTier { header, sheet, veil }

/// The bevel radius for a pane from its border radius: the liquid-glass
/// squircle needs a number, not a BorderRadius, and a zero radius means the
/// default bevel (18, the sheet tier's xl).
double _liquidRadius(BorderRadius r) {
  final v = r.topLeft.x > 0 ? r.topLeft.x : r.bottomLeft.x;
  return v > 0 ? v : 18;
}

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
/// every blur for an opaque tint; `liquidGlass` true layers the liquid-glass
/// surface treatment (lib/design/liquid_glass.dart) over whichever frost is
/// drawn. One pair of switches, whole app.
class FrostQuality extends InheritedWidget {
  const FrostQuality({
    super.key,
    required this.blurEnabled,
    required this.liquidGlass,
    required super.child,
  });

  final bool blurEnabled;
  final bool liquidGlass;

  static FrostQuality of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FrostQuality>() ??
      const FrostQuality(blurEnabled: true, liquidGlass: false, child: SizedBox());

  @override
  bool updateShouldNotify(FrostQuality oldWidget) =>
      oldWidget.blurEnabled != blurEnabled ||
      oldWidget.liquidGlass != liquidGlass;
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
    final theme = SoraTheme.of(context);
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
        // The liquid-glass rim replaces the hairline when it is on: the bevel
        // is the edge, drawn in LiquidGlassPane.
        border: border && !quality.liquidGlass
            ? Border.all(color: c.border, width: 1)
            : null,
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
          // The pane spans the whole surface; the content keeps its padding
          // inside it, under the bevel and the specular arc.
          quality.liquidGlass
              ? LiquidGlassPane(
                  radius: _liquidRadius(borderRadius),
                  child: Padding(padding: padding, child: child),
                )
              : Padding(padding: padding, child: child),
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

/// The scrim behind an open sheet: a 3px blur and a wash, as `.scrim` does.
class FrostScrim extends StatelessWidget {
  const FrostScrim({super.key, required this.opacity, this.onDismiss});

  /// 0–1, driven by the sheet's own animation so the two move together.
  final double opacity;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0.01) return const SizedBox.shrink();
    final c = SoraTheme.of(context).colors;
    final blur = FrostQuality.of(context).blurEnabled;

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
              // The reflection. Repaint-isolated and pointer-transparent, so it
              // never costs a layout pass.
              if (!theme.reducedMotion)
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
