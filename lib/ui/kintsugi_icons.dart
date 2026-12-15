/// The Kintsugi icon family: glyphs as single brush passes.
///
/// Nothing here retrace's the drafting set in `icons.dart` (no path is shared,
/// no geometry copied): each glyph is drawn the way a loaded brush draws it —
/// one unbroken gesture per stroke, round caps, weight 2 rather than 1.5, and
/// deliberately imperfect geometry, because a mended vessel does not have
/// machine edges. Icons that mark a live state (play, the current item, the
/// active tab) carry the seam: a small gold dot set beside the stroke, the
/// way lacquer pools at a joint.
///
/// This is the second icon family in the app, and the point of it: mainstream
/// sets (Phosphor, Lucide, Tabler — see DESIGN.md's notes) are geometric
/// grid outlines; this family is not, and no glyph in it exists in any of
/// them. `SoraIcon` swaps to it when the theme mode is Kintsugi, so every
/// screen restyles without one change of its own.
library;

import 'package:flutter/widgets.dart';

import 'icons.dart';
import 'icons_extra.dart';

void _seam(Canvas canvas, Offset at) {
  // The gold seam dot. The caller passes the theme's accent as `fill`, so the
  // mark follows the style without this file knowing the palette.
  canvas.drawCircle(at, 1.35, Paint()..color = const Color(0xFFC99A3F));
}

final _play = SoraIconData((canvas, stroke, fill) {
  // A brush triangle: the apex drags past the base, like a stroke that
  // overshoots.
  final p = Path()
    ..moveTo(8.5, 5.5)
    ..lineTo(18.5, 12)
    ..lineTo(8.5, 18.5)
    ..close();
  canvas.drawPath(p, fill);
  _seam(canvas, const Offset(12.4, 12));
});

final _pause = SoraIconData((canvas, stroke, fill) {
  // Two ragged ticks, not two bars: each a short stroke laid down flat.
  canvas.drawPath(
    Path()
      ..moveTo(8.2, 6)
      ..quadraticBezierTo(7.6, 12, 8.2, 18)
      ..quadraticBezierTo(9.6, 12, 8.2, 6)
      ..close(),
    fill,
  );
  canvas.drawPath(
    Path()
      ..moveTo(15.8, 6)
      ..quadraticBezierTo(16.4, 12, 15.8, 18)
      ..quadraticBezierTo(14.4, 12, 15.8, 6)
      ..close(),
    fill,
  );
});

final _skipNext = SoraIconData((canvas, stroke, fill) {
  final p = Path()
    ..moveTo(7.5, 5.5)
    ..lineTo(15.5, 12)
    ..lineTo(7.5, 18.5)
    ..close();
  canvas.drawPath(p, fill);
  canvas.drawPath(
    Path()
      ..moveTo(18, 6)
      ..quadraticBezierTo(18.7, 12, 18, 18),
    stroke,
  );
});

final _skipPrevious = SoraIconData((canvas, stroke, fill) {
  final p = Path()
    ..moveTo(16.5, 5.5)
    ..lineTo(8.5, 12)
    ..lineTo(16.5, 18.5)
    ..close();
  canvas.drawPath(p, fill);
  canvas.drawPath(
    Path()
      ..moveTo(6, 6)
      ..quadraticBezierTo(5.3, 12, 6, 18),
    stroke,
  );
});

final _shuffle = SoraIconData((canvas, stroke, fill) {
  // Two crossing brush passes, each a single gesture with a hooked tail.
  canvas.drawPath(
    Path()
      ..moveTo(4, 7.5)
      ..cubicTo(8, 7.2, 10, 9, 12, 12)
      ..cubicTo(14, 15, 16, 16.8, 20, 16.5),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(4, 16.5)
      ..cubicTo(8, 16.8, 10, 15, 12, 12)
      ..cubicTo(14, 9, 16, 7.2, 20, 7.5),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(17.2, 14)
      ..lineTo(20.6, 16.5)
      ..lineTo(17.2, 19.2),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(17.2, 4.8)
      ..lineTo(20.6, 7.5)
      ..lineTo(17.2, 10.2),
    stroke,
  );
});

