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

  static const ui.Color _soft = ui.Color(0xFFA8D59A);
  static const ui.Color _deep = ui.Color(0xFF58A869);

  /// لکه‌ی آبرنگیِ نرم (شعاعِ واحد) که لبه‌اش کامل در شن محو می‌شود
  static ui.Paint _unit(ui.Color col, double a) => ui.Paint()
    ..shader = ui.Gradient.radial(ui.Offset.zero, 1.0, [
      col.withValues(alpha: a),
      col.withValues(alpha: a * 0.85),
      col.withValues(alpha: a * 0.35),
      col.withValues(alpha: 0),
    ], const [0.0, 0.5, 0.78, 1.0]);

  static void _blob(ui.Canvas c, ui.Paint unit, ui.Offset o, double r, int seed) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate((_h(seed + 3) - 0.5) * 1.4);
    c.scale(r * (0.85 + 0.45 * _h(seed + 5)), r * (0.55 + 0.30 * _h(seed + 7)));
    c.drawCircle(ui.Offset.zero, 1.0, unit);
    c.restore();
  }

  static void _tuft(ui.Canvas c, String key, ui.Offset o, double h, int seed) {
    if (!WorldSprites.has(key)) return;
    WorldSprites.draw(c, key, o, h, flip: seed.isOdd, alpha: 0.9, shadow: false);
  }

  static void paint(ui.Canvas c, MapState s, Iterable<Goal> goals,
      List<List<ui.Offset>> paths, ui.Rect view, double zoom, bool dark) {
    WorldSprites.ensure();
    WorldSprites.dark = dark;
    final all = <String>{};
    final spots = <(ui.Offset, double, int)>[];
    var gi = 0;
    for (final g in goals) {
      final d = <String>{};
      _days(g.logs, g.actions, d);
      all.addAll(d);
      gi++;
      spots.add((ui.Offset(g.x, g.y), _level(d.length), gi * 101));
    }
    for (final r in s.rings) {
      _days(r.logs, r.actions, all);
    }
    final p = _level(all.length);
    WorldSprites.greenLevel = p;
    if (p <= 0) return;
    final me = ui.Offset(s.me.x, s.me.y);

    // هر بخشِ نقشه به اندازه‌ی پیشرفتِ هدفِ نزدیکش سبز می‌شود
    double localLevel(ui.Offset o) {
      var lv = p * 0.5;
      for (final (at, v, _) in spots) {
        lv = math.max(lv, v * math.exp(-(o - at).distance / 700));
      }
      return lv;
    }

    final wide = view.inflate(360);
    final samples = <(ui.Offset, ui.Offset, double, int)>[];
    var k = 0;
    for (final pts in paths) {
      var carry = 0.0;
      for (var i = 1; i < pts.length; i++) {
        final seg = pts[i] - pts[i - 1];
        final len = seg.distance;
        if (len <= 0) continue;
        final nrm = ui.Offset(-seg.dy / len, seg.dx / len);
        while (carry <= len) {
          k++;
          final o = pts[i - 1] + seg * (carry / len);
          if (wide.contains(o)) samples.add((o, nrm, localLevel(o), k));
          carry += 70;
        }
        carry -= len;
      }
    }

    // همه‌ی لکه‌ها در یک لایه‌ی واحد کشیده می‌شوند تا روی‌هم تیره نشوند:
    // سقفِ شفافیت همیشه بین ۲۵ تا ۴۰ درصد می‌ماند.
    c.saveLayer(
        view,
        ui.Paint()
          ..color = ui.Color.fromRGBO(
              0, 0, 0, (0.25 + 0.15 * p) * (dark ? 0.9 : 1.0)));
    final soft = _unit(_soft, 1.0);
    final deep = _unit(_deep, 0.85);
    for (var layer = 0; layer < 2; layer++) {
      final unit = layer == 0 ? soft : deep;
      final size = layer == 0 ? 1.0 : 0.6;
      for (final (o, nrm, lv, id) in samples) {
        // پیشرفتِ کم: لکه‌های جدا از هم؛ بیشتر: بزرگ‌تر و پیوسته
        if (_h(id * 13) > 0.25 + lv) continue;
        final off = nrm * ((_h(id * 7 + layer) - 0.5) * 90 * lv);
        _blob(c, unit, o + off, (38 + 150 * lv) * size, id + layer * 31);
      }
      for (final (at, v, seed) in [(me, p, 11), ...spots]) {
        if (v <= 0 || !view.inflate(500).contains(at)) continue;
        final r = (90 + 210 * v) * size;
        _blob(c, unit, at, r, seed);
        for (var i = 0; i < 3; i++) {
          final an = i * 2.1 + _h(seed + i) * 2;
          final o = at + ui.Offset(math.cos(an), math.sin(an) * 0.6) * (r * 0.7);
          _blob(c, unit, o, r * 0.6, seed + i * 17 + layer);
        }
      }
    }
    c.restore();

    // جزئیات: فقط چند بوته/چمن در نقاطِ کلیدی
    if (zoom <= 0.12) return;
    for (final (o, nrm, lv, id) in samples) {
      if (lv < 0.2 || id % 11 != 5) continue;
      final side = id.isEven ? 1.0 : -1.0;
      _tuft(c, id % 22 == 5 ? 'bush_round' : 'grass_clump_a',
          o + nrm * (side * (34 + 30 * lv)), 20 + 12 * lv, id);
    }
    for (final (at, v, seed) in spots) {
      if (v < 0.15 || !view.inflate(200).contains(at)) continue;
      final side = seed.isEven ? 1.0 : -1.0;
      _tuft(c, 'grass_clump_b', at + ui.Offset(side * 78, 40), 24 + 14 * v, seed);
      if (v > 0.4) {
        _tuft(c, 'bush_round', at + ui.Offset(-side * 88, 22), 28 + 12 * v, seed + 1);
      }
    }
  }
}
