import 'dart:async' show scheduleMicrotask;
import 'dart:math' as math;
import 'dart:ui' as ui;

import '../models/map_models.dart';
import 'hit_registry.dart';
import 'world_painter.dart' show WalkLayer;
import 'world_sprites.dart';

/// چمنِ پیشرفت: بیابان کم‌کم و به‌صورتِ لکه‌های بی‌شکلِ تصادفی، کنارِ جاده‌های خاکی
/// سبز می‌شود؛ هرچه روزهای انجام‌شده بیشتر، لکه‌ها بزرگ‌تر و بیشتر. دورتر از جاده‌ها بیابان می‌ماند.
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

  // ── منبعِ سبزی: فقط کنارِ جاده‌ها (نه سراسرِ بیابان) ──
  // هر نمونه = یک نقطه‌ی روی جاده + سطحِ پیشرفتِ همان هدف.
  static final List<double> _sx = [], _sy = [], _sr = [], _sl = [], _sc = [];
  static final Map<int, List<int>> _bucket = {};
  static const double _bs = 640; // اندازه‌ی خانه‌های جستجو (≥ دو برابرِ بیشینه‌ی شعاع)
  static int _roadSig = 0;

  // هندسه‌ی شاخه‌ها: ثبتِ نقشه (HitRegistry) درست قبل از رسمِ زمین خالی می‌شود،
  // پس بعد از پایانِ هر فریم یک عکس از آن می‌گیریم و فریمِ بعد استفاده می‌کنیم.
  static final List<(String, List<ui.Offset>)> _branches = [];
  static int _branchSig = 0;
  static bool _snapQueued = false;

  static void _queueSnapshot() {
    if (_snapQueued) return;
    _snapQueued = true;
    scheduleMicrotask(() {
      _snapQueued = false;
      final reg = HitRegistry.current;
      if (reg == null || reg.twigs.isEmpty) return;
      var sig = reg.twigs.length;
      for (final t in reg.twigs.values) {
        final pts = t.pts;
        if (pts.isEmpty) continue;
        sig = (sig * 31 + pts.length) & 0x3fffffff;
        sig = (sig * 31 + (pts.first.dx * 2).round()) & 0x3fffffff;
        sig = (sig * 31 + (pts.first.dy * 2).round()) & 0x3fffffff;
        sig = (sig * 31 + (pts.last.dx * 2).round()) & 0x3fffffff;
        sig = (sig * 31 + (pts.last.dy * 2).round()) & 0x3fffffff;
      }
      if (sig == _branchSig) return;
      _branchSig = sig;
      _branches
        ..clear()
        ..addAll([
          for (final e in reg.twigs.entries)
            if (e.value.pts.length > 1)
              (reg.geom[e.key]?.hostId ?? '', List<ui.Offset>.of(e.value.pts)),
        ]);
    });
  }

  static void _addPolyline(List<ui.Offset> pts, double lv, double corridor) {
    if (lv <= 0 || pts.length < 2) return;
    final r = 45.0 + 250.0 * lv;
    const gap = 34.0;
    var carry = 0.0;
    void put(double x, double y) {
      _sx.add(x);
      _sy.add(y);
      _sr.add(r);
      _sl.add(lv);
      _sc.add(corridor);
    }

    put(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final len = (b - a).distance;
      if (len <= 0.0001) continue;
      var d = gap - carry;
      while (d <= len) {
        final f = d / len;
        put(a.dx + (b.dx - a.dx) * f, a.dy + (b.dy - a.dy) * f);
        d += gap;
      }
      carry = len - (d - gap);
    }
  }

  static int _bk(int bx, int by) => (bx + 4096) * 8192 + (by + 4096);

  static void prepare(MapState s, Iterable<Goal> goals) {
    final all = <String>{};
    final levels = <String, double>{};
    final polys = <(List<ui.Offset>, double)>[];
    var sig = 7;
    for (final g in goals) {
      final d = <String>{};
      _days(g.logs, g.actions, d);
      all.addAll(d);
      final lv = _level(d.length);
      levels[g.id] = lv;
      if (lv <= 0) continue;
      sig = (sig * 31 + (lv * 100).round()) & 0x3fffffff;
      final pts = g.extra['roadHidden'] == true
          ? null
          : WalkLayer.roadSidePoints(s, g, 0.0);
      if (pts == null || pts.length < 2) continue;
      polys.add((pts, lv));
      sig = (sig * 31 + pts.length) & 0x3fffffff;
      sig = (sig * 31 + (pts[pts.length ~/ 2].dx * 2).round()) & 0x3fffffff;
      sig = (sig * 31 + (pts.last.dx * 2).round()) & 0x3fffffff;
      sig = (sig * 31 + (pts.last.dy * 2).round()) & 0x3fffffff;
    }
    for (final r in s.rings) {
      _days(r.logs, r.actions, all);
    }
    _p = _level(all.length);
    WorldSprites.greenLevel = _p;
    _queueSnapshot();
    sig = (sig * 31 + _branchSig) & 0x3fffffff;
    if (sig != _roadSig) {
      _roadSig = sig;
      _sx.clear();
      _sy.clear();
      _sr.clear();
      _sl.clear();
      _sc.clear();
      for (final (pts, lv) in polys) {
        _addPolyline(pts, lv, 28.0);
      }
      for (final (host, pts) in _branches) {
        _addPolyline(pts, levels[host] ?? 0.0, 14.0);
      }
      _bucket.clear();
      for (var i = 0; i < _sx.length; i++) {
        _bucket
            .putIfAbsent(_bk((_sx[i] / _bs).floor(), (_sy[i] / _bs).floor()),
                () => <int>[])
            .add(i);
      }
    }
  }

  static void clear() {
    _p = 0;
    WorldSprites.greenLevel = 0;
  }

  // ── نویزِ طبیعی: شکلِ لکه‌ها بی‌نظم و تصادفی است ──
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

  /// فاصله‌ی نقطه تا لبه‌ی «جاده‌ی خاکی» (منفی = روی جاده). بوته و علفِ تصادفی
  /// باید کنارِ جاده بنشینند، نه روی آن.
  static double _roadClear(double x, double y) {
    final bx = (x / _bs).floor(), by = (y / _bs).floor();
    var best = 1e9;
    for (var ox = -1; ox <= 1; ox++) {
      for (var oy = -1; oy <= 1; oy++) {
        final list = _bucket[_bk(bx + ox, by + oy)];
        if (list == null) continue;
        for (final i in list) {
          final dx = x - _sx[i], dy = y - _sy[i];
          final d = math.sqrt(dx * dx + dy * dy) - _sc[i];
          if (d < best) best = d;
        }
      }
    }
    return best;
  }

  /// «حاشیه‌ی سبزی» در هر نقطه: > ۰ یعنی سبز. فقط نزدیکِ جاده‌ها مثبت می‌شود؛
  /// هرچه پیشرفتِ آن هدف بیشتر، لکه‌ها بزرگ‌تر و به‌هم‌پیوسته‌تر (ولی همیشه بی‌شکل).
  static double _field(double x, double y) {
    final bx = (x / _bs).floor(), by = (y / _bs).floor();
    var s = 0.0, lv = 0.0;
    for (var ox = -1; ox <= 1; ox++) {
      for (var oy = -1; oy <= 1; oy++) {
        final list = _bucket[_bk(bx + ox, by + oy)];
        if (list == null) continue;
        for (final i in list) {
          final dx = x - _sx[i], dy = y - _sy[i];
          final r = _sr[i];
          final d2 = dx * dx + dy * dy;
          if (d2 > 4 * r * r) continue;
          final e = math.exp(-d2 / (r * r));
          if (e > s) {
            s = e;
            lv = _sl[i];
          }
        }
      }
    }
    if (s < 0.02) return -1;
    // پیچاندنِ مختصات تا لبه‌ها بی‌قاعده شوند
    final wx = x + (_noise(x / 160, y / 160) - 0.5) * 120;
    final wy = y + (_noise(x / 160 + 31, y / 160 + 17) - 0.5) * 120;
    final n = _noise(wx / 110, wy / 110) * 0.62 + _noise(wx / 45 + 7, wy / 45 + 3) * 0.38;
    final m = _noise(x / 260 + 50, y / 260 + 20); // تکه‌تکه‌شدنِ سبزی در طولِ جاده
    final f = s * (0.30 + 0.95 * n) * (0.35 + 0.65 * m);
    return f - (0.50 - 0.12 * lv);
  }

  // ── کشِ مسیرها: فقط وقتی دید یا پیشرفت عوض شود دوباره ساخته می‌شود ──
  static String _key = '';
  static final List<ui.Path> _layers = [];
  static final List<(ui.Offset, int)> _props = [];
  static ui.Path _bladesDark = ui.Path(), _bladesLight = ui.Path();

  // لایه‌های بسیار نازکِ هم‌پوشان: از لبه‌ی کاملاً محو تا هسته‌ی سبز.
  // روی هم که می‌افتند لبه‌ی لکه‌ها نرم و طبیعی می‌شود (بدونِ لبه‌ی سخت).
  static const List<double> _levels = [
    -0.26, -0.21, -0.16, -0.11, -0.06, -0.02, 0.03, 0.08, 0.14
  ];
  static const List<ui.Color> _colors = [
    ui.Color(0x14D6D08C),
    ui.Color(0x16D2CD88),
    ui.Color(0x18CCCB82),
    ui.Color(0x1ABFC878),
    ui.Color(0x20B4C46E),
    ui.Color(0x24A9BC66),
    ui.Color(0x2A9DB45E),
    ui.Color(0x30929F54),
    ui.Color(0x3A86A04E),
  ];

  static void _build(ui.Rect area, double step) {
    _layers
      ..clear()
      ..addAll([for (var i = 0; i < _levels.length; i++) ui.Path()]);
    final nx = (area.width / step).ceil(), ny = (area.height / step).ceil();
    final grid = [
      for (var j = 0; j <= ny; j++)
        [for (var i = 0; i <= nx; i++) _field(area.left + i * step, area.top + j * step)]
    ];
    for (var l = 0; l < _levels.length; l++) {
      final th = _levels[l];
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

    // چند تیغه‌ی علف و گاهی یک بوته/گل، فقط داخلِ لکه‌ها (شبکه‌ی ثابت در جهان)
    _bladesDark = ui.Path();
    _bladesLight = ui.Path();
    _props.clear();
    final cell = math.max(46.0, step * 2.2);
    for (var cx = (area.left / cell).floor(); cx * cell < area.right; cx++) {
      for (var cy = (area.top / cell).floor(); cy * cell < area.bottom; cy++) {
        final id = (cx * 9173 + cy * 6007) % 100003;
        final o = ui.Offset((cx + _h(id)) * cell, (cy + _h(id + 1)) * cell);
        final v = _field(o.dx, o.dy);
        if (v < -0.04) continue; // تا لبه‌ی محوِ خاکِ سبزشونده هم علف می‌روید
        if (_roadClear(o.dx, o.dy) < 0) continue; // نه روی جاده‌ی خاکی
        final path = _h(id + 2) < 0.6 ? _bladesDark : _bladesLight;
        final nb = v < 0.0 ? 1 : 3;
        for (var n = -nb; n <= nb; n++) {
          final base = o + ui.Offset(n * 4.0, _h(id + n + 9) * 5);
          path.moveTo(base.dx, base.dy);
          path.quadraticBezierTo(base.dx + n * 1.5, base.dy - 7,
              base.dx + n * 3.5, base.dy - 9 - 7 * _h(id + n + 5));
        }
        // چمن و بوته‌ی تصادفی کنارِ هم؛ هرچه از لبه به هسته برویم بیشتر و درشت‌تر
        final k = ((v + 0.05) / 0.25).clamp(0.0, 1.0);
        final r = _h(id + 3);
        if (r < 0.10 + 0.50 * k) {
          _props.add((o, id));
          // یک همسایه‌ی کنارش (چمن کنارِ بوته)
          if (v > 0.02 && _h(id + 6) < 0.55) {
            final o2 = o + ui.Offset((_h(id + 7) - 0.5) * 34, (_h(id + 8) - 0.2) * 18);
            if (_roadClear(o2.dx, o2.dy) >= 0) {
              _props.add((o2, id + 1 + (_h(id + 10) * 5).floor()));
            }
          }
        }
      }
    }
    _props.sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
  }

  static const List<(String, double)> _kinds = [
    ('grass_clump_a', 30), ('bush_round', 44), ('grass_clump_b', 34),
    ('leaf_bush', 34), ('flowers', 22), ('grass_clump_a', 26),
    ('flower_daisy', 22), ('grass_clump_b', 28),
  ];

  /// داخلِ لایه‌ی زمین (زیرِ جاده، درخت و برکه) کشیده می‌شود
  static void paint(ui.Canvas c, ui.Rect view, bool dark) {
    if (_p <= 0 || _sx.isEmpty) return;
    const snap = 600.0;
    final area = ui.Rect.fromLTRB(
        (view.left / snap).floor() * snap,
        (view.top / snap).floor() * snap,
        (view.right / snap).ceil() * snap,
        (view.bottom / snap).ceil() * snap);
    final step = math.max(18.0, (math.sqrt(area.width * area.height / 14000) / 6).ceil() * 6.0);
    final key = '$area|$step|${_p.toStringAsFixed(3)}|$_roadSig';
    if (key != _key) {
      _key = key;
      _build(area, step);
    }
    final dim = dark ? 0.42 : 1.0;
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
    final cullR = view.inflate(80);
    for (final (o, id) in _props) {
      if (!cullR.contains(o)) continue;
      final (key, h) = _kinds[id % _kinds.length];
      if (!WorldSprites.has(key)) continue;
      WorldSprites.draw(c, key, o, h * (0.8 + 0.5 * _h(id + 4)),
          flip: id.isOdd, shadowW: 0.4);
    }
  }
}
