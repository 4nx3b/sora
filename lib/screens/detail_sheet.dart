/// The detail view, as a modal route rather than a new page.
///
/// Synopsis, the track list with numbers and durations, and one action. No
/// invented ratings and no spoilers in the copy.
library;

import 'package:flutter/widgets.dart';

import '../bridge/models.dart';
import '../data/sample_catalogue.dart' as catalogue;
import '../design/frost.dart';
import '../design/ios_glass.dart' show showIosSheet;
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/provider_client.dart';
import '../state/player_state.dart';
import '../ui/icons.dart';
import '../ui/key_art.dart';
import '../ui/track_row.dart';
import 'artist_link.dart';

Future<void> showTrackDetail(
  BuildContext context,
  Track track,
  PlayerController player,
) {
  return _show(
    context,
    (context) => _Detail(
      title: track.title,
      subtitle: '${track.artist}\u2002\u00b7\u2002${track.durationLabel}',
      seed: catalogue.artSeed(track.id),
      synopsis: track.id == catalogue.featured.id
          ? catalogue.featuredSynopsis
          : 'From ${track.album ?? 'a single'} by ${track.artist}.',
      artist: track.artist,
      tracks: const [],
      onPlay: () => player.load([track]),
      onQueue: () => player.addToQueue(track),
      onRadio: () => player.startRadio(track),
      player: player,
    ),
  );
}

Future<void> showAlbumDetail(
  BuildContext context,
  Album album,
  PlayerController player,
) async {
  // The placeholder catalogue has no per-album track list, so the album's own
  // tracks are those that name it.
  var tracks = [
    catalogue.featured,
    ...catalogue.recentlyPlayed,
  ].where((t) => t.album == album.title).toList();

  // A remote album's own tracks, browsed through its InnerTube page
  // (FEATURES.md, "Artist songs / albums / similar subpages"); the sheet
  // waits for it so it opens with the real list, and stays with whatever it
  // could get when the page cannot be fetched.
  if (tracks.isEmpty && album.provider == 'innertube' && album.id.isNotEmpty) {
    final client = ProviderClient();
    try {
      tracks = await client.albumTracks(album) ?? const [];
    } finally {
      client.close();
    }
    if (!context.mounted) return;
  }

  return _show(
    context,
    (context) => _Detail(
      title: album.title,
      subtitle:
          '${album.artist}\u2002\u00b7\u2002${album.year}\u2002\u00b7\u2002${album.trackCount} tracks',
      seed: catalogue.artSeed(album.id),
      synopsis: album.title == catalogue.featured.album
          ? catalogue.featuredSynopsis
          : 'Recorded by ${album.artist}.',
      artist: album.artist,
      tracks: tracks,
      onPlay: tracks.isEmpty ? null : () => player.load(tracks),
      onQueue: null,
      player: player,
    ),
  );
}

