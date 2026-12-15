/// Liquid glass: the surface treatment and the springs that move it.
///
/// Two pieces, both derived from al1h3n/liquid-rust (MIT OR Apache-2.0; see
/// NOTICE):
///
///  * `LiquidSpring` / `LiquidAnimated` — liquid-rust's analytic damped
///    springs with Apple's `duration` / `bounce` parameterisation, solved in
///    closed form so any frame delta lands on the same curve and a retarget
///    keeps its velocity. Ported to Dart from that project's src/motion.rs.
///  * `LiquidGlassPane` — the glass itself. liquid-rust renders true lensing
///    on a wgpu surface, which cannot run inside Flutter's rasteriser; what
///    travels here is its look: a squircle bevel (Figma continuous corners,
///    60% smoothing), a lit rim that takes its colour from the theme, an
///    inner rim shadow, and a specular arc. Blur stays a `BackdropFilter`,
///    clipped, as the design already demands.
///
/// The pane is layered into `FrostPane` (lib/design/frost.dart) behind the
/// `liquidGlass` setting, so every floating surface in every style gets it.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'theme.dart';

/// Analytic damped spring, Apple's `duration` / `bounce` terms.
///
/// Ported from liquid-rust `src/motion.rs` (MIT OR Apache-2.0).
@immutable
class LiquidSpring {
  const LiquidSpring(this.duration, this.bounce);

  /// Perceptual settle time in seconds.
  final double duration;

  /// Bounce in -1..1: 0 no overshoot, positive rings, negative over-damps.
  final double bounce;

  /// SwiftUI `.smooth`: no overshoot.
  static const smooth = LiquidSpring(0.5, 0.0);

  /// SwiftUI `.snappy`: a small overshoot, for layout and morphs.
  static const snappy = LiquidSpring(0.5, 0.15);

  /// A surface opening: no overshoot, launched rather than eased in.
  static const emerge = LiquidSpring(0.45, 0.0);

  /// A surface closing: the same launched curve, quicker. Never bounces.
  static const recede = LiquidSpring(0.3, 0.0);

  /// Natural frequency, radians per second.
  double get _w0 => 2 * math.pi / duration.clamp(1e-3, double.maxFinite);

  double get _zeta {
    // Outside -0.95..0.95 a spring never settles; clamp as liquid-rust does.
    final b = bounce.clamp(-0.95, 0.95);
    return b >= 0 ? 1.0 - b : 1.0 / (1.0 + b);
  }

  /// Advances displacement `x0` and velocity `v0` by `t` seconds: closed
  /// form, so a frame of any size lands on the same curve.
  (double, double) solve(double x0, double v0, double t) {
    final w0 = _w0;
    final zeta = _zeta;
    if (zeta < 1.0) {
      final a = zeta * w0;
      final wd = w0 * math.sqrt(1.0 - zeta * zeta);
      final s = math.sin(wd * t);
      final c = math.cos(wd * t);
      final e = math.exp(-a * t);
      final b = (v0 + a * x0) / wd;
      return (
        e * (x0 * c + b * s),
        e * (v0 * c - (x0 * wd + a * b) * s),
      );
    } else if (zeta == 1.0) {
      final e = math.exp(-w0 * t);
      final b = v0 + w0 * x0;
      return (e * (x0 + b * t), e * (v0 - w0 * b * t));
    } else {
      final q = math.sqrt(zeta * zeta - 1.0);
      final r1 = -w0 * (zeta - q);
      final r2 = -w0 * (zeta + q);
      final c2 = (v0 - r1 * x0) / (r2 - r1);
      final c1 = x0 - c2;
      final e1 = math.exp(r1 * t);
      final e2 = math.exp(r2 * t);
      return (c1 * e1 + c2 * e2, c1 * r1 * e1 + c2 * r2 * e2);
    }
  }

  LiquidSpring get withoutBounce => LiquidSpring(duration * 0.8, math.min(bounce, 0));
}

/// A scalar driven by a [LiquidSpring] toward a target — interruptible, frame
/// independent, never easing in from rest when launched.
class LiquidAnimated {
  LiquidAnimated(this.value, this.spring)
      : velocity = 0,
        target = value;

  double value;
  double velocity;
  double target;
  LiquidSpring spring;

  static const _restEpsilon = 1e-3;

  bool get isAtRest {
    final offset = (value - target).abs();
    if (offset < _restEpsilon && velocity.abs() < _restEpsilon) return true;
    // How far the spring can still swing: its offset plus what its speed
    // carries it. Liquid-rust measures this in float steps of the target
    // (REST_STEPS of its f32 step); a double's step is ~2.2e-16 of its
    // magnitude, which is the same rule here.
    final limit = 16.0 * _floatStep();
    if (offset > limit) return false;
    final w0 = spring._w0;
    final carried = velocity.abs() / w0;
    return offset * offset + carried * carried <= limit * limit;
  }

  /// Gap to the next representable double at the target's magnitude.
  double _floatStep() {
    final x = target.abs();
    return x == 0 ? double.minPositive : x * 2.2e-16;
  }

  /// Retargets, keeping the current value and velocity.
  void animateTo(double newTarget, LiquidSpring newSpring) {
    target = newTarget;
    spring = newSpring;
  }

  /// Retargets and launches: leaves at `launch x w0 x distance`, so a surface
  /// opens at full speed and decelerates, as iOS surfaces do.
  void launchTo(double newTarget, LiquidSpring newSpring, [double launch = 1.0]) {
    final speed =
        (newTarget - value) * newSpring._w0 * math.max(0, launch);
    final faster = velocity * speed > 0 && velocity.abs() > speed.abs();
    if (!faster) velocity = speed;
    animateTo(newTarget, newSpring);
  }

