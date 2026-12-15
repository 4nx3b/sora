/// A track row: artwork, title, artist, duration.
///
/// The row is one tap target that opens the detail; play is a separate control
/// beside it, so the two actions never fight for the same pixels.
library;

import 'package:flutter/widgets.dart';

import '../design/motion.dart';

import '../bridge/models.dart';
import '../data/sample_catalogue.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import 'icons.dart';
import 'key_art.dart';

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.onPlay,
    required this.onOpen,
    this.index,
    this.showNumber = false,
  });

  final Track track;
  final VoidCallback onPlay;
  final VoidCallback onOpen;
  final int? index;

  /// Track numbers belong on an album listing, not on search results.
  final bool showNumber;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: '${track.title}, ${track.artist}, ${track.durationLabel}',
            excludeSemantics: true,
            child: Pressable(
              onTap: onOpen,
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  if (showNumber && index != null) ...[
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${index! + 1}',
                        style: theme.type.mono.copyWith(color: c.text3),
                        textAlign: TextAlign.right,
                      ),
                    ),
                    const SizedBox(width: Space.x3),
                  ] else ...[
                    SizedBox(
                      width: 56,
                      child: KeyArt(
                        seed: artSeed(track.id),
                        title: track.title,
                        aspectRatio: 1,
                        borderRadius: Radii.smAll,
                      ),
                    ),
                    const SizedBox(width: Space.x4),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          track.title,
                          style: theme.type.md
                              .copyWith(fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            if (track.downloaded) ...[
                              SoraIcon(
                                SoraIcons.downloaded,
                                size: 12,
                                color: c.ok,
                              ),
                              const SizedBox(width: Space.x1),
                            ],
                            Flexible(
                              child: Text(
                                track.artist,
                                style: theme.type.sm.copyWith(color: c.text3),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.x3),
                  Text(
                    track.durationLabel,
                    style: theme.type.mono.copyWith(color: c.text3),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.x2),
        _PlayControl(label: 'Play ${track.title}', onPressed: onPlay),
      ],
    );
  }
}

class _PlayControl extends StatelessWidget {
  const _PlayControl({required this.label, required this.onPressed});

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
                  border: focused
                      ? Border.all(color: c.focus, width: 2)
                      : null,
                ),
                child: Center(
                  child: SoraIcon(SoraIcons.play, size: 16, color: c.text2),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