Future<void> _show(BuildContext context, WidgetBuilder builder) {
  final theme = SoraTheme.of(context);
  // iOS style: UIKit's own sheet, with detents and a drag between them. The
  // sheet's content goes through IosSheetFace: the sheet's glass takes the
  // *system's* face (light/dark) rather than the app's, and the content's ink
  // follows the face that glass actually took (lib/design/ios_glass.dart).
  if (theme.isIos) {
    return showIosSheet(context: context, builder: builder);
  }
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: 'Close',
      transitionDuration: theme.motion(Motion.swap),
      reverseTransitionDuration: theme.motion(Motion.d3),
      pageBuilder: (context, _, __) => builder(context),
      transitionsBuilder: (context, animation, _, child) {
        // Reduced motion: a fade, with no travel.
        if (SoraTheme.of(context).reducedMotion) {
          return FadeTransition(opacity: animation, child: child);
        }
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: animation, curve: Motion.ease)),
            child: child,
          ),
        );
      },
    ),
  );
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.title,
    required this.subtitle,
    required this.seed,
    required this.synopsis,
    required this.tracks,
    required this.onPlay,
    required this.onQueue,
    required this.player,
    this.artist,
    this.onRadio,
  });

  final String title;
  final String subtitle;
  final int seed;
  final String synopsis;
  final List<Track> tracks;
  final VoidCallback? onPlay;
  final VoidCallback? onQueue;
  final PlayerController player;

  /// When set, the sheet offers a way through to the artist's page.
  final String? artist;

  /// When set, the sheet offers the track's radio (YouTube Music watch-next)
  /// as a second play action.
  final VoidCallback? onRadio;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    // The iOS style's sheet route carries the glass, the scrim and the
    // layout; only the content is built here.
    final sheet = _sheetContent(context, theme, c, gutter);
    if (theme.isIos) return sheet;

    return Stack(
      children: [
        Positioned.fill(
          child: FrostScrim(
            opacity: 1,
            onDismiss: () => Navigator.of(context).maybePop(),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.88,
            ),
            child: FrostPane(
              tier: FrostTier.sheet,
              borderRadius: const BorderRadius.vertical(top: Radii.xl),
              child: sheet,
            ),
          ),
        ),
      ],
    );
  }

  Widget _sheetContent(
    BuildContext context,
    SoraTheme theme,
    SoraColors c,
    double gutter,
  ) {
    return SafeArea(
      top: false,
      child: CustomScrollView(
                  shrinkWrap: true,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          gutter,
                          Space.x4,
                          gutter,
                          Space.x6,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Align(
                              alignment: Alignment.centerRight,
                              child: _CloseButton(),
                            ),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 112,
                                  child: KeyArt(seed: seed, title: title),
                                ),
                                const SizedBox(width: Space.x5),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(title, style: theme.type.title),
                                      const SizedBox(height: Space.x2),
                                      Text(
                                        subtitle,
                                        style: theme.type.sm
                                            .copyWith(color: c.text3),
                                      ),
                                      if (artist != null) ...[
                                        const SizedBox(height: Space.x3),
                                        ArtistLink(
                                          name: artist!,
                                          player: player,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: Space.x5),
                            Text(
                              synopsis,
                              style: theme.type.md.copyWith(color: c.text2),
                            ),
                            const SizedBox(height: Space.x6),
                            Row(
                              children: [
                                PressButton(
                                  primary: true,
                                  semanticLabel: 'Play $title',
                                  onPressed: onPlay == null
                                      ? null
                                      : () {
                                          onPlay!();
                                          Navigator.of(context).maybePop();
                                        },
                                  child: Text(
                                    'Play',
                                    style: theme.type.md.copyWith(
                                      color: const Color(0xFF14130F),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (onQueue != null) ...[
                                  const SizedBox(width: Space.x3),
                                  PressButton(
                                    semanticLabel: 'Add $title to the queue',
                                    onPressed: () {
                                      onQueue!();
                                      Navigator.of(context).maybePop();
                                    },
                                    child: Text(
                                      'Queue',
                                      style: theme.type.md
                                          .copyWith(color: c.text),
                                    ),
                                  ),
                                ],
                                if (onRadio != null) ...[
                                  const SizedBox(width: Space.x3),
                                  PressButton(
                                    semanticLabel: 'Start radio for $title',
                                    onPressed: () {
                                      onRadio!();
                                      Navigator.of(context).maybePop();
                                    },
                                    child: Text(
                                      'Radio',
                                      style: theme.type.md
                                          .copyWith(color: c.text),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (tracks.isNotEmpty)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          gutter,
                          0,
                          gutter,
                          Space.x7,
                        ),
                        sliver: SliverList.separated(
                          itemCount: tracks.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: Space.x4),
                          itemBuilder: (context, i) => TrackRow(
                            track: tracks[i],
                            index: i,
                            showNumber: true,
                            onPlay: () => player.load(tracks, startIndex: i),
                            onOpen: () => player.load(tracks, startIndex: i),
                          ),
                        ),
                      ),
                  ],
                ),
  );
  }
}

class _CloseButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = SoraTheme.of(context).colors;
    return Semantics(
      button: true,
      label: 'Close',
      child: Pressable(
        onTap: () => Navigator.of(context).maybePop(),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: Radii.pillAll,
            border: Border.all(color: c.borderStrong),
          ),
          child: Center(
            child: SoraIcon(SoraIcons.close, size: 16, color: c.text2),
          ),
        ),
      ),
    );
  }
}
