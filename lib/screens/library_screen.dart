/// Library: what is on the device and what has been saved.
///
/// The backlog (FEATURES.md, "Library and screens") turned it into tabs —
/// Songs (the imported local files), Playlists (the local ones, plus the
/// account's when signed in), Recap (the listening stats the core's history
/// already holds) — around the album grid it always was.
library;

import 'package:file_picker/file_picker.dart' show FilePicker, FileType;
import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../bridge/models.dart' show TrackPlays;
import '../data/sample_catalogue.dart' as catalogue;
import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/library.dart';
import '../state/player_state.dart';
import '../state/profiles.dart' show DebugLog;
import '../ui/controls.dart';
import '../ui/poster.dart';
import '../ui/track_row.dart';
import 'detail_sheet.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.player});

  final PlayerController player;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _tab = 0;
  List<TrackPlays>? _top;

  @override
  void initState() {
    super.initState();
    LocalLibrary.instance.restore();
    PlaylistStore.instance.restore();
    widget.player.topTracks(10).then((top) {
      if (mounted) setState(() => _top = top);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    final tabs = const ['Albums', 'Songs', 'Playlists', 'Recap'];

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, Space.x4),
              child: Text('Library', style: theme.type.page),
            ),
          ),
          // The tab row: one underline under the chosen word, scrolling
          // horizontally when the four do not fit.
          SliverToBoxAdapter(
            child: SizedBox(
              height: 40,
              child: ListView.separated(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 0),
                scrollDirection: Axis.horizontal,
                itemCount: tabs.length,
                separatorBuilder: (_, __) => const SizedBox(width: Space.x5),
                itemBuilder: (context, i) => Align(
                  widthFactor: 1,
                  child: Center(
                    child: _Tab(
                      label: tabs[i],
                      selected: _tab == i,
                      onTap: () => setState(() => _tab = i),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: Space.x2)),
          switch (_tab) {
            1 => _songs(context, gutter),
            2 => _playlists(context, gutter),
            3 => _recap(context, gutter),
            _ => _albums(context, gutter),
          },
        ],
      ),
    );
  }

  Widget _albums(BuildContext context, double gutter) {
    final columns = gridColumnCount(
      MediaQuery.sizeOf(context).width - gutter * 2,
      maxExtent: 180,
      spacing: Space.x4,
    );
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
      sliver: SliverList.separated(
        itemCount: (catalogue.albums.length / columns).ceil(),
        separatorBuilder: (_, __) => const SizedBox(height: Space.x6),
        itemBuilder: (context, row) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var col = 0; col < columns; col++) ...[
              if (col > 0) const SizedBox(width: Space.x4),
              Expanded(
                child: row * columns + col < catalogue.albums.length
                    ? PosterCard.album(
                        catalogue.albums[row * columns + col],
                        onTap: () => showAlbumDetail(
                          context,
                          catalogue.albums[row * columns + col],
                          widget.player,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The imported local files (FEATURES.md, "Local files / music folders"):
  /// picked files anywhere, or a real folder scanned where Dart sees the
  /// file system (desktop).
  Widget _songs(BuildContext context, double gutter) {
    final theme = SoraTheme.of(context);
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
      sliver: SliverList(
        delegate: SliverChildListDelegate([
          Text(
            'FILES ON THIS DEVICE',
            style: theme.type.kicker.copyWith(color: theme.colors.text3),
          ),
          const SizedBox(height: Space.x2),
          Text(
            'Plays without a connection',
            style: theme.type.sm.copyWith(color: theme.colors.text3),
          ),
          const SizedBox(height: Space.x5),
          SettingGroup(
            title: 'Import',
            children: [
              SettingRow(
                label: 'Add audio files',
                description: 'Pick tracks from anywhere on the device.',
                onTap: () async {
                  final files = await FilePicker.pickFiles(
                    type: FileType.audio,
                  );
                  final paths = [
                    for (final f in files)
                      if (f.path != null) f.path!,
                  ];
                  final added =
                      (await LocalLibrary.instance.importFiles(paths)).length;
                  if (mounted) {
                    setState(() {});
                    DebugLog.instance.log('library import: $added files');
                  }
                },
              ),
              SettingRow(
                label: 'Scan a music folder',
                description: 'A folder and everything under it (where the '
                    'file system is visible to the app).',
                onTap: () async {
                  final path = await FilePicker.getDirectoryPath();
                  if (path == null) return;
                  final added = await LocalLibrary.instance.scanDirectory(path);
                  if (mounted) {
                    setState(() {});
                    DebugLog.instance.log('library scan: $added files');
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: Space.x6),
          AnimatedBuilder(
            animation: LocalLibrary.instance,
            builder: (context, _) {
              final tracks = LocalLibrary.instance.tracks;
              if (tracks.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.x6),
                  child: Text(
                    'Nothing imported yet.',
                    style: theme.type.md
                        .copyWith(color: theme.colors.text3),
                  ),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < tracks.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.x4),
                      child: TrackRow(
                        track: tracks[i],
                        onPlay: () =>
                            widget.player.load(tracks, startIndex: i),
                        onOpen: () =>
                            showTrackDetail(context, tracks[i], widget.player),
                      ),
                    ),
                ],
              );
            },
          ),
        ]),
      ),
    );
  }

  /// The local playlists (FEATURES.md, "Playlists: local, auto, top, cached").
  Widget _playlists(BuildContext context, double gutter) {
    final theme = SoraTheme.of(context);
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
      sliver: SliverList(
        delegate: SliverChildListDelegate([
          AnimatedBuilder(
            animation: PlaylistStore.instance,
            builder: (context, _) {
              final playlists = PlaylistStore.instance.playlists;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (playlists.isEmpty) ...[
                    Text(
                      'No playlists yet.',
                      style: theme.type.md.copyWith(color: theme.colors.text3),
                    ),
                    const SizedBox(height: Space.x4),
                  ],
                  for (final playlist in playlists)
                    SettingRow(
                      label: playlist.name,
                      description:
                          '${playlist.tracks.length} tracks. Tap to play.',
                      onTap: () {
                        if (playlist.tracks.isEmpty) return;
                        widget.player.load(playlist.tracks, startIndex: 0);
                      },
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: Space.x5),
          SettingGroup(
            title: 'New',
            children: [
              SettingRow(
                label: 'Create a playlist',
                description: 'An empty one to fill from any track\'s sheet.',
                onTap: () => PlaylistStore.instance.create('Playlist'),
              ),
              SettingRow(
                label: 'Top tracks playlist',
                description: 'The ten most-played, as a playlist.',
                onTap: () async {
                  final top = await widget.player.topTracks(10);
                  if (top.isEmpty) return;
                  final playlist = await PlaylistStore.instance
                      .create('Top tracks');
                  for (final plays in top) {
                    await PlaylistStore.instance
                        .addTrack(playlist, plays.track);
                  }
                },
              ),
            ],
          ),
        ]),
      ),
    );
  }

  /// Recap: the stats the core's history already holds
  /// (FEATURES.md, "Recap / Rewarp stats stories").
  Widget _recap(BuildContext context, double gutter) {
    final theme = SoraTheme.of(context);
    final top = _top ?? const <TrackPlays>[];
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
      sliver: SliverList(
        delegate: SliverChildListDelegate([
          Text(
            'MOST PLAYED',
            style: theme.type.kicker.copyWith(color: theme.colors.text3),
          ),
          const SizedBox(height: Space.x4),
          if (top.isEmpty)
            Text(
              'Listen a while; the counts come from the history the core keeps.',
              style: theme.type.md.copyWith(color: theme.colors.text3),
            ),
          for (var i = 0; i < top.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.x4),
              child: TrackRow(
                track: top[i].track,
                onPlay: () =>
                    widget.player.load([for (final t in top) t.track], startIndex: i),
                onOpen: () =>
                    showTrackDetail(context, top[i].track, widget.player),
              ),
            ),
        ]),
      ),
    );
  }
}

/// One library tab: the word, with an underline when it is the one up.
class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.type.md.copyWith(
              color: selected ? c.text : c.text3,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          const SizedBox(height: Space.x1),
          Container(
            width: 24,
            height: 2,
            color: selected ? c.accent : const Color(0x00000000),
          ),
        ],
      ),
    );
  }
}
