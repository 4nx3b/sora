/// The app shell: theme host, navigator, tab bar and the player above both.
///
/// Four things live here and nowhere else:
///   * a `WidgetsApp`, so there is a real `Navigator` for pushed pages
///     (album, artist, queue, settings). Without it every `Navigator.of`
///     call throws and nothing can be opened.
///   * the player, as its own full-screen layer. It must not sit inside the
///     bottom column with the nav bar: `PlayerSheet` expands to the whole
///     screen, and in a `Column` that is unbounded, which breaks the layout of
///     the bar next to it.
///   * the theme, which the whole tree reads.
///   * the tab fade-through: a destination change fades the page out, jumps,
///     and fades the new page in with a scale up from 92 percent on the
///     springs Mornye's shell uses (GPL-3.0, see NOTICE).
library;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:liquidum/liquidum.dart' show GlassBackdrop;

import 'audio/audio_sink.dart';
import 'data/sample_catalogue.dart' as catalogue;
import 'design/frost.dart';
import 'design/motion.dart';
import 'design/scroll_physics.dart';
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
    // The saved settings come back before the first frame where possible;
    // whatever arrives late lands through notifyListeners anyway.
    _settings.restore();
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
        final colors = SoraColors.forMode(_settings.style, dark: _settings.dark);

        return SoraTheme(
          colors: colors,
          // Pieces restyle by it: the iOS style swaps icons and the nav bar
          // wholesale, so the mode rides with the theme itself.
          mode: _settings.style,
          dark: _settings.dark,
          // The user's Liquid Glass tuning (iOS style): tint colour, tint
          // strength and corner scale, carried so every glass surface in the
          // app follows them without each caller knowing.
          tint: _settings.glassTintColor,
          tintStrength: _settings.glassTintStrength,
          radiusScale: _settings.glassRadiusScale,
          // Honours the OS setting, as `prefers-reduced-motion` does on the site.
          reducedMotion: media.disableAnimations || _settings.reduceMotion,
          child: FrostQuality(
            // Transparency off (or the user's choice) drops every blur to a tint.
            blurEnabled: !media.highContrast && _settings.frostedGlass,
            child: Builder(
              builder: (context) {
                final theme = SoraTheme.of(context);
                // Mornye's scrolling on every page — home, search, library,
                // settings and the screens they push: the glide between
                // the ends, the bounce at them (lib/design/scroll_physics.dart).
                // WidgetsApp takes no scrollBehavior of its own (that is
                // MaterialApp's), so the configuration wraps it.
                return ScrollConfiguration(
                  behavior: SoraScrollBehavior(
                    reducedMotion: theme.reducedMotion,
                  ),
                  child: WidgetsApp(
                    title: 'Sora',
                    color: colors.surface,
                    navigatorKey: _navigator,
                    // No Material/Cupertino: the design system supplies every
                    // surface, so the app is built on WidgetsApp directly.
                    textStyle: theme.type.md,
                    // The status bar's ink follows the style's face, not the
                    // system's: a light app on a dark phone would otherwise
                    // show white clock digits on the light background.
                    builder: (context, child) =>
                        AnnotatedRegion<SystemUiOverlayStyle>(
                      value: _settings.dark
                          ? SystemUiOverlayStyle.light
                          : SystemUiOverlayStyle.dark,
                      child: child ?? const SizedBox.shrink(),
                    ),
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
                              begin: Offset(0, theme.isIos ? 0.03 : 0.02),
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
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    return Container(
      color: c.surface,
      child: Stack(
        children: [
          // The pages. They are not the glass's backdrop in the iOS style:
          // the standing glass (mini player, tab bar) reads the constant band
          // below instead, so its colour never follows what scrolls past —
          // and nothing reads the scrolling pages for luminance, which every
          // 50ms was re-snapshotting the whole screen for.
          Positioned.fill(
            child: _Screens(
              tab: tab,
              player: player,
              settings: settings,
              homeFeed: homeFeed,
            ),
          ),
          // The constant band the mini player and the nav bar sit over: a
          // strip of the theme's own surface, so both read constant colour
          // in the light theme and constant colour in the dark — never the
          // content scrolling under them. In the iOS style it is its own
          // GlassBackdrop: the glass over it shares one read of a strip that
          // never changes, so the bar stops sampling the live pages
          // entirely.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: kBottomInset + MediaQuery.paddingOf(context).bottom,
            child: theme.isIos
                ? GlassBackdrop(
                    child: ColoredBox(
                      key: const ValueKey('sora-constant-band'),
                      color: c.surface,
                      child: const SizedBox.expand(),
                    ),
                  )
                : ColoredBox(
                    key: const ValueKey('sora-constant-band'),
                    color: c.surface,
                    child: const SizedBox.expand(),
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

/// The tab pages, with Mornye's fade-through between destinations: the page
/// shown fades out on a short accelerating fade, the stack jumps to the new
/// tab, and the new page fades in while scaling up from 92 percent on the
/// effects spring. A change mid-flight starts from the opacity it has, so
/// quick taps never flash a page in from nothing.
class _Screens extends StatefulWidget {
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
  State<_Screens> createState() => _ScreensState();
}

class _ScreensState extends State<_Screens>
    with SingleTickerProviderStateMixin {
  /// 1 = the current page fully in; the exit runs 1 → 0, the entry 0 → 1.
  late final AnimationController _fade = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _fade.value = 1;
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_Screens old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _fadeToTab();
  }

  void _fadeToTab() {
    if (SoraTheme.of(context).reducedMotion || _fade.value <= 0.01) {
      _fade.value = 1;
      if (mounted && _shown != widget.tab) {
        setState(() => _shown = widget.tab);
      }
      return;
    }
    // Fade out on the short accelerating exit Mornye uses, then in on the
    // effects spring with the scale M3's fade-through carries.
    _fade
      ..duration = const Duration(milliseconds: 90)
      ..animateTo(
        0,
        curve: Motion.easeIn,
      )
      .whenCompleteOrCancel(() {
        if (!mounted) return;
        if (widget.tab != _shown) {
          setState(() => _shown = widget.tab);
        }
        springTo(
          _fade,
          1,
          spec: SoraSprings.effects,
          reducedMotion: false,
        );
      });
  }

  /// The tab the stack is showing (not the one it is fading toward).
  int _shown = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _fade,
      builder: (context, _) {
        final t = _fade.value;
        final scale = 0.92 + 0.08 * t;
        return Opacity(
          opacity: t,
          child: Transform.scale(
            scale: scale,
            // The pages of the tabs not shown are Offstage, not merely not
            // painted by an IndexedStack: RenderIndexedStack does not
            // implement `paintsChild`, so liquidum's "is it drawn" walk
            // (glass sampling what a backdrop holds) read the hidden page as
            // drawn, and the glass on it kept sampling a backdrop that had
            // never painted — a null layer on every 50ms read, on the
            // device a silent error and here a failed test. `Offstage`
            // answers `paintsChild` correctly, so the hidden page's glass
            // sleeps.
            child: Stack(
              fit: StackFit.expand,
              children: [
                Offstage(
                  offstage: _shown != 0,
                  child: HomeScreen(
                      player: widget.player,
                      settings: widget.settings,
                      autoFeed: widget.homeFeed),
                ),
                Offstage(
                  offstage: _shown != 1,
                  child: SearchScreen(player: widget.player),
                ),
                Offstage(
                  offstage: _shown != 2,
                  child: LibraryScreen(player: widget.player),
                ),
                Offstage(
                  offstage: _shown != 3,
                  child: SettingsScreen(
                      settings: widget.settings, player: widget.player),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
