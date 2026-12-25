import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// مرورگری که WebP نسازد (مثلِ بعضی نسخه‌های Safari) null برمی‌گرداند.
Future<Uint8List?> encodeWebp(Uint8List bytes, int quality) async {
  final bmp = await web.window
      .createImageBitmap(web.Blob(<JSAny>[bytes.toJS].toJS))
      .toDart;
  try {
    final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement;
    canvas.width = bmp.width;
    canvas.height = bmp.height;
    (canvas.getContext('2d') as web.CanvasRenderingContext2D)
        .drawImage(bmp, 0, 0);
    final done = Completer<web.Blob?>();
    canvas.toBlob(
      ((web.Blob? b) {
        done.complete(b);
      }).toJS,
      'image/webp',
      (quality / 100).toJS,
    );
    final out = await done.future;
    if (out == null || out.type != 'image/webp') return null;
    return (await out.arrayBuffer().toDart).toDart.asUint8List();
  } finally {
    bmp.close();
  }
}
