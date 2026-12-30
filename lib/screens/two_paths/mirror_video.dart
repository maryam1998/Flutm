import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../services/media_blob.dart';
import '../../services/media_kind.dart';

/// ویدیوهای «نمای تصویری»: فقط روی همین دستگاه ذخیره می‌شوند (مرجعِ mblob:).
bool isMirrorVideo(String? v) =>
    v != null &&
    MediaBlob.isRef(v) &&
    MediaKind.videoExts.contains(MediaKind.extOf(v));

/// [full] = false: فریمِ اول با نشانِ پخش (داخلِ قاب)؛ true: پخش‌کننده‌ی تمام‌صفحه
class MirrorVideo extends StatefulWidget {
  const MirrorVideo(this.source, {super.key, this.full = false});
  final String source;
  final bool full;

  @override
  State<MirrorVideo> createState() => _MirrorVideoState();
}

class _MirrorVideoState extends State<MirrorVideo> {
  VideoPlayerController? _video;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(MirrorVideo old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) {
      _video?.dispose();
      _video = null;
      _failed = false;
      _open();
    }
  }

  Future<void> _open() async {
    final ref = widget.source;
    VideoPlayerController? c;
    try {
      final src = await MediaBlob.playableSource(ref);
      if (!mounted || ref != widget.source) return;
      if (src == null) throw StateError('video not found');
      c = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(src))
          : VideoPlayerController.file(File(src));
      await c.initialize();
      // داخلِ قاب بی‌صدا؛ صدا فقط در نمای تمام‌صفحه
      await c.setVolume(widget.full ? 1 : 0);
      if (widget.full) {
        await c.setLooping(true);
      }
      if (!mounted || ref != widget.source) {
        await c.dispose();
        return;
      }
      setState(() => _video = c);
      if (widget.full) await c.play();
    } catch (e) {
      debugPrint('mirror video failed: $e');
      await c?.dispose();
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _video;
    if (c == null) {
      return ColoredBox(
        color: Colors.black87,
        child: Center(
          child: Icon(_failed ? Icons.videocam_off : Icons.videocam_outlined,
              color: Colors.white70, size: 30),
        ),
      );
    }
    if (!widget.full) {
      return Stack(fit: StackFit.expand, children: [
        ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: c.value.size.width,
              height: c.value.size.height,
              child: VideoPlayer(c),
            ),
          ),
        ),
        const Center(
          child: Icon(Icons.play_circle_fill, color: Colors.white70, size: 34),
        ),
      ]);
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (context, v, _) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => v.isPlaying ? c.pause() : c.play(),
        child: Stack(alignment: Alignment.center, children: [
          Center(
            child: AspectRatio(
                aspectRatio: v.aspectRatio, child: VideoPlayer(c)),
          ),
          if (!v.isPlaying)
            const Icon(Icons.play_circle_fill,
                color: Colors.white70, size: 64),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VideoProgressIndicator(c, allowScrubbing: true),
          ),
        ]),
      ),
    );
  }
}
