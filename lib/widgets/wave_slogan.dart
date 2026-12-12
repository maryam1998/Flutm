import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/grat_palette.dart';

/// شعارِ «افکارت رو روی موج جدید تنظیم کن و منتظر معجزه‌های زندگیت باش.»
/// دو شاخه‌ی برگِ مورب دو طرفِ متن و یک خطِ جداکننده با نیلوفرِ طلاییِ توخالی.
/// برای گذاشتن درست قبل از اولین کادرِ محتوایی هر صفحه.
class WaveSlogan extends StatelessWidget {
  const WaveSlogan(
      {super.key, this.padding = const EdgeInsets.fromLTRB(18, 14, 18, 4)});

  final EdgeInsetsGeometry padding;

  static const String text =
      'افکارت رو روی موج جدید تنظیم کن\nو منتظر معجزه‌های زندگیت باش.';

  @override
  Widget build(BuildContext context) {
    final pal = GratPalette.of(context);
    final lineColor = pal.emerald300.withValues(alpha: 0.55);
    Widget line() => Expanded(child: Container(height: 1, color: lineColor));
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // شاخه‌ی چپ: ساقه از پایین‌راست به بالاچپ
              CustomPaint(
                size: const Size(30, 34),
                painter: _SprigPainter(pal.emerald700, mirror: false),
              ),
              Expanded(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    color: pal.emerald700,
                    fontSize: 15.5,
                    height: 1.75,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              // شاخه‌ی راست: قرینه
              CustomPaint(
                size: const Size(30, 34),
                painter: _SprigPainter(pal.emerald700, mirror: true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 20),
              line(),
              const SizedBox(width: 12),
              CustomPaint(
                size: const Size(30, 20),
                painter: _LotusPainter(pal.gold500),
              ),
              const SizedBox(width: 12),
              line(),
              const SizedBox(width: 20),
            ],
          ),
        ],
      ),
    );
  }
}

/// شاخه‌ی برگ: ساقه‌ی مورب با پنج برگِ نوک‌تیز (یکی در نوک، بقیه یک‌درمیان دو طرف)
class _SprigPainter extends CustomPainter {
  _SprigPainter(this.color, {required this.mirror});
  final Color color;
  final bool mirror;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (mirror) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final sx = size.width / 100, sy = size.height / 100;
    Offset p(double x, double y) => Offset(x * sx, y * sy);
    final from = p(88, 96), to = p(30, 26);
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawLine(
        from,
        to,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true);

    void leaf(Offset base, double deg, double len, double wid) {
      final a = deg * math.pi / 180;
      final dir = Offset(math.cos(a), math.sin(a));
      final nrm = Offset(-dir.dy, dir.dx);
      final tip = base + dir * len;
      final mid = base + dir * (len * 0.5);
      final path = Path()
        ..moveTo(base.dx, base.dy)
        ..quadraticBezierTo(mid.dx + nrm.dx * wid, mid.dy + nrm.dy * wid,
            tip.dx, tip.dy)
        ..quadraticBezierTo(mid.dx - nrm.dx * wid, mid.dy - nrm.dy * wid,
            base.dx, base.dy)
        ..close();
      canvas.drawPath(path, fill);
    }

    Offset at(double t) => Offset.lerp(from, to, t)!;
    final k = (sx + sy) / 2;
    leaf(to, -128, 27 * k, 6.2 * k); // برگِ نوک
    leaf(at(0.20), -88, 24 * k, 5.8 * k); // راست (رو به بالا)
    leaf(at(0.30), 180, 25 * k, 5.8 * k); // چپ
    leaf(at(0.50), -85, 25 * k, 5.8 * k);
    leaf(at(0.62), 180, 25 * k, 5.8 * k);
    leaf(at(0.80), -82, 24 * k, 5.8 * k);
    leaf(at(0.90), 176, 22 * k, 5.4 * k);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SprigPainter o) =>
      o.color != color || o.mirror != mirror;
}

/// نیلوفرِ طلاییِ توخالی: یک گلبرگِ میانی، دو گلبرگِ کناری و دو گلبرگِ پهنِ پایین
class _LotusPainter extends CustomPainter {
  _LotusPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 100, sy = size.height / 100;
    Offset p(double x, double y) => Offset(x * sx, y * sy);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    Path petal(Offset a, Offset c1, Offset tip, Offset c2) => Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(c1.dx, c1.dy, tip.dx, tip.dy)
      ..quadraticBezierTo(c2.dx, c2.dy, a.dx, a.dy)
      ..close();

    final base = p(50, 92);
    // گلبرگ‌های پهنِ بیرونی (پایین)
    canvas.drawPath(petal(base, p(14, 98), p(2, 48), p(26, 56)), stroke);
    canvas.drawPath(petal(base, p(86, 98), p(98, 48), p(74, 56)), stroke);
    // گلبرگ‌های کناری
    canvas.drawPath(petal(base, p(22, 78), p(22, 12), p(40, 40)), stroke);
    canvas.drawPath(petal(base, p(78, 78), p(78, 12), p(60, 40)), stroke);
    // گلبرگِ میانی
    canvas.drawPath(petal(base, p(28, 52), p(50, 0), p(72, 52)), stroke);
  }

  @override
  bool shouldRepaint(covariant _LotusPainter o) => o.color != color;
}
