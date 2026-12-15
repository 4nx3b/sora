/// Settings: the index, and the sections it pushes.
///
/// The groups follow sora-private's settings catalogue (app behaviour,
/// playback, now playing, customisation, storage, providers) narrowed to the
/// settings this app really has. Nothing here is a placeholder switch: every
/// row changes something the app or the Rust core reads.
library;

import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../bridge/models.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/player_state.dart';
import '../state/settings_state.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';
import '../ui/icons_extra.dart';
import 'extensions_screen.dart';
import 'queue_screen.dart';
import 'session_screens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.settings, required this.player});

  final SettingsController settings;
  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) => ListView(
        padding: EdgeInsets.fromLTRB(
          gutter,
          MediaQuery.paddingOf(context).top + Space.x7,
          gutter,
          kBottomInset,
        ),
        children: [
          Text('Settings', style: theme.type.page),
          const SizedBox(height: Space.x2),
          Text(
            'Playback, appearance and where the music comes from.',
            style: theme.type.md.copyWith(color: c.text3),
          ),
          const SizedBox(height: Space.x7),

          SettingGroup(
            title: 'Appearance',
            note: 'Reduce motion also follows the system setting.',
            children: [
              const SettingRow(
                label: 'Style',
                description: 'Paper, the night edition, or Kintsugi: lacquer, '
                    'kaolin and one gold seam, drawn like a mended vessel.',
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedChoice<ThemeMode>(
                    value: settings.mode,
                    options: const [
                      (ThemeMode.light, 'Paper'),
                      (ThemeMode.night, 'Night'),
                      (ThemeMode.kintsugi, 'Kintsugi'),
                    ],
                    onChanged: settings.setMode,
                    semanticLabel: 'Style',
                  ),
                ),
              ),
              SettingRow(
                icon: SoraIcons.theme,
                label: 'Night edition',
                description: 'The dark half of the same palette.',
                trailing: SoraSwitch(
                  value: settings.mode == ThemeMode.night,
                  onChanged: (_) => settings.toggleTheme(),
                  semanticLabel: 'Night edition',
                ),
              ),
              SettingRow(
                label: 'Frosted glass',
                description: 'Blurred nav, player and sheets. Off is cheaper to draw.',
                trailing: SoraSwitch(
                  value: settings.frostedGlass,
                  onChanged: settings.setFrostedGlass,
                  semanticLabel: 'Frosted glass',
                ),
              ),
              SettingRow(
                label: 'Liquid glass',
                description: 'Squircle bevel, lit rim and a specular arc over the '
                    'frost, after al1h3n/liquid-rust.',
                trailing: SoraSwitch(
                  value: settings.liquidGlass,
                  onChanged: settings.setLiquidGlass,
                  semanticLabel: 'Liquid glass',
                ),
              ),
              SettingRow(
                label: 'Reduce motion',
                description: 'Keeps transitions to a short fade.',
                trailing: SoraSwitch(
                  value: settings.reduceMotion,
                  onChanged: settings.setReduceMotion,
                  semanticLabel: 'Reduce motion',
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x6),

          SettingGroup(
            title: 'Playback',
            children: [
              SettingRow(
                label: 'Audio quality',
                description: 'The ceiling for streamed audio.',
                trailing: SegmentedChoice<Quality>(
                  value: settings.quality,
                  semanticLabel: 'Audio quality',
                  options: const [
                    (Quality.low, 'Low'),
                    (Quality.normal, 'Normal'),
                    (Quality.high, 'High'),
                  ],
                  onChanged: settings.setQuality,
                ),
              ),
              SettingRow(
                label: 'Gapless playback',
                description: 'Pre-buffers the next track in the queue.',
                trailing: SoraSwitch(
                  value: settings.gaplessPlayback,
                  onChanged: settings.setGaplessPlayback,
                  semanticLabel: 'Gapless playback',
                ),
              ),
              SettingRow(
                label: 'Show audio format',
                description: 'A codec and bitrate badge in the player.',
                trailing: SoraSwitch(
                  value: settings.showFormatBadge,
                  onChanged: settings.setShowFormatBadge,
                  semanticLabel: 'Show audio format',
                ),
              ),
              SettingRow(
                icon: SoraIcons.queue,
                label: 'Play queue',
                description: 'Reorder or clear what is coming next.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => QueueScreen(player: player)),
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.history,
                label: 'History',
                description: 'What you have played, newest first.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => HistoryScreen(player: player)),
                ),
              ),
              SettingRow(
                label: 'Sleep timer and speed',
                description: 'Stop after a while; change tempo or pitch.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => SleepSpeedScreen(player: player)),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x6),

          SettingGroup(
            title: 'Network',
            children: [
              SettingRow(
                label: 'Offline mode',
                description: 'Only plays what is already downloaded.',
                trailing: SoraSwitch(
                  value: settings.offline,
                  onChanged: settings.setOffline,
                  semanticLabel: 'Offline mode',
                ),
              ),
              SettingRow(
                label: 'Data saver',
                description: 'Holds streaming at the lowest quality.',
                trailing: SoraSwitch(
                  value: settings.dataSaver,
                  onChanged: settings.setDataSaver,
                  semanticLabel: 'Data saver',
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.providers,
                label: 'Sources',
                description: 'Which catalogues are searched.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => ProvidersScreen(settings: settings)),
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.providers,
                label: 'Extensions',
                description: 'Install and manage Mornye plugins.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => const ExtensionsScreen()),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x6),

          SettingGroup(
            title: 'Storage',
            children: [
              SettingRow(
                icon: SoraIconsExtra.storage,
                label: 'Stream cache',
                description: 'Downloads are kept; cached streams can be cleared.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => StorageScreen(settings: settings)),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x6),

          SettingGroup(
            title: 'About',
            children: [
              SettingRow(
                icon: SoraIconsExtra.info,
                label: 'About Sora',
                onTap: () => Navigator.of(context).push(
                  _route((_) => const AboutScreen()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pushed settings sections share the app's page transition.
PageRouteBuilder<void> _route(WidgetBuilder builder) => PageRouteBuilder<void>(
      pageBuilder: (context, animation, secondary) => builder(context),
      transitionsBuilder: (context, animation, secondary, child) {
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
      transitionDuration: Motion.d3,
      reverseTransitionDuration: Motion.d2,
    );

/// Which catalogues are searched. Mirrors the core's ProviderRegistry.
class ProvidersScreen extends StatelessWidget {
  const ProvidersScreen({super.key, required this.settings});

  final SettingsController settings;

  static const _labels = {
    'local': ('On this device', 'Files you have downloaded or imported.'),
    'innertube': ('YouTube Music', 'The widest catalogue; needs a connection.'),
    'jiosaavn': ('JioSaavn', 'South Asian catalogue. Not configured yet.'),
    'navidrome': ('Navidrome', 'Your own server. Not configured yet.'),
  };

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return _Page(
      title: 'Sources',
      child: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
          children: [
            Text(
              'Search asks every enabled source and merges the results, keeping '
              'the best copy of a track that appears in more than one.',
              style: theme.type.md.copyWith(color: c.text2),
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Catalogues',
              note: 'JioSaavn and Navidrome need credentials before they '
                  'return anything.',
              children: [
                for (final entry in settings.providers.entries)
                  SettingRow(
                    label: _labels[entry.key]?.$1 ?? entry.key,
                    description: _labels[entry.key]?.$2,
                    trailing: SoraSwitch(
                      value: entry.value,
                      onChanged: (bool on) =>
                          settings.setProviderEnabled(entry.key, on),
                      semanticLabel: _labels[entry.key]?.$1 ?? entry.key,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Cache size and the one destructive action, kept behind its own page.
class StorageScreen extends StatefulWidget {
  const StorageScreen({super.key, required this.settings});

  final SettingsController settings;

  @override
  State<StorageScreen> createState() => _StorageScreenState();
}

class _StorageScreenState extends State<StorageScreen> {
  @override
  void initState() {
    super.initState();
    widget.settings.refreshCacheUsage();
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return _Page(
      title: 'Storage',
      child: AnimatedBuilder(
        animation: widget.settings,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
          children: [
            Text(
              'The core keeps a bounded cache of streamed audio and evicts the '
              'least recently used part of it. Downloads are pinned and are '
              'never evicted.',
              style: theme.type.md.copyWith(color: c.text2),
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Stream cache',
              children: [
                SettingRow(
                  label: 'In use',
                  trailing: Text(
                    formatBytes(widget.settings.cacheUsedBytes),
                    style: theme.type.mono.copyWith(color: c.text2),
                  ),
                ),
                SettingRow(
                  label: 'Clear cached streams',
                  description: 'Keeps downloads. Frees everything else.',
                  onTap: () => widget.settings.clearCache(),
                  trailing: Text(
                    'Clear',
                    style: theme.type.md.copyWith(
                      color: c.accentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    return _Page(
      title: 'About Sora',
      child: ListView(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
        children: [
          Text('Sora', style: theme.type.title),
          const SizedBox(height: Space.x2),
          Text(
            'A music player built as two halves: Flutter draws the interface '
            'and runs the animations, Rust does the work that would otherwise '
            'drop frames — provider requests and parsing, search ranking, the '
            'queue, stream selection and cache accounting.',
            style: theme.type.md.copyWith(color: c.text2),
          ),
          const SizedBox(height: Space.x6),
          SettingGroup(
            title: 'Build',
            children: [
              SettingRow(
                label: 'Version',
                trailing: Text(
                  '0.1.0',
                  style: theme.type.mono.copyWith(color: c.text2),
                ),
              ),
              SettingRow(
                label: 'Core',
                description: 'Rust, bridged with flutter_rust_bridge.',
                trailing: Text(
                  'sora_core',
                  style: theme.type.mono.copyWith(color: c.text2),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x6),
          Text(
            'The catalogue shown before a source is configured is sample data: '
            'the titles and artists are invented.',
            style: theme.type.sm.copyWith(color: c.text3),
          ),
        ],
      ),
    );
  }
}

/// Shared frame for a pushed settings page.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.child});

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
