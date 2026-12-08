import 'dart:math' as math;

import 'package:flutter/material.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  درخت، کاج، نخل و کاکتوسِ طراحی‌شده با کد (بدونِ تصویر و بدونِ دانلود).
//  گاهی (حدود ۳۴٪ از جایگاه‌ها، ثابت برای هر جایگاه) به‌جای اسپرایتِ آماده
//  کشیده می‌شوند تا نقشه یک‌دست و تکراری نباشد. شکلِ هر جایگاه با seed ثابت است.
// ═══════════════════════════════════════════════════════════════════════════
class ProcPlants {
  ProcPlants._();

  /// سهمِ جایگزینی (۰ تا ۱)
  static const double share = 0.34;

  /// kind: ۰=کاج ۱=درخت ۲=نخل ۳=شکوفه ۴=کاکتوس (همان kindهای spirits.dart)
  static bool picks(int seed, int kind) {
    if (kind < 0 || kind > 4) return false;
    final x = math.Random((seed * 2654435 + 977) & 0x3FFFFFFF).nextDouble();
    return x < share;
  }

  static const _designH = <double>[58, 58, 62, 58, 42];

  /// [h] = ارتفاعِ نهاییِ گیاه روی نقشه (همان که برای اسپرایت استفاده می‌شد)
  static void draw(Canvas canvas, int kind, Offset p, double h, double t,
      bool dark, int seed,
      {bool flip = false, double alpha = 1, double sway = 0}) {
    final a = alpha.clamp(0.0, 1.0);
    if (a <= 0.01 || h <= 0.5) return;
    final u = h / _designH[kind];
    final r = math.Random((seed * 7919 + kind * 131 + 5) & 0x3FFFFFFF);

    canvas.save();
    canvas.translate(p.dx, p.dy);
    if (flip) canvas.scale(-1, 1);

    // سایه‌ی زیرِ گیاه
    canvas.drawOval(
        Rect.fromCenter(
            center: Offset(0, 1 * u),
            width: (kind == 4 ? 20 : 34) * u,
            height: 8 * u),
        Paint()
          ..color = const Color(0xFF000000)
              .withValues(alpha: (dark ? 0.22 : 0.14) * a));

    final layer = a < 0.99;
    if (layer) {
      canvas.saveLayer(Rect.fromLTRB(-70 * u, -130 * u, 70 * u, 14 * u),
          Paint()..color = Color.fromRGBO(255, 255, 255, a));
    }
    // تکان‌خوردنِ ملایمِ باد حولِ ریشه
    if (kind != 4) canvas.rotate(sway);

    switch (kind) {
      case 0:
        _conifer(canvas, u, r, dark);
      case 2:
        _palm(canvas, u, r, dark, t, seed);
      case 4:
        _cactus(canvas, u, r, dark);
      default:
        _tree(canvas, u, r, dark, kind == 3);
    }

    if (layer) canvas.restore();
    canvas.restore();
  }

  // ───────────────────────── کمک‌ها ─────────────────────────
  static Color _d(Color c, bool dark) =>
      dark ? Color.lerp(c, const Color(0xFF000000), 0.24)! : c;

  static Paint _fill(Color c) => Paint()..color = c;

