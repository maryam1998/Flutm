import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// پل‌هایی که کاربر روی مسیرها می‌گذارد.
/// ذخیره: MapState.extra['bridges'] = [{key: مسیر, t: ۰..۱ روی مسیر}]
class UserBridges {
  UserBridges._();

  /// مسیرهای کشیده‌شده در آخرین فریم (کلید → خط‌وسط)
  static final Map<String, ui.Path> paths = {};
  static ui.Image? _img;
  static Future<void>? _loading;
  static const double width = 78;

  static Future<void> _load() async {
    try {
      final d = await rootBundle.load('assets/world/bridge_wood.png');
      final codec = await ui.instantiateImageCodec(
          d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      _img = (await codec.getNextFrame()).image;
    } catch (_) {}
  }

  static ui.Tangent? tangent(String key, double t) {
    final p = paths[key];
    if (p == null) return null;
    for (final m in p.computeMetrics()) {
      return m.getTangentForOffset(m.length * t.clamp(0.0, 1.0));
    }
    return null;
  }

  /// نزدیک‌ترین نقطه‌ی مسیرها به [o] (در فاصله‌ی [maxD])
  static ({String key, double t})? snap(ui.Offset o, double maxD) {
    ({String key, double t})? best;
    var bd = maxD;
    for (final e in paths.entries) {
      for (final m in e.value.computeMetrics()) {
        for (var d = 0.0; d <= m.length; d += 6) {
          final tg = m.getTangentForOffset(d);
          if (tg == null) continue;
          final dist = (tg.position - o).distance;
          if (dist < bd) {
            bd = dist;
            best = (key: e.key, t: d / m.length);
          }
        }
        break;
      }
    }
    return best;
  }

  /// بعد از کشیدنِ هر مسیر و قبل از قدم‌ها صدا زده می‌شود
  static void paintOn(
      ui.Canvas c, String key, ui.Path path, Object? list, bool dark) {
    paths[key] = path;
    if (list is! List) return;
    _loading ??= _load();
    final img = _img;
    if (img == null) return;
    for (final b in list) {
      if (b is! Map || b['key'] != key) continue;
      final tg = tangent(key, (b['t'] as num?)?.toDouble() ?? 0.5);
      if (tg == null) continue;
      var a = math.atan2(tg.vector.dy, tg.vector.dx);
      if (a > math.pi / 2) a -= math.pi;
      if (a <= -math.pi / 2) a += math.pi;
      // محورِ تصویرِ پل حدودِ ۳۰ درجه رو به بالا-راست است؛ برای سراشیبیِ دیگر آینه می‌شود
      const axis = 0.52;
      final flip = a > 0;
      final h = width * img.height / img.width;
      c.save();
      c.translate(tg.position.dx, tg.position.dy);
      c.rotate(flip ? a - axis : a + axis);
      if (flip) c.scale(-1, 1);
      c.drawImageRect(
          img,
          ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          ui.Rect.fromCenter(center: ui.Offset.zero, width: width, height: h),
          ui.Paint()
            ..filterQuality = ui.FilterQuality.medium
            ..colorFilter = dark
                ? const ui.ColorFilter.mode(
                    ui.Color(0xFFD8D4CC), ui.BlendMode.modulate)
                : null);
      c.restore();
    }
  }
}
