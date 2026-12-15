/// One icon set, drawn as paths with the current text colour.
///
/// No icon font and no emoji: each glyph is a stroked path at a single weight
/// (1.5px), matched to the adjacent text, and hidden from screen readers unless
/// it is the only label on a control.
///
/// When the iOS style is up the glyph swaps to Cupertino's own set wholesale
/// (`_iosGlyphs` below), so every screen restyles with the theme.
library;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/widgets.dart';

import '../design/theme.dart';
import 'icons_extra.dart' show SoraIconsExtra;

@immutable
class SoraIconData {
  const SoraIconData(this.draw);

  /// Draws into a 24x24 box; the painter scales it.
  final void Function(Canvas canvas, Paint stroke, Paint fill) draw;
}

abstract final class SoraIcons {
  static final play = SoraIconData((canvas, stroke, fill) {
    final p = Path()
      ..moveTo(8, 5)
      ..lineTo(19, 12)
      ..lineTo(8, 19)
      ..close();
    canvas.drawPath(p, fill);
  });

  static final pause = SoraIconData((canvas, stroke, fill) {
    canvas.drawRRect(
      RRect.fromLTRBR(7, 5, 10.5, 19, const Radius.circular(1)),
      fill,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(13.5, 5, 17, 19, const Radius.circular(1)),
      fill,
    );
  });

  static final skipNext = SoraIconData((canvas, stroke, fill) {
    final p = Path()
      ..moveTo(7, 5)
      ..lineTo(16, 12)
      ..lineTo(7, 19)
      ..close();
    canvas.drawPath(p, fill);
    canvas.drawLine(const Offset(18, 5), const Offset(18, 19), stroke);
  });

  static final skipPrevious = SoraIconData((canvas, stroke, fill) {
    final p = Path()
      ..moveTo(17, 5)
      ..lineTo(8, 12)
      ..lineTo(17, 19)
      ..close();
    canvas.drawPath(p, fill);
    canvas.drawLine(const Offset(6, 5), const Offset(6, 19), stroke);
  });

  static final shuffle = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(4, 7)
        ..lineTo(8, 7)
        ..cubicTo(12, 7, 12, 17, 16, 17)
        ..lineTo(20, 17),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(4, 17)
        ..lineTo(8, 17)
        ..cubicTo(10, 17, 11, 14, 12, 12),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(17.5, 14.5)
        ..lineTo(20.5, 17)
        ..lineTo(17.5, 19.5),
      stroke,
    );
  });

  static final repeat = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(7, 7)
        ..lineTo(17, 7)
        ..cubicTo(19, 7, 20, 8.5, 20, 10.5)
        ..lineTo(20, 12),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(17, 17)
        ..lineTo(7, 17)
        ..cubicTo(5, 17, 4, 15.5, 4, 13.5)
        ..lineTo(4, 12),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(14.5, 4.5)
        ..lineTo(17.2, 7)
        ..lineTo(14.5, 9.5),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(9.5, 14.5)
        ..lineTo(6.8, 17)
        ..lineTo(9.5, 19.5),
      stroke,
    );
  });

  /// Repeat-one: the repeat loop with a figure 1 in the middle.
  static final repeatOne = SoraIconData((canvas, stroke, fill) {
    repeat.draw(canvas, stroke, fill);
    canvas.drawLine(const Offset(12, 9.5), const Offset(12, 14.5), stroke);
    canvas.drawLine(const Offset(10.6, 10.8), const Offset(12, 9.5), stroke);
  });

  static final search = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(11, 11), 6, stroke);
    canvas.drawLine(const Offset(15.5, 15.5), const Offset(20, 20), stroke);
  });

  static final home = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(4, 11)
        ..lineTo(12, 4.5)
        ..lineTo(20, 11)
        ..lineTo(20, 19)
        ..lineTo(4, 19)
        ..close(),
      stroke,
    );
  });

  static final library = SoraIconData((canvas, stroke, fill) {
    canvas.drawLine(const Offset(6, 5), const Offset(6, 19), stroke);
    canvas.drawLine(const Offset(11, 5), const Offset(11, 19), stroke);
    canvas.drawPath(
      Path()
        ..moveTo(15.5, 5.8)
        ..lineTo(19.5, 18.4),
      stroke,
    );
  });

  static final queue = SoraIconData((canvas, stroke, fill) {
    canvas.drawLine(const Offset(4, 7), const Offset(16, 7), stroke);
    canvas.drawLine(const Offset(4, 12), const Offset(16, 12), stroke);
    canvas.drawLine(const Offset(4, 17), const Offset(11, 17), stroke);
    canvas.drawCircle(const Offset(18, 16), 2.6, stroke);
  });

  static final close = SoraIconData((canvas, stroke, fill) {
    canvas.drawLine(const Offset(6, 6), const Offset(18, 18), stroke);
    canvas.drawLine(const Offset(18, 6), const Offset(6, 18), stroke);
  });

  static final chevronLeft = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(15, 5)
        ..lineTo(8, 12)
        ..lineTo(15, 19),
      stroke,
    );
  });

  static final chevronRight = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(9, 5)
        ..lineTo(16, 12)
        ..lineTo(9, 19),
      stroke,
    );
  });

  static final chevronDown = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(5, 9)
        ..lineTo(12, 16)
        ..lineTo(19, 9),
      stroke,
    );
  });

  static final downloaded = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(12, 12), 7.5, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(8.5, 12)
        ..lineTo(11, 15)
        ..lineTo(15.5, 9),
      stroke,
    );
  });

  /// Theme switch: a half-filled disc, light and night in one glyph.
  static final theme = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(12, 12), 7.5, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(12, 4.5)
        ..arcToPoint(const Offset(12, 19.5), radius: const Radius.circular(7.5))
        ..close(),
      fill,
    );
  });

  static final lyrics = SoraIconData((canvas, stroke, fill) {
    canvas.drawLine(const Offset(5, 7), const Offset(19, 7), stroke);
    canvas.drawLine(const Offset(5, 12), const Offset(15, 12), stroke);
    canvas.drawLine(const Offset(5, 17), const Offset(17, 17), stroke);
  });
}

