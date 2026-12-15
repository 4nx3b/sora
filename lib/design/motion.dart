/// The motion pieces, each on the design's own tokens.
///
/// Rules kept throughout: one ease, one clock per sequence, content visible at
/// rest, and an end state under reduced motion. Nothing here starts a ticker
/// that outlives its widget, and the one continuous loop (the waveform) stops
/// when it is off-screen or the app is backgrounded.
library;

import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:liquidum/liquidum.dart' show Glass;

import 'theme.dart';
import 'tokens.dart';

/// The site's `focus-in`: rise + fade (+ a touch of blur on the real thing).
/// Content is laid out from the first frame; only opacity and offset animate,
/// so nothing is hidden from a screen reader while it waits.
class Rise extends StatefulWidget {
  const Rise({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = Motion.enter,
    this.distance = Motion.riseY,
  });

  /// `index * Motion.stagger`, for a list that reveals in sequence.
  factory Rise.staggered({
    Key? key,
    required int index,
    required Widget child,
    Duration duration = Motion.enter,
  }) =>
      Rise(
        key: key,
        delay: Motion.stagger * index,
        duration: duration,
        child: child,
      );

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double distance;

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (SoraTheme.of(context).reducedMotion) {
      _c.value = 1; // end state: fully visible, in place
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Motion.ease.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, widget.distance * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// Kinetic headline: letters arrive on their own staggered beat. Used once per
/// screen, on the featured title. The text is a single Semantics node so it is
/// read as one phrase, not letter by letter.
class KineticHeadline extends StatefulWidget {
  const KineticHeadline({
    super.key,
    required this.text,
    required this.style,
    this.maxLines = 3,
  });

  final String text;
  final TextStyle style;
  final int maxLines;

  @override
  State<KineticHeadline> createState() => _KineticHeadlineState();
}

class _KineticHeadlineState extends State<KineticHeadline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.hero,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (SoraTheme.of(context).reducedMotion) {
      _c.value = 1;
    } else if (_c.isDismissed) {
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(KineticHeadline old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text && !SoraTheme.of(context).reducedMotion) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Reduced motion, or a headline long enough that per-letter spans would
    // cost more than they are worth: plain text.
    if (SoraTheme.of(context).reducedMotion || widget.text.length > 48) {
      return Text(widget.text, style: widget.style, maxLines: widget.maxLines);
    }

    final letters = widget.text.characters.toList();
    // One clock drives every letter; each gets a window of it.
    return Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            return Text.rich(
              TextSpan(
                children: [
                  for (var i = 0; i < letters.length; i++)
                    WidgetSpan(
                      child: _Letter(
                        glyph: letters[i],
                        style: widget.style,
                        t: _window(_c.value, i, letters.length),
                      ),
                    ),
                ],
              ),
              style: widget.style,
              maxLines: widget.maxLines,
            );
          },
        ),
      ),
    );
  }

  /// Letter `i`'s progress: a staggered slice of the single controller.
  static double _window(double v, int i, int n) {
    const overlap = 0.55; // letters overlap rather than queue up
    final start = (i / math.max(n, 1)) * (1 - overlap);
    final span = 1 - start;
    final local = ((v - start) / span).clamp(0.0, 1.0);
    return Motion.ease.transform(local);
  }
}

class _Letter extends StatelessWidget {
  const _Letter({required this.glyph, required this.style, required this.t});

  final String glyph;
  final TextStyle style;
  final double t;

  @override
  Widget build(BuildContext context) {
    // A space cannot be rendered as an empty Text in a WidgetSpan without
    // collapsing, so it gets explicit width.
    if (glyph.trim().isEmpty) {
      return SizedBox(width: (style.fontSize ?? 16) * 0.28);
    }
    return Opacity(
      opacity: t,
      child: Transform.translate(
        offset: Offset(0, (style.fontSize ?? 16) * 0.35 * (1 - t)),
        child: Text(glyph, style: style),
      ),
    );
  }
}

/// The one continuously running piece: layered waves behind the now-playing
/// artwork. Paused when off-screen, when the app is backgrounded, when paused
/// by the user, and never started at all under reduced motion.
class Waveform extends StatefulWidget {
  const Waveform({
    super.key,
    required this.playing,
    this.height = 96,
    this.bands = 3,
  });

