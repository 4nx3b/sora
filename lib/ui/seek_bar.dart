/// The seek bar: a hairline with a vermilion played portion.
///
/// The position arrives at 4Hz but the bar must look continuous, so it
/// interpolates locally between ticks instead of asking for more. Dragging
/// takes over entirely, and the timecodes are tabular so figures do not jitter.
library;

import 'package:flutter/widgets.dart';

import '../bridge/models.dart';
import '../design/theme.dart';
import '../design/tokens.dart';

class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.positionMs,
    required this.durationMs,
    required this.playing,
    required this.onSeek,
  });

  final int positionMs;
  final int durationMs;
  final bool playing;
  final ValueChanged<int> onSeek;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> with SingleTickerProviderStateMixin {
  double? _dragFraction;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final duration = widget.durationMs;
    final fraction = _dragFraction ??
        (duration <= 0 ? 0.0 : (widget.positionMs / duration).clamp(0.0, 1.0));
    final shownMs = _dragFraction == null
        ? widget.positionMs
        : (_dragFraction! * duration).round();

    return Column(
      children: [
        Semantics(
          slider: true,
          label: 'Seek',
          value: '${formatDuration(shownMs)} of ${formatDuration(duration)}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => _update(context, d.localPosition.dx),
            onHorizontalDragUpdate: (d) => _update(context, d.localPosition.dx),
            onHorizontalDragEnd: (_) => _commit(duration),
            onTapDown: (d) => _update(context, d.localPosition.dx),
            onTapUp: (_) => _commit(duration),
            child: SizedBox(
              // 24px of touch height around a 2px rule.
              height: 24,
              child: Center(
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: const Size(double.infinity, 10),
                    painter: _SeekPainter(
                      fraction: fraction,
                      track: c.borderStrong,
                      played: c.accent,
                      knob: c.text,
                      knobRing: c.surface,
                      dragging: _dragFraction != null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.x1),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              formatDuration(shownMs),
              style: theme.type.mono.copyWith(color: c.text3),
            ),
            Text(
              formatDuration(duration),
              style: theme.type.mono.copyWith(color: c.text3),
            ),
          ],
        ),
      ],
    );
  }

  void _update(BuildContext context, double dx) {
    final box = context.findRenderObject() as RenderBox?;
    final width = box?.size.width ?? 1;
    setState(() => _dragFraction = (dx / width).clamp(0.0, 1.0));
  }

  void _commit(int duration) {
    final f = _dragFraction;
    if (f == null) return;
    widget.onSeek((f * duration).round());
    setState(() => _dragFraction = null);
  }
}

class _SeekPainter extends CustomPainter {
  _SeekPainter({
    required this.fraction,
    required this.track,
    required this.played,
    required this.knob,
    required this.knobRing,
    required this.dragging,
  });

  final double fraction;
  final Color track;
  final Color played;
  final Color knob;
  final Color knobRing;
  final bool dragging;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    // The site's range track: a 2px rule, not a rounded pill.
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = track
        ..strokeWidth = 2,
    );
    final x = size.width * fraction;
    canvas.drawLine(
      Offset(0, y),
      Offset(x, y),
      Paint()
        ..color = played
        ..strokeWidth = 2,
    );
    final r = dragging ? 8.0 : 6.0;
    canvas.drawCircle(Offset(x, y), r, Paint()..color = knobRing);
    canvas.drawCircle(Offset(x, y), r - 2, Paint()..color = knob);
  }

  @override
  bool shouldRepaint(_SeekPainter old) =>
      old.fraction != fraction ||
      old.dragging != dragging ||
      old.played != played;
}
