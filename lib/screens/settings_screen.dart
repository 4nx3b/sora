/// Settings: the index, and the sections it pushes.
///
/// The groups follow sora-private's settings catalogue (app behaviour,
/// playback, now playing, customisation, storage, providers) narrowed to the
/// settings this app really has. Nothing here is a placeholder switch: every
/// row changes something the app or the Rust core reads.
library;

import 'package:flutter/widgets.dart';
import 'package:liquidum/liquidum.dart' show GlassBackdrop, GlassSlider;

import '../app.dart' show kBottomInset;
import '../bridge/models.dart';
import '../data/sample_catalogue.dart' as catalogue;
import '../design/ios_glass.dart' show IosGlassPanel;
import '../design/motion.dart' show Pressable;
import '../design/theme.dart';
import '../design/tokens.dart';
import '../state/player_state.dart';
import '../state/settings_state.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';
import '../ui/icons_extra.dart';
import '../ui/key_art.dart';
import 'extensions_screen.dart';
import 'onboarding_screen.dart';
import 'queue_screen.dart';
import 'session_screens.dart';
import 'settings_backlog_screens.dart'
    show BackupScreen, ImportScreen, IntegrationsScreen, LyricsSourcesScreen,
    NavLayoutScreen, ToolsScreen;
import 'settings_text_field.dart';
import 'ytm_account_screen.dart';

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
                description: 'Paper, the drafting-paper edition — or iOS, '
                    'the Liquid Glass of iOS 26 as every bar, sheet, control '
                    'and icon, exactly as UIKit draws them.',
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: SegmentedChoice<ThemeMode>(
                  value: settings.style,
                  options: const [
                    (ThemeMode.paper, 'Paper'),
                    (ThemeMode.ios, 'iOS'),
                  ],
                  onChanged: settings.setStyle,
                  semanticLabel: 'Style',
                ),
              ),
              SettingRow(
                icon: SoraIcons.theme,
                label: 'Dark mode',
                description: 'The dark face of whichever style is up.',
                trailing: SoraSwitch(
                  value: settings.dark,
                  onChanged: (_) => settings.toggleDark(),
                  semanticLabel: 'Dark mode',
                ),
              ),
              SettingRow(
                label: 'Frosted glass',
                description: 'Paper style: blurred nav, player and sheets. '
                    'Off is cheaper to draw. The iOS style is always glass.',
                trailing: SoraSwitch(
                  value: settings.frostedGlass,
                  onChanged: settings.setFrostedGlass,
                  semanticLabel: 'Frosted glass',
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
              // The design's own faces, committed with the app (FEATURES.md,
              // "Fonts / font catalogue"). The iOS style stays on the
              // system face; the choice overrides the pairing in Paper.
              const SettingRow(
                label: 'Font',
                description: "The bundled faces; system is the design's own "
                    'pairing.',
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: Wrap(
                  spacing: Space.x2,
                  runSpacing: Space.x2,
                  children: [
                    for (final (font, label) in const [
                      ('system', 'System'),
                      ('Geist', 'Sans'),
                      ('InstrumentSerif', 'Serif'),
                      ('GeistMono', 'Mono'),
                    ])
                      _FontChip(
                        label: label,
                        selected: settings.font == font,
                        onTap: () => settings.setFont(font),
                      ),
                  ],
                ),
              ),
              SettingRow(
                label: 'Navigation bar',
                description: 'Which tabs the bar carries, in what order.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => NavLayoutScreen(settings: settings)),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x6),

          // The iOS style's own tuning, with a live preview of the glass as
          // each change lands — the way Mornye's appearance page renders its
          // glass settings. Only offered when the style is up: in Paper there
          // is no glass to tune.
          if (settings.style == ThemeMode.ios) ...[
            SettingGroup(
              title: 'Liquid glass',
              note: 'The preview shows the glass as your changes land on it.',
              children: [
                const GlassPreviewCard(),
                const SettingRow(
                  label: 'Tint',
                  description: "The colour the glass carries. Default is "
                      "UIKit's own untinted glass.",
                ),
                _TintPicker(
                  selected: settings.glassTintColor,
                  controller: settings,
                ),
                _GlassTuneRow(
                  label: 'Tint strength',
                  description: 'How strongly the tint is laid on the glass.',
                  value: settings.glassTintStrength,
                  valueLabel:
                      '${(settings.glassTintStrength * 100).round()}%',
                  onChanged: settings.setGlassTintStrength,
                ),
                _GlassTuneRow(
                  label: 'Corner radius',
                  description: 'How round the glass panels are, as a multiple '
                      'of the radius each surface was drawn with.',
                  value:
                      (settings.glassRadiusScale - 0.5) / 1.25,
                  valueLabel:
                      '\u00d7${settings.glassRadiusScale.toStringAsFixed(2)}',
                  onChanged: (v) =>
                      settings.setGlassRadiusScale(0.5 + v * 1.25),
                ),
                SettingRow(
                  label: 'Glow',
                  description: 'The luminous rim and soft light the settings '
                      'cards cast. Off is the plain flat card.',
                  trailing: SoraSwitch(
                    value: settings.glassGlow,
                    onChanged: settings.setGlassGlow,
                    semanticLabel: 'Glow',
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.x6),
          ],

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
                label: 'Video background',
                description: 'A canvas-style loop of the track\'s own video '
                    'where the art sits, streamed and muted.',
                trailing: SoraSwitch(
                  value: settings.canvas,
                  onChanged: settings.setCanvas,
                  semanticLabel: 'Video background',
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
              _SliderRow(
                label: 'Crossfade',
                description: 'The next track starts under the fading current '
                    'one. Zero is a hard cut.',
                value: settings.crossfadeSeconds,
                min: 0,
                max: 12,
                valueLabel: settings.crossfadeSeconds == 0
                    ? 'Off'
                    : '${settings.crossfadeSeconds.toStringAsFixed(1)} s',
                onChanged: settings.setCrossfadeSeconds,
              ),
              SettingRow(
                label: 'Pause on a call',
                description: 'An interruption (a call, headphones unplugged) '
                    'pauses playback.',
                trailing: SoraSwitch(
                  value: settings.pauseOnCall,
                  onChanged: settings.setPauseOnCall,
                  semanticLabel: 'Pause on a call',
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
              SettingRow(
                icon: SoraIconsExtra.heart,
                label: 'YouTube Music account',
                description: 'Sign in with Google for your history, liked '
                    'songs and playlists — and streams that actually play.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => YtmAccountScreen(player: player)),
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.heart,
                label: 'Lyrics sources',
                description: 'Which services answer, in what order — '
                    'LRCLIB, KuGou, Musixmatch, Genius.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => LyricsSourcesScreen(settings: settings)),
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.providers,
                label: 'Integrations',
                description: 'Scrobbling to ListenBrainz and Last.fm, and '
                    'the Telegram bot.',
                onTap: () => Navigator.of(context).push(
                  _route((_) =>
                      IntegrationsScreen(settings: settings)),
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.storage,
                label: 'Backup and import',
                description: 'The app\'s own files over WebDAV; playlists '
                    'imported from Spotify.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => BackupScreen(settings: settings)),
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.providers,
                label: 'Proxy',
                description: 'One host:port every request goes through.',
                trailing: _ProxyField(settings: settings),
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
            title: 'Security',
            note: 'FEATURES.md, "Security / privacy".',
            children: [
              SettingRow(
                label: 'Incognito history',
                description: 'Do not record what is played. What is already '
                    'recorded stays.',
                trailing: SoraSwitch(
                  value: settings.incognito,
                  onChanged: settings.setIncognito,
                  semanticLabel: 'Incognito history',
                ),
              ),
              SettingRow(
                label: 'Lock on launch',
                description: 'Ask for the current profile\'s passcode at '
                    'start, when it has one.',
                trailing: SoraSwitch(
                  value: settings.lockOnLaunch,
                  onChanged: settings.setLockOnLaunch,
                  semanticLabel: 'Lock on launch',
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x6),

          SettingGroup(
            title: 'Tools',
            children: [
              SettingRow(
                icon: SoraIconsExtra.info,
                label: 'Profiles, diagnostics, remote',
                description: 'The profiles with their passcodes, the debug '
                    'log, the Audio Lab, the LAN remote and the update '
                    'check.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => ToolsScreen(settings: settings, player: player)),
                ),
              ),
              SettingRow(
                icon: SoraIconsExtra.info,
                label: 'Import',
                description: 'A Spotify playlist, with your own token.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => ImportScreen(settings: settings)),
                ),
              ),
              SettingRow(
                icon: SoraIcons.queue,
                label: 'Run the setup wizard',
                description: 'The first-launch walkthrough, again.',
                onTap: () => Navigator.of(context).push(
                  _route((_) => OnboardingScreen(settings: settings)),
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

/// One setting as a plain drag-slider row (the crossfade).
class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.description,
    required this.value,
    required this.min,
    required this.max,
    required this.valueLabel,
    required this.onChanged,
  });

  final String label;
  final String description;
  final double value;
  final double min;
  final double max;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final t = max <= min ? 0.0 : ((value - min) / (max - min)).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.x4, Space.x3, Space.x4, Space.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: theme.type.md)),
              Text(valueLabel, style: theme.type.sm.copyWith(color: c.text3)),
            ],
          ),
          const SizedBox(height: Space.x2),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) {
                  final frac =
                      (details.localPosition.dx / width).clamp(0.0, 1.0);
                  onChanged(min + frac * (max - min));
                },
                child: SizedBox(
                  height: 24,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Container(
                        height: 3,
                        decoration: BoxDecoration(
                          color: c.border,
                          borderRadius: Radii.smAll,
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: t,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: Radii.smAll,
                          ),
                        ),
                      ),
                      Positioned(
                        left: (t * width - 9).clamp(0.0, width - 18),
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.accent, width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The proxy field, collapsed into a row the width of a trailing widget.
class _ProxyField extends StatelessWidget {
  const _ProxyField({required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: SettingsTextField(
        value: settings.proxyUrl,
        onChanged: settings.setProxyUrl,
        semanticLabel: 'Proxy',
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

/// Which catalogues are searched, in what order, with each one's own
/// configuration (FEATURES.md, "Provider order / switch" and the provider
/// rows). Mirrors the core's ProviderRegistry.
class ProvidersScreen extends StatelessWidget {
  const ProvidersScreen({super.key, required this.settings});

  final SettingsController settings;

  static const _labels = {
    'local': ('On this device', 'Files you have downloaded or imported.'),
    'innertube': ('YouTube Music', 'The widest catalogue; needs a connection.'),
    'jiosaavn': ('JioSaavn', 'The public api.php catalogue; no account.'),
    'navidrome': ('Navidrome', 'Your own server, over the Subsonic API.'),
    'soundcloud': ('SoundCloud', 'With its public client id, from the web '
        'player.'),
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
              'Search asks every enabled source in the order below and '
              'merges the results, keeping the best copy of a track that '
              'appears in more than one — the first source wins a tie.',
              style: theme.type.md.copyWith(color: c.text2),
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Catalogues',
              note: 'SoundCloud and Navidrome need their fields before they '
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
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Order',
              note: 'The merge order; move a source with the buttons.',
              children: [
                for (var i = 0; i < settings.providerOrder.length; i++)
                  SettingRow(
                    label: '${i + 1}. ${_labels[settings.providerOrder[i]]?.$1 ?? settings.providerOrder[i]}',
                    description: i == 0
                        ? 'Asked first; ties in the merge resolve by it.'
                        : 'Position ${i + 1} in the merge.',
                    trailing: _OrderButtons(
                      onUp: i > 0
                          ? () => _reorder(i, i - 1)
                          : null,
                      onDown: i < settings.providerOrder.length - 1
                          ? () => _reorder(i, i + 1)
                          : null,
                      label: _labels[settings.providerOrder[i]]?.$1 ??
                          settings.providerOrder[i],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'SoundCloud',
              note: 'The public client id the web player loads; scrape one '
                  'from any page\'s JavaScript.',
              children: [
                _ProviderField(
                  label: 'Client id',
                  value: settings.soundcloudClientId,
                  onChanged: settings.setSoundcloudClientId,
                ),
              ],
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Navidrome',
              note: 'The Subsonic API: server, user, password.',
              children: [
                _ProviderField(
                  label: 'Server URL',
                  value: settings.navidromeUrl,
                  onChanged: (v) => settings.setNavidrome(
                    url: v,
                    user: settings.navidromeUser,
                    password: settings.navidromePassword,
                  ),
                ),
                _ProviderField(
                  label: 'Username',
                  value: settings.navidromeUser,
                  onChanged: (v) => settings.setNavidrome(
                    url: settings.navidromeUrl,
                    user: v,
                    password: settings.navidromePassword,
                  ),
                ),
                _ProviderField(
                  label: 'Password',
                  value: settings.navidromePassword,
                  obscure: true,
                  onChanged: (v) => settings.setNavidrome(
                    url: settings.navidromeUrl,
                    user: settings.navidromeUser,
                    password: v,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _reorder(int from, int to) {
    final list = [...settings.providerOrder];
    final moved = list.removeAt(from);
    list.insert(to.clamp(0, list.length), moved);
    settings.setProviderOrder(list);
  }
}

/// The move-up / move-down pair on an order row.
class _OrderButtons extends StatelessWidget {
  const _OrderButtons({required this.onUp, required this.onDown, required this.label});

  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    Widget button(VoidCallback? onTap, String direction) {
      final enabled = onTap != null;
      return Semantics(
        label: 'Move $label $direction',
        button: true,
        enabled: enabled,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              shape: BoxShape.circle,
              border: Border.all(color: enabled ? c.borderStrong : c.border),
            ),
            child: Center(
              child: SoraIcon(
                direction == 'up' ? SoraIcons.close : SoraIcons.queue,
                size: 16,
                color: enabled ? c.text2 : c.border,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(onUp, 'up'),
        const SizedBox(width: Space.x2),
        button(onDown, 'down'),
      ],
    );
  }
}

/// One provider credential field, in the sources page.
class _ProviderField extends StatelessWidget {
  const _ProviderField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.obscure = false,
  });

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.x4, Space.x3, Space.x4, Space.x1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.type.md),
          const SizedBox(height: Space.x2),
          SettingsTextField(
            value: value,
            onChanged: onChanged,
            semanticLabel: label,
            obscure: obscure,
          ),
        ],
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
                  '0.2.0',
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

// ── the Liquid Glass tuning section (shown only in the iOS style) ──

/// A live preview of the style's glass, exactly as the app draws it: a
/// dense, colourful backdrop — album-cover colours, dense because light
/// glass over pale colours reads as grey — with the featured release's own
/// mini player and a row of the style's transport glass floating over it.
/// Both pieces are the app's real surfaces (`IosGlassPanel`), so the tint,
/// tint strength and corner scale land on the preview as they land on the
/// app: nothing is redrawn by hand, and nothing here is interactive.
///
/// This is the preview pattern of Mornye's appearance page (GPL-3.0, see
/// NOTICE): a card that renders the app's own components over a sample
/// backdrop, shrunk, rather than a mock-up.
class GlassPreviewCard extends StatelessWidget {
  const GlassPreviewCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    const track = catalogue.featured;

    return ExcludeSemantics(
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              Space.x3, Space.x3, Space.x3, Space.x2),
          child: ClipRRect(
            borderRadius: Radii.xlAll,
            child: SizedBox(
              height: 188,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // The sample backdrop: the colours a cover would put under
                  // the glass. Over it — not under the settings page — so the
                  // glass reads this, as UIKit's glass reads what it floats
                  // over.
                  GlassBackdrop(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            // The style's own blue, and a harbour pair dense
                            // enough that light glass reads as glass.
                            c.accent.withValues(alpha: 1),
                            const Color(0xFF277F94),
                            const Color(0xFFC69756),
                          ],
                        ),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(Space.x4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // The mini player, as it sits at the bottom of the app.
                        IosGlassPanel(
                          radius: Radii.lg.x,
                          padding: const EdgeInsets.all(Space.x2),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 40,
                                child: KeyArt(
                                  seed: catalogue.artSeed(track.id),
                                  title: track.title,
                                  aspectRatio: 1,
                                  borderRadius: Radii.smAll,
                                ),
                              ),
                              const SizedBox(width: Space.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      track.title,
                                      style: theme.type.sm.copyWith(
                                          fontWeight: FontWeight.w500),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      track.artist,
                                      style: theme.type.xs
                                          .copyWith(color: c.text2),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: Space.x2),
                              SoraIcon(SoraIcons.play,
                                  size: 20, color: c.text),
                            ],
                          ),
                        ),
                        // A transport row of the style's own round glass.
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final icon in [
                              SoraIcons.skipPrevious,
                              SoraIcons.pause,
                              SoraIcons.skipNext,
                            ])
                              SizedBox(
                                width: 44,
                                height: 44,
                                child: IosGlassPanel(
                                  radius: 22,
                                  child: Center(
                                    child: SoraIcon(icon,
                                        size: 18, color: c.text),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One tint choice. [color] null is "Default" — UIKit's own glass — drawn as
/// an empty ring; a colour draws as itself. The selected swatch is ringed.
class _TintPicker extends StatelessWidget {
  const _TintPicker({required this.selected, required this.controller});

  /// The tint now in force, as the controller holds it (null = default).
  final Color? selected;

  /// Whose glass to tint: the settings controller this screen already holds.
  final SettingsController controller;

  static const _choices = <(String, Color?)>[
    ('Default', null),
    ('Blue', Color(0xFF007AFF)),
    ('Teal', Color(0xFF00C7BE)),
    ('Amber', Color(0xFFFF9500)),
    ('Rose', Color(0xFFFF2D55)),
    ('Graphite', Color(0xFF8E8E93)),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 84,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final (label, color) in _choices)
            _TintSwatch(
              label: label,
              color: color,
              selected: _sameColor(selected, color),
              controller: controller,
            ),
        ],
      ),
    );
  }

  static bool _sameColor(Color? a, Color? b) {
    if (a == null || b == null) return a == null && b == null;
    return a.toARGB32() == b.toARGB32();
  }
}

class _TintSwatch extends StatelessWidget {
  const _TintSwatch({
    required this.label,
    required this.color,
    required this.selected,
    required this.controller,
  });

  final String label;
  final Color? color;
  final bool selected;
  final SettingsController controller;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      button: true,
      label: 'Glass tint: $label',
      selected: selected,
      excludeSemantics: true,
      child: Pressable(
        onTap: () => controller.setGlassTintColor(color),
        child: SizedBox(
          width: 44,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // Default: an empty ring on the surface — glass's own colour
                  // is nothing to draw.
                  color: color ?? const Color(0x00000000),
                  border: Border.all(
                    color: selected ? c.text : c.borderStrong,
                    width: selected ? 2.5 : 1.5,
                  ),
                ),
              ),
              const SizedBox(height: Space.x1),
              Text(
                label,
                style: theme.type.xs.copyWith(
                  color: selected ? c.text : c.text3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tuning row: a labelled slider — the iOS style's own `GlassSlider`, whose
/// thumb lifts into a liquid lens — with the value shown as text beside the
/// label.
class _GlassTuneRow extends StatelessWidget {
  const _GlassTuneRow({
    required this.label,
    required this.description,
    required this.value,
    required this.valueLabel,
    required this.onChanged,
  });

  final String label;
  final String description;

  /// 0–1, the slider's own position.
  final double value;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          Space.x4, Space.x3, Space.x4, Space.x3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: theme.type.md),
              ),
              Text(valueLabel, style: theme.type.mono.copyWith(color: c.text2)),
            ],
          ),
          const SizedBox(height: Space.x1),
          Text(description, style: theme.type.sm.copyWith(color: c.text3)),
          const SizedBox(height: Space.x2),
          GlassSlider(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}


/// One font choice, as a chip that selects itself.
class _FontChip extends StatelessWidget {
  const _FontChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: 'Font: $label',
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.x3,
            vertical: Space.x2,
          ),
          decoration: BoxDecoration(
            color: selected ? c.accentWash : c.surfaceRaised,
            borderRadius: Radii.pillAll,
            border: Border.all(color: selected ? c.accent : c.border),
          ),
          child: Text(
            label,
            style: theme.type.sm
                .copyWith(color: selected ? c.accentText : c.text2),
          ),
        ),
      ),
    );
  }
}