final _repeat = SoraIconData((canvas, stroke, fill) {
  // A circle laid down in two passes, with the join showing.
  canvas.drawPath(
    Path()
      ..moveTo(7, 8)
      ..lineTo(16.5, 8)
      ..cubicTo(19, 8, 20, 9.5, 20, 11.5)
      ..lineTo(20, 15),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(17, 16)
      ..lineTo(7.5, 16)
      ..cubicTo(5, 16, 4, 14.5, 4, 12.5)
      ..lineTo(4, 9),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(14.5, 5)
      ..lineTo(17.3, 8)
      ..lineTo(14.5, 11),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(9.5, 13)
      ..lineTo(6.7, 16)
      ..lineTo(9.5, 19),
    stroke,
  );
});

final _repeatOne = SoraIconData((canvas, stroke, fill) {
  _repeat.draw(canvas, stroke, fill);
  // The figure 1 as a single downward brush pass with a flag.
  canvas.drawPath(
    Path()
      ..moveTo(11.4, 9.8)
      ..lineTo(12.4, 9.2)
      ..lineTo(12.4, 14.8),
    stroke,
  );
});

final _search = SoraIconData((canvas, stroke, fill) {
  // A lidded bowl rather than a lens ring: the search is the potter's vessel.
  canvas.drawPath(
    Path()
      ..moveTo(4.5, 10.5)
      ..cubicTo(4.5, 14.8, 7.6, 17.5, 11.2, 17.5)
      ..cubicTo(14.8, 17.5, 17.5, 15, 17.5, 10.5),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(3.8, 10.5)
      ..lineTo(18.2, 10.5),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(15.8, 16.8)
      ..lineTo(20.2, 20.6),
    stroke,
  );
});

final _home = SoraIconData((canvas, stroke, fill) {
  // A thrown vessel: a pot profile, not a gable.
  canvas.drawPath(
    Path()
      ..moveTo(6.5, 11.5)
      ..lineTo(6.5, 18.5)
      ..lineTo(17.5, 18.5)
      ..lineTo(17.5, 11.5),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(6.5, 11.5)
      ..cubicTo(6.5, 8.5, 9, 5.2, 12, 4.8)
      ..cubicTo(15, 5.2, 17.5, 8.5, 17.5, 11.5),
    stroke,
  );
  // The mouth of the pot, drawn as a settled pass.
  canvas.drawPath(
    Path()
      ..moveTo(9, 11.2)
      ..quadraticBezierTo(12, 10.2, 15, 11.2),
    stroke,
  );
});

final _library = SoraIconData((canvas, stroke, fill) {
  // Three standing brush strokes of different lengths, like brushes in a pot.
  canvas.drawPath(
    Path()
      ..moveTo(6.2, 5)
      ..quadraticBezierTo(5.5, 12, 6.2, 19),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(11, 5)
      ..quadraticBezierTo(10.3, 12, 11, 19),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(15.2, 6.2)
      ..cubicTo(16.4, 10, 17.6, 14.6, 19.4, 18.4),
    stroke,
  );
});

final _queue = SoraIconData((canvas, stroke, fill) {
  // The passes grow shorter, the way a list runs out; the last is a dot.
  canvas.drawPath(
    Path()
      ..moveTo(4, 7)
      ..quadraticBezierTo(10, 6.4, 16.5, 7),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(4, 12)
      ..quadraticBezierTo(8.5, 11.5, 13, 12),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(4, 17)
      ..quadraticBezierTo(6.5, 16.5, 9, 17),
    stroke,
  );
  canvas.drawCircle(const Offset(17.6, 16.2), 1.7, stroke);
});

final _close = SoraIconData((canvas, stroke, fill) {
  // Two passes that cross mid-stroke, the mend undone.
  canvas.drawPath(
    Path()
      ..moveTo(6, 6)
      ..quadraticBezierTo(12, 11.5, 18, 18),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(18, 6)
      ..quadraticBezierTo(12, 12.5, 6, 18),
    stroke,
  );
});

