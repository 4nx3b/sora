/// The YouTube Music account: sign in with Google, then the account's own
/// library — liked songs, playlists and what has been played.
///
/// Signing in opens the real accounts.google.com page in a WebView and keeps
/// only the cookies the browser ends up with (lib/net/ytm_auth.dart); with
/// those, streams resolve, and this screen fills with the account's data.
/// Signing out forgets the cookies and everything drawn from them.
library;

import 'package:flutter/widgets.dart';

import '../app.dart' show kBottomInset;
import '../bridge/models.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/provider_client.dart';
import '../net/ytm_auth.dart';
import '../state/player_state.dart';
import '../ui/controls.dart';
import '../ui/icons_extra.dart';
import '../net/innertube.dart' show YtmPlaylist;
import 'ytm_signin_screen.dart';

/// The screen Settings > Network > YouTube Music account pushes, and the
/// Library tab's account section links to: the signed-in row (or the sign-in
/// button), then liked songs, playlists and history.
class YtmAccountScreen extends StatefulWidget {
  const YtmAccountScreen({super.key, required this.player});

  final PlayerController player;

  @override
  State<YtmAccountScreen> createState() => _YtmAccountScreenState();
}

class _YtmAccountScreenState extends State<YtmAccountScreen> {
  late final ProviderClient _client = ProviderClient();
  bool _busy = false;
  String _error = '';

  List<Track>? _liked;
  List<YtmPlaylist>? _playlists;
  List<Track>? _history;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _reload() async {
    if (!YtmSession.instance.signedIn || _busy) return;
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final results = await Future.wait([
        _client.likedSongs(),
        _client.playlists(),
        _client.history(),
      ]);
      if (!mounted) return;
      setState(() {
        _liked = results[0] as List<Track>?;
        _playlists = results[1] as List<YtmPlaylist>?;
        _history = results[2] as List<Track>?;
      });
    } on Object {
      if (mounted) {
        setState(() => _error = 'The library could not be loaded.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() async {
    final store = await showYtmSignIn(context);
    if (store == null) return;
    YtmSession.instance.adopt(store);
    // The account's own name is a nice-to-have; the library works without.
    final name = await _client.accountName();
    if (name.isNotEmpty) {
      YtmSession.instance.setName(name);
    }
    _reload();
  }

  void _signOut() {
    YtmSession.instance.signOut();
    setState(() {
      _liked = null;
      _playlists = null;
      _history = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);
    final session = YtmSession.instance;

    return Container(
      color: theme.colors.surface,
      child: Column(
        children: [
          SizedBox(height: MediaQuery.paddingOf(context).top),
          const PageHeader(title: 'YouTube Music'),
          Expanded(
            child: AnimatedBuilder(
              animation: session,
              builder: (context, _) => ListView(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, kBottomInset),
                children: [
                  Text(
                    'Signing in opens the Google page itself; Sora keeps only '
                    'the session cookies, never the password. With them the '
                    'streams of the account play and its library loads.',
                    style: theme.type.md.copyWith(color: theme.colors.text2),
                  ),
                  const SizedBox(height: Space.x6),
                  SettingGroup(
                    title: 'Account',
                    children: [
                      if (!session.signedIn) ...[
                        SettingRow(
                          label: _busy ? 'Signing in…' : 'Sign in with Google',
                          description: 'History, liked songs and playlists '
                              'then load from your account.',
                          onTap: _signIn,
                        ),
                      ] else ...[
                        SettingRow(
                          icon: SoraIconsExtra.artist,
                          label: session.accountName.isEmpty
                              ? 'Signed in'
                              : session.accountName,
                          description: 'Streams resolve with this session.',
                        ),
                        SettingRow(
                          label: 'Sign out',
                          description: 'Forgets the session cookies.',
                          onTap: _signOut,
                        ),
                      ],
                    ],
                  ),
                  if (session.signedIn) ...[
                    const SizedBox(height: Space.x6),
                    SettingGroup(
                      title: 'Liked songs',
                      children: [
                        if (_liked == null)
                          const SettingRow(
                              label: _notLoadedLabel)
                        else if (_liked!.isEmpty)
                          const SettingRow(
                              label: 'No liked songs yet')
                        else ...[
                          SettingRow(
                            label: 'Play all',
                            description:
                                '${_liked!.length} liked songs.',
                            onTap: () => widget.player.load(_liked!),
                          ),
                          for (final track in _liked!.take(10))
                            SettingRow(
                              label: track.title,
                              description: track.artist,
                              onTap: () =>
                                  widget.player.load(_liked!, startIndex: _liked!.indexOf(track)),
                            ),
                        ],
                      ],
                    ),
                    const SizedBox(height: Space.x6),
                    SettingGroup(
                      title: 'Your playlists',
                      children: [
                        if (_playlists == null)
                          const SettingRow(
                              label: _notLoadedLabel)
                        else if (_playlists!.isEmpty)
                          const SettingRow(
                              label: 'No playlists yet')
                        else
                          for (final playlist in _playlists!)
                            SettingRow(
                              label: playlist.title,
                              description: playlist.subtitle,
                              onTap: () => _openPlaylist(playlist),
                            ),
                      ],
                    ),
                    const SizedBox(height: Space.x6),
                    SettingGroup(
                      title: 'History',
                      children: [
                        if (_history == null)
                          const SettingRow(
                              label: _notLoadedLabel)
                        else if (_history!.isEmpty)
                          const SettingRow(
                              label: 'Nothing played yet')
                        else
                          for (final track in _history!.take(10))
                            SettingRow(
                              label: track.title,
                              description: track.artist,
                              onTap: () => widget.player.load([track]),
                            ),
                      ],
                    ),
                  ],
                  if (_error.isNotEmpty) ...[
                    const SizedBox(height: Space.x4),
                    Text(
                      _error,
                      style: theme.type.sm.copyWith(color: theme.colors.accentText),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _notLoadedLabel = 'Loading…';

  Future<void> _openPlaylist(YtmPlaylist playlist) async {
    setState(() => _error = '');
    final tracks = await _client.playlistTracks(playlist.id);
    if (tracks == null || tracks.isEmpty) {
      if (mounted) {
        setState(() => _error = '"${playlist.title}" could not be loaded.');
      }
      return;
    }
    widget.player.load(tracks);
  }
}
