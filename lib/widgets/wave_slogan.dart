import 'package:flutter/material.dart';
import '../theme/grat_palette.dart';

/// شعارِ «افکارت رو روی موج جدید تنظیم کن و منتظر معجزه‌های زندگیت باش.»
/// دو شاخه‌ی برگِ مورب دو طرفِ متن و یک خطِ جداکننده با نیلوفرِ طلاییِ توخالی.
/// برای گذاشتن درست قبل از اولین کادرِ محتوایی هر صفحه.
class WaveSlogan extends StatelessWidget {
  const WaveSlogan(
      {super.key,
      this.padding = const EdgeInsets.fromLTRB(18, 14, 18, 4),
      this.leaves = true});

  /// false = بدونِ شاخه‌های برگِ دو طرف
  final bool leaves;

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
              if (leaves)
                Image.asset('assets/world/wave_leaf.png', height: 38),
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
              if (leaves)
                Transform.flip(
                  flipX: true,
                  child: Image.asset('assets/world/wave_leaf.png', height: 38),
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