  /// Follows playback: a paused track has still water.
  final bool playing;
  final double height;
  final int bands;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  Ticker? _ticker;
  double _t = 0;
  bool _onScreen = true;
  bool _foreground = true;

  /// The last tick that repainted. The wave crosses 0.06 cycles a second —
  /// it moves less than a third of a pixel between 30Hz frames — so the
  /// ticker, which fires per *frame* (60–120Hz), only rebuilds and repaints
  /// every 33ms. A setState per frame did nothing visible and cost the
  /// frame budget the player sheet's glass needs.
  Duration _lastPaint = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((elapsed) {
      if (elapsed - _lastPaint < const Duration(milliseconds: 33)) return;
      _lastPaint = elapsed;
      // 0.06 cycles/second: slow enough to read as water, not as a loader.
      setState(() => _t = elapsed.inMilliseconds / 1000.0 * 0.06);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Waveform old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final reduced = SoraTheme.of(context).reducedMotion;
    final shouldRun = widget.playing && _onScreen && _foreground && !reduced;
    if (shouldRun && !(_ticker?.isActive ?? false)) {
      _ticker?.start();
    } else if (!shouldRun && (_ticker?.isActive ?? false)) {
      _ticker?.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SoraTheme.of(context).colors;
    return ExcludeSemantics(
      child: SizedBox(
        height: widget.height,
        child: NotificationListener<ScrollNotification>(
          child: _VisibilityProbe(
            onChanged: (visible) {
              _onScreen = visible;
              _sync();
            },
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _WavePainter(
                  t: _t,
                  bands: widget.bands,
                  accent: c.accent,
                  ink: c.text3,
                ),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reports whether the widget is inside the viewport, so the ticker can stop.
class _VisibilityProbe extends StatefulWidget {
  const _VisibilityProbe({required this.child, required this.onChanged});

  final Widget child;
  final ValueChanged<bool> onChanged;

  @override
  State<_VisibilityProbe> createState() => _VisibilityProbeState();
}

class _VisibilityProbeState extends State<_VisibilityProbe> {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final box = context.findRenderObject() as RenderBox?;
          if (box == null || !box.hasSize) return;
          final offset = box.localToGlobal(Offset.zero);
          final screen = MediaQuery.sizeOf(context);
          final visible = offset.dy < screen.height &&
              offset.dy + box.size.height > 0 &&
              offset.dx < screen.width &&
              offset.dx + box.size.width > 0;
          widget.onChanged(visible);
        });
        return widget.child;
      },
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.t,
    required this.bands,
    required this.accent,
    required this.ink,
  });

  final double t;
  final int bands;
  final Color accent;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    for (var b = 0; b < bands; b++) {
      final depth = (b + 1) / bands;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = (b == 0 ? accent : ink).withValues(alpha: 0.10 + 0.14 * (1 - depth));

      final path = Path();
      final amplitude = size.height * 0.16 * depth;
      final phase = t * 2 * math.pi * (1 + b * 0.35);
      final mid = size.height * (0.45 + 0.12 * b);
      // 2px steps: smooth enough on screen, a third of the segments of 1px.
      for (double x = 0; x <= size.width; x += 2) {
        final y = mid +
            math.sin((x / size.width) * 2 * math.pi * (1.2 + b * 0.4) + phase) *
                amplitude;
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.t != t || old.accent != accent || old.ink != ink;
}

/// A button that presses into depth: the ink offset shadow collapses under the
/// press, so the control appears to sit down onto the paper.
class PressButton extends StatefulWidget {
  const PressButton({
    super.key,
    required this.child,
    required this.onPressed,
    required this.semanticLabel,
    this.primary = false,
    this.minSize = 44,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final String semanticLabel;
  final bool primary;

  /// 44 on touch targets, never below 24.
  final double minSize;

  @override
  State<PressButton> createState() => _PressButtonState();
}

class _PressButtonState extends State<PressButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final enabled = widget.onPressed != null;

    // UIKit's glass button face: the capsule of Liquid Glass that swells
    // under the finger, tinted with the accent when it is the primary
    // control.
    if (theme.isIos) {
      return Glass(
        interactive: true,
        radius: 999,
        tint: widget.primary
            ? c.accent.withValues(alpha: enabled ? 0.9 : 0.5)
            : c.surfaceRaised.withValues(alpha: 0.4),
        visible: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: widget.minSize,
            minHeight: widget.minSize,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.x4,
                vertical: Space.x2,
              ),
              child: widget.child,
            ),
          ),
        ),
      );
    }

    final offset = _down ? 1.0 : 3.0;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTap: widget.onPressed,
        child: Focus(
          child: Builder(
            builder: (context) {
              final focused = Focus.of(context).hasFocus;
              return AnimatedContainer(
                duration: theme.motion(Motion.d1),
                curve: Motion.ease,
                constraints: BoxConstraints(
                  minWidth: widget.minSize,
                  minHeight: widget.minSize,
                ),
                transform: Matrix4.translationValues(3 - offset, 3 - offset, 0),
                decoration: BoxDecoration(
                  color: widget.primary ? c.accent : c.surfaceRaised,
                  borderRadius: Radii.pillAll,
                  border: Border.all(
                    color: focused ? c.focus : c.borderStrong,
                    width: focused ? 2 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: c.shadowInk.withValues(alpha: enabled ? 1 : 0.3),
                      offset: Offset(offset, offset),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.x4,
                      vertical: Space.x2,
                    ),
                    child: widget.child,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Shimmering placeholders shaped like the content they replace. One clock for
/// the whole screen's skeletons via [SkeletonClock]; a still frame when motion
/// is reduced.
class Skeleton extends StatelessWidget {
  const Skeleton({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = Radii.smAll,
  });

  final double width;
  final double height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final clock = SkeletonClock.maybeOf(context);

    final base = DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceSunk,
        borderRadius: borderRadius,
      ),
      child: SizedBox(width: width, height: height),
    );

    if (theme.reducedMotion || clock == null) {
      return ExcludeSemantics(child: base);
    }

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: clock,
          builder: (context, _) {
            final t = clock.value;
            return ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment(-1 + t * 2, 0),
                end: Alignment(-0.4 + t * 2, 0),
                colors: [
                  c.surfaceSunk.withValues(alpha: 0),
                  c.text.withValues(alpha: 0.05),
                  c.surfaceSunk.withValues(alpha: 0),
                ],
              ).createShader(rect),
              child: base,
            );
          },
        ),
      ),
    );
  }
}