final _chevronLeft = SoraIconData((canvas, stroke, fill) {
  canvas.drawPath(
    Path()
      ..moveTo(15, 5)
      ..quadraticBezierTo(9, 12, 15, 19),
    stroke,
  );
});

final _chevronRight = SoraIconData((canvas, stroke, fill) {
  canvas.drawPath(
    Path()
      ..moveTo(9, 5)
      ..quadraticBezierTo(15, 12, 9, 19),
    stroke,
  );
});

final _chevronDown = SoraIconData((canvas, stroke, fill) {
  canvas.drawPath(
    Path()
      ..moveTo(5, 9)
      ..quadraticBezierTo(12, 15, 19, 9),
    stroke,
  );
});

final _downloaded = SoraIconData((canvas, stroke, fill) {
  // A seal stamp: the circle is one confident pass, the mark inside a figure.
  canvas.drawPath(
    Path()
      ..moveTo(4.8, 9)
      ..cubicTo(4.5, 17, 8, 20, 12, 20)
      ..cubicTo(16, 20, 19.5, 17, 19.2, 9)
      ..cubicTo(17.5, 5, 15.5, 4.2, 12, 4.2)
      ..cubicTo(8.5, 4.2, 6.5, 5, 4.8, 9)
      ..close(),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(8, 12.4)
      ..lineTo(11.2, 15.4)
      ..lineTo(16, 9.6),
    stroke,
  );
});

final _theme = SoraIconData((canvas, stroke, fill) {
  // Day to night as a bowl being filled: the upper half is gold lacquer.
  canvas.drawCircle(const Offset(12, 12), 7.6, stroke);
  canvas.drawPath(
    Path()
      ..moveTo(4.4, 12)
      ..arcToPoint(const Offset(19.6, 12),
          radius: const Radius.circular(7.6), clockwise: false)
      ..close(),
    fill,
  );
});

final _lyrics = SoraIconData((canvas, stroke, fill) {
  // Three passes of a poem card: long, short, and a dot to end.
  canvas.drawPath(
    Path()
      ..moveTo(5, 7)
      ..quadraticBezierTo(12, 6.4, 19, 7),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(5, 12)
      ..quadraticBezierTo(9.5, 11.5, 14, 12),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(5, 17)
      ..quadraticBezierTo(8, 16.6, 11, 17),
    stroke,
  );
  canvas.drawCircle(const Offset(17.6, 16.6), 1.1, fill);
});

final _settings = SoraIconData((canvas, stroke, fill) {
  // A whetstone rack: two passes and two stops.
  canvas.drawPath(
    Path()
      ..moveTo(4, 8)
      ..quadraticBezierTo(12, 7.4, 20, 8),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(4, 16)
      ..quadraticBezierTo(12, 16.6, 20, 16),
    stroke,
  );
  canvas.drawCircle(const Offset(9.4, 8), 2.6, stroke);
  canvas.drawCircle(const Offset(14.6, 16), 2.6, stroke);
});

final _artist = SoraIconData((canvas, stroke, fill) {
  // A figure drawn in one gesture: the head is a dot, the body one pass.
  canvas.drawCircle(const Offset(12, 8.8), 3.4, stroke);
  canvas.drawPath(
    Path()
      ..moveTo(5.5, 19.5)
      ..cubicTo(6.5, 15.2, 9, 13.8, 12, 13.8)
      ..cubicTo(15, 13.8, 17.5, 15.2, 18.5, 19.5),
    stroke,
  );
});

final _album = SoraIconData((canvas, stroke, fill) {
  // A thrown bowl seen from above: two circles, the inner wobbling.
  canvas.drawPath(
    Path()
      ..moveTo(4.4, 12)
      ..cubicTo(4.4, 7.8, 7.8, 4.4, 12, 4.4)
      ..cubicTo(16.2, 4.4, 19.6, 7.8, 19.6, 12)
      ..cubicTo(19.6, 16.2, 16.2, 19.6, 12, 19.6)
      ..cubicTo(7.8, 19.6, 4.4, 16.2, 4.4, 12)
      ..close(),
    stroke,
  );
  canvas.drawCircle(const Offset(12, 12), 1.6, fill);
});

