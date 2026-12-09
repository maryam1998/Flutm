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

  /// نسبتِ ارتفاع به پهنا برای هر تصویرِ چمن/بوته
  static const Map<String, double> _ratio = {
    'grass_patch': 0.62,
    'grass_clump_a': 0.60,
    'grass_clump_b': 0.76,
    'bush_round': 0.78,
    'leaf_bush': 0.68,
    'patch_a': 0.68,
  };

  /// تنوعِ چمن‌ها و بوته‌ها (هرکدام که لود نشد کنار گذاشته می‌شود)
  static const List<String> _turfs = [
    'grass_clump_a', 'grass_patch', 'grass_clump_b', 'grass_clump_a',
    'grass_clump_b', 'grass_patch',
  ];
  static const List<String> _bushes = ['bush_round', 'leaf_bush', 'bush_round', 'patch_a'];

  static String _pick(List<String> pool, int seed) {
    final n = pool.length;
    for (var i = 0; i < n; i++) {
      final k = pool[(seed.abs() + i) % n];
      if (WorldSprites.has(k)) return k;
    }
    return 'grass_patch';
  }

  static void _tuft(ui.Canvas c, String key, ui.Offset center, double w, double a, int seed) {
    final h = w * (_ratio[key] ?? 0.68);
    WorldSprites.draw(c, key, center + ui.Offset(0, h / 2), h,
        flip: seed.isOdd, alpha: a, shadow: false);
  }

  /// زمینِ سبزِ کمرنگ زیرِ هر توف/بوته تا خاک همان محدوده هم کمی سبز شود
  static void _ground(ui.Canvas c, ui.Offset o, double w, double p, bool dark) {
    _glow(c, o + ui.Offset(0, w * 0.18), w * 0.85, 0.16 + 0.26 * p, dark);
  }

  /// لکه‌ی بیضوی با لبه‌ی خیلی نرم (شعاعِ واحد؛ با scale بزرگ می‌شود)
  static ui.Paint _unit(ui.Color col, double a) => ui.Paint()
    ..shader = ui.Gradient.radial(ui.Offset.zero, 1.0, [
      col.withValues(alpha: a),
      col.withValues(alpha: a * 0.88),
      col.withValues(alpha: a * 0.38),
      col.withValues(alpha: 0),
    ], const [0.0, 0.5, 0.8, 1.0]);

  static void _blob(ui.Canvas c, ui.Paint unit, ui.Offset o, double rx, double ry) {
    c.save();
    c.translate(o.dx, o.dy);
    c.scale(rx, ry);
    c.drawCircle(ui.Offset.zero, 1.0, unit);
    c.restore();
  }

  /// پرزهای ریز روی چمنزار: تیغه‌ی چمن و گل‌های وحشی
  static const List<String> _wild = [
    'grass_blades', 'flower_daisy', 'grass_blades', 'flower_poppy',
    'grass_blades', 'flower_violet', 'flowers',
  ];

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
        final tw = 40 + 45 * lv * (0.5 + _h(seed + i + 80));
        final to = o + ui.Offset(math.cos(an) * d, math.sin(an) * d * 0.7);
        _ground(c, to, tw, lv, dark);
        _tuft(c, _pick(_turfs, seed + i), to, tw, 0.65 + 0.35 * lv, seed + i);
      }
    }

    // ── چمنزارِ طبیعی ─────────────────────────────────────────────────────
    // زمینِ بیابان خودش سبز می‌شود: لکه‌های بیضیِ نرم و نامنظم (سه تُن: روشنِ
    // زرد‌مایل در لبه، سبزِ میانی، سبزِ پررنگ در دل) که کنارِ هم می‌نشینند و لبه‌شان
    // کم‌کم در شن حل می‌شود؛ هرچه پیشرفت بیشتر، پهن‌تر و پررنگ‌تر.
    final cLight = _unit(dark ? const ui.Color(0xFF5E9A3E) : const ui.Color(0xFFB4D26A), 0.30 + 0.22 * p);
    final cMid = _unit(dark ? const ui.Color(0xFF3F7F2C) : const ui.Color(0xFF86BE4A), 0.30 + 0.26 * p);
    final cDeep = _unit(dark ? const ui.Color(0xFF2F6A22) : const ui.Color(0xFF63A23A), 0.22 + 0.26 * p);
    final reach = 85 + 230 * p; // فاصله‌ی سبز شدن از دو طرف مسیر
    final step = detail ? 46.0 : 90.0;
    final samples = <List<(ui.Offset, ui.Offset, int)>>[];
    var k = 0;
    for (final pts in paths) {
      if (pts.length < 2) continue;
      final out = <(ui.Offset, ui.Offset, int)>[];
      var carry = 0.0;
      for (var i = 1; i < pts.length; i++) {
        final seg = pts[i] - pts[i - 1];
        final len = seg.distance;
        if (len <= 0) continue;
        final nrm = ui.Offset(-seg.dy / len, seg.dx / len);
        while (carry <= len) {
          k++;
          final o = pts[i - 1] + seg * (carry / len);
          if (view.inflate(reach * 1.4).contains(o)) out.add((o, nrm, k));
          carry += step;
        }
        carry -= len;
      }
      samples.add(out);
    }
    // لایه‌ی ۱: روشن و پهن (لبه‌ی محو)، ۲: میانی، ۳: پررنگ و کوچک
    for (var layer = 0; layer < 3; layer++) {
      for (final out in samples) {
        for (final (o, nrm, id) in out) {
          for (var side = -1; side <= 1; side += 2) {
            final h1 = _h(id * 7 + side * 13 + layer * 101);
            final h2 = _h(id * 11 + side * 5 + layer * 59);
            final lateral = side * reach * (0.12 + 0.50 * h1) * (layer == 0 ? 1.0 : layer == 1 ? 0.75 : 0.5);
            final along = (h2 - 0.5) * step * 1.4;
            final seg = ui.Offset(nrm.dy, -nrm.dx);
            final ctr = o + nrm * lateral + seg * along;
            final rr = reach * (layer == 0 ? 0.62 : layer == 1 ? 0.46 : 0.30) * (0.7 + 0.6 * h2);
            _blob(c, layer == 0 ? cLight : layer == 1 ? cMid : cDeep, ctr, rr, rr * 0.72);
          }
          if (layer == 1) _blob(c, cMid, o, reach * 0.30, reach * 0.22); // زیرِ خودِ جاده
        }
      }
    }
    if (detail) {
      // پرزِ چمنزار: چمن‌های درشت، بوته‌ها، تیغه‌ها و گل‌های وحشی
      for (final out in samples) {
        for (final (o, nrm, id) in out) {
          if (id % 2 == 1 && id % 3 != 0) continue;
          for (var side = -1; side <= 1; side += 2) {
            final h1 = _h(id * 3 + side * 17);
            final to = o + nrm * (side * reach * (0.10 + 0.45 * h1));
            if (!cull.contains(to)) continue;
            final tw = 54 + 62 * p * (0.6 + 0.6 * h1);
            if (id % 2 == 0) {
              _tuft(c, _pick(_turfs, id + side), to, tw, 0.5 + 0.45 * p, id + side);
            }
            if (p > 0.25 && (id + side) % 4 == 0) {
              final bo = to + ui.Offset((h1 - 0.5) * 70, 18 + 30 * h1);
              _tuft(c, _pick(_bushes, id), bo, 34 + 34 * p, 1.0, id);
            }
            // تیغه‌ها و گل‌های ریز
            final nw = 1 + (3 * p).round();
            for (var j = 0; j < nw; j++) {
              final hh = _h(id * 31 + j * 7 + side);
              final key = _wild[(id + j * 3 + side.abs()) % _wild.length];
              if (!WorldSprites.has(key)) continue;
              final wo = to + ui.Offset((hh - 0.5) * 140, (_h(id + j * 19) - 0.3) * 80);
              if (!cull.contains(wo)) continue;
              WorldSprites.draw(c, key, wo, 20 + 16 * hh, flip: j.isOdd,
                  alpha: 0.75 + 0.25 * p, shadow: false);
            }
          }
        }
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
