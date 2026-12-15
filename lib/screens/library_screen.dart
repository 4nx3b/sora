/// Library: what is on the device and what has been saved.
///
/// A grid rather than shelves, because this is a collection to browse, not a
/// feed to skim. One aspect ratio across every tile; the featured row from home
/// is deliberately not repeated here.
library;

import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../data/sample_catalogue.dart' as catalogue;
import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/player_state.dart';
import '../ui/poster.dart';
import '../ui/track_row.dart';
import 'detail_sheet.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    final columns = gridColumnCount(
      MediaQuery.sizeOf(context).width - gutter * 2,
      maxExtent: 180,
      spacing: Space.x4,
    );
    final downloaded =
        catalogue.recentlyPlayed.where((t) => t.downloaded).toList();

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, Space.x7),
              child: Text('Library', style: theme.type.page),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: Text(
                'ALBUMS',
                style: theme.type.kicker.copyWith(color: c.text3),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(gutter, Space.x4, gutter, Space.x9),
            // Rows of cards at their natural height, not a grid with a fixed
            // tile extent: a fixed extent clipped the card whenever the art or
            // caption was taller than the guess.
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
                                player,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (downloaded.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Space.x4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ON THIS DEVICE',
                      style: theme.type.kicker.copyWith(color: c.text3),
                    ),
                    const SizedBox(height: Space.x2),
                    Text(
                      'Plays without a connection',
                      style: theme.type.sm.copyWith(color: c.text3),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
              sliver: SliverList.separated(
                itemCount: downloaded.length,
                separatorBuilder: (_, __) => const SizedBox(height: Space.x4),
                itemBuilder: (context, i) => TrackRow(
                  track: downloaded[i],
                  onPlay: () => player.load(downloaded, startIndex: i),
                  onOpen: () =>
                      showTrackDetail(context, downloaded[i], player),
                ),
              ),
            ),
          ] else
            const SliverToBoxAdapter(child: SizedBox(height: kBottomInset)),
        ],
      ),
    );
  }
}
