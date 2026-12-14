/// Icons added for the settings, queue and detail pages.
///
/// Same construction as `icons.dart`: one 24px grid, stroke weight matched to
/// the adjacent text, drawn with the canvas rather than a font so there is no
/// icon package and no emoji.
library;

import 'package:flutter/widgets.dart';

import 'icons.dart';

abstract final class SoraIconsExtra {
  /// Settings: a slider rack, not a cog — it matches the drafting language.
  static final settings = SoraIconData((canvas, stroke, fill) {
    canvas.drawLine(const Offset(4, 8), const Offset(20, 8), stroke);
    canvas.drawLine(const Offset(4, 16), const Offset(20, 16), stroke);
    canvas.drawCircle(const Offset(9, 8), 2.6, stroke);
    canvas.drawCircle(const Offset(15, 16), 2.6, stroke);
  });

  static final artist = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(12, 9), 3.8, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(5.5, 19.5)
        ..cubicTo(6.5, 15.4, 9, 14, 12, 14)
        ..cubicTo(15, 14, 17.5, 15.4, 18.5, 19.5),
      stroke,
    );
  });

  static final album = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(12, 12), 7.6, stroke);
    canvas.drawCircle(const Offset(12, 12), 1.8, stroke);
  });

  static final download = SoraIconData((canvas, stroke, fill) {
    canvas.drawLine(const Offset(12, 4.5), const Offset(12, 14.5), stroke);
    canvas.drawPath(
      Path()
        ..moveTo(8, 10.8)
        ..lineTo(12, 14.8)
        ..lineTo(16, 10.8),
      stroke,
    );
    canvas.drawLine(const Offset(5, 19), const Offset(19, 19), stroke);
  });

  static final storage = SoraIconData((canvas, stroke, fill) {
    canvas.drawRRect(
      RRect.fromLTRBR(4, 5, 20, 11, const Radius.circular(2)),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(4, 13, 20, 19, const Radius.circular(2)),
      stroke,
    );
    canvas.drawLine(const Offset(7.5, 8), const Offset(7.6, 8), stroke);
    canvas.drawLine(const Offset(7.5, 16), const Offset(7.6, 16), stroke);
  });

  static final providers = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(7, 7), 2.8, stroke);
    canvas.drawCircle(const Offset(17, 7), 2.8, stroke);
    canvas.drawCircle(const Offset(12, 17), 2.8, stroke);
    canvas.drawLine(const Offset(8.8, 8.8), const Offset(11, 14.4), stroke);
    canvas.drawLine(const Offset(15.2, 8.8), const Offset(13, 14.4), stroke);
  });

  static final info = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(12, 12), 7.5, stroke);
    canvas.drawLine(const Offset(12, 11), const Offset(12, 16), stroke);
    canvas.drawCircle(const Offset(12, 8.2), 0.6, fill);
  });

  static final history = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(12, 12), 7.5, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(12, 7.5)
        ..lineTo(12, 12)
        ..lineTo(15.4, 14),
      stroke,
    );
  });

  static final heart = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(12, 18.6)
        ..cubicTo(4.8, 13.8, 4, 10.6, 5.9, 8.2)
        ..cubicTo(7.8, 5.9, 11, 6.4, 12, 8.9)
        ..cubicTo(13, 6.4, 16.2, 5.9, 18.1, 8.2)
        ..cubicTo(20, 10.6, 19.2, 13.8, 12, 18.6)
        ..close(),
      stroke,
    );
  });

  static final playlist = SoraIconData((canvas, stroke, fill) {
    canvas.drawLine(const Offset(4, 7), const Offset(15, 7), stroke);
    canvas.drawLine(const Offset(4, 12), const Offset(15, 12), stroke);
    canvas.drawLine(const Offset(4, 17), const Offset(10, 17), stroke);
    canvas.drawLine(const Offset(19, 5), const Offset(19, 15), stroke);
    canvas.drawCircle(const Offset(17, 15.6), 2.2, stroke);
  });

  /// Reorder-up, the mirror of `SoraIcons.chevronDown`.
  static final arrowUp = SoraIconData((canvas, stroke, fill) {
    canvas.drawPath(
      Path()
        ..moveTo(7, 14)
        ..lineTo(12, 9)
        ..lineTo(17, 14),
      stroke,
    );
  });

  /// A dot grid, for the "open actions" affordance on a row.
  static final more = SoraIconData((canvas, stroke, fill) {
    canvas.drawCircle(const Offset(12, 6), 1.4, fill);
    canvas.drawCircle(const Offset(12, 12), 1.4, fill);
    canvas.drawCircle(const Offset(12, 18), 1.4, fill);
  });
}