  /// Advances by `dt` seconds; true while still moving.
  bool step(double dt) {
    if (dt <= 0) return !isAtRest;
    if (isAtRest) {
      value = target;
      velocity = 0;
      return false;
    }
    final (x, v) = spring.solve(value - target, velocity, dt);
    if (x.isNaN || v.isNaN || x.isInfinite || v.isInfinite) {
      // A bad target or spring lands at once rather than animating forever.
      if (!target.isFinite) target = value.isFinite ? value : 0;
      value = target;
      velocity = 0;
      return false;
    }
    value = target + x;
    velocity = v;
    if (isAtRest) {
      value = target;
      velocity = 0;
      return false;
    }
    return true;
  }
}

/// A squircle path: continuous corners, the Figma 60% smoothing shape
/// liquid-rust's glass bevel uses (control points at 0.57858 x radius).
Path squirclePath(Rect rect, double radius) {
  final r = radius.clamp(0.0, math.min(rect.width, rect.height) / 2);
  if (r <= 0) {
    return Path()..addRect(rect);
  }
  // Control-point offset for 60% smoothing, as Figma's smooth corner does.
  final k = 0.57858 * r;

  final left = rect.left, top = rect.top, right = rect.right, bottom = rect.bottom;
  final p = Path()
    ..moveTo(left + r, top)
    // top edge
    ..lineTo(right - r, top)
    // top-right corner
    ..cubicTo(right - r + k, top, right, top + r - k, right, top + r)
    // right edge
    ..lineTo(right, bottom - r)
    // bottom-right corner
    ..cubicTo(right, bottom - r + k, right - r + k, bottom, right - r, bottom)
    // bottom edge
    ..lineTo(left + r, bottom)
    // bottom-left corner
    ..cubicTo(left + r - k, bottom, left, bottom - r + k, left, bottom - r)
    // left edge
    ..lineTo(left, top + r)
    // top-left corner
    ..cubicTo(left, top + r - k, left + r - k, top, left + r, top)
    ..close();
  return p;
}

/// The glass pane layered over a frosted surface: squircle bevel, lit rim,
/// inner rim shadow and a specular arc, all on the existing blur.
class LiquidGlassPane extends StatelessWidget {
  const LiquidGlassPane({
    super.key,
    required this.child,
    this.radius = 18,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;

  /// The bevel radius of the squircle clip.
  final double radius;

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    // The rim: text-coloured, one lighting angle, 1px. It reads as glass
    // against the theme because it borrows the theme's own ink.
    final rim = c.text.withValues(alpha: 0.28);
    final rimDim = c.text.withValues(alpha: 0.08);

    return LayoutBuilder(
      builder: (context, constraints) {
        final rect = Offset.zero & constraints.biggest;
        final path = squirclePath(rect, radius);

        return Stack(
          children: [
            // The bevel's inner shadow along the bottom edge, where the
            // thickness of the glass turns away from the light.
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _RimShadowPainter(
                    path: path,
                    color: c.text.withValues(alpha: 0.10),
                  ),
                ),
              ),
            ),
            Padding(
              padding: padding,
              child: ClipPath(
                clipper: _SquircleClipper(path),
                child: DecoratedBox(
                  // The specular arc and its faint counter-arc, inside the clip
                  // so the light stays on the glass.
                  decoration: BoxDecoration(
                    border: Border.fromBorderSide(
                      BorderSide(color: rimDim),
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _SpecularPainter(
                              rim: rim,
                              rimDim: rimDim,
                            ),
                          ),
                        ),
                      ),
                      child,
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SquircleClipper extends CustomClipper<Path> {
  _SquircleClipper(this.path);
  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(_SquircleClipper old) => old.path != path;
}

/// A 1px lit rim: the outline of the squircle, stroked with the text colour
/// at low alpha, brighter along the top-left where the light sits.
class _RimShadowPainter extends CustomPainter {
  _RimShadowPainter({required this.path, required this.color});

  final Path path;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawPath(path.shift(const Offset(0, 1.5)), stroke);
  }

  @override
  bool shouldRepaint(_RimShadowPainter old) =>
      old.color != color || old.path != path;
}

/// The specular arc: a soft arc highlight upper-left, and a fainter
/// counter-arc lower right — the two places glass catches light.
class _SpecularPainter extends CustomPainter {
  _SpecularPainter({required this.rim, required this.rimDim});

  final Color rim;
  final Color rimDim;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // The arc, quarter-ellipse hugging the top-left corner inside.
    final arc = Rect.fromLTWH(-w * 0.12, -h * 0.14, w * 0.7, h * 0.62);
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        arc.center.translate(0, arc.height / 2),
        math.max(arc.width, arc.height),
        [rim.withValues(alpha: 0.10), rim.withValues(alpha: 0.0)],
        [0.0, 1.0],
      );
    canvas.drawRect(Offset.zero & size, paint);

    // The counter-arc, lower right, fainter.
    final counter = Rect.fromLTWH(w * 0.45, h * 0.55, w * 0.65, h * 0.6);
    final counterPaint = Paint()
      ..shader = ui.Gradient.radial(
        counter.center,
        math.max(counter.width, counter.height),
        [rimDim.withValues(alpha: 0.0), rimDim.withValues(alpha: 0.0)],
        [0.0, 1.0],
      );
    canvas.drawRect(Offset.zero & size, counterPaint);
  }

  @override
  bool shouldRepaint(_SpecularPainter old) =>
      old.rim != rim || old.rimDim != rimDim;
}
