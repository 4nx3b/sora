/// An artist page: their releases and the tracks of theirs in the catalogue.
///
/// A pushed route rather than a sheet, because it is a place you browse from
/// rather than a thing you glance at. The key art is drawn, as everywhere else.
library;

import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../bridge/models.dart';
import '../data/sample_catalogue.dart' as catalogue;
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/innertube.dart' as innertube;
import '../net/integrations.dart' show WikipediaBio;
import '../net/provider_client.dart';
import '../state/player_state.dart';
import '../ui/controls.dart';
import '../ui/key_art.dart';
import '../ui/poster.dart';
import '../ui/track_row.dart';
import 'detail_sheet.dart';

/// Push the artist page for [name], by their channel id when the caller
/// knows it (the similar-artist tiles carry one, so they skip the search).
Future<void> showArtist(
  BuildContext context,
  String name,
  PlayerController player, {
  String? browseId,
}) {
  final theme = SoraTheme.of(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: theme.motion(Motion.swap),
      reverseTransitionDuration: theme.motion(Motion.d3),
      pageBuilder: (context, _, __) => ArtistScreen(
        name: name,
        player: player,
        browseId: browseId,
      ),
      transitionsBuilder: (context, animation, _, child) {
        if (SoraTheme.of(context).reducedMotion) return child;
        final curved = CurvedAnimation(parent: animation, curve: Motion.ease);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0.04, 0), end: Offset.zero)
                .animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

class ArtistScreen extends StatefulWidget {
  const ArtistScreen({
    super.key,
    required this.name,
    required this.player,
    this.browseId,
  });

  final String name;
  final PlayerController player;

  /// The artist's channel id, when the caller knows it: the browse goes
  /// straight there instead of resolving through a search.
  final String? browseId;

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  /// The artist's Wikipedia summary (FEATURES.md, "Wikipedia artist bio"),
  /// fetched once when the page opens; empty until then or when there is
  /// no page.
  String? _bio;

  /// The artist's InnerTube page (FEATURES.md, "Artist songs / albums /
  /// similar subpages"): their real top songs, releases and similar artists,
  /// merged into the catalogue page below. Null when unreachable — the
  /// catalogue-only page stays.
  innertube.ArtistPage? _remote;
  late final ProviderClient _client = ProviderClient();

  @override
  void initState() {
    super.initState();
    _loadBio();
    _loadRemote();
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _loadBio() async {
    final bio = await const WikipediaBio().artist(widget.name);
    if (mounted && bio != null) {
      setState(() => _bio = bio);
    }
  }

  Future<void> _loadRemote() async {
    final page = await _client.artistPage(
      widget.name,
      browseId: widget.browseId,
    );
    if (mounted && page != null) {
      setState(() => _remote = page);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.name;
    final player = widget.player;
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    final remote = _remote;
    final tracks = <Track>[
      if (catalogue.featured.artist == name) catalogue.featured,
      ...catalogue.recentlyPlayed.where((t) => t.artist == name),
      // The artist's real top songs off InnerTube, playable as they are.
      ...?remote?.songs,
    ];
    final releases = <Album>[
      ...catalogue.albums.where((a) => a.artist == name),
      // Their albums and singles off the carousels, tappable into their own
      // pages (the detail sheet fetches a remote album's tracks itself).
      ...?remote?.albums,
      ...?remote?.singles,
    ];

    return Container(
      color: c.surface,
      child: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          PageHeader(title: name),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: KeyArt(
                        seed: catalogue.artSeed(name),
                        title: name,
                        aspectRatio: 1,
                        borderRadius: Radii.lgAll,
                      ),
                    ),
                    const SizedBox(width: Space.x5),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${releases.length} release'
                            '${releases.length == 1 ? '' : 's'} · '
                            '${tracks.length} track'
                            '${tracks.length == 1 ? '' : 's'}'
                            '${remote == null ? ' here' : ''}',
                            style: theme.type.sm.copyWith(color: c.text3),
                          ),
                          const SizedBox(height: Space.x3),
                          if (tracks.isNotEmpty)
                            PressButton(
                              primary: true,
                              semanticLabel: 'Play $name',
                              onPressed: () async {
                                await player.load(tracks);
                                await player.togglePlay();
                              },
                              child: Text(
                                'Play',
                                style: theme.type.md.copyWith(
                                  color: const Color(0xFF14130F),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                // The artist's bio, from Wikipedia's REST summary
                // (FEATURES.md, "Wikipedia artist bio").
                if (_bio != null) ...[
                  const SizedBox(height: Space.x7),
                  Text(
                    _bio!,
                    style: theme.type.md.copyWith(color: c.text2),
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (releases.isNotEmpty) ...[
                  const SizedBox(height: Space.x9),
                  Text(
                    'RELEASES',
                    style: theme.type.kicker.copyWith(color: c.text3),
                  ),
                  const SizedBox(height: Space.x4),
                  // Natural height: a fixed shelf height clipped the cards.
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < releases.length; i++) ...[
                          if (i > 0) const SizedBox(width: Space.x4),
                          SizedBox(
                            width: 150,
                            child: PosterCard.album(
                              releases[i],
                              onTap: () => showAlbumDetail(context, releases[i], player),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (tracks.isNotEmpty) ...[
                  const SizedBox(height: Space.x9),
                  Text(
                    remote == null ? 'TRACKS' : 'SONGS',
                    style: theme.type.kicker.copyWith(color: c.text3),
                  ),
                  const SizedBox(height: Space.x4),
                  for (var i = 0; i < tracks.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.x4),
                      child: TrackRow(
                        track: tracks[i],
                        index: i + 1,
                        showNumber: true,
                        onPlay: () => player.load(tracks, startIndex: i),
                        onOpen: () =>
                            showTrackDetail(context, tracks[i], player),
                      ),
                    ),
                ],
                // Similar artists, straight off the page's own carousel:
                // each tile opens that artist's page by their channel id,
                // which skips the resolving search.
                if (remote != null && remote.similar.isNotEmpty) ...[
                  const SizedBox(height: Space.x9),
                  Text(
                    'SIMILAR ARTISTS',
                    style: theme.type.kicker.copyWith(color: c.text3),
                  ),
                  const SizedBox(height: Space.x4),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < remote.similar.length; i++) ...[
                          if (i > 0) const SizedBox(width: Space.x4),
                          SizedBox(
                            width: 150,
                            child: PosterCard(
                              title: remote.similar[i].name,
                              subtitle: 'Artist',
                              fact: remote.similar[i].subscribers,
                              seed:
                                  catalogue.artSeed(remote.similar[i].browseId),
                              onTap: () => showArtist(
                                context,
                                remote.similar[i].name,
                                player,
                                browseId: remote.similar[i].browseId,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
