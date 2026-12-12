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

  // مقیاسِ فعلیِ بوم (زوم). سیگمای محوکننده روی صفحه باید محدود بماند؛
  // در زوم زیاد، بلورِ چند صد پیکسلی حافظه‌ی گرافیک را پر می‌کند و صفحه سیاه/هنگ می‌شود.
  static double _zoom = 1.0;

  static Paint _line(Color col, double w, double a, [double blur = 0]) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = w
      ..color = col.withValues(alpha: a.clamp(0.0, 1.0).toDouble());
    if (blur > 0) {
      final cap = 10.0 / _zoom; // حداکثر ~۱۰ پیکسل روی صفحه
      p.maskFilter = MaskFilter.blur(BlurStyle.normal, math.min(blur, cap));
    }
    return p;
  }

  /// [width] پهنای نوار، [p] پیشرفت ۰..۱
  static void paint(Canvas c, Path path, double width, double p, int seed,
      {required bool dark, required bool detail}) {
    if (p <= 0) return;
    try {
      final m = c.getTransform();
      final z = math.sqrt(m[0] * m[0] + m[1] * m[1]);
      _zoom = z.isFinite && z > 0.01 ? z : 1.0;
    } catch (_) {
      _zoom = 1.0;
    }
    WorldSprites.ensure();
    WorldSprites.dark = dark;
    // رنگِ‌آمیزیِ محوِ زمین (بدونِ لبه‌ی سخت)؛ کم‌رنگ تا در شب هاله‌ی روشن نسازد
    final k = dark ? 0.55 : 1.0;
    c.drawPath(
        path,
        _line(const Color(0xFFA8D59A), width * (1.25 + 0.35 * p),
            (0.07 + 0.11 * p) * k, math.max(3.0, width * 0.6)));

    // ── سبز شدنِ خودِ جاده: لکه‌های چمن داخلِ مسیرِ خاکی که با پیشرفت زیادتر،
    // درشت‌تر و به‌هم‌پیوسته‌تر می‌شوند (از وسطِ جاده شروع می‌شود) ──
    final step = detail ? 9.0 : 22.0;
    final cover = math.pow(p, 0.8).toDouble(); // سهمِ جاده که سبز می‌شود
    final blobs = [Path(), Path(), Path()]; // سه ضخامتِ مختلف
    var idx = seed & 0xFFFF;
    for (final m in path.computeMetrics()) {
      for (var d = step * 0.5; d < m.length; d += step) {
        idx++;
        // احتمالِ لکه: از ۰ شروع می‌شود و با p بالا می‌رود؛ در طولِ جاده تکه‌تکه
        final patchy = 0.55 + 0.45 * _h(idx ~/ 7 + 11);
        if (_h(idx * 3 + 1) > cover * patchy * 1.15) continue;
        final tg = m.getTangentForOffset(d);
        if (tg == null) continue;
        final v = tg.vector;
        final n = Offset(-v.dy, v.dx);
        final off = (_h(idx + 5) - 0.5) * width * (0.25 + 0.45 * cover);
        final len = step * (0.7 + 0.9 * _h(idx + 8));
        final a0 = tg.position + n * off - v * (len / 2);
        final a1 = tg.position + n * off + v * (len / 2);
        final g = blobs[(_h(idx + 13) * 3).floor().clamp(0, 2).toInt()];
        g
          ..moveTo(a0.dx, a0.dy)
          ..lineTo(a1.dx, a1.dy);
      }
    }
    final bw = width * (0.16 + 0.12 * cover);
    final kk = dark ? 0.62 : 1.0;
    final soft = detail ? math.max(0.8, width * 0.07) : 0.0;
    final tones = [
      const Color(0xFF5E8F3A),
      const Color(0xFF7FA84A),
      const Color(0xFFA6C766),
    ];
    for (var i = 0; i < 3; i++) {
      c.drawPath(
          blobs[i],
          _line(tones[i], bw * (1.25 - 0.3 * i), (0.50 + 0.18 * cover) * kk, soft));
    }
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
