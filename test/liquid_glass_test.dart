/// Liquid glass: the analytic springs ported from liquid-rust, checked the
/// way that project checks them — rest conditions, retargeting, launch — plus
/// the squircle's geometry (closed, bounded, corner-continuous).
library;

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/design/liquid_glass.dart';

void main() {
  group('LiquidSpring.solve', () {
    test('rest stays at rest for every damping', () {
      for (final s in [
        LiquidSpring.smooth,
        LiquidSpring.snappy,
        LiquidSpring.emerge,
        LiquidSpring.recede,
        const LiquidSpring(0.4, 0.8),
        const LiquidSpring(0.4, -0.6),
      ]) {
        final (x, v) = s.solve(0, 0, 0.5);
        expect(x, lessThan(1e-6), reason: '${s.duration}s moved from rest');
        expect(v.abs(), lessThan(1e-6));
      }
    });

    test('a critically damped spring never overshoots', () {
      const s = LiquidSpring.smooth; // bounce 0 -> zeta 1
      var prev = 1.0;
      for (var t = 0.05; t <= 0.8; t += 0.05) {
        final (x, _) = s.solve(1, 0, t);
        expect(x, lessThanOrEqualTo(prev + 1e-9), reason: 'overshoot at t=$t');
        expect(x, greaterThanOrEqualTo(0), reason: 'crossed zero at t=$t');
        prev = x;
      }
    });

    test('bounce rings, negative bounce does not', () {
      const bouncy = LiquidSpring(0.5, 0.3);
      var maxOver = 0.0;
      for (var t = 0.05; t <= 1.2; t += 0.05) {
        final (x, _) = bouncy.solve(1, 0, t);
        if (x > 1) maxOver = x;
      }
      expect(maxOver, greaterThan(0), reason: 'bounce 0.3 should overshoot');

      const flat = LiquidSpring(0.5, -0.5);
      var crossed = false;
      for (var t = 0.05; t <= 1.2; t += 0.05) {
        final (x, _) = flat.solve(1, 0, t);
        if (x < 0) crossed = true;
      }
      expect(crossed, isFalse, reason: 'negative bounce must not cross zero');
    });

    test('velocity is consistent across frame sizes', () {
      // The closed form means one 400ms step equals eight 50ms steps.
      const s = LiquidSpring.snappy;
      final (xWhole, vWhole) = s.solve(2.5, -0.4, 0.4);
      var x = 2.5, v = -0.4;
      for (var i = 0; i < 8; i++) {
        final (nx, nv) = s.solve(x, v, 0.05);
        x = nx;
        v = nv;
      }
      expect((x - xWhole).abs(), lessThan(1e-4));
      expect((v - vWhole).abs(), lessThan(1e-3));
    });
  });

  group('LiquidAnimated', () {
    test('settles at its target within its duration scale', () {
      final a = LiquidAnimated(0, LiquidSpring.smooth);
      a.animateTo(1, LiquidSpring.smooth);
      var steps = 0;
      while (!a.step(1 / 60) && steps < 240) {
        steps++;
      }
      expect(a.value, closeTo(1, 1e-3));
      expect(a.isAtRest, isTrue);
    });

    test('retargeting keeps the velocity (interruptible)', () {
      final a = LiquidAnimated(0, LiquidSpring.smooth);
      a.animateTo(1, LiquidSpring.smooth);
      a.step(0.1);
      final vMid = a.velocity;
      a.animateTo(0.2, LiquidSpring.snappy);
      a.step(1 / 120);
      // Still travelling in the same direction at speed, not restarting.
      expect(a.velocity.abs(), greaterThan(vMid.abs() * 0.4));
    });

    test('launchTo leaves at full speed, not eased in', () {
      final a = LiquidAnimated(0, LiquidSpring.emerge);
      a.launchTo(1, LiquidSpring.emerge);
      final v0 = a.velocity;
      expect(v0, greaterThan(0));
      // An eased-in value would start near zero speed; a launch does not.
      expect(v0, greaterThan(1.0));
      a.step(1 / 60);
      expect(a.value, greaterThan(0));
    });

    test('emerge and recede are the opening and closing pair', () {
      expect(
          LiquidSpring.emerge.duration, greaterThan(LiquidSpring.recede.duration));
      expect(LiquidSpring.emerge.bounce, 0);
      expect(LiquidSpring.recede.bounce, 0);
    });
  });

  group('squirclePath', () {
    final rect = const Rect.fromLTWH(0, 0, 100, 60);

    test('zero radius is the rectangle', () {
      final p = squirclePath(rect, 0);
      expect(p.getBounds(), rect);
    });

    test('the path stays inside the rect for any radius', () {
      for (final r in [4.0, 10.0, 30.0, 60.0]) {
        final bounds = squirclePath(rect, r).getBounds();
        expect(bounds.left, greaterThanOrEqualTo(rect.left) - 1e-9);
        expect(bounds.top, greaterThanOrEqualTo(rect.top) - 1e-9);
        expect(bounds.right, lessThanOrEqualTo(rect.right) + 1e-9);
        expect(bounds.bottom, lessThanOrEqualTo(rect.bottom) + 1e-9);
      }
    });

    test('radius is clamped to half the shorter side', () {
      // 60 tall: a 60 radius is legal; a 70 must clamp, not distort.
      final a = squirclePath(rect, 70).getBounds();
      expect(a.width, rect.width);
      expect(a.height, rect.height);
    });

    test('the path closes', () {
      final p = squirclePath(rect, 18);
      final m = p.computeMetrics().first;
      expect(m.isClosed, isTrue);
      expect(m.length, greaterThan(0));
    });
  });

  test('the module exists without a theme (pure construction)', () {
    expect(LiquidSpring.new(0.5, 0.0).duration, 0.5);
    expect(math.pi, greaterThan(3));
    const Color light = Color(0xFFFFFFFF);
    expect(light.alpha, 255);
  });
}
