import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// رودخانه، برکه و پل از روی نقاشی‌های داده‌شده.
/// اگر تصویرها لود نشوند چیزی رسم نمی‌شود (برکه‌ی برداریِ قبلی می‌ماند).
class WaterArt {
  WaterArt._();

  static ui.Image? _sand, _grass, _pond, _bridge;
  static ui.Shader? _sandSh, _grassSh;
  static Future<void>? _loading;

  static void ensure() {
    _loading ??= _load();
  }

  static Future<ui.Image?> _img(String name) async {
    try {
      final d = await rootBundle.load('assets/world/$name.png');
      final codec = await ui.instantiateImageCodec(
          d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _load() async {
    _sand = await _img('river_sand');
    _grass = await _img('river_grass');
    _pond = await _img('pond');
    _bridge = await _img('bridge');
  }

  static ui.Shader _shader(ui.Image i) => ui.ImageShader(
      i,
      ui.TileMode.mirror, // در طولِ رود آینه‌ای تکرار می‌شود (بدونِ درز)
      ui.TileMode.clamp,
      Float64List.fromList(
          [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
      filterQuality: ui.FilterQuality.medium);

  static ui.ColorFilter? _tint(bool dark) => dark
      ? const ui.ColorFilter.mode(ui.Color(0xFFB4AEA6), ui.BlendMode.modulate)
      : null;

  /// نوارِ رود روی خط‌وسطِ [pts]؛ دو سرش باریک و محو می‌شود.
  static void _ribbon(ui.Canvas c, List<ui.Offset> pts, double width,
      ui.Image img, ui.Shader sh, double alpha, bool dark) {
    if (pts.length < 2 || alpha <= 0.01) return;
    final cum = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      cum.add(cum.last + (pts[i] - pts[i - 1]).distance);
    }
    final total = cum.last;
    if (total < 1) return;
    final pos = <ui.Offset>[];
    final tex = <ui.Offset>[];
    final col = <ui.Color>[];
    final ih = img.height.toDouble();
    for (var i = 0; i < pts.length; i++) {
      final d = pts[math.min(i + 1, pts.length - 1)] - pts[math.max(i - 1, 0)];
      final len = d.distance;
      if (len < 1e-6) continue;
      final n = ui.Offset(-d.dy / len, d.dx / len);
      final end =
          (math.min(cum[i], total - cum[i]) / (width * 0.9)).clamp(0.0, 1.0);
      final half = width * 0.5 * (0.45 + 0.55 * end);
      final u = cum[i] * ih / width;
      final color = ui.Color.fromRGBO(
          255, 255, 255, (alpha * end).clamp(0.0, 1.0).toDouble());
      pos
        ..add(pts[i] - n * half)
        ..add(pts[i] + n * half);
      tex
        ..add(ui.Offset(u, 0))
        ..add(ui.Offset(u, ih));
      col
        ..add(color)
        ..add(color);
    }
    c.drawVertices(
        ui.Vertices(ui.VertexMode.triangleStrip, pos,
            textureCoordinates: tex, colors: col),
        ui.BlendMode.modulate,
        ui.Paint()
          ..shader = sh
          ..colorFilter = _tint(dark));
  }

  static void _sprite(ui.Canvas c, ui.Image img, ui.Offset center, double w,
      double alpha, bool dark,
      {double angle = 0}) {
    final h = w * img.height / img.width;
    c.save();
    c.translate(center.dx, center.dy);
    if (angle != 0) c.rotate(angle);
    c.drawImageRect(
        img,
        ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        ui.Rect.fromCenter(center: ui.Offset.zero, width: w, height: h),
        ui.Paint()
          ..filterQuality = ui.FilterQuality.medium
          ..color =
              ui.Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0).toDouble())
          ..colorFilter = dark && identical(img, _pond)
              ? const ui.ColorFilter.mode(
                  ui.Color(0xFFE8EAE6), ui.BlendMode.modulate)
              : _tint(dark));
    c.restore();
  }

  static bool pond(
      ui.Canvas c, ui.Offset center, double w, double alpha, bool dark) {
    final i = _pond;
    if (i == null) return false;
    _sprite(c, i, center, w, alpha, dark);
    return true;
  }

  /// برکه‌ی زنده: موج‌های آرام، برقِ آفتاب روی آب، سایه‌ی ماهی و سنجاقک.
  static bool livePond(ui.Canvas c, ui.Offset center, double w, double alpha,
      double t, int seed, bool dark) {
    if (!pond(c, center, w, alpha, dark)) return false;
    final a = alpha.clamp(0.0, 1.0).toDouble();
    final rx = w * 0.29, ry = w * 0.13;
    final ph = (seed % 97) * 0.37;
    ui.Color white(double o) =>
        ui.Color.fromRGBO(255, 255, 255, (o * a).clamp(0.0, 1.0).toDouble());
    final line = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = math.max(0.5, w * 0.007);
    c.save();
    c.clipPath(ui.Path()
      ..addOval(ui.Rect.fromCenter(
          center: center, width: rx * 2.1, height: ry * 2.1)));
    // ماهی‌ها
    for (var k = 0; k < 2; k++) {
      final q = t * (0.35 + 0.12 * k) * (k == 0 ? 1 : -1) + ph + k * 2.6;
      final dir = k == 0 ? 1.0 : -1.0;
      final p = center +
          ui.Offset(math.cos(q) * rx * 0.62, math.sin(q) * ry * 0.55);
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(
          math.atan2(math.cos(q) * ry * dir, -math.sin(q) * rx * dir));
      final l = w * 0.055;
      final tail = math.sin(t * 7 + k) * l * 0.18;
      final fish = ui.Paint()
        ..color = ui.Color.fromRGBO(20, 70, 95, 0.45 * a);
      c.drawOval(
          ui.Rect.fromCenter(
              center: ui.Offset.zero, width: l, height: l * 0.36),
          fish);
      c.drawPath(
          ui.Path()
            ..moveTo(-l * 0.4, 0)
            ..lineTo(-l * 0.75, -l * 0.2 + tail)
            ..lineTo(-l * 0.75, l * 0.2 + tail)
            ..close(),
          fish);
      c.restore();
    }
    // حلقه‌های موج
    for (var k = 0; k < 3; k++) {
      final u = t * 0.22 + k / 3 + ph;
      final f = u - u.floorToDouble();
      final n = u.floor() * 7 + k * 13 + seed;
      final o = center +
          ui.Offset(math.sin(n * 1.7) * rx * 0.5, math.cos(n * 2.3) * ry * 0.45);
      line.color = white((1 - f) * 0.65);
      c.drawOval(
          ui.Rect.fromCenter(
              center: o, width: w * 0.2 * f, height: w * 0.09 * f),
          line);
    }
    // برقِ آفتاب
    for (var k = 0; k < 7; k++) {
      final b = math.max(0.0, math.sin(t * 1.7 + k * 2.4 + ph));
      final o = center +
          ui.Offset(math.sin(k * 4.1 + ph) * rx * 0.8 + math.sin(t * 0.6 + k) * 2,
              math.cos(k * 2.9 + ph) * ry * 0.7);
      line.color = white(b * 0.8);
      c.drawLine(
          o - ui.Offset(w * 0.018 * b, 0), o + ui.Offset(w * 0.018 * b, 0), line);
    }
    c.restore();
    // سنجاقک
    final d = center +
        ui.Offset(math.sin(t * 0.8 + ph) * rx * 1.1,
            math.sin(t * 1.9 + ph) * ry * 0.6 - w * 0.1);
    final flap = (math.sin(t * 28) * 0.5 + 0.5) * w * 0.012 + w * 0.006;
    for (final side in const [-1.0, 1.0]) {
      c.drawOval(
          ui.Rect.fromCenter(
              center: d + ui.Offset(side * w * 0.016, -flap * 0.4),
              width: w * 0.03,
              height: flap),
          ui.Paint()..color = white(0.75));
    }
    c.drawLine(
        d - ui.Offset(0, w * 0.012),
        d + ui.Offset(0, w * 0.018),
        ui.Paint()
          ..strokeWidth = math.max(0.6, w * 0.008)
          ..color = ui.Color.fromRGBO(30, 110, 130, a));
    return true;
  }

  static const bool kShowRivers = false;

  /// رودی که از دلِ برکه بیرون می‌آید. جهت و پیچ‌ها برای هر برکه تصادفی و ثابت است.
  /// [away] نقطه‌ای که رود نباید سمتش برود («من»).
  static void riverFrom(ui.Canvas c, ui.Offset pondAt, double pondW,
      ui.Offset away, int seed, double length, double green, double t, bool dark,
      {bool detail = true}) {
    // رودهای بلند حذف شد؛ فقط برکه می‌ماند. (برای برگرداندنِ رود: true)
    if (!kShowRivers) return;
    final sand = _sand, grass = _grass;
    if (sand == null || grass == null || length < 12) return;
    final r = math.Random(seed * 7919 + 17);
    var ang = r.nextDouble() * math.pi * 2;
    final toAway = away - pondAt;
    if (math.cos(ang) * toAway.dx + math.sin(ang) * toAway.dy > 0) {
      ang += math.pi;
    }
    final p1 = r.nextDouble() * 6.28, p2 = r.nextDouble() * 6.28;
    final bend = (r.nextDouble() - 0.5) * 0.0022;
    var p = pondAt +
        ui.Offset(math.cos(ang) * pondW * 0.22, math.sin(ang) * pondW * 0.12);
    final pts = <ui.Offset>[p];
    for (var d = 8.0; d <= length + 30; d += 8) {
      final h = ang +
          bend * d +
          0.6 * math.sin(d / 71 + p1) +
          0.35 * math.sin(d / 29 + p2);
      p += ui.Offset(math.cos(h), math.sin(h)) * 8;
      pts.add(p);
    }
    final width = math.min(pondW * 0.34, 30 + length * 0.07);
    if (green < 0.99) {
      _ribbon(c, pts, width, sand, _sandSh ??= _shader(sand), 1, dark);
    }
    _ribbon(c, pts, width, grass, _grassSh ??= _shader(grass), green, dark);

    // جریانِ آب: خط‌های روشنی که رو به پایین‌دست حرکت می‌کنند
    if (detail) {
      final flow = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeCap = ui.StrokeCap.round
        ..strokeWidth = math.max(0.6, width * 0.025);
      final n = pts.length - 1;
      final count = (n / 3).ceil();
      for (var k = 0; k < count; k++) {
        final u = (t * 3.2 + k * n / count) % n;
        final i = u.floor();
        if (i + 2 > n) continue;
        final d = pts[i + 1] - pts[i];
        final nor = ui.Offset(-d.dy, d.dx) / math.max(0.001, d.distance);
        final off = nor * (math.sin(k * 5.3) * width * 0.14);
        final a = ui.Offset.lerp(pts[i], pts[i + 1], u - i)!;
        flow.color = ui.Color.fromRGBO(
            255, 255, 255, 0.7 * math.sin(math.pi * u / n).clamp(0.0, 1.0));
        c.drawLine(a + off, a + off + d * 0.9, flow);
      }
    }

    // پل: فقط روی رودِ بلند و سرسبز
    final b = _bridge;
    final i = (pts.length * 0.55).floor();
    if (b == null || length < 320 || green < 0.5 || i + 2 >= pts.length) return;
    final d = pts[i + 2] - pts[i - 2];
    var rot = math.atan2(d.dy, d.dx) - 0.7;
    while (rot > math.pi / 2) {
      rot -= math.pi;
    }
    while (rot < -math.pi / 2) {
      rot += math.pi;
    }
    _sprite(c, b, pts[i], width * 1.5, (green - 0.5) * 3, dark, angle: rot);
  }
}
