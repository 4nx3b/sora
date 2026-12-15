/// The play queue: what is playing, what is next, and reordering.
///
/// The order lives in Rust (`rust/src/queue.rs`); this screen sends moves and
/// removals to the core and rebuilds from the core's own list, so shuffle and
/// repeat stay consistent with playback. The list is fetched rather than
/// derived locally: Rust owns play order, the UI only displays it.
library;

import 'package:flutter/widgets.dart';

import '../design/motion.dart';

import '../app.dart' show kBottomInset;
import '../bridge/models.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/player_state.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';
import '../ui/icons_extra.dart';
import '../ui/key_art.dart';
import 'queue_move_button.dart';

class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key, required this.player});

  final PlayerController player;

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  List<Track> _tracks = const [];

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    widget.player.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final tracks = await widget.player.queueTracks();
    if (!mounted) return;
    setState(() => _tracks = tracks);
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    final currentIndex = widget.player.snapshot.queueIndex;

    return Container(
      color: c.surface,
      child: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          PageHeader(
            title: 'Play queue',
            trailing: Semantics(
              button: true,
              label: 'Clear the queue',
              excludeSemantics: true,
              child: Pressable(
                onTap: _tracks.isEmpty ? null : widget.player.clearQueue,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 44,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(left: Space.x3),
                  child: Text(
                    'Clear',
                    style: theme.type.md.copyWith(
                      color: _tracks.isEmpty ? c.text3 : c.accentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _tracks.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: gutter),
                      child: Text(
                        'Nothing queued. Play something from home, search or '
                        'your library and it will appear here.',
                        textAlign: TextAlign.center,
                        style: theme.type.md.copyWith(color: c.text3),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding:
                        EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
                    itemCount: _tracks.length,
                    itemBuilder: (BuildContext context, int i) {
                      final track = _tracks[i];
                      return _QueueRow(
                        key: ValueKey('${track.id}-$i'),
                        track: track,
                        current: i == currentIndex,
                        onPlay: () => widget.player.playAt(i),
                        onRemove: () => widget.player.removeAt(i),
                        onMoveUp: i == 0
                            ? null
                            : () => widget.player.moveInQueue(i, i - 1),
                        onMoveDown: i == _tracks.length - 1
                            ? null
                            : () => widget.player.moveInQueue(i, i + 2),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    super.key,
    required this.track,
    required this.current,
    required this.onPlay,
    required this.onRemove,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  final Track track;
  final bool current;
  final VoidCallback onPlay;
  final VoidCallback onRemove;

  /// Reordering is explicit rather than a drag: a drag handle is unreachable
  /// by keyboard and screen reader, and ReorderableListView is Material-only
  /// (this app is built on WidgetsApp).
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.x1),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: current
                  ? '${track.title}, playing now'
                  : 'Play ${track.title}',
              excludeSemantics: true,
              child: Pressable(
                onTap: onPlay,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  decoration: BoxDecoration(
                    color: current ? c.accentWash : null,
                    borderRadius: Radii.mdAll,
                  ),
                  padding: const EdgeInsets.all(Space.x2),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: KeyArt(
                          seed: track.id.hashCode,
                          title: track.title,
                          aspectRatio: 1,
                          borderRadius: Radii.smAll,
                        ),
                      ),
                      const SizedBox(width: Space.x3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.type.md.copyWith(
                                fontWeight:
                                    current ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.type.sm.copyWith(color: c.text3),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        track.durationLabel,
                        style: theme.type.mono.copyWith(color: c.text3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Remove and drag sit outside the row's own tap target.
          Semantics(
            button: true,
            label: 'Remove ${track.title} from the queue',
            excludeSemantics: true,
            child: Pressable(
              onTap: onRemove,
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Center(
                  child: SoraIcon(SoraIcons.close, size: 16, color: c.text3),
                ),
              ),
            ),
          ),
          QueueMoveButton(
            icon: SoraIconsExtra.arrowUp,
            label: 'Move ${track.title} up',
            onPressed: onMoveUp,
          ),
          QueueMoveButton(
            icon: SoraIcons.chevronDown,
            label: 'Move ${track.title} down',
            onPressed: onMoveDown,
          ),
        ],
      ),
    );
  }
}
