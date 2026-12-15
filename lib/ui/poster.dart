/// A poster card and the horizontal shelf it lives in.
///
/// Each card is one link: title, artist and one fact. Secondary actions sit
/// outside the tap target. The shelf scrolls inside itself with snap and
/// labelled previous/next buttons, and leaves the last card partly visible.
library;

import 'package:flutter/widgets.dart';

import '../bridge/models.dart';
import '../data/sample_catalogue.dart';
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import 'icons.dart';
import 'key_art.dart';

const double _posterWidth = 148;

class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.fact,
    required this.seed,
    required this.onTap,
    this.downloaded = false,
  });

  factory PosterCard.track(Track track, {required VoidCallback onTap}) => PosterCard(
        title: track.title,
        subtitle: track.artist,
        fact: track.durationLabel,
        seed: artSeed(track.id),
        downloaded: track.downloaded,
        onTap: onTap,
      );

  factory PosterCard.album(Album album, {required VoidCallback onTap}) => PosterCard(
        title: album.title,
        subtitle: album.artist,
        // A remote album's count is unknown until its page is opened; its
        // year says more than a false zero.
        fact: album.trackCount > 0
            ? '${album.trackCount} tracks'
            : album.year != null
                ? '${album.year}'
                : 'Album',
        seed: artSeed(album.id),
        onTap: onTap,
      );

  final String title;
  final String subtitle;

  /// One fact only: a duration, a track count. Never invented ratings.
  final String fact;
  final int seed;
  final VoidCallback onTap;
  final bool downloaded;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return SizedBox(
      width: _posterWidth,
      child: Semantics(
        button: true,
        label: '$title, $subtitle, $fact',
        excludeSemantics: true,
        child: _Pressable(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              KeyArt(seed: seed, title: title),
              const SizedBox(height: Space.x3),
              Text(
                title,
                style: theme.type.md.copyWith(fontWeight: FontWeight.w500),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: Space.x1),
              Text(
                subtitle,
                style: theme.type.sm.copyWith(color: c.text3),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: Space.x1),
              Row(
                children: [
                  if (downloaded) ...[
                    SoraIcon(SoraIcons.downloaded, size: 12, color: c.ok),
                    const SizedBox(width: Space.x1),
                  ],
                  Text(fact, style: theme.type.mono.copyWith(color: c.text3)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Press feedback without a hover-lift: the card settles 1px and dims slightly.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    return FocusableActionDetector(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: Builder(
        builder: (context) => GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: widget.onTap,
          child: AnimatedOpacity(
            opacity: _down ? 0.78 : 1,
            duration: theme.motion(Motion.d1),
            curve: Motion.ease,
            child: AnimatedSlide(
              offset: _down ? const Offset(0, 0.006) : Offset.zero,
              duration: theme.motion(Motion.d1),
              curve: Motion.ease,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A titled row of posters. The row scrolls, never the page.
class Shelf extends StatefulWidget {
  const Shelf({
    super.key,
    required this.title,
    required this.children,
    this.kicker,
  });

  final String title;
  final String? kicker;
  final List<Widget> children;

  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _nudge(int direction) {
    if (!_scroll.hasClients) return;
    final theme = SoraTheme.of(context);
    // Two cards at a time, clamped to the extent.
    final target = (_scroll.offset + direction * (_posterWidth + Space.x4) * 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (theme.reducedMotion) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(target, duration: Motion.swap, curve: Motion.ease);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.kicker != null) ...[
                      Text(
                        widget.kicker!.toUpperCase(),
                        style: theme.type.kicker.copyWith(color: c.text3),
                      ),
                      const SizedBox(height: Space.x2),
                    ],
                    Text(widget.title, style: theme.type.title),
                  ],
                ),
              ),
              _ShelfButton(
                icon: SoraIcons.chevronLeft,
                label: 'Scroll ${widget.title} left',
                onPressed: () => _nudge(-1),
              ),
              const SizedBox(width: Space.x2),
              _ShelfButton(
                icon: SoraIcons.chevronRight,
                label: 'Scroll ${widget.title} right',
                onPressed: () => _nudge(1),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.x4),
        SizedBox(
          // Poster (2:3) + the three text lines below it.
          // Measured with the real styles and text scale, not guessed.
          height: _posterWidth / posterAspect + _captionHeight(context, theme),
          child: ListView.separated(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            // Snap to card starts; the trailing padding leaves the last card
            // partly visible so the row reads as continuing.
            padding: EdgeInsets.only(left: gutter, right: gutter * 2),
            itemCount: widget.children.length,
            cacheExtent: _posterWidth * 2,
            separatorBuilder: (_, __) => const SizedBox(width: Space.x4),
            itemBuilder: (context, i) => Rise.staggered(
              index: i.clamp(0, 6),
              child: widget.children[i],
            ),
          ),
        ),
      ],
    );
  }
}

/// Full height of a [PosterCard]: the 2:3 art plus its measured caption.
/// Grids and shelves use this instead of guessing a ratio or a fixed height.
double posterCardHeight(BuildContext context, {double width = _posterWidth}) =>
    width / posterAspect + _captionHeight(context, SoraTheme.of(context));

/// Tile width of a grid laid out like SliverGridDelegateWithMaxCrossAxisExtent,
/// so the grid can size its rows from the width each card is really given.
double gridTileWidth(double available, {required double maxExtent, required double spacing}) {
  final count = ((available + spacing) / (maxExtent + spacing)).ceil().clamp(1, 99);
  return (available - spacing * (count - 1)) / count;
}

/// Height of a poster's caption: title, subtitle and fact lines plus gaps.
double _captionHeight(BuildContext context, SoraTheme theme) {
  final scaler = MediaQuery.textScalerOf(context);
  double line(TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: 'Hg', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final h = p.height;
    p.dispose();
    return h;
  }

  return line(theme.type.md.copyWith(fontWeight: FontWeight.w500)) +
      line(theme.type.sm) +
      line(theme.type.mono) +
      Space.x3 +
      Space.x1 * 2 +
      // 1px press slide and rounding headroom.
      2;
}

class _ShelfButton extends StatelessWidget {
  const _ShelfButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final SoraIconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = SoraTheme.of(context).colors;
    return Semantics(
      button: true,
      label: label,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed();
              return null;
            },
          ),
        },
        child: Builder(
          builder: (context) => Pressable(
            onTap: onPressed,
            child: Container(
              // 44x44 touch target.
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: Radii.pillAll,
                border: Border.all(color: c.borderStrong),
              ),
              child: Center(child: SoraIcon(icon, size: 16, color: c.text2)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Columns for a card grid with a maximum tile width, matching
/// SliverGridDelegateWithMaxCrossAxisExtent.
int gridColumnCount(double available, {required double maxExtent, required double spacing}) =>
    ((available + spacing) / (maxExtent + spacing)).ceil().clamp(1, 99);
