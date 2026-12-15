/// The settings pages the FEATURES.md backlog added: lyrics sources and their
/// tokens, the integrations (scrobbling, Telegram), backup over WebDAV, the
/// import (Spotify), tools (profiles, diagnostics, the LAN remote, the update
/// check) and the Audio Lab (equalizer, AutoEq import, analysis).
///
/// They share the pushed-page frame and the setting-row vocabulary the main
/// settings screen uses; the credentials fields are
/// [SettingsTextField] (plain EditableText, no Material).
library;

import 'dart:io' as io;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../audio/audio_sink.dart' show EqBandInfo;
import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/integrations.dart';
import '../state/downloads.dart';
import '../state/lan_remote.dart';
import '../state/library.dart';
import '../state/player_state.dart';
import '../state/profiles.dart';
import '../state/settings_state.dart';
import '../state/stores.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';
import 'settings_text_field.dart';

/// The frame every pushed page in this file shares: a header over content.
class Page extends StatelessWidget {
  const Page({super.key, required this.title, required this.child});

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

/// Push one of the pages below with the app's page transition.
PageRouteBuilder<void> pushPage(WidgetBuilder builder) =>
    PageRouteBuilder<void>(
      pageBuilder: (context, animation, secondary) => builder(context),
      transitionsBuilder: (context, animation, secondary, child) {
        if (SoraTheme.of(context).reducedMotion) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: const Cubic(0.2, 0, 0, 1),
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0.04, 0), end: Offset.zero)
                .animate(curved),
            child: child,
          ),
        );
      },
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 120),
    );

/// One labelled credential field: a row wrapping the text field.
class _FieldRow extends StatelessWidget {
  const _FieldRow({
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

/// A message line for actions that finish (backups, imports): a small
/// dismissed-after-two-seconds toast, drawn with the design system.
void showNote(BuildContext context, String message) {
  final theme = SoraTheme.of(context);
  final entry = OverlayEntry(
    builder: (context) => Positioned(
      bottom: kBottomInset - Space.x6,
      left: 0,
      right: 0,
      child: Align(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: Space.x6),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.x4,
            vertical: Space.x2,
          ),
          decoration: BoxDecoration(
            color: theme.colors.surfaceRaised,
            borderRadius: Radii.smAll,
            border: Border.all(color: theme.colors.border),
          ),
          child: Text(message, style: theme.type.sm),
        ),
      ),
    ),
  );
  Overlay.of(context).insert(entry);
  Future.delayed(const Duration(seconds: 2), entry.remove);
}

// ── Lyrics sources: the priority sheet and the tokens ─────────────────────

class LyricsSourcesScreen extends StatelessWidget {
  const LyricsSourcesScreen({super.key, required this.settings});

  final SettingsController settings;

