import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/background_store.dart';
import '../../widgets/dark_adapt.dart';
import '../../widgets/paywall.dart';
import '../beliefs_tab.dart';
import '../friends_tab.dart';
import '../gratitude_tab.dart';
import '../shenakht/shenakht_tab.dart';
import '../store_tab.dart';

/// صفحه‌های تمرین که برای مدیر داخلِ تبِ «هدف گذاری» باز می‌شوند:
/// ۰ شناخت، ۱ بازی فراوانی، ۲ شکرگذاری، ۳ بازنویسی، ۴ دوستان
class AdminPracticePage extends StatelessWidget {
  const AdminPracticePage(
      {super.key, required this.page, required this.onOpenStore});
  final int page;
  final VoidCallback onOpenStore;

  @override
  Widget build(BuildContext context) {
    final hasBg = context.watch<BackgroundStore>().overridesBackdrop;
    return ColoredBox(
      color: hasBg ? Colors.transparent : const Color(0xFFF6F4FB),
      child: Padding(
        padding: EdgeInsets.only(top: page == 0 ? 0 : 14),
        child: switch (page) {
          0 => const PremiumGate(
              title: 'شناخت', child: DarkAdapt(child: ShenakhtTab())),
          4 => const PremiumGate(
              title: 'دوستان هم‌فرکانسی', child: FriendsTab()),
          1 => const StoreTab(),
          2 => const GratitudeTab(),
          _ => DarkAdapt(
              child: ColoredBox(
                color: hasBg ? Colors.transparent : const Color(0xFFF6F4FB),
                child: const BeliefsTab(),
              ),
            ),
        },
      ),
    );
  }
}

/// ردیفِ آیکون‌های رنگیِ بالای نوارِ پایین (راست به چپ):
/// شناخت، شکرگذاری، نمای تصویری، بازی فراوانی، بازنویسی، دوستان
class AdminPracticeRow extends StatelessWidget {
  const AdminPracticeRow({
    super.key,
    required this.active,
    required this.onTap,
    required this.visual,
    required this.onVisual,
  });
  final int? active;
  final ValueChanged<int> onTap;

  /// true = نمای تصویری باز است و دکمه «جدول متنی» می‌شود
  final bool visual;
  final VoidCallback onVisual;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget item(String label, Color tile, Color ink, Widget icon,
            VoidCallback tap, {bool on = false}) =>
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 25,
                height: 25,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: dark ? ink.withValues(alpha: 0.25) : tile,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: IconTheme(
                  data: IconThemeData(size: 18, color: dark ? tile : ink),
                  child: icon,
                ),
              ),
              const SizedBox(height: 3),
              Text(label,
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: on ? FontWeight.w900 : FontWeight.w500,
                      color: dark ? Colors.white : const Color(0xFF15151C))),
            ]),
          ),
        );

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF161925) : const Color(0xFFFAFAFC),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1F2A2450), blurRadius: 10, offset: Offset(0, 3)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            textDirection: TextDirection.rtl,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final w in [
                item(
                    'شناخت',
                    const Color(0xFFF4D9FA),
                    const Color(0xFF8E3FA8),
                    Builder(
                        builder: (context) => CustomPaint(
                            size: const Size(18, 18),
                            painter: _HeadHeartPainter(
                                IconTheme.of(context).color!))),
                    () => onTap(0),
                    on: active == 0),
                item(
                    'شکرگذاری',
                    const Color(0xFFFBDCEB),
                    const Color(0xFFA94F7C),
                    const Icon(Icons.volunteer_activism_outlined),
                    () => onTap(2),
                    on: active == 2),
                item(
                    visual ? 'جدول متنی' : 'نمای تصویری',
                    const Color(0xFFD2F0F0),
                    const Color(0xFF1F6F6B),
                    Icon(visual
                        ? Icons.table_rows_outlined
                        : Icons.image_outlined),
                    onVisual),
                item(
                    'بازی فراوانی',
                    const Color(0xFFFDE0CC),
                    const Color(0xFFB8622C),
                    const Icon(Icons.shopping_bag_outlined),
                    () => onTap(1),
                    on: active == 1),
                item(
                    'بازنویسی',
                    const Color(0xFFE3DFFA),
                    const Color(0xFF5B5494),
                    const Icon(Icons.auto_fix_high_outlined),
                    () => onTap(3),
                    on: active == 3),
                item(
                    'دوستان',
                    const Color(0xFFFFEFC2),
                    const Color(0xFFD9A62E),
                    const Icon(Icons.people_alt_outlined),
                    () => onTap(4),
                    on: active == 4),
              ])
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: w)),
            ],
          ),
        ),
      ),
    );
  }
}

/// آیکونِ «شناخت»: نیم‌رخِ سر با قلبِ داخلش
class _HeadHeartPainter extends CustomPainter {
  _HeadHeartPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
        Path()
          ..moveTo(7, 22)
          ..lineTo(7, 17.5)
          ..cubicTo(4.5, 15.8, 3, 13.2, 3, 10.5)
          ..cubicTo(3, 5.8, 7, 2, 12, 2)
          ..cubicTo(16.6, 2, 20, 5.3, 20.3, 9.5)
          ..lineTo(22, 13)
          ..lineTo(20, 13.8)
          ..lineTo(20, 16.5)
          ..quadraticBezierTo(20, 18.5, 18, 18.5)
          ..lineTo(15.5, 18.5)
          ..lineTo(15.5, 22),
        line);
    canvas.drawPath(
        Path()
          ..moveTo(11.5, 14)
          ..cubicTo(5.5, 10, 8, 5.5, 11.5, 8)
          ..cubicTo(15, 5.5, 17.5, 10, 11.5, 14)
          ..close(),
        line);
  }

  @override
  bool shouldRepaint(covariant _HeadHeartPainter o) => o.color != color;
}
