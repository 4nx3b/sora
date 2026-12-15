/// The player: a mini pill that expands into a full frosted sheet.
///
/// One drag controller drives the whole transition (sheet offset, scrim,
/// artwork size and the pill's fade), so there is a single clock to scrub and
/// a single end state under reduced motion. The artwork is the shared element:
/// it grows from the pill into the sheet rather than cross-fading. Opening
/// settles on Mornye's standard spring; closing lands with the weight of its
/// landing spring, a few points past the resting place and back (GPL-3.0,
/// see NOTICE). In the iOS style the surfaces themselves are Liquid Glass
/// (FrostPane defers to lib/design/ios_glass.dart when that style is up).
library;

import 'package:flutter/widgets.dart' hide RepeatMode;

import '../bridge/models.dart';
import '../data/sample_catalogue.dart';
import '../design/frost.dart';
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../net/provider_client.dart';
import '../state/player_state.dart';
import '../state/settings_state.dart';
import 'icons.dart';
import 'key_art.dart';
import 'lyrics_view.dart';
import 'seek_bar.dart';
import 'video_background.dart';

class PlayerSheet extends StatefulWidget {
  const PlayerSheet({
    super.key,
    required this.controller,
    this.settings,
    this.collapsedBottom = 0,
  });

  final PlayerController controller;

  /// The settings, for the canvas video background's switch; without them
  /// (tests) the canvas never resolves and the drawn art stays.
  final SettingsController? settings;

  /// Space below the collapsed pill, so it sits above the tab bar instead of
  /// covering it and taking its taps. The expanded sheet ignores it.
  final double collapsedBottom;

