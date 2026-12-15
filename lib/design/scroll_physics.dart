/// Page scroll: the bounce at both ends of a list, with Android's own glide
/// between them — Mornye's scrolling, ported (GPL-3.0, see NOTICE).
///
/// The bounce's glide is the iPhone's: it carries a slow flick further than
/// Android does and a fast one only about half as far, so a long list felt
/// heavy beside the platform's own lists. Here a flick travels as far and as
/// long as it does there, and still bounces where the list ends — and the
/// bounce it lands in is driven by the speed the glide still had when it
/// reached the end, so a slow crawl nudges the edge and a fast flick rides
/// deep into it. That is Mornye's own two-part trick: a ClampingScroll
/// glide that hands its remaining velocity into the bounce's spring.
///
/// Applied app-wide by [SoraScrollBehavior] (lib/app.dart, WidgetsApp's
/// `scrollBehavior`), so every page — home, search, library, settings and
/// the screens they push — glides and bounces the same way. Scrollables that
/// set their own physics (the poster shelves' snap) are untouched, as
/// Mornye's own are.
library;

import 'package:flutter/gestures.dart' show kMinFlingVelocity;
import 'package:flutter/widgets.dart';

/// The bounce at both ends of a list, with Android's glide between them.
///
/// A fling glides with Android's friction until it reaches an end of the
/// list, then bounces back from there on the bounce's own spring, at the
/// speed the glide still had — the faster the flick, the harder the bounce.
class GlideBounceScrollPhysics extends BouncingScrollPhysics {
  const GlideBounceScrollPhysics({super.parent});

  @override
  GlideBounceScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      GlideBounceScrollPhysics(parent: buildParent(ancestor));

  // The platform's lists fling from a slower flick than the bounce asks
  // for, and do not add one flick's speed to the next.
  @override
  double get minFlingVelocity => kMinFlingVelocity;

  @override
  double carriedMomentum(double existingVelocity) => 0;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final tolerance = toleranceFor(position);
    // Past an end, or at rest: the bounce's own way back.
    if (position.outOfRange || velocity.abs() < tolerance.velocity) {
      return super.createBallisticSimulation(position, velocity);
    }
    return _GlideThenBounce(
      position: position.pixels,
      velocity: velocity,
      leadingExtent: position.minScrollExtent,
      trailingExtent: position.maxScrollExtent,
      spring: spring,
      tolerance: tolerance,
    );
  }
}

/// Android's glide until it reaches an end of the list, then the bounce's
/// spring from there at the speed the glide still had.
class _GlideThenBounce extends Simulation {
  _GlideThenBounce({
    required double position,
    required double velocity,
    required double leadingExtent,
    required double trailingExtent,
    required SpringDescription spring,
    super.tolerance,
  }) : _glide = ClampingScrollSimulation(
         position: position,
         velocity: velocity,
         tolerance: tolerance,
       ) {
    final rest = _glide.x(double.maxFinite);
    final double end;
    if (rest > trailingExtent) {
      end = trailingExtent;
    } else if (rest < leadingExtent) {
      end = leadingExtent;
    } else {
      return;
    }
    // The glide only moves one way: halve toward the time it crosses the
    // end.
    var before = 0.0;
    var after = 0.1;
    while (!_glide.isDone(after)) {
      after *= 2;
    }
    final forward = velocity > 0;
    for (var i = 0; i < 32; i++) {
      final middle = (before + after) / 2;
      if ((_glide.x(middle) < end) == forward) {
        before = middle;
      } else {
        after = middle;
      }
    }
    _bounceAt = after;
    _bounce = ScrollSpringSimulation(
      spring,
      end,
      end,
      _glide.dx(after),
      tolerance: tolerance,
    );
  }

  final ClampingScrollSimulation _glide;
  ScrollSpringSimulation? _bounce;
  double _bounceAt = double.infinity;

  @override
  double x(double time) =>
      time < _bounceAt ? _glide.x(time) : _bounce!.x(time - _bounceAt);

  @override
  double dx(double time) =>
      time < _bounceAt ? _glide.dx(time) : _bounce!.dx(time - _bounceAt);

  @override
  bool isDone(double time) => _bounce == null
      ? _glide.isDone(time)
      : time >= _bounceAt && _bounce!.isDone(time - _bounceAt);
}

/// The app's scrolling: Mornye's fluid glide-and-bounce on every page.
///
/// Under reduced motion the bounce is dropped — lists stop where they end,
/// as `disableOverscrollEffects` does in Mornye.
class SoraScrollBehavior extends ScrollBehavior {
  const SoraScrollBehavior({this.reducedMotion = false});

  final bool reducedMotion;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => reducedMotion
      ? const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
      : const GlideBounceScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        );
}
