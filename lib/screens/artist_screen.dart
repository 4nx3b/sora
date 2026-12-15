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
import '../net/integrations.dart' show WikipediaBio;
import '../state/player_state.dart';
import '../ui/controls.dart';
import '../ui/key_art.dart';
import '../ui/poster.dart';
import '../ui/track_row.dart';
import 'detail_sheet.dart';

/// Push the artist page for [name].
Future<void> showArtist(
  BuildContext context,
  String name,
  PlayerController player,
) {
  final theme = SoraTheme.of(context);
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: theme.motion(Motion.swap),
      reverseTransitionDuration: theme.motion(Motion.d3),
      pageBuilder: (context, _, __) =>
          ArtistScreen(name: name, player: player),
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
  const ArtistScreen({super.key, required this.name, required this.player});

  final String name;
  final PlayerController player;

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  /// The artist's Wikipedia summary (FEATURES.md, "Wikipedia artist bio"),
  /// fetched once when the page opens; empty until then or when there is
  /// no page.
  String? _bio;

  @override
  void initState() {
    super.initState();
    _loadBio();
  }

  Future<void> _loadBio() async {
    final bio = await const WikipediaBio().artist(widget.name);
    if (mounted && bio != null) {
      setState(() => _bio = bio);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.name;
    final player = widget.player;
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    final tracks = <Track>[
      if (catalogue.featured.artist == name) catalogue.featured,
      ...catalogue.recentlyPlayed.where((t) => t.artist == name),
    ];
    final releases =
        catalogue.albums.where((a) => a.artist == name).toList(growable: false);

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
                            '${tracks.length == 1 ? '' : 's'} here',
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
                    'TRACKS',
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
