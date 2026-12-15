/// Home: one featured title, then shelves.
///
/// The featured slot is the single bold thing on the screen — large key art,
/// the display face, a hook and one action. Everything below it stays quiet.
library;

import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../data/sample_catalogue.dart' as catalogue;
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/innertube.dart' show FeedSection;
import '../net/provider_client.dart';
import '../state/player_state.dart';
import '../state/settings_state.dart';
import '../ui/icons.dart';
import '../ui/key_art.dart';
import '../ui/poster.dart';
import '../ui/story_strip.dart';
import 'detail_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.player,
    required this.settings,
    this.autoFeed = false,
  });

  final PlayerController player;
  final SettingsController settings;

  /// Fetch YouTube Music's feed on open. The app turns it on; tests leave it
  /// off so no network call outlives a widget test.
  final bool autoFeed;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// The home screen keeps the sample shelves and adds YouTube Music's own feed
/// beneath them when it can be fetched: browse request, Dart parse, and the
/// sections rendered exactly as the local shelves are. Offline or failing,
/// nothing changes — the feed is additive, never a replacement.
class _HomeScreenState extends State<HomeScreen> {
  final ProviderClient _feedClient = ProviderClient();
  List<FeedSection> _feed = const [];

  @override
  void initState() {
    super.initState();
    if (widget.autoFeed) {
      _load();
    }
  }

  Future<void> _load() async {
    final sections = await _feedClient.homeFeed();
    if (!mounted) return;
    if (sections != null && sections.isNotEmpty) {
      setState(() => _feed = sections);
    }
  }

  @override
  void dispose() {
    _feedClient.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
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
                    label: widget.settings.mode == ThemeMode.night
                        ? 'Switch to the light theme'
                        : 'Switch to the night theme',
                    onPressed: widget.settings.toggleTheme,
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, Space.x7, gutter, 0),
            child: _Featured(player: widget.player),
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
                    onTap: () => showTrackDetail(context, track, widget.player),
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
                    onTap: () => showAlbumDetail(context, album, widget.player),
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
        // YouTube Music's own shelves, after the local ones: the same card
        // language, the same detail sheet, playable exactly the same way.
        for (final section in _feed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: Space.x10),
              child: Shelf(
                kicker: 'YouTube Music',
                title: section.title,
                children: [
                  for (final track in section.tracks)
                    PosterCard.track(
                      track,
                      onTap: () =>
                          showTrackDetail(context, track, widget.player),
                    ),
                ],
              ),
            ),
          ),
        // Room for the pill, the nav bar and the home indicator.
        const SliverToBoxAdapter(child: SizedBox(height: kBottomInset)),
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
    const track = catalogue.featured;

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
                  SoraIcon(
                    SoraIcons.play,
                    size: 16,
                    color: const Color(0xFF14130F),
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
            return Pressable(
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
