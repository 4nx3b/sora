/// The canvas-style video background (FEATURES.md, "Canvas / artist video"):
/// a real video-only stream out of the track's own player response — the
/// smallest video format it offers — muted and looped in the player's art
/// place. A `video_player` controller owns the stream; when it cannot open or
/// decode, this renders nothing and the drawn key art stays.
library;

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import '../design/tokens.dart';

class VideoCanvas extends StatefulWidget {
  const VideoCanvas({super.key, required this.url, this.borderRadius});

  final String url;

  /// The rounding the drawn art uses; the video takes it over.
  final BorderRadius? borderRadius;

  @override
  State<VideoCanvas> createState() => _VideoCanvasState();
}

class _VideoCanvasState extends State<VideoCanvas> {
  VideoPlayerController? _controller;

  @override
  void initState() {
    super.initState();
    _open(widget.url);
  }

  @override
  void didUpdateWidget(VideoCanvas old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      final oldController = _controller;
      _controller = null;
      // The old controller disposes off the frame path: the platform view it
      // owns is still mounted in this build.
      oldController?.dispose();
      _open(widget.url);
    }
  }

  Future<void> _open(String url) async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      // Canvas behaviour: a muted loop behind the music — the audio stream
      // stays the player's own.
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on Object {
      // A format this device refuses, or the URL expired between the player
      // response and here: the drawn art stays, the video was never promised.
      await controller.dispose();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return const SizedBox.shrink();

    final radius = widget.borderRadius ?? Radii.lgAll;
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: controller.value.size.width,
            height: controller.value.size.height,
            child: VideoPlayer(controller),
          ),
        ),
      ),
    );
  }
}