class SoraIcon extends StatelessWidget {
  const SoraIcon(
    this.icon, {
    super.key,
    this.size = 20,
    this.color,
    this.semanticLabel,
  });

  final SoraIconData icon;
  final double size;
  final Color? color;

  /// Only set when the icon is the sole label of a control.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF14130F);
    final theme = SoraTheme.maybeOf(context);
    // Cupertino's own glyphs when the iOS style is up; the drafting set
    // otherwise.
    if (theme != null && theme.isIos) {
      final glyph = _iosGlyphs[icon];
      if (glyph != null) {
        Widget painted = Icon(glyph, size: size, color: c);
        if (semanticLabel != null) {
          painted = Semantics(label: semanticLabel, image: true, child: painted);
        } else {
          painted = ExcludeSemantics(child: painted);
        }
        return painted;
      }
    }
    final painted = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _IconPainter(icon: icon, color: c, box: size)),
    );
    if (semanticLabel == null) {
      return ExcludeSemantics(child: painted);
    }
    return Semantics(label: semanticLabel, image: true, child: painted);
  }
}

/// Cupertino's glyph for one of the app's icons, or null when there is no
/// mapping. Controls that need a real `IconData` in the iOS style
/// (GlassButton's icon, for instance) look it up here.
IconData? iosGlyphFor(SoraIconData icon) => _iosGlyphs[icon];

/// Cupertino's glyph for each icon of both sets, keyed by the icon instance
/// (identity — SoraIconData defines no ==). In the iOS style these are drawn
/// instead of the drafting set, so even the icons are UIKit's.
final Map<Object, IconData> _iosGlyphs = {
  SoraIcons.play: CupertinoIcons.play_fill,
  SoraIcons.pause: CupertinoIcons.pause,
  SoraIcons.skipNext: CupertinoIcons.forward_fill,
  SoraIcons.skipPrevious: CupertinoIcons.backward_fill,
  SoraIcons.shuffle: CupertinoIcons.shuffle,
  SoraIcons.repeat: CupertinoIcons.repeat,
  SoraIcons.repeatOne: CupertinoIcons.repeat_1,
  SoraIcons.search: CupertinoIcons.search,
  SoraIcons.home: CupertinoIcons.home,
  SoraIcons.library: CupertinoIcons.music_albums,
  SoraIcons.queue: CupertinoIcons.list_bullet,
  SoraIcons.close: CupertinoIcons.xmark,
  SoraIcons.chevronLeft: CupertinoIcons.chevron_left,
  SoraIcons.chevronRight: CupertinoIcons.chevron_right,
  SoraIcons.chevronDown: CupertinoIcons.chevron_down,
  SoraIcons.downloaded: CupertinoIcons.checkmark_circle,
  SoraIcons.theme: CupertinoIcons.circle_lefthalf_fill,
  SoraIcons.lyrics: CupertinoIcons.text_quote,
  SoraIconsExtra.settings: CupertinoIcons.gear,
  SoraIconsExtra.artist: CupertinoIcons.person,
  SoraIconsExtra.album: CupertinoIcons.disc_3,
  SoraIconsExtra.download: CupertinoIcons.arrow_down_circle,
  SoraIconsExtra.storage: CupertinoIcons.external_drive,
  SoraIconsExtra.providers: CupertinoIcons.antenna_radiowaves_left_right,
  SoraIconsExtra.info: CupertinoIcons.info,
  SoraIconsExtra.history: CupertinoIcons.clock,
  SoraIconsExtra.heart: CupertinoIcons.heart_fill,
  SoraIconsExtra.playlist: CupertinoIcons.music_note_list,
  SoraIconsExtra.arrowUp: CupertinoIcons.arrow_up,
  SoraIconsExtra.more: CupertinoIcons.ellipsis,
};

class _IconPainter extends CustomPainter {
  _IconPainter({required this.icon, required this.color, required this.box});

  final SoraIconData icon;
  final Color color;
  final double box;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      // One weight across the set, unscaled so it stays crisp at any size.
      ..strokeWidth = 1.5 / scale * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    icon.draw(canvas, stroke, fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.color != color || old.icon != icon || old.box != box;
}
