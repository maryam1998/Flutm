import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

/// جاده‌ی خاکیِ اهداف اصلی: خودِ نقاشیِ جاده (assets/roads/road_strip.png، بریده‌شده
/// از تصویرِ جاده‌هایی که داده شده) مثل یک نوارِ تصویری روی خط‌وسطِ مسیر خم می‌شود؛
/// لبه‌ی برجسته‌ی تیره، شانه‌ی روشنِ شن، ردِ پا و سنگ‌ریزه همان نقاشی است.
/// (شاخه و زیرشاخه جاده‌ی خاکی نیستند؛ آن‌ها نقطه‌چین + فلش‌اند.)
class DirtRoad {
  DirtRoad._();

  static ui.Image? _strip;
  static Future<void>? _loading;
  static bool get ready => _strip != null;

  static void ensure() {
    _loading ??= _load();
  }

  static Future<void> _load() async {
    try {
      final data = await rootBundle.load('assets/roads/road_strip.png');
      final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      _strip = (await codec.getNextFrame()).image;
    } catch (_) {
      // فایل نبود: رسمِ رنگیِ ساده می‌ماند
    }
  }

  static ui.Shader? _shader;
  static ui.Shader _stripShader() {
    return _shader ??= ui.ImageShader(
        _strip!,
        TileMode.mirror, // در طولِ جاده آینه (بدونِ درز)؛ لبه‌ها در عرض ثابت‌اند
        TileMode.clamp,
        Float64List.fromList(
            [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
        filterQuality: FilterQuality.medium);
  }

  static final Map<String, _Mesh> _cache = {};

  /// [path] خط‌وسطِ جاده، [width] پهنای جاده (بدنه)، [key] برای کش.
  static void paint(Canvas c, Path path, double width, String key,
      {double alpha = 1.0,
      bool dark = false,
      Color? tint,
      double detail = 1.0}) {
    if (_strip == null || width <= 0.2 || alpha <= 0.01) return;
    final mesh = _meshFor(path, width, key);
    if (mesh == null) return;

    // سایه‌ی نرمِ زیرِ جاده (نور از بالا-چپ ← سایه کمی به پایین-راست)
    if (detail > 0.5) {
      c.drawPath(
          path.shift(Offset(width * 0.05, width * 0.10)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * 0.95
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFF503C28).withValues(alpha: 0.16 * alpha)
            ..maskFilter =
                MaskFilter.blur(BlurStyle.normal, math.max(1.0, width * 0.16)));
    }

    final tt = tint ?? Colors.white;
    final mul = dark
        ? Color.lerp(const Color(0xFF8C8478), tt, 0.10)!
        : Color.lerp(Colors.white, tt, 0.07)!;
    final paint = Paint()
      ..shader = _stripShader()
      ..isAntiAlias = true
      ..colorFilter = ColorFilter.mode(mul, BlendMode.modulate);
    if (alpha < 0.999) {
      c.saveLayer(mesh.bounds.inflate(4),
          Paint()..color = Color.fromARGB((255 * alpha).round(), 0, 0, 0));
      c.drawVertices(mesh.v, BlendMode.modulate, paint);
      c.restore();
    } else {
      c.drawVertices(mesh.v, BlendMode.modulate, paint);
    }
  }

  static _Mesh? _meshFor(Path path, double width, String key) {
    final b = path.getBounds();
    final sig =
        '${width.toStringAsFixed(1)}|${b.left.toStringAsFixed(1)},${b.top.toStringAsFixed(1)},${b.right.toStringAsFixed(1)},${b.bottom.toStringAsFixed(1)}';
    final hit = _cache[key];
    if (hit != null && hit.sig == sig) return hit;
    final m = _build(path, width, sig, key);
    if (m == null) return null;
    if (_cache.length > 200) _cache.clear();
    _cache[key] = m;
    return m;
  }

  static _Mesh? _build(Path path, double width, String sig, String key) {
    final ms = path.computeMetrics().toList();
    if (ms.isEmpty) return null;
    final img = _strip!;
    final stripH = img.height.toDouble();
    // پهنای کلِ نقاشی (با شانه‌ها) کمی بیشتر از «بدنه» است
    final full = width * 1.35;
    final pxPerUnit = stripH / full;
    final seed = key.hashCode & 0xFFFF;
    final pos = <double>[];
    final tex = <double>[];
    final col = <int>[];
    final idx = <int>[];
    Rect? bounds;

    for (final m in ms) {
      final len = m.length;
      if (len < 3) continue;
      final p0 = m.getTangentForOffset(0)!.position;
      final p1 = m.getTangentForOffset(len)!.position;
      // همیشه از چپ به راست نمونه می‌گیریم تا لبه‌ی برجسته‌ی تیره بالا بماند
      // (نورِ ثابت از بالا-چپ، مثل بقیه‌ی نقشه)
      final rev = p0.dx > p1.dx;
      final step = math.max(2.5, full * 0.30);
      final n = math.max(2, (len / step).ceil());
      final base = pos.length ~/ 4; // هر نمونه ۲ رأس
      for (var i = 0; i <= n; i++) {
        final d = len * i / n;
        final dd = rev ? len - d : d;
        final tg = m.getTangentForOffset(dd);
        if (tg == null) continue;
        var v = tg.vector;
        if (rev) v = -v;
        final vl = v.distance;
        if (vl < 1e-6) continue;
        final nn = Offset(-v.dy / vl, v.dx / vl);
        // سرها باریک‌تر و محو، و کمی نوسانِ طبیعیِ پهنا
        final endD = math.min(d, len - d);
        final ramp = _smooth(endD / (full * 1.1));
        final wob = 1.0 +
            0.06 * math.sin(d * 0.035 + seed) +
            0.04 * math.sin(d * 0.091 + seed * 0.7);
        final hw = full * 0.5 * wob * (0.55 + 0.45 * ramp);
        final cpt = tg.position;
        final l = cpt - nn * hw;
        final r = cpt + nn * hw;
        final u = d * pxPerUnit;
        pos.addAll([l.dx, l.dy, r.dx, r.dy]);
        tex.addAll([u, 0, u, stripH]);
        final a = (255 * (0.08 + 0.92 * ramp)).round().clamp(0, 255);
        final argb = (a << 24) | 0x00FFFFFF;
        col.addAll([argb, argb]);
        final rect = Rect.fromPoints(l, r);
        bounds = bounds == null ? rect : bounds.expandToInclude(rect);
      }
      // مثلث‌ها (نوار): رأس‌ها جفت‌جفت (چپ، راست)
      final count = pos.length ~/ 2 - base * 2;
      for (var k = 0; k + 3 < count; k += 2) {
        final a0 = base * 2 + k;
        idx.addAll([a0, a0 + 1, a0 + 2, a0 + 1, a0 + 3, a0 + 2]);
      }
    }
    if (idx.isEmpty || bounds == null) return null;
    final v = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.fromList(pos),
      textureCoordinates: Float32List.fromList(tex),
      colors: Int32List.fromList(col),
      indices: Uint16List.fromList(idx),
    );
    return _Mesh(sig, v, bounds);
  }

  static double _smooth(double x) {
    final t = x.clamp(0.0, 1.0).toDouble();
    return t * t * (3 - 2 * t);
  }
}

class _Mesh {
  _Mesh(this.sig, this.v, this.bounds);
  final String sig;
  final ui.Vertices v;
  final Rect bounds;
}