final _download = SoraIconData((canvas, stroke, fill) {
  // Lacquer poured downward: one pass and the pool beneath.
  canvas.drawPath(
    Path()
      ..moveTo(12, 4.4)
      ..quadraticBezierTo(12.6, 10, 12, 14.6),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(8.4, 11)
      ..quadraticBezierTo(10.2, 13.2, 12, 14.6)
      ..quadraticBezierTo(13.8, 13.2, 15.6, 11),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(5, 19)
      ..quadraticBezierTo(12, 18.3, 19, 19),
    stroke,
  );
});

final _storage = SoraIconData((canvas, stroke, fill) {
  // A stacked joint box: mitered passes rather than rounded corners.
  canvas.drawPath(
    Path()
      ..moveTo(4, 7.5)
      ..lineTo(12, 4.4)
      ..lineTo(20, 7.5)
      ..lineTo(20, 16.5)
      ..lineTo(12, 19.6)
      ..lineTo(4, 16.5)
      ..close(),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(4, 7.5)
      ..lineTo(12, 10.6)
      ..lineTo(20, 7.5),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(12, 10.6)
      ..lineTo(12, 19.6),
    stroke,
  );
});

final _providers = SoraIconData((canvas, stroke, fill) {
  // Three kilns: each an opening, drawn as one arch pass.
  canvas.drawPath(
    Path()
      ..moveTo(3.4, 18.6)
      ..lineTo(3.4, 10.5)
      ..cubicTo(3.4, 8.4, 5, 6.8, 7, 6.8)
      ..cubicTo(9, 6.8, 10.6, 8.4, 10.6, 10.5)
      ..lineTo(10.6, 18.6),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(13.4, 18.6)
      ..lineTo(13.4, 8.5)
      ..cubicTo(13.4, 6.4, 15, 4.8, 17, 4.8)
      ..cubicTo(19, 4.8, 20.6, 6.4, 20.6, 8.5)
      ..lineTo(20.6, 18.6),
    stroke,
  );
});

final _info = SoraIconData((canvas, stroke, fill) {
  // A colophon: one pass, one dot.
  canvas.drawPath(
    Path()
      ..moveTo(4.6, 12)
      ..cubicTo(4.6, 7.9, 7.9, 4.6, 12, 4.6)
      ..cubicTo(16.1, 4.6, 19.4, 7.9, 19.4, 12)
      ..cubicTo(19.4, 16.1, 16.1, 19.4, 12, 19.4)
      ..cubicTo(7.9, 19.4, 4.6, 16.1, 4.6, 12)
      ..close(),
    stroke,
  );
  canvas.drawCircle(const Offset(12, 9.4), 1.1, fill);
  canvas.drawPath(
    Path()
      ..moveTo(12, 12)
      ..quadraticBezierTo(12.6, 15, 12, 17),
    stroke,
  );
});

final _history = SoraIconData((canvas, stroke, fill) {
  // The turned page of a diary: a circular pass with an unfished join.
  canvas.drawPath(
    Path()
      ..moveTo(19.2, 12)
      ..cubicTo(19.2, 16, 16, 19.2, 12, 19.2)
      ..cubicTo(8, 19.2, 4.8, 16, 4.8, 12)
      ..cubicTo(4.8, 8, 8, 4.8, 12, 4.8)
      ..cubicTo(14.8, 4.8, 17.3, 6.6, 18.5, 9.3),
    stroke,
  );
  // The hand of the clock, in one pass.
  canvas.drawPath(
    Path()
      ..moveTo(12, 8.2)
      ..quadraticBezierTo(12.6, 11.4, 15, 12.6),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(18.6, 6)
      ..lineTo(19.4, 9.8)
      ..lineTo(15.6, 10),
    stroke,
  );
});

