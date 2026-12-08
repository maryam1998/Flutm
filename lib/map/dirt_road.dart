import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'seeded.dart';

/// جاده‌ی خاکیِ نقاشی‌شده: بافتِ خاکِ بدون‌درز (از تصویرِ جاده‌ها) روی یک
/// پهنای ارگانیک و بر پایه‌ی seed (هر جاده شکلِ حاشیه‌ی خودش را دارد).
class DirtRoad {
  DirtRoad._();

  static ui.Image? _tile;
  static Future<void>? _loading;
  static bool get ready => _tile != null;

  static void ensure() {
    _loading ??= _load();
  }

  static Future<void> _load() async {
    try {
      final data = await rootBundle.load('assets/roads/dirt_tile.png');
      final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      _tile = (await codec.getNextFrame()).image;
    } catch (_) {
      // فایل نبود: همان رسمِ رنگیِ قبلی می‌ماند
    }
  }

  static ui.Shader? _shader;
  static double _shaderK = 0;
  static ui.Shader _tileShader(double k) {
    if (_shader == null || (_shaderK - k).abs() > 1e-6) {
      _shaderK = k;
      final m = Float64List.fromList(
          [k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
      _shader = ui.ImageShader(
          _tile!, TileMode.mirror, TileMode.mirror, m,
          filterQuality: FilterQuality.medium);
    }
    return _shader!;
  }

  // کشِ چندضلعیِ هر جاده (با امضای مسیر، تا هر فریم دوباره ساخته نشود)
  static final Map<String, _Shape> _cache = {};

  /// [path] خط‌وسطِ جاده، [width] پهنای بدنه، [key] برای seed و کش،
  /// [grow] ۰..۱ (برای شاخه‌هایی که کم‌کم جاده می‌شوند)، [tint] هماهنگی با محیط.
  static void paint(Canvas c, Path path, double width, String key,
      {double alpha = 1.0,
      bool dark = false,
      Color? tint,
      double detail = 1.0}) {
    if (_tile == null || width <= 0.2 || alpha <= 0.01) return;
    final shape = _shapeFor(path, width, key);
    if (shape == null) return;

    // ۱) سایه/شانه‌ی نرمِ لبه (ماسه‌ی روشن‌تر دورِ جاده)
    final shoulder = Paint()
      ..color = (dark ? const Color(0xFF6B5A3E) : const Color(0xFFEFCB8F))
          .withOpacity(0.55 * alpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(1.2, width * 0.22));
    c.drawPath(shape.outer, shoulder);

    // ۲) بدنه با بافتِ نقاشی‌شده
    final body = Paint()
      ..shader = _tileShader(math.max(0.35, math.min(1.2, width / 60)))
      ..isAntiAlias = true;
    final tt = tint ?? Colors.white;
    final mul = dark
        ? Color.lerp(const Color(0xFF8C8478), tt, 0.12)!
        : Color.lerp(Colors.white, tt, 0.14)!;
    body.colorFilter = ColorFilter.mode(mul, BlendMode.modulate);
    if (alpha < 0.999) {
      c.saveLayer(shape.bounds.inflate(4),
          Paint()..color = Color.fromARGB((255 * alpha).round(), 0, 0, 0));
      c.drawPath(shape.body, body);
      c.restore();
    } else {
      c.drawPath(shape.body, body);
    }

    // ۳) لبه‌ی تیره‌ترِ کم‌رنگ (برجستگیِ حاشیه، مثل نقاشی)
    if (detail > 0.5) {
      final lip = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, width * 0.045)
        ..strokeJoin = StrokeJoin.round
        ..color = (dark ? Colors.black : const Color(0xFF8A5A22))
            .withOpacity(0.28 * alpha);
      c.drawPath(shape.leftEdge, lip);
      lip.color = (dark ? Colors.black : const Color(0xFF8A5A22))
          .withOpacity(0.16 * alpha);
      c.drawPath(shape.rightEdge, lip);

      // ۴) سنگ‌ریزه‌های کوچکِ بر پایه‌ی seed
      final pb = Paint();
      for (final p in shape.pebbles) {
        pb.color = (dark ? const Color(0xFF3B3226) : const Color(0xFF7A5A33))
            .withOpacity(0.5 * alpha);
        c.drawOval(
            Rect.fromCenter(center: p.$1, width: p.$2 * 1.5, height: p.$2),
            pb);
        pb.color = const Color(0xFFFFF0CC).withOpacity(0.35 * alpha);
        c.drawCircle(p.$1 + Offset(-p.$2 * 0.2, -p.$2 * 0.25), p.$2 * 0.28, pb);
      }
    }
  }

  static _Shape? _shapeFor(Path path, double width, String key) {
    final b = path.getBounds();
    final sig =
        '${width.toStringAsFixed(1)}|${b.left.toStringAsFixed(1)},${b.top.toStringAsFixed(1)},${b.right.toStringAsFixed(1)},${b.bottom.toStringAsFixed(1)}';
    final hit = _cache[key];
    if (hit != null && hit.sig == sig) return hit;
    final ms = path.computeMetrics().toList();
    if (ms.isEmpty) return null;
    var len = 0.0;
    for (final m in ms) {
      len += m.length;
    }
    if (len < 2) return null;
    final s = _build(ms, width, key, sig);
    if (_cache.length > 300) _cache.clear();
    _cache[key] = s;
    return s;
  }

  static _Shape _build(
      List<ui.PathMetric> ms, double w, String key, String sig) {
    final rnd = seeded('dirt:$key');
    // فازها و دامنه‌های تصادفیِ نویزِ حاشیه (هر جاده یک‌جور)
    final f1 = 0.011 + rnd() * 0.009, f2 = 0.033 + rnd() * 0.02;
    final p1 = rnd() * 6.28, p2 = rnd() * 6.28, p3 = rnd() * 6.28;
    final q1 = rnd() * 6.28, q2 = rnd() * 6.28;
    final step = math.max(6.0, w * 0.55);

    final L = <Offset>[], R = <Offset>[];
    final peb = <(Offset, double)>[];
    var s0 = 0.0;
    for (final m in ms) {
      for (var d = 0.0; d <= m.length + 0.01; d += step) {
        final tg = m.getTangentForOffset(math.min(d, m.length));
        if (tg == null) continue;
        final s = s0 + d;
        final v = tg.vector;
        final n = Offset(-v.dy, v.dx);
        // نویزِ پهنا (جداگانه برای دو لبه) و کمی ریزش‌ِ مرکز
        final wl = w *
            (0.5 +
                0.13 * math.sin(s * f1 + p1) +
                0.07 * math.sin(s * f2 + p2));
        final wr = w *
            (0.5 +
                0.13 * math.sin(s * f1 + q1 + 1.3) +
                0.07 * math.sin(s * f2 + q2));
        final drift = w * 0.06 * math.sin(s * f1 * 0.6 + p3);
        // سرِ جاده کمی باریک‌تر می‌شود
        final endK = math.min(1.0, math.min(s, 1e9) / (w * 1.2) + 0.35);
        final c = tg.position + n * drift;
        L.add(c - n * wl * endK);
        R.add(c + n * wr * endK);
        // سنگ‌ریزه کنارِ جاده
        if (rnd() < 0.16 * (step / 10).clamp(0.6, 2.0)) {
          final side = rnd() < 0.5 ? -1.0 : 1.0;
          final off = (side < 0 ? wl : wr) * (0.78 + rnd() * 0.5);
          peb.add((c + n * side * off, math.max(1.0, w * (0.03 + rnd() * 0.04))));
        }
      }
      s0 += m.length;
    }
    void smoothInto(Path out, List<Offset> p, {required bool move}) {
      if (p.isEmpty) return;
      if (move) {
        out.moveTo(p.first.dx, p.first.dy);
      } else {
        out.lineTo(p.first.dx, p.first.dy);
      }
      for (var i = 1; i < p.length - 1; i++) {
        final mid = Offset.lerp(p[i], p[i + 1], 0.5)!;
        out.quadraticBezierTo(p[i].dx, p[i].dy, mid.dx, mid.dy);
      }
      if (p.length > 1) out.lineTo(p.last.dx, p.last.dy);
    }

    Path line(List<Offset> p) {
      final o = Path();
      smoothInto(o, p, move: true);
      return o;
    }

    Path loop(List<Offset> a, List<Offset> b) {
      final o = Path();
      smoothInto(o, a, move: true);
      smoothInto(o, b.reversed.toList(), move: false);
      return o..close();
    }

    final body = loop(L, R);
    final cl = <Offset>[], cr = <Offset>[];
    for (var i = 0; i < L.length; i++) {
      final mid = Offset.lerp(L[i], R[i], 0.5)!;
      cl.add(mid + (L[i] - mid) * 1.28);
      cr.add(mid + (R[i] - mid) * 1.28);
    }
    final outer = loop(cl, cr);
    return _Shape(sig, body, outer, line(L), line(R), peb, body.getBounds());
  }
}

class _Shape {
  _Shape(this.sig, this.body, this.outer, this.leftEdge, this.rightEdge,
      this.pebbles, this.bounds);
  final String sig;
  final Path body, outer, leftEdge, rightEdge;
  final List<(Offset, double)> pebbles;
  final Rect bounds;
}
