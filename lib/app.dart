/// The app shell: theme host, navigator, tab bar and the player above both.
///
/// Three things live here and nowhere else:
///   * a `WidgetsApp`, so there is a real `Navigator` for pushed pages
///     (album, artist, queue, settings). Without it every `Navigator.of`
///     call throws and nothing can be opened.
///   * the player, as its own full-screen layer. It must not sit inside the
///     bottom column with the nav bar: `PlayerSheet` expands to the whole
///     screen, and in a `Column` that is unbounded, which breaks the layout of
///     the bar next to it.
///   * the theme, which the whole tree reads.
library;

import 'package:flutter/widgets.dart';

import 'audio/audio_sink.dart';
import 'data/sample_catalogue.dart' as catalogue;
import 'design/frost.dart';
import 'design/theme.dart';
import 'design/tokens.dart';
import 'net/lyrics_client.dart';
import 'net/provider_client.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'state/player_state.dart';
import 'state/settings_state.dart';
import 'ui/nav_bar.dart';
import 'ui/player_sheet.dart';

/// Height the scrolling screens must keep clear at the bottom: nav bar, the
/// mini player above it, and the home indicator.
const double kBottomInset = 180;

class SoraApp extends StatefulWidget {
  const SoraApp({
    super.key,
    this.player,
    this.settings,
    this.homeFeed = true,
  });

  /// Injected by tests; the app builds its own with a real sink and client.
  final PlayerController? player;
  final SettingsController? settings;

  /// Whether the home screen fetches YouTube Music's feed on open. Off in
  /// tests: a network fetch in a widget test leaves a pending timer behind,
  /// which the tester treats as a failure. The app itself keeps it on.
  final bool homeFeed;

  @override
  State<SoraApp> createState() => _SoraAppState();
}

class _SoraAppState extends State<SoraApp> {
  late final PlayerController _player = widget.player ??
      PlayerController(
        sink: JustAudioSink(),
        client: ProviderClient(),
        // LRCLIB lookup when the player's lyrics pane is empty.
        lyrics: LyricsClient(),
      );
  late final SettingsController _settings =
      widget.settings ?? SettingsController();
  late final bool _ownsPlayer = widget.player == null;
  late final bool _ownsSettings = widget.settings == null;

  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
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
    // Only dispose what this widget created; injected controllers belong to
    // their caller.
    if (_ownsPlayer) _player.dispose();
    if (_ownsSettings) _settings.dispose();
    super.dispose();
  }

  void _selectTab(int i) {
    // Tapping the current tab pops back to the top of that tab's stack.
    if (i == _tab) {
      _navigator.currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _settings,
      builder: (context, _) {
        final media = MediaQuery.of(context);
        final colors = SoraColors.forMode(_settings.mode);

        return SoraTheme(
          colors: colors,
          // Some pieces restyle by mode (the Kintsugi icon set), so the mode
          // rides with the theme itself.
          mode: _settings.mode,
          // Honours the OS setting, as `prefers-reduced-motion` does on the site.
          reducedMotion: media.disableAnimations || _settings.reduceMotion,
          child: FrostQuality(
            // Transparency off (or the user's choice) drops every blur to a tint.
            blurEnabled: !media.highContrast && _settings.frostedGlass,
            // Liquid glass is the opt-in surface treatment on top of the blur
            // (lib/design/liquid_glass.dart, from al1h3n/liquid-rust).
            liquidGlass: _settings.liquidGlass,
            child: Builder(
              builder: (context) {
                final theme = SoraTheme.of(context);
                return WidgetsApp(
                  title: 'Sora',
                  color: colors.surface,
                  navigatorKey: _navigator,
                  // No Material/Cupertino: the design system supplies every
                  // surface, so the app is built on WidgetsApp directly.
                  textStyle: theme.type.md,
                  pageRouteBuilder: <T>(settings, builder) =>
                      PageRouteBuilder<T>(
                    settings: settings,
                    pageBuilder: (context, animation, secondary) =>
                        builder(context),
                    transitionsBuilder:
                        (context, animation, secondary, child) {
                      if (SoraTheme.of(context).reducedMotion) return child;
                      final curved = CurvedAnimation(
                        parent: animation,
                        curve: Motion.ease,
                      );
                      return FadeTransition(
                        opacity: curved,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.02),
                            end: Offset.zero,
                          ).animate(curved),
                          child: child,
                        ),
                      );
                    },
                    transitionDuration: theme.motion(Motion.swap),
                    reverseTransitionDuration: theme.motion(Motion.d3),
                  ),
                  home: _Shell(
                    tab: _tab,
                    player: _player,
                    settings: _settings,
                    homeFeed: widget.homeFeed,
                    onSelectTab: _selectTab,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// The home route: screens, then the player, then the nav bar.
///
/// Each is a sibling in one `Stack` so the player can cover the whole screen
/// without the nav bar constraining it.
class _Shell extends StatelessWidget {
  const _Shell({
    required this.tab,
    required this.player,
    required this.settings,
    required this.homeFeed,
    required this.onSelectTab,
  });

  final int tab;
  final PlayerController player;
  final SettingsController settings;
  final bool homeFeed;
  final ValueChanged<int> onSelectTab;

  @override
  Widget build(BuildContext context) {
    final colors = SoraTheme.of(context).colors;
    return Container(
      color: colors.surface,
      child: Stack(
        children: [
          Positioned.fill(
            child: _Screens(
              tab: tab,
              player: player,
              settings: settings,
              homeFeed: homeFeed,
            ),
          ),
          // Nav bar below the player in paint order, so the expanded sheet
          // covers it rather than the tab bar punching through it.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SoraNavBar(index: tab, onChanged: onSelectTab),
          ),
          // The player owns the full screen: with an empty queue it paints
          // nothing, collapsed only the pill at the bottom, expanded it covers
          // everything including the nav bar.
          Positioned.fill(
            child: PlayerSheet(
              controller: player,
              // Nav item row (56) + its bottom padding + the safe area + a gap.
              collapsedBottom: 56 +
                  Space.x3 +
                  Space.x2 +
                  MediaQuery.paddingOf(context).bottom,
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps each tab's scroll position without rebuilding the others.
class _Screens extends StatelessWidget {
  const _Screens({
    required this.tab,
    required this.player,
    required this.settings,
    required this.homeFeed,
  });

  final int tab;
  final PlayerController player;
  final SettingsController settings;
  final bool homeFeed;

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: tab,
      children: [
        HomeScreen(player: player, settings: settings, autoFeed: homeFeed),
        SearchScreen(player: player),
        LibraryScreen(player: player),
        SettingsScreen(settings: settings, player: player),
      ],
    );
  }
}
