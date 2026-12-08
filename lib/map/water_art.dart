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
          ..colorFilter = _tint(dark));
    c.restore();
  }

  static bool pond(
      ui.Canvas c, ui.Offset center, double w, double alpha, bool dark) {
    final i = _pond;
    if (i == null) return false;
    _sprite(c, i, center, w, alpha, dark);
    return true;
  }

  /// مسیرِ رود از کنارِ «من» به سمتی که از هدف‌ها دورتر است.
  static List<ui.Offset> _course(
      ui.Offset me, List<ui.Offset> goals, int seed, double length) {
    var best = math.pi / 4;
    var bestScore = -1e9;
    for (var k = 0; k < 36; k++) {
      final a = k * math.pi / 18;
      var gap = math.pi;
      for (final g in goals) {
        final b = math.atan2(g.dy - me.dy, g.dx - me.dx);
        final d = math.atan2(math.sin(a - b), math.cos(a - b)).abs();
        gap = math.min(gap, d);
      }
      // ترجیحِ پایین-راست (هم‌جهت با زاویه‌ی نقاشی)
      final score = math.min(gap, 0.9) + 0.25 * math.cos(a - math.pi / 4);
      if (score > bestScore) {
        bestScore = score;
        best = a;
      }
    }
    final dir = ui.Offset(math.cos(best), math.sin(best));
    final nor = ui.Offset(-dir.dy, dir.dx);
    final ph = (seed % 628) / 100.0;
    final pts = <ui.Offset>[];
    for (var d = 0.0;; d += 8) {
      final x = math.min(d, length);
      final wob = (math.sin(x / 62 + ph) * 22 + math.sin(x / 137 + ph * 2) * 26) *
          (x / 120).clamp(0.0, 1.0);
      pts.add(me + dir * (34 + x) + nor * wob);
      if (d >= length) break;
    }
    return pts;
  }

  /// مرحله‌ها: [grow] طولِ رود (۰..۱)، [green] ساحلِ شنی ← ساحلِ سبز.
  static void river(ui.Canvas c, ui.Offset me, List<ui.Offset> goals, int seed,
      double grow, double green, bool dark) {
    final sand = _sand, grass = _grass;
    if (sand == null || grass == null) return;
    final pts = _course(me, goals, seed, 150 + 550 * grow);
    final width = 58 + 16 * green;
    if (green < 0.99) {
      _ribbon(c, pts, width, sand, _sandSh ??= _shader(sand), 1, dark);
    }
    _ribbon(c, pts, width, grass, _grassSh ??= _shader(grass), green, dark);

    // پل‌ها: وقتی رود بلند و ساحل سبز شد یکی‌یکی پیدا می‌شوند
    final b = _bridge;
    if (b == null) return;
    const at = [26, 46, 66]; // شماره‌ی نقطه (هر نقطه ۸ واحد)
    for (var j = 0; j < at.length; j++) {
      final i = at[j];
      final a = ((green - 0.2 - 0.25 * j) * 5).clamp(0.0, 1.0).toDouble();
      if (a <= 0 || i + 6 >= pts.length) continue;
      final d = pts[i + 2] - pts[i - 2];
      // محورِ آب در نقاشیِ پل حدودِ ۴۰ درجه است
      var rot = math.atan2(d.dy, d.dx) - 0.7;
      while (rot > math.pi / 2) {
        rot -= math.pi;
      }
      while (rot < -math.pi / 2) {
        rot += math.pi;
      }
      _sprite(c, b, pts[i], width * 1.25, a, dark, angle: rot);
    }
  }
}