  static Paint _stroke(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = w
    ..color = c;

  static Offset _quad(Offset a, Offset c, Offset b, double s) {
    final k = 1 - s;
    return a * (k * k) + c * (2 * k * s) + b * (s * s);
  }

  static Offset _quadTan(Offset a, Offset c, Offset b, double s) {
    final k = 1 - s;
    final d = (c - a) * (2 * k) + (b - c) * (2 * s);
    final l = d.distance;
    return l < 0.0001 ? const Offset(1, 0) : d / l;
  }

  // ───────────────────────── درختِ پهن‌برگ / شکوفه ─────────────────────────
  static void _tree(Canvas c, double u, math.Random r, bool dark, bool bloom) {
    final lean = (r.nextDouble() - 0.5) * 5 * u;
    final trunk = _d(const Color(0xFF7B5232), dark);
    final trunkHi = _d(const Color(0xFF9A6B42), dark);

    // تنه‌ی مخروطیِ کمی خمیده
    c.drawPath(
        Path()
          ..moveTo(-3.8 * u, 0)
          ..quadraticBezierTo(-2.4 * u + lean * 0.3, -14 * u, -1.8 * u + lean, -28 * u)
          ..lineTo(1.8 * u + lean, -28 * u)
          ..quadraticBezierTo(2.6 * u + lean * 0.3, -14 * u, 3.8 * u, 0)
          ..close(),
        _fill(trunk));
    c.drawLine(Offset(-1.2 * u, -2 * u), Offset(-0.6 * u + lean * 0.8, -24 * u),
        _stroke(trunkHi, 1.2 * u));
    // دو شاخه‌ی اصلی
    c.drawLine(Offset(lean * 0.8, -20 * u), Offset(-9 * u + lean, -31 * u),
        _stroke(trunk, 2.4 * u));
    c.drawLine(Offset(lean * 0.8, -22 * u), Offset(9 * u + lean, -33 * u),
        _stroke(trunk, 2.4 * u));

    // رنگِ تاج
    final Color base, mid, hi;
    if (bloom) {
      base = _d(const Color(0xFFD9708F), dark);
      mid = _d(const Color(0xFFF08FAE), dark);
      hi = _d(const Color(0xFFFFC2D4), dark);
    } else {
      final v = r.nextInt(3);
      if (v == 0) {
        base = _d(const Color(0xFF2F7A3A), dark);
        mid = _d(const Color(0xFF45A04A), dark);
        hi = _d(const Color(0xFF7BCB63), dark);
      } else if (v == 1) {
        base = _d(const Color(0xFF3F7F3C), dark);
        mid = _d(const Color(0xFF5FA748), dark);
        hi = _d(const Color(0xFF9AD35E), dark);
      } else {
        base = _d(const Color(0xFF2E6F4A), dark);
        mid = _d(const Color(0xFF3F9462), dark);
        hi = _d(const Color(0xFF74C08A), dark);
      }
    }

    final cx = lean, cy = -40 * u;
    final n = 6 + r.nextInt(3);
    final blobs = <(Offset, double)>[];
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + r.nextDouble() * 0.6;
      final rr = (0.55 + 0.45 * r.nextDouble()) * 11 * u;
      blobs.add((
        Offset(cx + math.cos(a) * rr * 0.95, cy + math.sin(a) * rr * 0.7),
        (9.5 + 4.5 * r.nextDouble()) * u
      ));
    }
    blobs.add((Offset(cx, cy - 2 * u), 13 * u));
    for (final b in blobs) {
      c.drawCircle(b.$1 + Offset(0, 2 * u), b.$2, _fill(base));
    }
    for (final b in blobs) {
      c.drawCircle(b.$1, b.$2 * 0.92, _fill(mid));
    }
    for (final b in blobs) {
      c.drawCircle(b.$1 + Offset(-b.$2 * 0.28, -b.$2 * 0.32), b.$2 * 0.5,
          _fill(hi.withValues(alpha: 0.75)));
    }

    // گل‌ها یا میوه‌ها
    final dots = bloom ? 12 : (r.nextBool() ? 5 : 0);
    for (var i = 0; i < dots; i++) {
      final a = r.nextDouble() * math.pi * 2;
      final d = r.nextDouble() * 14 * u;
      final o = Offset(cx + math.cos(a) * d, cy + math.sin(a) * d * 0.7);
      final col = bloom
          ? (i.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFFFE08A))
          : const Color(0xFFE5483C);
      c.drawCircle(o, (bloom ? 1.5 : 1.8) * u, _fill(_d(col, dark)));
    }
  }

  // ───────────────────────── کاج / سرو ─────────────────────────
  static void _conifer(Canvas c, double u, math.Random r, bool dark) {
    final trunk = _d(const Color(0xFF6E4A2E), dark);
    c.drawRect(Rect.fromLTRB(-2.2 * u, -10 * u, 2.2 * u, 0), _fill(trunk));
    final dk = _d(const Color(0xFF21633A), dark);
    final md = _d(const Color(0xFF2F8049), dark);
    final lt = _d(const Color(0xFF55A862), dark);
    final tiers = 3 + r.nextInt(2);
    for (var i = 0; i < tiers; i++) {
      final f = i / tiers;
      final yb = (-8 - f * 30) * u; // پایه‌ی طبقه
      final w = (17 - f * 9) * u; // نیم‌پهنا
      final hgt = (22 - f * 4) * u;
      final path = Path()
        ..moveTo(-w, yb)
        ..quadraticBezierTo(0, yb + 4 * u, w, yb)
        ..lineTo(0, yb - hgt)
        ..close();
      c.drawPath(path, _fill(i.isEven ? md : dk));
      // نیمه‌ی روشنِ سمتِ چپ
      c.drawPath(
          Path()
            ..moveTo(-w, yb)
            ..lineTo(0, yb - hgt)
            ..lineTo(0, yb + 1 * u)
            ..close(),
          _fill(lt.withValues(alpha: 0.45)));
    }
  }

  // ───────────────────────── نخل ─────────────────────────
  static void _palm(Canvas c, double u, math.Random r, bool dark, double t,
      int seed) {
    final lean = (r.nextDouble() - 0.5) * 12 * u;
    final top = Offset(lean, -50 * u);
    final ctl = Offset(lean * 0.15 - 3 * u * (lean >= 0 ? 1 : -1), -26 * u);
    final trunk = _d(const Color(0xFF8B6A3E), dark);
    final ring = const Color(0xFF000000).withValues(alpha: 0.2);

    // تنه: دو لبه‌ی منحنی
    final left = Path()..moveTo(-3.6 * u, 0);
    left.quadraticBezierTo(ctl.dx - 3 * u, ctl.dy, top.dx - 1.8 * u, top.dy);
    left.lineTo(top.dx + 1.8 * u, top.dy);
    left.quadraticBezierTo(ctl.dx + 3 * u, ctl.dy, 3.6 * u, 0);
    left.close();
    c.drawPath(left, _fill(trunk));
    for (var i = 1; i < 9; i++) {
      final s = i / 9.0;
      final q = _quad(Offset.zero, ctl, top, s);
      final w = (3.4 - 1.6 * s) * u;
      c.drawLine(Offset(q.dx - w, q.dy), Offset(q.dx + w, q.dy + 1.3 * u),
          _stroke(ring, 0.9 * u));
    }

    // نارگیل‌ها
    final coco = _d(const Color(0xFF5A3C22), dark);
    for (var i = 0; i < 3; i++) {
      c.drawCircle(top + Offset((i - 1) * 3.2 * u, 2.6 * u + (i == 1 ? 1.5 * u : 0)),
          2.3 * u, _fill(coco));
    }

    // برگ‌ها با پرچه‌های ریز
    final n = 8 + r.nextInt(2);
    final c1 = _d(const Color(0xFF2E8B4A), dark);
    final c2 = _d(const Color(0xFF58B25A), dark);
    for (var i = 0; i < n; i++) {
      final a = -math.pi + (i + 0.5) / n * math.pi;
      final len = (24 + 5 * r.nextDouble()) * u;
      final wob = math.sin(t * 1.5 + i + seed) * 1.5 * u;
      final droop = (5 + 7 * (math.cos(a)).abs()) * u;
      final end = top +
          Offset(math.cos(a) * len, math.sin(a) * len * 0.5 + droop + wob);
      final cp = top +
          Offset(math.cos(a) * len * 0.55, math.sin(a) * len * 0.95 - 5 * u);
      final col = i.isEven ? c1 : c2;
      c.drawPath(
          Path()
            ..moveTo(top.dx, top.dy)
            ..quadraticBezierTo(cp.dx, cp.dy, end.dx, end.dy),
          _stroke(col, 2.2 * u));
      // پرچه‌ها
      final lp = _stroke(col, 1.1 * u);
      for (var k = 1; k <= 7; k++) {
        final s = 0.22 + k * 0.105;
        final pt = _quad(top, cp, end, s);
        final tg = _quadTan(top, cp, end, s);
        final nr = Offset(-tg.dy, tg.dx);
        final ll = (7.5 - 4.5 * s) * u;
        for (final sg in const [-1.0, 1.0]) {
          final dir = tg * 0.7 + nr * (0.7 * sg) + const Offset(0, 0.35);
          final dl = dir.distance;
          c.drawLine(pt, pt + dir / dl * ll, lp);
        }
      }
    }
  }

  // ───────────────────────── کاکتوس ─────────────────────────
  static void _cactus(Canvas c, double u, math.Random r, bool dark) {
    final body = _d(const Color(0xFF4F9D5D), dark);
    final shade = _d(const Color(0xFF3A7D48), dark);
    final light = _d(const Color(0xFF7CC38A), dark);
    final h = (32 + 8 * r.nextDouble()) * u;
    final bw = 5.2 * u;

    // بازوها (پشتِ تنه)
    final arms = <(double, double, double)>[]; // (side, y, upLen)
    if (r.nextDouble() < 0.85) {
      arms.add((-1.0, -h * (0.35 + 0.15 * r.nextDouble()), (8 + 8 * r.nextDouble()) * u));
    }
    if (r.nextDouble() < 0.75) {
      arms.add((1.0, -h * (0.5 + 0.15 * r.nextDouble()), (8 + 9 * r.nextDouble()) * u));
    }
    for (final a in arms) {
      final path = Path()
        ..moveTo(a.$1 * 3 * u, a.$2)
        ..lineTo(a.$1 * 11.5 * u, a.$2)
        ..lineTo(a.$1 * 11.5 * u, a.$2 - a.$3);
      c.drawPath(path, _stroke(shade, 5.6 * u));
      c.drawPath(path, _stroke(body, 4.4 * u));
      c.drawLine(Offset(a.$1 * 11.5 * u - 0.9 * u, a.$2 - 1 * u),
          Offset(a.$1 * 11.5 * u - 0.9 * u, a.$2 - a.$3 + 1 * u),
          _stroke(light.withValues(alpha: 0.6), 0.9 * u));
    }

    // تنه‌ی اصلی با لبه‌ی گرد
    final rr = RRect.fromRectAndRadius(
        Rect.fromLTRB(-bw, -h, bw, 0), Radius.circular(bw));
    c.drawRRect(rr, _fill(shade));
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(-bw + 0.8 * u, -h + 0.8 * u, bw - 0.8 * u, 0),
            Radius.circular(bw - 0.8 * u)),
        _fill(body));
    // برجستگی‌های طولی
    final rib = _stroke(shade.withValues(alpha: 0.8), 0.8 * u);
    c.drawLine(Offset(-1.6 * u, -h + 3 * u), Offset(-1.6 * u, -2 * u), rib);
    c.drawLine(Offset(1.8 * u, -h + 3 * u), Offset(1.8 * u, -2 * u), rib);
    c.drawLine(Offset(-3.4 * u, -h + 4 * u), Offset(-3.4 * u, -3 * u),
        _stroke(light.withValues(alpha: 0.55), 1.0 * u));
    // خارها
    final sp = _fill(const Color(0xFFFFF3C4).withValues(alpha: 0.9));
    for (var i = 0; i < 9; i++) {
      c.drawCircle(
          Offset((r.nextDouble() - 0.5) * 7 * u, -h * (0.1 + 0.85 * r.nextDouble())),
          0.55 * u,
          sp);
    }
    // گلِ سرِ کاکتوس
    if (r.nextDouble() < 0.65) {
      final fc = r.nextBool() ? const Color(0xFFFF6F9C) : const Color(0xFFFFC94A);
      final o = Offset(0, -h - 0.5 * u);
      for (var i = 0; i < 5; i++) {
        final a = i / 5 * math.pi * 2 - math.pi / 2;
        c.drawCircle(o + Offset(math.cos(a), math.sin(a)) * 2.3 * u, 1.8 * u,
            _fill(_d(fc, dark)));
      }
      c.drawCircle(o, 1.3 * u, _fill(const Color(0xFFFFF1A8)));
    }
  }
}