/// One ticker for every skeleton on screen, instead of one each.
class SkeletonClock extends InheritedNotifier<Animation<double>> {
  const SkeletonClock({super.key, required Animation<double> super.notifier, required super.child});

  static Animation<double>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SkeletonClock>()?.notifier;
}

/// Hosts the shared skeleton clock. Only runs while something is loading.
class SkeletonScope extends StatefulWidget {
  const SkeletonScope({super.key, required this.loading, required this.child});

  final bool loading;
  final Widget child;

  @override
  State<SkeletonScope> createState() => _SkeletonScopeState();
}

class _SkeletonScopeState extends State<SkeletonScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didUpdateWidget(SkeletonScope old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final reduced = SoraTheme.of(context).reducedMotion;
    if (widget.loading && !reduced) {
      if (!_c.isAnimating) _c.repeat();
    } else if (_c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SkeletonClock(notifier: _c, child: widget.child);
}

/// Every tap target's press response: a small scale-down and dim while held,
/// a spring back on release and a faint lift on hover. Wrap any tappable thing
/// in this instead of a bare GestureDetector, so the smallest control answers
/// the finger. Reduced motion keeps the dim (state is still visible) and
/// drops the scale.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.semanticLabel,
    this.pressedScale = 0.96,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// When set, the target is announced as a button with this label.
  final String? semanticLabel;

  /// 0.96 for rows and cards, about 0.9 for small icon buttons.
  final double pressedScale;
  final HitTestBehavior behavior;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _hover = false;

  void _setDown(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  void _setHover(bool v) {
    if (_hover != v) setState(() => _hover = v);
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final enabled = widget.onTap != null || widget.onLongPress != null;
    final double scale;
    if (!enabled || theme.reducedMotion) {
      scale = 1;
    } else if (_down) {
      scale = widget.pressedScale;
    } else {
      scale = _hover ? 1.01 : 1;
    }
    final double opacity = !enabled ? 0.45 : (_down ? 0.82 : 1);

    Widget child = AnimatedScale(
      scale: scale,
      // In fast, out with a little spring.
      duration: theme.motion(_down ? Motion.d1 : Motion.d3),
      curve: _down ? Motion.ease : Curves.easeOutBack,
      child: AnimatedOpacity(
        opacity: opacity,
        duration: theme.motion(Motion.d1),
        curve: Motion.ease,
        child: widget.child,
      ),
    );
    child = MouseRegion(
      onEnter: (_) => _setHover(true),
      onExit: (_) => _setHover(false),
      child: GestureDetector(
        behavior: widget.behavior,
        onTapDown: enabled ? (_) => _setDown(true) : null,
        onTapUp: enabled ? (_) => _setDown(false) : null,
        onTapCancel: enabled ? () => _setDown(false) : null,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: child,
      ),
    );
    final label = widget.semanticLabel;
    if (label != null) {
      child = Semantics(
        button: true,
        enabled: enabled,
        label: label,
        child: child,
      );
    }
    return child;
  }
}

// ── springs, from Mornye (GPL-3.0, see NOTICE) ──

/// A spring, as SwiftUI names one: by the time its motion reads as done and
/// by its bounce. Ported from Mornye's `MornyeMotion` (lib/theme/app_motion)
/// for the player's expand/collapse and the tab fade-through, on plain
/// `flutter/physics` so nothing else is pulled in.
abstract final class SoraSprings {
  /// Small controls and content that moves: 350ms, no bounce.
  static const standard = SpringSpec(millis: 350, bounce: 0);

  /// A full-screen surface dragged shut: it lands with its weight, a few
  /// points past its resting place, and returns.
  static const landing = SpringSpec(millis: 500, bounce: 0.22);

  /// A selection carried to another slot: slow enough to see it travel.
  static const carry = SpringSpec(millis: 480, bounce: 0.15);

  /// Fast effects: opacity fades and small scales, 250ms, no bounce.
  static const effects = SpringSpec(millis: 250, bounce: 0);
}

@immutable
class SpringSpec {
  const SpringSpec({required this.millis, required this.bounce});

  final int millis;
  final double bounce;

  SpringDescription get description => SpringDescription(
        mass: 1,
        stiffness: stiffness,
        // From the definition the ratio names: damping = ratio * 2*sqrt(k*m).
        damping: dampingRatio * 2 * math.sqrt(stiffness),
      );

  /// From material_3_expressive's `withDurationAndBounce`, inverted: a spring
  /// that settles in `millis` with `bounce` overshoot.
  double get stiffness {
    final b = bounce.clamp(0.0, 1.0).toDouble();
    final omega = 2 * math.pi / (millis / 1000);
    return (omega * omega * (1 + 2 * b).clamp(1.0, 12.0)).toDouble();
  }

  double get dampingRatio => (1 - bounce.clamp(0.0, 1.0)).clamp(0.05, 1.0);
}

/// A curve that follows [SpringSpec]'s simulation from 0 toward 1 over the
/// time the spring takes to settle; it overshoots past 1 when the spec has
/// bounce, which is exactly what an `animateTo` curve wants.
class SpringCurve extends Curve {
  factory SpringCurve(SpringSpec spec) {
    final sim = SpringSimulation(spec.description, 0, 1, 0);
    return SpringCurve._(sim, _settleTime(sim));
  }

  const SpringCurve._(this._simulation, this.duration);

  final SpringSimulation _simulation;
  final Duration duration;

  static Duration _settleTime(SpringSimulation simulation) {
    const step = 1 / 1000;
    var settledSince = 0.0;
    for (var t = 0.0; t < 3; t += step) {
      final settled = (simulation.x(t) - 1).abs() < 0.002 &&
          simulation.dx(t).abs() < 0.02;
      if (!settled) {
        settledSince = t + step;
      } else if (t - settledSince >= 0.05) {
        break;
      }
    }
    return Duration(microseconds: (settledSince * 1e6).round());
  }

  @override
  double transformInternal(double t) {
    final seconds = duration.inMicroseconds / 1e6;
    if (seconds <= 0) return 1;
    return _simulation.x(t.clamp(0.0, 1.0) * seconds);
  }
}

/// Settles [controller] to [target] along [spec]'s spring, from wherever it
/// is. Reduced motion jumps straight there.
Future<void> springTo(
  AnimationController controller,
  double target, {
  required SpringSpec spec,
  required bool reducedMotion,
}) {
  if (reducedMotion) {
    controller.value = target;
    return Future<void>.value();
  }
  final curve = SpringCurve(spec);
  return controller.animateTo(
    target,
    duration: curve.duration,
    curve: curve,
  );
}
