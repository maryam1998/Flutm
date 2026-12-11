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

  // ── نویزِ طبیعی: شکلِ چمنزارها بی‌نظم و مستقل از جاده‌هاست ──
  static double _hash(int x, int y) => _h((x * 157 + y * 113) % 10007);

  static double _noise(double x, double y) {
    final xi = x.floor(), yi = y.floor();
    var fx = x - xi, fy = y - yi;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    final a = _hash(xi, yi), b = _hash(xi + 1, yi);
    final c = _hash(xi, yi + 1), d = _hash(xi + 1, yi + 1);
    return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy;
  }

  static double _field(double x, double y) {
    // پیچاندنِ مختصات تا لبه‌ها دندانه‌دار و غیرِ گرد شوند
    final wx = x + (_noise(x / 190, y / 190) - 0.5) * 260;
    final wy = y + (_noise(x / 190 + 31, y / 190 + 17) - 0.5) * 260;
    var v = _noise(wx / 520, wy / 520) * 0.60 +
        _noise(wx / 210 + 9, wy / 210 + 4) * 0.28 +
        _noise(wx / 75, wy / 75) * 0.12;
    for (final (at, lv) in _spots) {
      final dx = x - at.dx, dy = y - at.dy;
      v += 0.16 * lv * math.exp(-(dx * dx + dy * dy) / 360000);
    }
    return v;
  }

  // ── کشِ مسیرها: فقط وقتی دید یا پیشرفت عوض شود دوباره ساخته می‌شود ──
  static String _key = '';
  static final List<ui.Path> _layers = [];
  static final List<(ui.Offset, int)> _props = [];
  static ui.Path _bladesDark = ui.Path(), _bladesLight = ui.Path();

  static const List<double> _levels = [-0.035, 0.0, 0.065, 0.14];
  static const List<ui.Color> _colors = [
    ui.Color(0x70D3D487), // لبه‌ی محوِ زرد‌سبز
    ui.Color(0xDDAFCA62),
    ui.Color(0xC093B94C),
    ui.Color(0xA872A343),
  ];

  static void _build(ui.Rect area, double step) {
    final t = 0.64 - 0.30 * _p;
    _layers
      ..clear()
      ..addAll([for (var i = 0; i < _levels.length; i++) ui.Path()]);
    final nx = (area.width / step).ceil(), ny = (area.height / step).ceil();
    final grid = [
      for (var j = 0; j <= ny; j++)
        [for (var i = 0; i <= nx; i++) _field(area.left + i * step, area.top + j * step)]
    ];
    for (var l = 0; l < _levels.length; l++) {
      final th = t + _levels[l];
      for (var j = 0; j < ny; j++) {
        for (var i = 0; i < nx; i++) {
          final x = area.left + i * step, y = area.top + j * step;
          final v = [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]];
          if (v.every((e) => e < th)) continue;
          final q = [
            ui.Offset(x, y),
            ui.Offset(x + step, y),
            ui.Offset(x + step, y + step),
            ui.Offset(x, y + step),
          ];
          final poly = <ui.Offset>[];
          for (var a = 0; a < 4; a++) {
            final b = (a + 1) % 4;
            if (v[a] >= th) poly.add(q[a]);
            if ((v[a] >= th) != (v[b] >= th)) {
              poly.add(ui.Offset.lerp(q[a], q[b], (th - v[a]) / (v[b] - v[a]))!);
            }
          }
          _layers[l].addPolygon(poly, true);
        }
      }
    }

    // بافتِ علف و چند بوته/گل، فقط داخلِ چمنزار (شبکه‌ی ثابت در جهان)
    _bladesDark = ui.Path();
    _bladesLight = ui.Path();
    _props.clear();
    final cell = math.max(64.0, step * 1.8);
    for (var cx = (area.left / cell).floor(); cx * cell < area.right; cx++) {
      for (var cy = (area.top / cell).floor(); cy * cell < area.bottom; cy++) {
        final id = (cx * 9173 + cy * 6007) % 100003;
        final o = ui.Offset((cx + _h(id)) * cell, (cy + _h(id + 1)) * cell);
        final v = _field(o.dx, o.dy);
        if (v < t) continue;
        final path = _h(id + 2) < 0.6 ? _bladesDark : _bladesLight;
        for (var n = -2; n <= 2; n++) {
          final base = o + ui.Offset(n * 4.0, _h(id + n + 9) * 5);
          path.moveTo(base.dx, base.dy);
          path.quadraticBezierTo(base.dx + n * 1.5, base.dy - 7,
              base.dx + n * 3.5, base.dy - 9 - 7 * _h(id + n + 5));
        }
        if (v > t + 0.05 && _h(id + 3) < 0.14) _props.add((o, id));
      }
    }
    _props.sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
  }

  static const List<(String, double)> _kinds = [
    ('bush_round', 44), ('leaf_bush', 34), ('grass_clump_a', 30),
    ('grass_clump_b', 34), ('flowers', 22), ('flower_daisy', 22),
  ];

  /// داخلِ لایه‌ی زمین (زیرِ جاده، درخت و برکه) کشیده می‌شود
  static void paint(ui.Canvas c, ui.Rect view, bool dark) {
    if (_p <= 0) return;
    const snap = 600.0;
    final area = ui.Rect.fromLTRB(
        (view.left / snap).floor() * snap,
        (view.top / snap).floor() * snap,
        (view.right / snap).ceil() * snap,
        (view.bottom / snap).ceil() * snap);
    final step = math.max(28.0, (math.sqrt(area.width * area.height / 9000) / 8).ceil() * 8.0);
    final key = '$area|$step|${_p.toStringAsFixed(3)}|'
        '${_spots.map((e) => '${e.$1.dx.round()},${e.$1.dy.round()},${e.$2.toStringAsFixed(2)}').join(';')}';
    if (key != _key) {
      _key = key;
      _build(area, step);
    }
    final dim = dark ? 0.55 : 1.0;
    for (var l = 0; l < _layers.length; l++) {
      c.drawPath(
          _layers[l],
          ui.Paint()
            ..isAntiAlias = false
            ..color = _colors[l].withValues(alpha: _colors[l].a * dim));
    }
    final stroke = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = 2.2;
    c.drawPath(_bladesDark, stroke..color = const ui.Color(0xFF5E8F36).withValues(alpha: 0.75 * dim));
    c.drawPath(_bladesLight, stroke..color = const ui.Color(0xFFD4E38A).withValues(alpha: 0.85 * dim));
    for (final (o, id) in _props) {
      final (key, h) = _kinds[id % _kinds.length];
      if (!WorldSprites.has(key)) continue;
      WorldSprites.draw(c, key, o, h * (0.8 + 0.5 * _h(id + 4)),
          flip: id.isOdd, shadowW: 0.4);
    }
  }
}
