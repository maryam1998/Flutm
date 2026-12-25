import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'img_downscale.dart';

const _channel = MethodChannel('phanes/webp');

/// فقط اندروید (MainActivity.kt). بقیه‌ی سیستم‌ها همان JPEG را نگه می‌دارند.
Future<Uint8List?> encodeWebp(Uint8List bytes, int quality) async {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  // اول جهتِ عکس (EXIF) اعمال می‌شود، چون فشرده‌سازِ اندروید آن را نمی‌خواند
  final upright = await downscaleToJpeg(bytes, 1280, 95) ?? bytes;
  return _channel.invokeMethod<Uint8List>(
      'encode', {'bytes': upright, 'quality': quality});
}