  static const _labels = {
    'lrclib': 'LRCLIB',
    'kugou': 'KuGou',
    'musixmatch': 'Musixmatch',
    'genius': 'Genius',
    'betterlyrics': 'BetterLyrics',
    'youlyplus': 'YouLyPlus',
    'simpmusic': 'SimpMusic',
    'paxsenix': 'Paxsenix',
  };
  static const _descriptions = {
    'lrclib': 'Open, key-less, synced lyrics.',
    'kugou': 'The public krc.kugou.com; needs the track duration.',
    'musixmatch': 'Your own user token; richsync when it answers.',
    'genius': 'Your own access token; plain text.',
    'betterlyrics': 'The extension\'s own API; TTML flattened to synced LRC.',
    'youlyplus': 'The Lyrics+ community mirrors; word-synced, read as lines.',
    'simpmusic': 'SimpMusic\'s community lyrics API.',
    'paxsenix': 'A public Apple Music lyrics relay; no token.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Lyrics sources',
      child: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
          children: [
            Text(
              'Every source is asked in this order until one answers. '
              'Six need nothing at all — LRCLIB, KuGou, BetterLyrics, '
              'YouLyPlus, SimpMusic and Paxsenix; the other two take your own '
              'token below.',
              style: theme.type.md.copyWith(color: theme.colors.text2),
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Priority',
              note: 'Drag a row to move it.',
              children: [
                _PriorityList(settings: settings),
              ],
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Tokens',
              note: 'Nothing is bundled with the app; both are yours.',
              children: [
                _FieldRow(
                  label: 'Musixmatch token',
                  value: settings.musixmatchToken,
                  onChanged: (v) => settings.setLyricsTokens(musixmatch: v),
                ),
                _FieldRow(
                  label: 'Genius token',
                  value: settings.geniusToken,
                  onChanged: (v) => settings.setLyricsTokens(genius: v),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PriorityList extends StatelessWidget {
  const _PriorityList({required this.settings});

  final SettingsController settings;

  /// One source's row with its move buttons — the queue's own vocabulary, not
  /// a Material reorderable list (the app keeps ReorderableListView out by
  /// design; see the queue screen).
  Widget _row(BuildContext context, String id, int index, int count) {
    return SettingRow(
      label: LyricsSourcesScreen._labels[id] ?? id,
      description: LyricsSourcesScreen._descriptions[id] ?? '',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MoveButton(
            icon: SoraIcons.close,
            label: 'Move ${LyricsSourcesScreen._labels[id] ?? id} up',
            enabled: index > 0,
            onPressed: () => _move(index, index - 1),
          ),
          const SizedBox(width: Space.x2),
          _MoveButton(
            icon: SoraIcons.queue,
            label: 'Move ${LyricsSourcesScreen._labels[id] ?? id} down',
            enabled: index < count - 1,
            onPressed: () => _move(index, index + 1),
          ),
        ],
      ),
    );
  }

  void _move(int from, int to) {
    final list = [...settings.lyricsSourceOrder];
    final moved = list.removeAt(from);
    list.insert(to.clamp(0, list.length), moved);
    settings.setLyricsSourceOrder(list);
  }

  @override
  Widget build(BuildContext context) {
    final order = settings.lyricsSourceOrder;
    return Column(
      children: [
        for (var i = 0; i < order.length; i++) _row(context, order[i], i, order.length),
      ],
    );
  }
}

/// A small round button that can be disabled, for the move-up/move-down pair.
class _MoveButton extends StatelessWidget {
  const _MoveButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.enabled = true,
  });

  final SoraIconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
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
              icon,
              size: 16,
              color: enabled ? c.text2 : c.border,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Integrations: scrobbling and the Telegram bot ─────────────────────────

class IntegrationsScreen extends StatelessWidget {
  const IntegrationsScreen({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Integrations',
      child: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
          children: [
            SettingGroup(
              title: 'Scrobbling',
              note: 'Every listen that counts in history is submitted.',
              children: [
                SettingRow(
                  label: 'Scrobble',
                  description: 'Submit listens to ListenBrainz or Last.fm.',
                  trailing: SoraSwitch(
                    value: settings.scrobble,
                    onChanged: settings.setScrobble,
                    semanticLabel: 'Scrobble',
                  ),
                ),
                _FieldRow(
                  label: 'ListenBrainz user token',
                  value: settings.listenbrainzToken,
                  onChanged: settings.setListenbrainzToken,
                ),
                _FieldRow(
                  label: 'Last.fm API key',
                  value: settings.lastfmApiKey,
                  onChanged: (v) => settings.setLastfm(apiKey: v),
                ),
                _FieldRow(
                  label: 'Last.fm shared secret',
                  value: settings.lastfmSecret,
                  onChanged: (v) => settings.setLastfm(secret: v),
                ),
                _FieldRow(
                  label: 'Last.fm session key',
                  value: settings.lastfmSessionKey,
                  onChanged: (v) => settings.setLastfm(sessionKey: v),
                ),
              ],
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Telegram bot',
              note: 'BotFather gives the token; the chat id is the chat the '
                  'bot reports to.',
              children: [
                _FieldRow(
                  label: 'Bot token',
                  value: settings.telegramToken,
                  onChanged: (v) => settings.setTelegram(token: v),
                ),
                _FieldRow(
                  label: 'Chat id',
                  value: settings.telegramChatId,
                  onChanged: (v) => settings.setTelegram(chatId: v),
                ),
                SettingRow(
                  label: 'Send now-playing now',
                  description: 'A test message through the bot.',
                  onTap: () async {
                    final bot = TelegramBot(token: settings.telegramToken);
                    final ok = await bot.send(
                      settings.telegramChatId,
                      'Sora: ${settings.telegramChatId.isEmpty ? 'hello' : 'now playing test'}',
                    );
                    if (context.mounted) {
                      showNote(context, ok ? 'Sent.' : 'The bot did not answer.');
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Backup (WebDAV) and import (Spotify) ───────────────────────────────────

class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Backup and restore',
      child: AnimatedBuilder(
        animation: settings,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
          children: [
            SettingGroup(
              title: 'WebDAV',
              note: 'The app\'s own files — settings, playlists, the queue '
                  'and the library — copied to your server.',
              children: [
                _FieldRow(
                  label: 'Server URL',
                  value: settings.webdavUrl,
                  onChanged: (v) => settings.setWebdav(url: v),
                ),
                _FieldRow(
                  label: 'Username',
                  value: settings.webdavUser,
                  onChanged: (v) => settings.setWebdav(user: v),
                ),
                _FieldRow(
                  label: 'Password',
                  value: settings.webdavPassword,
                  onChanged: (v) => settings.setWebdav(password: v),
                  obscure: true,
                ),
                SettingRow(
                  label: 'Back up now',
                  description: 'Writes the app\'s files to the server.',
                  onTap: () => _backup(context),
                ),
                SettingRow(
                  label: 'Restore',
                  description: 'Reads the backup back; restart to apply '
                      'everything.',
                  onTap: () => _restore(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  WebdavBackup get _client => WebdavBackup(
        url: settings.webdavUrl,
        username: settings.webdavUser,
        password: settings.webdavPassword,
      );

  Future<void> _backup(BuildContext context) async {
    var done = 0;
    for (final store in AppStores.all) {
      final data = await store.raw();
      if (data != null && data.isNotEmpty) {
        if (await _client.put('${store.fileName}.bin', data)) done++;
      }
    }
    DebugLog.instance.log('backup: $done files');
    if (context.mounted) {
      showNote(context, done > 0 ? 'Backed up $done files.' : 'The backup failed.');
    }
  }

  Future<void> _restore(BuildContext context) async {
    var done = 0;
    for (final store in AppStores.all) {
      final data = await _client.get('${store.fileName}.bin');
      if (data != null && data.isNotEmpty) {
        if (await store.writeRaw(data)) done++;
      }
    }
    DebugLog.instance.log('restore: $done files');
    if (context.mounted) {
      showNote(
        context,
        done > 0 ? 'Restored $done files. Restart to apply.' : 'No backup found.',
      );
    }
  }
}

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key, required this.settings});

  final SettingsController settings;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final _playlistId = TextEditingController();
  String _status = '';
  String _tuneStatus = '';

  @override
  void dispose() {
    _playlistId.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Import',
      child: ListView(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
        children: [
          SettingGroup(
            title: 'Spotify',
            note: 'Your own API token, and the playlist id from its link '
                '(open.spotify.com/playlist/<id>).',
            children: [
              _FieldRow(
                label: 'OAuth token',
                value: widget.settings.spotifyToken,
                onChanged: widget.settings.setSpotifyToken,
              ),
              _FieldRow(
                label: 'Playlist id',
                value: _playlistId.text,
                onChanged: (v) => setState(() => _playlistId.text = v),
              ),
              SettingRow(
                label: 'Import',
                description: 'Creates a local playlist of the tracks; '
                    'playing resolves them through search.',
                onTap: () => _import(),
              ),
              if (_status.isNotEmpty)
                SettingRow(label: _status, description: ''),
            ],
          ),
          const SizedBox(height: Space.x6),
          SettingGroup(
            title: 'TuneMyMusic',
            note: 'A playlist exported from tunemymusic.com as CSV '
                '(its "Export to CSV" file).',
            children: [
              SettingRow(
                label: 'Pick the export file',
                description: 'Title, Artist, Album, Duration — the columns '
                    'named in the file are found wherever they sit.',
                onTap: _importExport,
              ),
              if (_tuneStatus.isNotEmpty)
                SettingRow(label: _tuneStatus, description: ''),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _import() async {
    final id = _playlistId.text.trim();
    if (id.isEmpty) {
      setState(() => _status = 'A playlist id is needed.');
      return;
    }
    final importer = SpotifyImport(token: widget.settings.spotifyToken);
    final tracks = await importer.playlist(id);
    if (tracks.isEmpty) {
      setState(() => _status = 'Nothing imported — check the token and id.');
      return;
    }
    final playlist = await PlaylistStore.instance.create('Spotify import');
    for (final track in tracks) {
      await PlaylistStore.instance.addTrack(playlist, track);
    }
    setState(() => _status = 'Imported ${tracks.length} tracks.');
    DebugLog.instance.log('spotify import: ${tracks.length} tracks');
  }

  /// A TuneMyMusic export: the CSV picked off disk, its rows into a local
  /// playlist, each row's play resolved through search (FEATURES.md,
  /// "Import / sync").
  Future<void> _importExport() async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    final path = files.isNotEmpty ? files.single.path : null;
    if (path == null) return;
    try {
      final csv = (await io.File(path).readAsString()).replaceFirst('\uFEFF', '');
      final rows = parseExportCsv(csv);
      if (rows.isEmpty) {
        setState(() => _tuneStatus = 'No tracks found in the file.');
        return;
      }
      final playlist = await PlaylistStore.instance.create('TuneMyMusic import');
      for (final row in rows) {
        await PlaylistStore.instance.addTrack(playlist, row.toTrack());
      }
      setState(() => _tuneStatus = 'Imported ${rows.length} tracks.');
      DebugLog.instance.log('tunemymusic import: ${rows.length} tracks');
    } on Object {
      setState(() => _tuneStatus = 'The file could not be read.');
    }
  }
}

// ── Tools: profiles, diagnostics, the LAN remote, the update check ─────────

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key, required this.settings, required this.player});

  final SettingsController settings;
  final PlayerController player;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  ReleaseInfo? _update;
  String? _remoteCode;

  @override
  Widget build(BuildContext context) {
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Tools',
      child: AnimatedBuilder(
        animation: Listenable.merge([
          ProfileStore.instance,
          DebugLog.instance,
        ]),
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
          children: [
            SettingGroup(
              title: 'Profiles',
              note: 'Each profile is its own passcode-gated space.',
              children: [
                for (final profile in ProfileStore.instance.profiles)
                  SettingRow(
                    label: profile.name,
                    description: ProfileStore.instance.currentId == profile.id
                        ? 'Current' + (profile.passcode == null ? ', no passcode' : ', passcode set')
                        : (profile.passcode == null ? 'No passcode' : 'Passcode set'),
                    onTap: () => ProfileStore.instance.switchTo(profile),
                  ),
                SettingRow(
                  label: 'Add profile',
                  description: 'A profile with its own four-digit passcode.',
                  onTap: () async {
                    await ProfileStore.instance.create(
                      'Profile ${ProfileStore.instance.profiles.length + 1}',
                      passcode: '0000',
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'Diagnostics',
              children: [
                SettingRow(
                  label: 'Debug log',
                  description: '${DebugLog.instance.lines.length} lines, kept '
                      'across restarts.',
                  onTap: () => Navigator.of(context)
                      .push(pushPage((_) => const LogsScreen())),
                ),
                SettingRow(
                  label: 'Audio Lab',
                  description: 'The equalizer, the AutoEq import and the '
                      'analysis of what is playing.',
                  onTap: () => Navigator.of(context).push(
                    pushPage((_) => AudioLabScreen(player: widget.player)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'This device',
              children: [
                SettingRow(
                  label: 'Remote control',
                  description: 'Anything on your Wi-Fi commands playback with '
                      'the pairing code shown while it runs.',
                  trailing: SoraSwitch(
                    value: _remoteCode != null,
                    onChanged: _toggleRemote,
                    semanticLabel: 'Remote control',
                  ),
                ),
                if (_remoteCode != null)
                  SettingRow(
                    label: 'Pairing code $_remoteCode',
                    description: 'Send it as ?code= to http://<this device>:4321.',
                  ),
              ],
            ),
            const SizedBox(height: Space.x6),
            SettingGroup(
              title: 'About',
              children: [
                SettingRow(
                  label: 'Check for updates',
                  description: _update?.version ?? 'This repository\'s releases.',
                  onTap: () async {
                    final release = await const UpdateCheck().latest();
                    setState(() => _update = release);
                    DebugLog.instance.log(
                      release == null ? 'update: none' : 'update: ${release.version}',
                    );
                  },
                ),
                if (_update != null)
                  SettingRow(
                    label: 'Open the release',
                    description: _update!.url,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleRemote(bool on) async {
    if (on) {
      final ok = await LanRemote.instance.start(widget.player);
      setState(() => _remoteCode = ok ? LanRemote.instance.code : null);
    } else {
      await LanRemote.instance.stop();
      setState(() => _remoteCode = null);
    }
  }
}

class LogsScreen extends StatelessWidget {
  const LogsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Debug log',
      child: AnimatedBuilder(
        animation: DebugLog.instance,
        builder: (context, _) => ListView(
          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
          children: [
            SettingRow(
              label: 'Clear',
              description: 'Empties the log here and in its file.',
              onTap: () => DebugLog.instance.clear(),
            ),
            for (final line in DebugLog.instance.lines.reversed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.x1),
                child: Text(
                  line,
                  style: theme.type.sm.copyWith(color: theme.colors.text2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── The Audio Lab: the equalizer, AutoEq, analysis ─────────────────────────

class AudioLabScreen extends StatelessWidget {
  const AudioLabScreen({super.key, required this.player});

  final PlayerController player;

  @override
  Widget build(BuildContext context) {
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Audio Lab',
      child: ListView(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
        children: [
          _EqualizerSection(player: player),
          const SizedBox(height: Space.x6),
          _AnalysisSection(player: player),
          const SizedBox(height: Space.x6),
          const _AutoEqSection(),
        ],
      ),
    );
  }
}

/// The analysis of the track playing, from its download or cached file.
class _AnalysisSection extends StatefulWidget {
  const _AnalysisSection({required this.player});

  final PlayerController player;

  @override
  State<_AnalysisSection> createState() => _AnalysisSectionState();
}

class _AnalysisSectionState extends State<_AnalysisSection> {
  AnalysisReport? _report;
  String _state = 'The playing track\'s file is analyzed.';

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final report = _report;
    return SettingGroup(
      title: 'Analysis',
      note: 'Loudness (LUFS), true peak (dBTP) and the octave spectrum, '
          'measured in the Rust core.',
      children: [
        if (report != null) ...[
          SettingRow(
            label: 'Integrated loudness',
            description: report.integratedLufs.isFinite
                ? '${report.integratedLufs.toStringAsFixed(1)} LUFS'
                : 'Silence (the gates closed).',
          ),
          SettingRow(
            label: 'True peak',
            description: report.truePeakDbtp.isFinite
                ? '${report.truePeakDbtp.toStringAsFixed(1)} dBTP'
                : 'No signal.',
          ),
          const SettingRow(
            label: 'Spectrum',
            description: 'The octave bars below, normalized to the loudest.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.x4, 0, Space.x4, Space.x3),
            child: SizedBox(
              height: 56,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final value in report.spectrum)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: FractionallySizedBox(
                          heightFactor: value.clamp(0.0, 1.0) == 0
                              ? 0.02
                              : value.clamp(0.0, 1.0),
                          child: Container(
                            color: theme.colors.accent,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ] else
          SettingRow(label: _state, description: ''),
        SettingRow(
          label: 'Analyze what is playing',
          description: 'Needs the track downloaded or cached.',
          onTap: _analyze,
        ),
      ],
    );
  }

  Future<void> _analyze() async {
    final track = widget.player.snapshot.current;
    if (track == null) {
      setState(() => _state = 'Nothing is playing.');
      return;
    }
    final path = DownloadManager.instance.pathFor(track);
    if (path == null) {
      setState(() => _state = 'Download the track first.');
      return;
    }
    setState(() => _state = 'Analyzing…');
    final report = await SoraCore.instance.analyzeFile(path);
    if (!mounted) return;
    setState(() {
      _report = report;
      _state = report == null ? 'The analysis failed.' : '';
    });
    DebugLog.instance.log(
      report == null ? 'analysis: failed' : 'analysis: ${track.title} done',
    );
  }
}

/// AutoEq's `Graphic EQ` row, pasted, reduced to the ten bands.
class _AutoEqSection extends StatefulWidget {
  const _AutoEqSection();

  @override
  State<_AutoEqSection> createState() => _AutoEqSectionState();
}

class _AutoEqSectionState extends State<_AutoEqSection> {
  final _line = TextEditingController();
  List<EqBand> _bands = const [];

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    return SettingGroup(
      title: 'AutoEq import',
      note: 'Paste an AutoEq result\'s "Graphic EQ" row; the ten bands take '
          'their nearest gains.',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.x4, Space.x3, Space.x4, 0),
          child: SettingsTextField(
            value: _line.text,
            onChanged: (v) => _line.text = v,
            semanticLabel: 'AutoEq Graphic EQ row',
          ),
        ),
        SettingRow(
          label: 'Parse',
          description: 'Reads the row into the ten ISO bands.',
          onTap: () async {
            final bands = await SoraCore.instance.parseAutoeq(_line.text.trim());
            setState(() => _bands = bands);
          },
        ),
        if (_bands.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.x4, 0, Space.x4, Space.x3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final band in _bands)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.x1),
                    child: Text(
                      '${band.frequencyHz >= 1000 ? '${(band.frequencyHz / 1000).toStringAsFixed(1)} kHz' : '${band.frequencyHz.toStringAsFixed(0)} Hz'}: '
                      '${band.gainDb >= 0 ? '+' : ''}${band.gainDb.toStringAsFixed(1)} dB',
                      style: theme.type.sm,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}


/// The platform equalizer: its own bands, as real sliders (Android carries
/// one on the audio session; other platforms report none and say so).
class _EqualizerSection extends StatefulWidget {
  const _EqualizerSection({required this.player});

  final PlayerController player;

  @override
  State<_EqualizerSection> createState() => _EqualizerSectionState();
}

class _EqualizerSectionState extends State<_EqualizerSection> {
  List<EqBandInfo>? _bands;
  final _gains = <double>[];

  Future<void> _load() async {
    final bands = await widget.player.equalizerBands();
    if (!mounted) return;
    setState(() => _bands = bands);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final bands = _bands;
    final rows = <Widget>[
      const SettingRow(
        label: 'Bands',
        description: "The platform equalizer's own, read live.",
      ),
    ];
    if (bands == null) {
      rows.add(const SettingRow(
        label: 'Reading the equalizer…',
        description: 'The bands come from the audio session.',
      ));
    } else if (bands.isEmpty) {
      rows.add(const SettingRow(
        label: 'No platform equalizer here',
        description: 'Android carries one; other platforms do not.',
      ));
    } else {
      for (final band in bands) {
        final index = band.index;
        while (_gains.length <= index) {
          _gains.add(0);
        }
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(Space.x4, Space.x2, Space.x4, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${band.label}  ${_gains[index].toStringAsFixed(1)} dB',
                  style: theme.type.sm),
              _GainSlider(
                value: _gains[index],
                min: band.minDb,
                max: band.maxDb,
                onChanged: (v) {
                  setState(() => _gains[index] = v);
                  widget.player.setBandGain(index, v);
                },
              ),
            ],
          ),
        ));
      }
    }
    return SettingGroup(
      title: 'Equalizer',
      note: 'Gains apply live through the audio session.',
      children: rows,
    );
  }
}

/// A plain slider that drags with a finger (the design system's own bar,
/// not Material's): a track with a thumb you drag.
class _GainSlider extends StatelessWidget {
  const _GainSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final t = max <= min ? 0.0 : ((value - min) / (max - min)).clamp(0.0, 1.0);
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) {
          final dx = details.localPosition.dx;
          final frac = (dx / width).clamp(0.0, 1.0);
          onChanged(min + frac * (max - min));
        },
        child: SizedBox(
          height: 28,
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
                left: (t * width - 12).clamp(0.0, width - 24),
                child: Container(
                  width: 24,
                  height: 24,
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
    });
  }
}


/// The navigation bar layout (FEATURES.md, "Nav bar layout editor"): which
/// of the four tabs the bar carries, in what order — move buttons again,
/// the queue's own vocabulary.
class NavLayoutScreen extends StatelessWidget {
  const NavLayoutScreen({super.key, required this.settings});

  final SettingsController settings;

  static const _labels = {
    'home': 'Home',
    'search': 'Search',
    'library': 'Library',
    'settings': 'Settings',
  };
  static const _all = ['home', 'search', 'library', 'settings'];

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    return Page(
      title: 'Navigation bar',
      child: AnimatedBuilder(
        animation: settings,
        builder: (context, _) {
          final tabs = settings.navTabs;
          final hidden = _all.where((t) => !tabs.contains(t)).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
            children: [
              Text(
                'The bar carries these tabs, in this order.',
                style: theme.type.md.copyWith(color: theme.colors.text2),
              ),
              const SizedBox(height: Space.x5),
              SettingGroup(
                title: 'Shown',
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    SettingRow(
                      label: _labels[tabs[i]] ?? tabs[i],
                      description: 'Position ${i + 1}.',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _NavMove(
                            label: 'Move up',
                            enabled: i > 0,
                            onPressed: () {
                              final list = [...tabs];
                              final moved = list.removeAt(i);
                              list.insert(i - 1, moved);
                              settings.setNavTabs(list);
                            },
                          ),
                          const SizedBox(width: Space.x2),
                          _NavMove(
                            label: 'Move down',
                            enabled: i < tabs.length - 1,
                            onPressed: () {
                              final list = [...tabs];
                              final moved = list.removeAt(i);
                              list.insert(i + 1, moved);
                              settings.setNavTabs(list);
                            },
                          ),
                          const SizedBox(width: Space.x2),
                          _NavMove(
                            label: 'Hide',
                            enabled: true,
                            onPressed: () {
                              final list = [...tabs]..removeAt(i);
                              if (list.isNotEmpty) settings.setNavTabs(list);
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: Space.x6),
              SettingGroup(
                title: 'Hidden',
                children: [
                  if (hidden.isEmpty)
                    const SettingRow(
                      label: 'Nothing hidden',
                      description: 'Every tab is on the bar.',
                    ),
                  for (final tab in hidden)
                    SettingRow(
                      label: _labels[tab] ?? tab,
                      description: 'Off the bar. Tap to bring back.',
                      onTap: () => settings.setNavTabs([...tabs, tab]),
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

/// One small move/hide button for the layout rows.
class _NavMove extends StatelessWidget {
  const _NavMove({
    required this.label,
    required this.onPressed,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Semantics(
      label: label,
      button: true,
      enabled: enabled,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.x2, vertical: Space.x1),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: Radii.smAll,
            border: Border.all(color: enabled ? c.borderStrong : c.border),
          ),
          child: Text(
            label,
            style: theme.type.sm.copyWith(color: enabled ? c.text2 : c.border),
          ),
        ),
      ),
    );
  }
}