  @override
  State<PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<PlayerSheet>
    with SingleTickerProviderStateMixin {
  /// 0 = pill, 1 = full sheet. Drag and taps both write here.
  late final AnimationController _expand = AnimationController(
    vsync: this,
    duration: Motion.swap,
  );

  bool _showLyrics = false;

  /// The canvas video background (FEATURES.md, "Canvas / artist video"):
  /// the current track's own video, resolved once per track when the switch
  /// is on, rendered in the art's place. Null keeps the drawn art.
  String? _canvasUrl;
  String? _canvasTrackId;
  ProviderClient? _canvasClient;

  void _maybeResolveCanvas(Track track) {
    if (widget.settings?.canvas != true) {
      _canvasUrl = null;
      return;
    }
    if (_canvasTrackId == track.id) return;
    _canvasTrackId = track.id;
    _canvasUrl = null;
    _resolveCanvas(track);
  }

  Future<void> _resolveCanvas(Track track) async {
    final client = _canvasClient ??= ProviderClient();
    final url = await client.videoUrl(track);
    if (!mounted || _canvasTrackId != track.id) return;
    if (url == null) return;
    setState(() => _canvasUrl = url);
  }

  @override
  void dispose() {
    _canvasClient?.close();
    _expand.dispose();
    super.dispose();
  }

  void _open() {
    springTo(
      _expand,
      1,
      spec: SoraSprings.standard,
      reducedMotion: SoraTheme.of(context).reducedMotion,
    );
  }

  void _close() {
    springTo(
      _expand,
      0,
      spec: SoraSprings.landing,
      reducedMotion: SoraTheme.of(context).reducedMotion,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_expand, widget.controller]),
      builder: (context, _) {
        final snapshot = widget.controller.snapshot;
        if (snapshot.current == null) return const SizedBox.shrink();
        final t = Motion.ease.transform(_expand.value);
        // One resolve per track while the canvas switch is on; the call is
        // async and its result lands through setState, never during build.
        _maybeResolveCanvas(snapshot.current!);

        return Stack(
          fit: StackFit.expand,
          children: [
            if (t > 0.01)
              Positioned.fill(
                child: FrostScrim(opacity: t, onDismiss: _close),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: t < 0.5 ? widget.collapsedBottom : 0,
              child: GestureDetector(
                onVerticalDragUpdate: (d) {
                  final height = MediaQuery.sizeOf(context).height;
                  _expand.value =
                      (_expand.value - d.primaryDelta! / (height * 0.8))
                          .clamp(0.0, 1.0);
                },
                onVerticalDragEnd: (d) {
                  final fling = d.primaryVelocity ?? 0;
                  if (fling < -200) {
                    _open();
                  } else if (fling > 200) {
                    _close();
                  } else {
                    _expand.value > 0.5 ? _open() : _close();
                  }
                },
                child: t < 0.5
                    ? _MiniPill(
                        snapshot: snapshot,
                        controller: widget.controller,
                        opacity: 1 - t * 2,
                        onOpen: _open,
                      )
                    : _FullPlayer(
                        snapshot: snapshot,
                        controller: widget.controller,
                        t: (t - 0.5) * 2,
                        showLyrics: _showLyrics,
                        canvasUrl: _canvasUrl,
                        onToggleLyrics: () {
                          setState(() => _showLyrics = !_showLyrics);
                          // Opening the pane with nothing to show: look the
                          // current track up through the lyric sources once.
                          if (_showLyrics &&
                              widget.controller.lyrics.isEmpty &&
                              widget.controller.current != null) {
                            widget.controller.refreshLyrics();
                          }
                        },
                        onClose: _close,
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The collapsed player: artwork, title, one transport control.
class _MiniPill extends StatelessWidget {
  const _MiniPill({
    required this.snapshot,
    required this.controller,
    required this.opacity,
    required this.onOpen,
  });

  final PlayerSnapshot snapshot;
  final PlayerController controller;
  final double opacity;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final track = snapshot.current!;
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    // The pill's fade on open/collapse. Glass must not sit under an Opacity —
    // liquidum's glass has to paint into the root layer to read what is
    // behind it — so in the iOS style the pill shows and hides instead of
    // fading (liquidum's own `visible` morph is for glass the app creates on
    // the fly; the pill is a standing surface, and the sheet rising over it
    // carries the transition).
    final shown = opacity.clamp(0.0, 1.0) > 0.02;

    final pill = Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Space.x2),
      child: FrostPane(
        tier: FrostTier.header,
        borderRadius: Radii.lgAll,
        child: Semantics(
          button: true,
          label: 'Open player: ${track.title} by ${track.artist}',
          child: Pressable(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.all(Space.x2),
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: KeyArt(
                      seed: artSeed(track.id),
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
                          style: theme.type.sm
                              .copyWith(fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          track.artist,
                          style: theme.type.xs.copyWith(color: c.text3),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.x2),
                  _TransportButton(
                    icon: snapshot.playing
                        ? SoraIcons.pause
                        : SoraIcons.play,
                    label: snapshot.playing ? 'Pause' : 'Play',
                    onPressed: controller.togglePlay,
                    size: 44,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (theme.isIos) {
      return Visibility(
        visible: shown,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        child: pill,
      );
    }
    return Opacity(opacity: shown ? opacity : 0.0, child: pill);
  }
}

/// The expanded player, full height, over a veil of the artwork.
class _FullPlayer extends StatelessWidget {
  const _FullPlayer({
    required this.snapshot,
    required this.controller,
    required this.t,
    required this.showLyrics,
    required this.canvasUrl,
    required this.onToggleLyrics,
    required this.onClose,
  });

  final PlayerSnapshot snapshot;
  final PlayerController controller;
  final double t;
  final bool showLyrics;

  /// The canvas video background's URL, when the switch is on and the
  /// track's own video resolved; null keeps the drawn art.
  final String? canvasUrl;
  final VoidCallback onToggleLyrics;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
    final track = snapshot.current!;
    final media = MediaQuery.of(context);
    final gutter = Space.gutter(media.size.width);

    return SizedBox(
      height: media.size.height,
      child: FrostPane(
        tier: FrostTier.veil,
        borderRadius: const BorderRadius.vertical(top: Radii.xl),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Column(
              children: [
                // Grab handle + close, so the sheet can be dismissed by tap too.
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.x3),
                  child: Row(
                    children: [
                      _TransportButton(
                        icon: SoraIcons.chevronDown,
                        label: 'Close player',
                        onPressed: onClose,
                        size: 44,
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            track.provider == 'sample'
                                ? 'NOW PLAYING'
                                : track.provider.toUpperCase(),
                            style: theme.type.kicker.copyWith(color: c.text3),
                          ),
                        ),
                      ),
                      _TransportButton(
                        icon: SoraIcons.lyrics,
                        label: showLyrics ? 'Hide lyrics' : 'Show lyrics',
                        onPressed: onToggleLyrics,
                        size: 44,
                        active: showLyrics,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child: showLyrics
                        ? LyricsView(
                            lyrics: controller.lyrics,
                            positionMs: snapshot.positionMs,
                            onSeek: controller.seekTo,
                          )
                        : _Artwork(
                            track: track,
                            playing: snapshot.playing,
                            canvasUrl: canvasUrl,
                          ),
                  ),
                ),
                const SizedBox(height: Space.x5),
                // The display face carries the title: one bold thing per view.
                KineticHeadline(
                  text: track.title,
                  style: theme.type.display,
                ),
                const SizedBox(height: Space.x2),
                Text(
                  track.album == null
                      ? track.artist
                      : '${track.artist} — ${track.album}',
                  style: theme.type.lg.copyWith(color: c.text2),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: Space.x6),
                SeekBar(
                  positionMs: snapshot.positionMs,
                  durationMs: snapshot.durationMs,
                  playing: snapshot.playing,
                  onSeek: controller.seekTo,
                ),
                const SizedBox(height: Space.x4),
                _Transport(snapshot: snapshot, controller: controller),
                const SizedBox(height: Space.x6),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Artwork with the waveform behind it — the one continuous animation. With
/// the canvas on and the track's own video resolved, the video takes the
/// art's place: a real stream, muted and looped, not an animation drawn to
/// look like one.
class _Artwork extends StatelessWidget {
  const _Artwork({
    required this.track,
    required this.playing,
    this.canvasUrl,
  });

  final Track track;
  final bool playing;
  final String? canvasUrl;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Waveform(playing: playing, height: 120),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: canvasUrl != null
                ? AspectRatio(
                    aspectRatio: 1,
                    child: VideoCanvas(url: canvasUrl!),
                  )
                : KeyArt(
                    seed: artSeed(track.id),
                    title: track.title,
                    aspectRatio: 1,
                    borderRadius: Radii.lgAll,
                  ),
          ),
        ),
      ],
    );
  }
}

class _Transport extends StatelessWidget {
  const _Transport({required this.snapshot, required this.controller});

  final PlayerSnapshot snapshot;
  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _TransportButton(
          icon: SoraIcons.shuffle,
          label: snapshot.shuffle ? 'Shuffle on' : 'Shuffle off',
          onPressed: controller.toggleShuffle,
          size: 44,
          active: snapshot.shuffle,
        ),
        _TransportButton(
          icon: SoraIcons.skipPrevious,
          label: 'Previous track',
          onPressed: controller.previous,
          size: 48,
        ),
        // The primary control, in the accent, pressing into depth.
        PressButton(
          primary: true,
          minSize: 64,
          semanticLabel: snapshot.playing ? 'Pause' : 'Play',
          onPressed: controller.togglePlay,
          child: SoraIcon(
            snapshot.playing ? SoraIcons.pause : SoraIcons.play,
            size: 26,
            // Vermilion fill takes ink, as --color-on-accent does.
            color: const Color(0xFF14130F),
          ),
        ),
        _TransportButton(
          icon: SoraIcons.skipNext,
          label: 'Next track',
          onPressed: controller.next,
          size: 48,
        ),
        _TransportButton(
          icon: snapshot.repeat == RepeatMode.one
              ? SoraIcons.repeatOne
              : SoraIcons.repeat,
          label: switch (snapshot.repeat) {
            RepeatMode.off => 'Repeat off',
            RepeatMode.all => 'Repeat all',
            RepeatMode.one => 'Repeat one',
          },
          onPressed: controller.cycleRepeat,
          size: 44,
          active: snapshot.repeat != RepeatMode.off,
        ),
      ],
    );
  }
}

/// A bordered round control. 44px minimum, visible focus ring, accent tint when
/// its mode is on — state shown by more than colour (the icon changes too).
class _TransportButton extends StatelessWidget {
  const _TransportButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.size,
    this.active = false,
  });

  final SoraIconData icon;
  final String label;
  final VoidCallback onPressed;
  final double size;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;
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
              child: AnimatedContainer(
                duration: theme.motion(Motion.d2),
                curve: Motion.ease,
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: active ? c.accentWash : null,
                  borderRadius: Radii.pillAll,
                  border: Border.all(
                    color: focused
                        ? c.focus
                        : (active ? c.accentText : c.borderStrong),
                    width: focused ? 2 : 1,
                  ),
                ),
                child: Center(
                  child: SoraIcon(
                    icon,
                    size: size * 0.42,
                    color: active ? c.accentText : c.text2,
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
