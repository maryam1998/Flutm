import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'water_art.dart';
import 'world_sprites.dart';

/// مسیرِ پیشرفته: خاک کم‌کم به نوارِ چمن با حاشیه، گل و (در پیشرفتِ زیاد) برکه.
class GreenRoad {
  GreenRoad._();

  static double _h(int n) {
    final v = math.sin(n * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  static Paint _line(Color col, double w, double a, [double blur = 0]) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w
      ..color = col.withValues(alpha: a.clamp(0.0, 1.0).toDouble());
    if (blur > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    return p;
  }

  /// [width] پهنای نوار، [p] پیشرفت ۰..۱
  static void paint(Canvas c, Path path, double width, double p, int seed,
      {required bool dark, required bool detail}) {
    if (p <= 0) return;
    WorldSprites.ensure();
    WorldSprites.dark = dark;
    // رنگِ‌آمیزیِ محوِ زمین (بدونِ لبه‌ی سخت)
    final k = dark ? 0.9 : 1.0;
    c.drawPath(
        path,
        _line(const Color(0xFFA8D59A), width * (1.5 + 0.7 * p),
            (0.18 + 0.20 * p) * k, math.max(2.0, width * 0.45)));
    c.drawPath(
        path,
        _line(const Color(0xFF58A869), width * (0.8 + 0.3 * p), 0.22 * p * k,
            math.max(1.5, width * 0.3)));
    if (!detail) return;

    const flowers = ['flower_daisy', 'flower_poppy', 'flower_violet'];
    var i = seed & 0xFFFF;
    for (final m in path.computeMetrics()) {
      // حاشیه‌ی چمن در دو طرف
      for (var d = 8.0; d < m.length - 6; d += 130) {
        i++;
        final tg = m.getTangentForOffset(d);
        if (tg == null) continue;
        final n = Offset(-tg.vector.dy, tg.vector.dx);
        final side = i.isEven ? 1.0 : -1.0;
        final at = tg.position + n * (side * width * (0.52 + 0.12 * _h(i)));
        WorldSprites.draw(c, 'grass_blades', at, (8 + 7 * _h(i + 3)) * (0.5 + 0.5 * p),
            flip: i.isOdd, alpha: p * 1.4, shadow: false);
        // گل‌ها کمی بیرون‌تر
        if (p >= 0.4 && i % 3 == 0) {
          final f = tg.position - n * (side * (width * 0.7 + 8 * _h(i + 9)));
          WorldSprites.draw(c, flowers[i % 3], f, 12 + 9 * _h(i + 5) * p,
              flip: i.isOdd, alpha: p * 1.5, shadowW: 0.3);
        }
        if (p >= 0.6 && i % 5 == 0) {
          final b = tg.position + n * (side * (width * 0.9 + 16));
          WorldSprites.draw(c, i % 10 == 0 ? 'flowers' : 'leaf_bush', b, 18 + 10 * p,
              flip: i.isOdd, alpha: p * 1.4, shadowW: 0.4);
        }
      }
      // برکه‌ی کوچک کنارِ مسیرهای پیشرفته
      if (p >= 0.75 && m.length > 150) {
        final tg = m.getTangentForOffset(m.length * (0.35 + 0.3 * _h(seed & 0xFF)));
        if (tg != null) {
          WaterArt.ensure();
          final n = Offset(-tg.vector.dy, tg.vector.dx);
          final side = seed.isEven ? 1.0 : -1.0;
          WaterArt.pond(c, tg.position + n * (side * (width * 0.6 + 42)),
              44 + 20 * p, p, dark);
        }
      }
    }
  }
}
