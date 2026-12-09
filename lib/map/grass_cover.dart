import 'dart:math' as math;
import 'dart:ui' as ui;

import '../models/map_models.dart';
import 'world_sprites.dart';

/// چمنِ پیشرفت: هرچه روزهای انجام‌شده بیشتر، سبزیِ زیرِ مسیرها و هدف‌ها وسیع‌تر.
class GrassCover {
  GrassCover._();

  static void _days(Map<String, dynamic> logs, List<ActionNode> nodes, Set<String> out) {
    for (final e in logs.entries) {
      final v = e.value;
      if (v != null && v != false && v != 0) out.add(e.key);
    }
    for (final a in nodes) {
      _days(a.logs, a.children, out);
    }
  }

  /// ۰ = کویر، ۱ = کاملاً سرسبز
  static double _level(int days) => days <= 0 ? 0.0 : 1 - math.exp(-days / 25);

  static double _h(int n) {
    final v = math.sin(n * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  static void _glow(ui.Canvas c, ui.Offset o, double r, double a, bool dark) {
    final col = dark ? const ui.Color(0xFF4E8F34) : const ui.Color(0xFF79B83E);
    c.drawCircle(
        o,
        r,
        ui.Paint()
          ..shader = ui.Gradient.radial(o, r, [
            col.withValues(alpha: a),
            col.withValues(alpha: a * 0.6),
            col.withValues(alpha: 0),
          ], const [0.0, 0.55, 1.0]));
  }

  static void _tuft(ui.Canvas c, String key, ui.Offset center, double w, double a, int seed) {
    // grass_patch حدوداً ۳۰۰×۱۸۵ است
    final h = w * (key == 'grass_patch' ? 0.62 : 0.68);
    WorldSprites.draw(c, key, center + ui.Offset(0, h / 2), h,
        flip: seed.isOdd, alpha: a, shadow: false);
  }

  static void paint(ui.Canvas c, MapState s, Iterable<Goal> goals,
      List<List<ui.Offset>> paths, ui.Rect view, double zoom, bool dark) {
    WorldSprites.ensure();
    WorldSprites.dark = dark;
    final all = <String>{};
    final perGoal = <Goal, double>{};
    for (final g in goals) {
      final d = <String>{};
      _days(g.logs, g.actions, d);
      all.addAll(d);
      perGoal[g] = _level(d.length);
    }
    for (final r in s.rings) {
      _days(r.logs, r.actions, all);
    }
    final p = _level(all.length);
    WorldSprites.greenLevel = p;
    if (p <= 0) return;
    final cull = view.inflate(260);
    final detail = zoom > 0.12;

    void spot(ui.Offset o, double lv, double base, int seed) {
      if (lv <= 0 || !cull.contains(o)) return;
      final r = base + 150 * lv;
      _glow(c, o, r, 0.22 + 0.38 * lv, dark);
      if (!detail) return;
      final n = 3 + (7 * lv).round();
      for (var i = 0; i < n; i++) {
        final an = i * 2 * math.pi / n + _h(seed + i);
        final d = r * (0.28 + 0.34 * _h(seed + i + 40));
        _tuft(c, 'grass_patch', o + ui.Offset(math.cos(an) * d, math.sin(an) * d * 0.7),
            40 + 45 * lv * (0.5 + _h(seed + i + 80)), 0.65 + 0.35 * lv, seed + i);
      }
    }

    // زیرِ مسیرها: بسترِ سبزِ پیوسته و نرم (نه نقطه‌نقطه). با پیشرفت، پهن‌تر و
    // پررنگ‌تر می‌شود تا زمینِ دورِ جاده‌ی خاکی هم کم‌کم چمن شود.
    final bed = dark ? const ui.Color(0xFF3F7A2C) : const ui.Color(0xFF7DB847);
    final bedLight = dark ? const ui.Color(0xFF4F8F37) : const ui.Color(0xFF93CC5A);
    final wide = 70 + 300 * p;
    ui.Paint stroke(ui.Color col, double w, double a, double blur) =>
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeCap = ui.StrokeCap.round
          ..strokeJoin = ui.StrokeJoin.round
          ..strokeWidth = w
          ..color = col.withValues(alpha: a.clamp(0.0, 1.0).toDouble())
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur);
    final soft = stroke(bed, wide, 0.16 + 0.30 * p, wide * 0.28);
    final mid = stroke(bed, wide * 0.62, 0.14 + 0.28 * p, wide * 0.16);
    final core = stroke(bedLight, wide * 0.34, 0.10 + 0.22 * p, wide * 0.10);
    var k = 0;
    for (final pts in paths) {
      if (pts.length < 2) continue;
      final path = ui.Path()..moveTo(pts.first.dx, pts.first.dy);
      var inView = false;
      for (final o in pts) {
        path.lineTo(o.dx, o.dy);
        if (!inView && view.inflate(wide).contains(o)) inView = true;
      }
      if (!inView) continue;
      c.drawPath(path, soft);
      c.drawPath(path, mid);
      c.drawPath(path, core);
      if (!detail) continue;
      // چند توفِ چمنِ درشت و کم‌تراکم روی بستر (فقط برای بافت)
      var carry = 0.0;
      for (var i = 1; i < pts.length; i++) {
        final seg = pts[i] - pts[i - 1];
        final len = seg.distance;
        if (len <= 0) continue;
        while (carry <= len) {
          final o = pts[i - 1] + seg * (carry / len);
          carry += 90;
          k++;
          if (!cull.contains(o)) continue;
          final nrm = ui.Offset(-seg.dy / len, seg.dx / len);
          final side = (_h(k + 3) - 0.5) * 2 * wide * 0.32;
          _tuft(c, 'grass_patch', o + nrm * side, 46 + 50 * p, 0.35 + 0.4 * p, k);
          if (p > 0.35 && k % 5 == 0) {
            _tuft(c, k % 10 == 0 ? 'leaf_bush' : 'patch_a',
                o - nrm * side, 20 + 22 * p, 1.0, k);
          }
        }
        carry -= len;
      }
    }

    spot(ui.Offset(s.me.x, s.me.y), p, s.me.radius + 50, 11);
    var gi = 0;
    for (final e in perGoal.entries) {
      gi++;
      spot(ui.Offset(e.key.x, e.key.y), e.value, 90, gi * 101);
    }
  }
}
