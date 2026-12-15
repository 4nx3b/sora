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
import '../net/innertube.dart' show ExploreChip, FeedSection;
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

  /// The Explore chips (FEATURES.md, "Explore / Browse / genre pages"),
  /// fetched beside the feed; the row under the header.
  List<ExploreChip> _chips = const [];

  /// The edit-layout sheet's open state (FEATURES.md, "Edit home layout").
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoFeed) {
      _load();
    }
  }

  Future<void> _load() async {
    final sections = await _feedClient.homeFeed();
    final chips = await _feedClient.exploreChips();
    if (!mounted) return;
    setState(() {
      if (sections != null && sections.isNotEmpty) {
        _feed = sections;
      }
      if (chips.isNotEmpty) {
        _chips = chips.take(10).toList(growable: false);
      }
    });
  }

  /// One Explore chip tapped: its shelf loads into the queue
  /// (FEATURES.md, "Explore / Browse / genre pages").
  Future<void> _openChip(ExploreChip chip) async {
    final tracks = await _feedClient.exploreShelf(chip);
    if (!mounted || tracks == null || tracks.isEmpty) return;
    await widget.player.load(tracks, startIndex: 0);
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
                    label: widget.settings.dark
                        ? 'Switch to the light theme'
                        : 'Switch to the dark theme',
                    onPressed: widget.settings.toggleTheme,
                  ),
                  const SizedBox(width: Space.x2),
                  _IconControl(
                    icon: SoraIcons.queue,
                    label: _editing
                        ? 'Done editing the home layout'
                        : 'Edit the home layout',
                    onPressed: () => setState(() => _editing = !_editing),
                  ),
                ],
              ),
            ),
          ),
        ),
        // The Explore row: moods and genres as chips, each loading its own
        // shelf (FEATURES.md, "Explore / Browse / genre pages").
        if (_chips.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x5, gutter, 0),
              child: SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _chips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: Space.x2),
                  itemBuilder: (context, i) => _Chip(
                    chip: _chips[i],
                    onTap: () => _openChip(_chips[i]),
                  ),
                ),
              ),
            ),
          ),
        // The edit-layout row: which shelves stay on the home screen
        // (FEATURES.md, "Edit home layout").
        if (_editing)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, 0),
              child: _LayoutEditor(
                settings: widget.settings,
                feed: _feed,
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gutter, Space.x7, gutter, 0),
            child: _Featured(player: widget.player),
          ),
        ),
        if (!_hidden('Back in rotation'))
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
        if (!_hidden('Albums in full'))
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
        if (!_hidden('Stories'))
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: Space.x10),
              child: StoryStrip(),
            ),
          ),
        // YouTube Music's own shelves, after the local ones: the same card
        // language, the same detail sheet, playable exactly the same way.
        for (final section in _feed)
          if (!_hidden(section.title))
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

  /// Whether the layout editor has hidden a shelf.
  bool _hidden(String title) => widget.settings.hiddenShelves.contains(title);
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

/// One Explore chip, as a pill.
class _Chip extends StatelessWidget {
  const _Chip({required this.chip, required this.onTap});

  final ExploreChip chip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: 'Browse ${chip.title}',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.x3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: Radii.smAll,
            border: Border.all(color: c.border),
          ),
          child: Text(chip.title, style: theme.type.sm),
        ),
      ),
    );
  }
}

/// The edit-layout row: every shelf on the home screen, each with its own
/// show/hide switch, written to the hidden-shelves setting.
class _LayoutEditor extends StatelessWidget {
  const _LayoutEditor({required this.settings, required this.feed});

  final SettingsController settings;
  final List<FeedSection> feed;

  static const _localShelves = ['Back in rotation', 'Albums in full', 'Stories'];

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final titles = [..._localShelves, for (final section in feed) section.title];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'HOME LAYOUT',
          style: theme.type.kicker.copyWith(color: theme.colors.text3),
        ),
        const SizedBox(height: Space.x3),
        for (final title in titles)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.x1),
            child: Row(
              children: [
                Expanded(child: Text(title, style: theme.type.md)),
                _HideSwitch(
                  value: !settings.hiddenShelves.contains(title),
                  onChanged: (shown) {
                    final hidden = {...settings.hiddenShelves};
                    shown ? hidden.remove(title) : hidden.add(title);
                    settings.setHiddenShelves(hidden.toList(growable: false));
                  },
                  label: 'Show $title',
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A small switch with its own look (the settings screen's is heavier than
/// this row needs).
class _HideSwitch extends StatelessWidget {
  const _HideSwitch({required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: label,
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: Container(
          width: 40,
          height: 22,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? c.accent : c.surfaceSunk,
            borderRadius: Radii.smAll,
          ),
          child: Align(
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: value ? c.surface : c.text3,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
