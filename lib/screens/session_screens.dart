/// History and the sleep timer / speed page (sora-private HistoryScreen,
/// SleepTimer and SongTuning). The rules live in rust/src/session.rs.
library;

import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../bridge/models.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/player_state.dart';
import '../ui/controls.dart';
import '../ui/track_row.dart';
import 'detail_sheet.dart';

class _SessionPage extends StatelessWidget {
  const _SessionPage({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = SoraTheme.of(context).colors;
    return Container(
      color: c.surface,
      child: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          PageHeader(title: title),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.player});

  final PlayerController player;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<HistoryEntry>> _entries = widget.player.history();

  Future<void> _clear() async {
    await widget.player.clearHistory();
    if (!mounted) return;
    setState(() => _entries = widget.player.history());
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return _SessionPage(
      title: 'History',
      child: FutureBuilder<List<HistoryEntry>>(
        future: _entries,
        builder: (context, snap) {
          final entries = snap.data ?? const <HistoryEntry>[];
          final tracks = [for (final e in entries) e.track];
          return ListView(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
            children: [
              Text(
                'A play counts once it passes half the track or four minutes, '
                'whichever is shorter, and at least 30 seconds.',
                style: theme.type.md.copyWith(color: c.text2),
              ),
              const SizedBox(height: Space.x6),
              if (entries.isEmpty)
                Text(
                  'Nothing played yet.',
                  style: theme.type.md.copyWith(color: c.text3),
                )
              else ...[
                for (var i = 0; i < entries.length; i++) ...[
                  TrackRow(
                    track: entries[i].track,
                    index: i,
                    onPlay: () => widget.player.load(tracks, startIndex: i),
                    onOpen: () => showTrackDetail(
                        context, entries[i].track, widget.player),
                  ),
                  const SizedBox(height: Space.x4),
                ],
                SettingGroup(
                  title: 'Manage',
                  children: [
                    SettingRow(
                      label: 'Clear history',
                      description: 'Also resets top tracks.',
                      onTap: _clear,
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class SleepSpeedScreen extends StatelessWidget {
  const SleepSpeedScreen({super.key, required this.player});

  final PlayerController player;

  static const List<(int, String)> _sleepOptions = [
    (0, 'Off'),
    (15, '15 min'),
    (30, '30 min'),
    (60, '60 min'),
  ];
  static const List<(double, String)> _speedOptions = [
    (0.75, '0.75x'),
    (1.0, '1x'),
    (1.25, '1.25x'),
    (1.5, '1.5x'),
  ];
  static const List<(double, String)> _pitchOptions = [
    (-2.0, '-2'),
    (-1.0, '-1'),
    (0.0, '0'),
    (1.0, '+1'),
    (2.0, '+2'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return _SessionPage(
      title: 'Sleep timer and speed',
      child: AnimatedBuilder(
        animation: player,
        builder: (context, _) {
          final sleep = player.sleep;
          final tuning = player.tuning;
          final left =
              sleep.remainingMs(DateTime.now().millisecondsSinceEpoch);
          return ListView(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
            children: [
              SettingGroup(
                title: 'Sleep timer',
                note: 'The last ten seconds fade out instead of cutting.',
                children: [
                  _ChoiceRow(
                    label: 'Stop after',
                    child: SegmentedChoice<int>(
                      value: sleep.mode == SleepMode.off ? 0 : -1,
                      options: _sleepOptions,
                      semanticLabel: 'Stop after',
                      onChanged: (int m) {
                        if (m == 0) {
                          player.cancelSleep();
                        } else {
                          player.setSleepMinutes(m);
                        }
                      },
                    ),
                  ),
                  SettingRow(
                    label: 'Stop at end of track',
                    trailing: SoraSwitch(
                      value: sleep.mode == SleepMode.endOfTrack,
                      onChanged: (bool on) {
                        if (on) {
                          player.sleepAtEndOfTrack();
                        } else {
                          player.cancelSleep();
                        }
                      },
                      semanticLabel: 'Stop at end of track',
                    ),
                  ),
                  if (left != null)
                    SettingRow(
                      label: 'Time left',
                      trailing: Text(
                        formatDuration(left),
                        style: theme.type.mono.copyWith(color: c.text2),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Space.x6),
              SettingGroup(
                title: 'Speed and pitch',
                note: 'Applies to everything you play until you reset it.',
                children: [
                  _ChoiceRow(
                    label: 'Speed',
                    child: SegmentedChoice<double>(
                      value: tuning.speed,
                      options: _speedOptions,
                      semanticLabel: 'Speed',
                      onChanged: (double s) {
                        player.setTuning(s, tuning.pitchSemitones);
                      },
                    ),
                  ),
                  _ChoiceRow(
                    label: 'Pitch, in semitones',
                    child: SegmentedChoice<double>(
                      value: tuning.pitchSemitones,
                      options: _pitchOptions,
                      semanticLabel: 'Pitch',
                      onChanged: (double p) {
                        player.setTuning(tuning.speed, p);
                      },
                    ),
                  ),
                  if (!tuning.isNeutral)
                    SettingRow(
                      label: 'Reset speed and pitch',
                      onTap: () => player.setTuning(1, 0),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A label with its choices on their own line, scrolling sideways when the
/// screen is too narrow rather than overflowing.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.x4,
        vertical: Space.x3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.type.md),
          const SizedBox(height: Space.x2),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: child,
          ),
        ],
      ),
    );
  }
}
