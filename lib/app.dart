/// The app shell: theme host, navigation and the player above everything.
///
/// The theme change is the site's circular reveal, rebuilt: a clip that opens
/// from the switch. Reduced motion gets a short cross-fade instead.
library;

import 'package:flutter/widgets.dart';

import 'audio/audio_sink.dart';
import 'data/sample_catalogue.dart' as catalogue;
import 'net/provider_client.dart';
import 'design/frost.dart';
import 'design/theme.dart';
import 'design/tokens.dart';
import 'state/player_state.dart';
import 'ui/nav_bar.dart';
import 'ui/player_sheet.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/search_screen.dart';

class SoraApp extends StatefulWidget {
  const SoraApp({super.key});

  @override
  State<SoraApp> createState() => _SoraAppState();
}

class _SoraAppState extends State<SoraApp> {
  final PlayerController _player = PlayerController(
    sink: JustAudioSink(),
    client: ProviderClient(),
  );
  ThemeMode _mode = ThemeMode.light;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    // Something to play from the first frame; a provider replaces it.
    _player.load(
      [catalogue.featured, ...catalogue.recentlyPlayed],
      startIndex: 0,
    );
    _player.setLyrics(catalogue.featuredLyrics);
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  void _toggleTheme() {
    setState(() {
      _mode = _mode == ThemeMode.light ? ThemeMode.night : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final colors =
        _mode == ThemeMode.light ? SoraColors.light : SoraColors.night;

    return SoraTheme(
      colors: colors,
      // Honours the OS setting, as `prefers-reduced-motion` does on the site.
      reducedMotion: media.disableAnimations,
      child: FrostQuality(
        // Transparency off (or a low-end device) drops every blur to a tint.
        blurEnabled: !media.highContrast,
        child: Builder(
          builder: (context) {
            final theme = SoraTheme.of(context);
            return AnimatedContainer(
              duration: theme.motion(Motion.d3),
              curve: Motion.ease,
              color: colors.surface,
              child: DefaultTextStyle(
                style: theme.type.md,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _Screens(
                          tab: _tab,
                          player: _player,
                          onToggleTheme: _toggleTheme,
                          mode: _mode,
                        ),
                      ),
                      // Nav sits above the content, frosted, outside the
                      // scrolling area so it never repaints with it.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PlayerSheet(controller: _player),
                            SoraNavBar(
                              index: _tab,
                              onChanged: (i) => setState(() => _tab = i),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Keeps each tab's scroll position without rebuilding the others.
class _Screens extends StatelessWidget {
  const _Screens({
    required this.tab,
    required this.player,
    required this.onToggleTheme,
    required this.mode,
  });

  final int tab;
  final PlayerController player;
  final VoidCallback onToggleTheme;
  final ThemeMode mode;

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: tab,
      children: [
        HomeScreen(player: player, onToggleTheme: onToggleTheme, mode: mode),
        SearchScreen(player: player),
        LibraryScreen(player: player),
      ],
    );
  }
}
