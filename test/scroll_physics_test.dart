/// The app's page scrolling, as Mornye's is: a fling glides with Android's
/// friction, and where the list ends it bounces — harder the faster the
/// flick that reached it — then springs back inside its ends.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sora/design/scroll_physics.dart';

Widget _list() => ScrollConfiguration(
      behavior: const SoraScrollBehavior(),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ListView(
          children: [
            for (var i = 0; i < 80; i++)
              SizedBox(height: 100, child: Text('row $i')),
          ],
        ),
      ),
    );

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position;

void main() {
  testWidgets(
      'the behavior picks the glide-and-bounce physics, and drops it '
      'under reduced motion', (tester) async {
    late BuildContext captured;
    Future<void> pump(bool reduced) => tester.pumpWidget(
          ScrollConfiguration(
            behavior: SoraScrollBehavior(reducedMotion: reduced),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Builder(
                builder: (context) {
                  captured = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );

    await pump(false);
    expect(
      ScrollConfiguration.of(captured).getScrollPhysics(captured),
      isA<GlideBounceScrollPhysics>(),
    );

    await pump(true);
    expect(
      ScrollConfiguration.of(captured).getScrollPhysics(captured),
      isA<ClampingScrollPhysics>(),
    );
  });

  testWidgets('a flick glides the list and settles inside its ends',
      (tester) async {
    await tester.pumpWidget(_list());

    // A fast flick down the list: the glide is moving…
    await tester.fling(find.byType(ListView), const Offset(0, -400), 3000);
    await tester.pump(const Duration(milliseconds: 16));
    expect(_position(tester).pixels, greaterThan(0));

    // …and settles inside the list's ends, without bouncing past them.
    await tester.pumpAndSettle();
    final position = _position(tester);
    expect(
      position.pixels,
      inInclusiveRange(position.minScrollExtent, position.maxScrollExtent),
    );
  });

  testWidgets('the list bounces at its ends and springs back',
      (tester) async {
    await tester.pumpWidget(_list());

    // At the top (pixels 0), a flick toward the start rides into the
    // bounce: the page goes past its end…
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1200);
    await tester.pump(const Duration(milliseconds: 16));
    expect(_position(tester).pixels, lessThan(0));

    // …then springs back to rest at the end itself.
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, closeTo(0.0, 0.01));
  });

  testWidgets('a faster flick bounces deeper past the end', (tester) async {
    Future<double> deepest(double speed) async {
      await tester.pumpWidget(_list());
      // Park the list inside its ends, past the top…
      await tester.drag(find.byType(ListView), const Offset(0, -90));
      await tester.pump(const Duration(milliseconds: 100));
      // …then fling back toward the top: released in range, the glide runs
      // to the list's end and hands what speed it still carries into the
      // bounce — so what is measured is the bounce the fling's speed
      // bought, not the finger's drag.
      await tester.fling(find.byType(ListView), const Offset(0, 60), speed);
      var deepest = 0.0;
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final pixels = _position(tester).pixels;
        if (pixels < deepest) deepest = pixels;
      }
      return -deepest;
    }

    final slow = await deepest(600);
    final fast = await deepest(2400);

    // It bounced at all, and a flick four times as fast rides far deeper
    // past the end: the bounce follows the speed the glide still carried.
    expect(slow, greaterThan(0));
    expect(fast, greaterThan(slow * 1.5));
  });
}
