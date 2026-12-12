import 'package:flutter/material.dart';
import '../theme/grat_palette.dart';

/// شعارِ «افکارت رو روی موج جدید تنظیم کن و منتظر معجزه‌های زندگیت باش.»
/// دو شاخه‌ی برگ دو طرفِ متن و یک خطِ جداکننده با نیلوفر زیرش.
/// برای گذاشتن درست قبل از اولین کادرِ محتوایی هر صفحه.
class WaveSlogan extends StatelessWidget {
  const WaveSlogan({super.key, this.padding = const EdgeInsets.fromLTRB(18, 14, 18, 4)});

  final EdgeInsetsGeometry padding;

  static const String text =
      'افکارت رو روی موج جدید تنظیم کن\nو منتظر معجزه‌های زندگیت باش.';

  @override
  Widget build(BuildContext context) {
    final pal = GratPalette.of(context);
    final line = Expanded(
      child: Container(
        height: 1,
        color: pal.emerald300.withValues(alpha: 0.55),
      ),
    );
    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Transform.flip(
                flipX: true,
                child: Icon(Icons.eco_outlined, size: 30, color: pal.emerald700),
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
              Icon(Icons.eco_outlined, size: 30, color: pal.emerald700),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const SizedBox(width: 24),
              line,
              const SizedBox(width: 10),
              Icon(Icons.spa_outlined, size: 22, color: pal.gold600),
              const SizedBox(width: 10),
              line,
              const SizedBox(width: 24),
            ],
          ),
        ],
      ),
    );
  }
}
