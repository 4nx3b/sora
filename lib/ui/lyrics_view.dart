/// Timed lyrics.
///
/// The active line comes from Rust's binary search, not a scan in Dart. Lines
/// are tappable to seek. A change of line scrolls with Mornye's soft spring and
/// the rows after it trail behind on Mornye's staggered spring
/// (lib/mornye/lyric_scroll_motion.dart). Under reduced motion the list still
/// moves to the active line, it just jumps instead of gliding.
library;

import 'package:flutter/widgets.dart';

import '../bridge/models.dart';
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../mornye/lyric_scroll_motion.dart';

class LyricsView extends StatefulWidget {
  const LyricsView({
    super.key,
    required this.lyrics,
    required this.positionMs,
    required this.onSeek,
  });

  final Lyrics lyrics;
  final int positionMs;
  final ValueChanged<int> onSeek;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();

  // One shared clock for every row's trailing spring, as Mornye does it.
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: LyricScrollMotion.duration,
    value: 1,
  );

  int? _lastActive;
  double _distance = 0;
  int _revision = 0;
  double _previousProgress = 1;

  static const _lineHeight = 44.0;

  @override
  void dispose() {
    _motion.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.lyrics.activeIndex(widget.positionMs);
    if (active != null && active != _lastActive) {
      _lastActive = active;
      _centre(active);
    }
  }

  void _centre(int index) {
    if (!_scroll.hasClients) return;
    final target = (index * _lineHeight -
            _scroll.position.viewportDimension / 2 +
            _lineHeight / 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (SoraTheme.of(context).reducedMotion) {
      _distance = 0;
      _scroll.jumpTo(target);
      return;
    }
    // Keep any unfinished displacement from the previous scroll, then start
    // the shared clock again for this one.
    _previousProgress = _motion.value;
    _revision++;
    _distance = target - _scroll.offset;
    _motion.forward(from: 0);
    _scroll.animateTo(
      target,
      duration: LyricScrollMotion.scrollDuration,
      curve: LyricScrollMotion.scrollCurve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    if (widget.lyrics.isEmpty) {
      return Center(
        child: Text(
          'No lyrics for this track',
          style: theme.type.md.copyWith(color: c.text3),
        ),
      );
    }

    final active = widget.lyrics.activeIndex(widget.positionMs);

    return ListView.builder(
      controller: _scroll,
      itemCount: widget.lyrics.lines.length,
      itemExtent: _lineHeight,
      padding: const EdgeInsets.symmetric(vertical: Space.x6),
      itemBuilder: (context, i) {
        final line = widget.lyrics.lines[i];
        final isActive = i == active;
        if (line.text.isEmpty) return const SizedBox(height: _lineHeight);
        return LyricScrollMotion(
          progress: _motion,
          distance: _distance,
          rowsAfterFocus: active == null ? 0 : i - active,
          enabled: !theme.reducedMotion,
          motionRevision: _revision,
          previousProgress: _previousProgress,
          child: Semantics(
            button: widget.lyrics.synced,
            selected: isActive,
            child: Pressable(
              onTap:
                  widget.lyrics.synced ? () => widget.onSeek(line.atMs) : null,
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnimatedDefaultTextStyle(
                  duration: theme.motion(Motion.d3),
                  curve: Motion.ease,
                  style: isActive
                      ? theme.type.title.copyWith(color: c.text)
                      : theme.type.lg.copyWith(color: c.text3),
                  child: Text(line.text, maxLines: 2),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
