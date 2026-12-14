/// Home: one featured title, then shelves.
///
/// The featured slot is the single bold thing on the screen — large key art,
/// the display face, a hook and one action. Everything below it stays quiet.
library;

import 'package:flutter/widgets.dart';

import '../bridge/models.dart';
import '../data/sample_catalogue.dart' as catalogue;
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/player_state.dart';
import '../ui/icons.dart';
import '../ui/key_art.dart';
import '../ui/poster.dart';
import '../ui/story_strip.dart';
import 'detail_sheet.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.player,
    required this.onToggleTheme,
    required this.mode,
  });

  final PlayerController player;
  final VoidCallback onToggleTheme;
  final ThemeMode mode;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final width = MediaQuery.sizeOf(context).width;
    final gutter = Space.gutter(width);

    return CustomScrollView(
      // Nav + player pill clear the bottom of the list.
      slivers: [
        SliverToBoxAdapter(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Sora',
                      style: theme.type.title.copyWith(letterSpacing: -0.5),
                    ),
                  ),
                  _IconControl(
                    icon: SoraIcons.theme,
                    label: mode == ThemeMode.light
                        ? 'Switch to the night theme'
                        : 'Switch to the light theme',
                    onPressed: onToggleTheme,
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, Space.x7, gutter, 0),
            child: _Featured(player: player),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: Space.x10),
            child: Shelf(
              kicker: 'Lately',
              title: 'Back in rotation',
              children: [
                for (final track in catalogue.recentlyPlayed)
                  PosterCard.track(
                    track,
                    onTap: () => showTrackDetail(context, track, player),
                  ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: Space.x10),
            child: Shelf(
              kicker: 'Releases',
              title: 'Albums in full',
              children: [
                for (final album in catalogue.albums)
                  PosterCard.album(
                    album,
                    onTap: () => showAlbumDetail(context, album, player),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.only(top: Space.x10),
            child: StoryStrip(),
          ),
        ),
        // Room for the pill, the nav bar and the home indicator.
        const SliverToBoxAdapter(child: SizedBox(height: 180)),
      ],
    );
  }
}

class _Featured extends StatelessWidget {
  const _Featured({required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final track = catalogue.featured;

    final art = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: KeyArt(
        seed: catalogue.artSeed(track.id),
        title: track.title,
      ),
    );

    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'FEATURED RELEASE',
          style: theme.type.kicker.copyWith(color: c.text3),
        ),
        const SizedBox(height: Space.x4),
        // The one kinetic headline on the screen.
        KineticHeadline(text: track.title, style: theme.type.display),
        const SizedBox(height: Space.x3),
        Text(
          '${track.artist} · ${track.album} · ${track.durationLabel}',
          style: theme.type.md.copyWith(color: c.text2),
        ),
        const SizedBox(height: Space.x4),
        Text(
          catalogue.featuredSynopsis,
          style: theme.type.lede.copyWith(color: c.text2),
        ),
        const SizedBox(height: Space.x6),
        Row(
          children: [
            PressButton(
              primary: true,
              semanticLabel: 'Play ${track.title}',
              onPressed: () async {
                await player.load(
                  [track, ...catalogue.recentlyPlayed],
                  startIndex: 0,
                );
                await player.togglePlay();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SoraIcon(
                    SoraIcons.play,
                    size: 16,
                    color: Color(0xFF14130F),
                  ),
                  const SizedBox(width: Space.x2),
                  Text(
                    'Play',
                    style: theme.type.md.copyWith(
                      color: const Color(0xFF14130F),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.x3),
            PressButton(
              semanticLabel: 'Add ${track.title} to the queue',
              onPressed: () => player.addToQueue(track),
              child: Text(
                'Add to queue',
                style: theme.type.md.copyWith(color: c.text),
              ),
            ),
          ],
        ),
      ],
    );

    if (wide) {
      return Rise(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            art,
            const SizedBox(width: Space.x8),
            Expanded(child: copy),
          ],
        ),
      );
    }
    return Rise(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: art),
          const SizedBox(height: Space.x7),
          copy,
        ],
      ),
    );
  }
}

class _IconControl extends StatelessWidget {
  const _IconControl({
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
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return GestureDetector(
              onTap: onPressed,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: Radii.pillAll,
                  border: Border.all(
                    color: focused ? c.focus : c.borderStrong,
                    width: focused ? 2 : 1,
                  ),
                ),
                child: Center(child: SoraIcon(icon, size: 18, color: c.text2)),
              ),
            );
          },
        ),
      ),
    );
  }
}
