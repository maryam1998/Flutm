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

  // ── ورودی‌ها (از prepare) ──
  static double _p = 0;
  static List<(ui.Offset, double)> _spots = const [];

  static void prepare(MapState s, Iterable<Goal> goals) {
    final all = <String>{};
    final spots = <(ui.Offset, double)>[];
    for (final g in goals) {
      final d = <String>{};
      _days(g.logs, g.actions, d);
      all.addAll(d);
      spots.add((ui.Offset(g.x, g.y), _level(d.length)));
    }
    for (final r in s.rings) {
      _days(r.logs, r.actions, all);
    }
    _p = _level(all.length);
    spots.add((ui.Offset(s.me.x, s.me.y), _p));
    _spots = spots;
    WorldSprites.greenLevel = _p;
  }

  static void clear() {
    _p = 0;
    WorldSprites.greenLevel = 0;
  }

  // ── لکه‌های کوچک و پراکنده‌ی سبز ──
  /// فرمِ بی‌نظم با لبه‌ی منحنی (شعاعِ تقریبیِ r)
  static ui.Path _spot(ui.Offset o, double r, int seed) {
    const n = 9;
    final pts = [
      for (var i = 0; i < n; i++)
        o +
            ui.Offset(math.cos(i * math.pi * 2 / n) * 1.25,
                    math.sin(i * math.pi * 2 / n) * 0.75) *
                (r * (0.6 + 0.7 * _h(seed + i * 11)))
    ];
    final start = (pts[n - 1] + pts[0]) / 2;
    final path = ui.Path()..moveTo(start.dx, start.dy);
    for (var i = 0; i < n; i++) {
      final mid = (pts[i] + pts[(i + 1) % n]) / 2;
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    return path..close();
  }

  /// داخلِ لایه‌ی زمین (زیرِ جاده، درخت و برکه) کشیده می‌شود
  static void paint(ui.Canvas c, ui.Rect view, bool dark) {
    if (_p <= 0) return;
    const cell = 240.0;
    final dim = dark ? 0.6 : 1.0;
    final fill = ui.Paint();
    final blade = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = 2.0
      ..color = const ui.Color(0xFF58A869).withValues(alpha: 0.55 * dim);
    final area = view.inflate(cell);
    for (var cx = (area.left / cell).floor(); cx * cell < area.right; cx++) {
      for (var cy = (area.top / cell).floor(); cy * cell < area.bottom; cy++) {
        final id = (cx * 9173 + cy * 6007) % 100003;
        final o = ui.Offset((cx + _h(id)) * cell, (cy + _h(id + 1)) * cell);
        var lv = _p;
        for (final (at, v) in _spots) {
          if ((o - at).distanceSquared < 250000) lv = math.max(lv, v + 0.15 * v);
        }
        // هر خانه نوبتِ خودش را دارد؛ با پیشرفت، لکه‌ها یکی‌یکی ظاهر می‌شوند
        final age = lv * 0.8 - _h(id + 2);
        if (age <= 0) continue;
        final grow = math.min(1.0, 0.45 + age * 1.5);
        final r = (24 + 34 * _h(id + 3)) * grow;
        c.drawPath(
            _spot(o, r * 1.3, id),
            fill..color = const ui.Color(0xFFA8D59A).withValues(alpha: 0.38 * dim));
        c.drawPath(
            _spot(o + ui.Offset(r * 0.15, 0), r * 0.75, id + 40),
            fill..color = const ui.Color(0xFF58A869).withValues(alpha: 0.28 * dim));
        // یک لکه‌ی ریزِ همراه
        c.drawPath(
            _spot(o + ui.Offset((_h(id + 5) - 0.5) * r * 4, r * (0.4 + _h(id + 6))),
                r * 0.35, id + 80),
            fill..color = const ui.Color(0xFFA8D59A).withValues(alpha: 0.4 * dim));
        if (_h(id + 7) < 0.55) {
          for (var k = -1; k <= 1; k++) {
            c.drawLine(o + ui.Offset(k * 5.0, 4),
                o + ui.Offset(k * 10.0, -9.0 + k.abs() * 3), blade);
          }
        }
      }
    }
  }
}
