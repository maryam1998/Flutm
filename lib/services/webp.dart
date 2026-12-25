import 'dart:typed_data';

import 'webp_io.dart' if (dart.library.js_interop) 'webp_web.dart' as impl;

bool isWebp(Uint8List b) =>
    b.length > 12 &&
    b[0] == 0x52 &&
    b[1] == 0x49 &&
    b[8] == 0x57 &&
    b[9] == 0x45 &&
    b[10] == 0x42 &&
    b[11] == 0x50;

/// فشرده‌سازی WebP با موتورِ خودِ سیستم (اندروید/مرورگر).
/// اگر نشد یا حجم کم نشد، همان بایت‌های ورودی برمی‌گردد.
Future<Uint8List> toWebp(Uint8List bytes, {int quality = 80}) async {
  if (isWebp(bytes)) return bytes;
  try {
    final out = await impl.encodeWebp(bytes, quality);
    if (out != null && isWebp(out) && out.length < bytes.length) return out;
  } catch (_) {}
  return bytes;
}
