import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'mirror_video.dart';

/// یک عکسِ نمایشگر: یا [bytes] (عکسِ کاربر) یا [scene] (تصویرِ آماده)
class ViewerPhoto {
  const ViewerPhoto({this.bytes, this.scene, this.video, this.caption = ''});
  final String? video; // مرجعِ ویدیوی کاربر
  final Uint8List? bytes;
  final Widget? scene;
  final String caption;
}

/// نمایشگرِ تمام‌صفحه مثلِ گالری: زوم با دو انگشت یا دو ضربه، ورق‌زدن به بعدی و قبلی.
/// اگر کاربر «ویرایش» را بزند، شماره‌ی همان عکس برگردانده می‌شود.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.photos, required this.initial});
  final List<ViewerPhoto> photos;
  final int initial;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _zoomed = false;
  int _fingers = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int step) => _pages.animateToPage(_index + step,
      duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final caption = widget.photos[_index].caption;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(children: [
            Row(children: [
              IconButton(
                tooltip: 'بستن',
                color: Colors.white,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Text('${_index + 1} / ${widget.photos.length}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white)),
              ),
              IconButton(
                tooltip: 'ویرایشِ عکس',
                color: Colors.white,
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.pop(context, _index),
              ),
            ]),
            Expanded(
              child: Listener(
                onPointerDown: (_) => setState(() => _fingers++),
                onPointerUp: (_) => setState(() => _fingers--),
                onPointerCancel: (_) => setState(() => _fingers--),
                child: PageView.builder(
                  controller: _pages,
                  // هنگامِ زوم، کشیدنِ انگشت عکس را جابه‌جا می‌کند نه صفحه را
                  physics: _zoomed || _fingers > 1
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  itemCount: widget.photos.length,
                  onPageChanged: (i) => setState(() {
                    _index = i;
                    _zoomed = false;
                  }),
                  itemBuilder: (_, i) => _ZoomPage(
                    photo: widget.photos[i],
                    onZoom: (z) {
                      if (z != _zoomed) setState(() => _zoomed = z);
                    },
                  ),
                ),
              ),
            ),
            if (caption.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(caption,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: Colors.white)),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'قبلی',
                  color: Colors.white,
                  disabledColor: Colors.white24,
                  icon: const Icon(Icons.chevron_left, size: 32),
                  onPressed: _index > 0 ? () => _go(-1) : null,
                ),
                IconButton(
                  tooltip: 'بعدی',
                  color: Colors.white,
                  disabledColor: Colors.white24,
                  icon: const Icon(Icons.chevron_right, size: 32),
                  onPressed: _index < widget.photos.length - 1
                      ? () => _go(1)
                      : null,
                ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

class _ZoomPage extends StatefulWidget {
  const _ZoomPage({required this.photo, required this.onZoom});
  final ViewerPhoto photo;
  final ValueChanged<bool> onZoom;

  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  final _zoom = TransformationController();
  Offset _tap = Offset.zero;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(_changed);
  }

  void _changed() => widget.onZoom(_zoom.value.getMaxScaleOnAxis() > 1.01);

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  /// دو ضربه: زوم روی همان نقطه یا برگشت به اندازه‌ی اول
  void _doubleTap() {
    const s = 2.5;
    _zoom.value = _zoom.value.getMaxScaleOnAxis() > 1.01
        ? Matrix4.identity()
        : Matrix4(s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, -_tap.dx * (s - 1),
            -_tap.dy * (s - 1), 0, 1);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.photo.bytes;
    final video = widget.photo.video;
    if (video != null) return MirrorVideo(video, full: true);
    return GestureDetector(
      onDoubleTapDown: (d) => _tap = d.localPosition,
      onDoubleTap: _doubleTap,
      child: InteractiveViewer(
        transformationController: _zoom,
        maxScale: 5,
        child: SizedBox.expand(
          child: bytes != null
              ? Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true)
              : Center(
                  child:
                      AspectRatio(aspectRatio: 4 / 3, child: widget.photo.scene),
                ),
        ),
      ),
    );
  }
}