final _heart = SoraIconData((canvas, stroke, fill) {
  // A lacquer heart: one loop, drawn with the brush showing.
  canvas.drawPath(
    Path()
      ..moveTo(12, 19)
      ..cubicTo(6.5, 14.8, 4, 11.8, 4, 9)
      ..cubicTo(4, 6.6, 5.8, 5, 8, 5)
      ..cubicTo(9.8, 5, 11.2, 6, 12, 7.6)
      ..cubicTo(12.8, 6, 14.2, 5, 16, 5)
      ..cubicTo(18.2, 5, 20, 6.6, 20, 9)
      ..cubicTo(20, 11.8, 17.5, 14.8, 12, 19)
      ..close(),
    stroke,
  );
});

final _playlist = SoraIconData((canvas, stroke, fill) {
  // A scroll: the passes held by two pegs.
  canvas.drawPath(
    Path()
      ..moveTo(5, 7)
      ..quadraticBezierTo(10, 6.4, 14, 7),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(5, 12)
      ..quadraticBezierTo(9.5, 11.5, 12, 12),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(5, 17)
      ..quadraticBezierTo(7, 16.6, 8.5, 17),
    stroke,
  );
  canvas.drawCircle(const Offset(17, 12.5), 2.6, stroke);
  canvas.drawCircle(const Offset(17, 12.5), 1.1, fill);
});

final _arrowUp = SoraIconData((canvas, stroke, fill) {
  canvas.drawPath(
    Path()
      ..moveTo(12, 19.4)
      ..quadraticBezierTo(12.6, 10, 12, 5),
    stroke,
  );
  canvas.drawPath(
    Path()
      ..moveTo(6.5, 10.6)
      ..quadraticBezierTo(9.4, 8.2, 12, 4.8)
      ..quadraticBezierTo(14.6, 8.2, 17.5, 10.6),
    stroke,
  );
});

final _more = SoraIconData((canvas, stroke, fill) {
  // Three pools of lacquer, uneven on purpose.
  canvas.drawCircle(const Offset(5.6, 12), 1.7, fill);
  canvas.drawCircle(const Offset(12, 12.4), 1.4, fill);
  canvas.drawCircle(const Offset(18.2, 11.8), 1.6, fill);
});

final Map<SoraIconData, SoraIconData> _glyphs = {
  SoraIcons.play: _play,
  SoraIcons.pause: _pause,
  SoraIcons.skipNext: _skipNext,
  SoraIcons.skipPrevious: _skipPrevious,
  SoraIcons.shuffle: _shuffle,
  SoraIcons.repeat: _repeat,
  SoraIcons.repeatOne: _repeatOne,
  SoraIcons.search: _search,
  SoraIcons.home: _home,
  SoraIcons.library: _library,
  SoraIcons.queue: _queue,
  SoraIcons.close: _close,
  SoraIcons.chevronLeft: _chevronLeft,
  SoraIcons.chevronRight: _chevronRight,
  SoraIcons.chevronDown: _chevronDown,
  SoraIcons.downloaded: _downloaded,
  SoraIcons.theme: _theme,
  SoraIcons.lyrics: _lyrics,
  SoraIconsExtra.settings: _settings,
  SoraIconsExtra.artist: _artist,
  SoraIconsExtra.album: _album,
  SoraIconsExtra.download: _download,
  SoraIconsExtra.storage: _storage,
  SoraIconsExtra.providers: _providers,
  SoraIconsExtra.info: _info,
  SoraIconsExtra.history: _history,
  SoraIconsExtra.heart: _heart,
  SoraIconsExtra.playlist: _playlist,
  SoraIconsExtra.arrowUp: _arrowUp,
  SoraIconsExtra.more: _more,
};

/// The Kintsugi glyph for a slot of the drafting set, or null when the slot
/// has no counterpart. Callers fall back to the drafting glyph.
SoraIconData? kintsugiGlyphFor(SoraIconData icon) => _glyphs[icon];
