/// Composed key art, drawn rather than fetched.
///
/// There is no artwork in this repository, so covers are drawn in the design's
/// own palette: a horizon, a silhouette and a seal, seeded per release so each
/// one is recognisably itself and stable between rebuilds. Not grey boxes, and
/// no "sample image" labels on the surface.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/theme.dart';
import '../design/tokens.dart';

/// 2:3 posters across every shelf, as the recipe asks.
const double posterAspect = 2 / 3;

class KeyArt extends StatelessWidget {
  const KeyArt({
    super.key,
    required this.seed,
    required this.title,
    this.aspectRatio = posterAspect,
    this.borderRadius = Radii.mdAll,
    this.showTitle = false,
  });

  final int seed;
  final String title;
  final double aspectRatio;
  final BorderRadius borderRadius;

  /// A tonal panel with the name set large, for the featured slot.
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return Semantics(
      label: 'Cover art for $title',
      image: true,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: RepaintBoundary(
          child: ClipRRect(
            borderRadius: borderRadius,
            child: CustomPaint(
              painter: _KeyArtPainter(
                seed: seed,
                surface: c.surfaceSunk,
                ink: c.text,
                muted: c.text3,
                accent: c.accent,
                border: c.border,
              ),
              child: showTitle
                  ? Padding(
                      padding: const EdgeInsets.all(Space.x5),
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Text(
                          title,
                          style: theme.type.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                  : const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyArtPainter extends CustomPainter {
  _KeyArtPainter({
    required this.seed,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.border,
  });

  final int seed;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rng = math.Random(seed);
    final rect = Offset.zero & size;

    canvas.drawRect(rect, Paint()..color = surface);

    // Horizon, placed in the lower third but never identically.
    final horizon = size.height * (0.58 + rng.nextDouble() * 0.14);
    canvas.drawRect(
      Rect.fromLTRB(0, horizon, size.width, size.height),
      Paint()..color = ink.withValues(alpha: 0.06),
    );
    canvas.drawLine(
      Offset(0, horizon),
      Offset(size.width, horizon),
      Paint()
        ..color = muted.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );

    // A silhouette on the horizon: masts and sheds on the quay. One stroke
    // weight throughout, true proportions, no primitive-shape "illustration".
    final count = 3 + rng.nextInt(4);
    final stroke = Paint()
      ..color = ink.withValues(alpha: 0.55)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < count; i++) {
      final x = size.width * (0.12 + 0.76 * (i / math.max(count - 1, 1)));
      final h = size.height * (0.08 + rng.nextDouble() * 0.22);
      canvas.drawLine(Offset(x, horizon), Offset(x, horizon - h), stroke);
      // A crossarm on some of them.
      if (rng.nextBool()) {
        final w = size.width * 0.05;
        final y = horizon - h * (0.55 + rng.nextDouble() * 0.25);
        canvas.drawLine(Offset(x - w, y), Offset(x + w, y), stroke);
      }
    }

    // The one vermilion mark: a lamp, or a low sun.
    final markX = size.width * (0.2 + rng.nextDouble() * 0.6);
    final markY = horizon - size.height * (0.26 + rng.nextDouble() * 0.2);
    canvas.drawCircle(
      Offset(markX, markY),
      size.width * 0.035,
      Paint()..color = accent,
    );

    // A seal watermark in a corner, drawn as a ring and two rules.
    final sealC = Offset(size.width * 0.82, size.height * 0.16);
    final sealR = size.width * 0.085;
    final seal = Paint()
      ..color = muted.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawCircle(sealC, sealR, seal);
    canvas.drawLine(
      Offset(sealC.dx - sealR * 0.5, sealC.dy),
      Offset(sealC.dx + sealR * 0.5, sealC.dy),
      seal,
    );
    canvas.drawLine(
      Offset(sealC.dx, sealC.dy - sealR * 0.5),
      Offset(sealC.dx, sealC.dy + sealR * 0.5),
      seal,
    );

    // Hairline frame, matching the site's `--shadow-card`.
    canvas.drawRect(
      rect.deflate(0.5),
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_KeyArtPainter old) =>
      old.seed != seed || old.surface != surface || old.accent != accent;
}
