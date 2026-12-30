import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/background_store.dart';
import '../../widgets/dark_adapt.dart';
import '../beliefs_tab.dart';
import '../gratitude_tab.dart';
import '../home_tab.dart';
import '../store_tab.dart';

/// صفحه‌های تمرین که برای مدیر داخلِ تبِ «هدف گذاری» باز می‌شوند:
/// ۰ خانه، ۱ بازی فراوانی، ۲ شکرگذاری، ۳ بازنویسی
class AdminPracticePage extends StatelessWidget {
  const AdminPracticePage(
      {super.key, required this.page, required this.onOpenStore});
  final int page;
  final VoidCallback onOpenStore;

  @override
  Widget build(BuildContext context) {
    final hasBg = context.watch<BackgroundStore>().overridesBackdrop;
    return ColoredBox(
      color: hasBg ? Colors.transparent : Colors.white,
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: switch (page) {
          0 => HomeTab(onOpenStore: onOpenStore),
          1 => const StoreTab(),
          2 => const GratitudeTab(),
          _ => DarkAdapt(
              child: ColoredBox(
                color: hasBg ? Colors.transparent : Colors.white,
                child: const BeliefsTab(),
              ),
            ),
        },
      ),
    );
  }
}

/// ردیفِ دکمه‌ها: خانه و بازی فراوانی سمتِ راستِ دکمه‌ی دایره‌ای،
/// شکرگذاری و بازنویسی سمتِ چپِ آن.
class AdminPracticeRow extends StatelessWidget {
  const AdminPracticeRow({
    super.key,
    required this.active,
    required this.onTap,
    required this.center,
    required this.color,
    required this.borderColor,
    required this.dimColor,
  });
  final int? active;
  final ValueChanged<int> onTap;
  final Widget center;
  final Color color, borderColor, dimColor;

  static const _items = [
    (Icons.home_outlined, 'خانه'),
    (Icons.shopping_bag_outlined, 'بازی فراوانی'),
    (Icons.volunteer_activism_outlined, 'شکرگذاری'),
    (Icons.auto_fix_high_outlined, 'بازنویسی'),
  ];

  Widget _side(List<int> pages) => Expanded(
        child: Material(
          color: color,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: borderColor)),
          child: Row(
            children: [
              for (final i in pages) Expanded(child: _item(i)),
            ],
          ),
        ),
      );

  Widget _item(int i) {
    final c = i == active ? const Color(0xFF178A7C) : dimColor;
    return InkWell(
      onTap: () => onTap(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(_items[i].$1, size: 22, color: c),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_items[i].$2,
                maxLines: 1,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight:
                        i == active ? FontWeight.w900 : FontWeight.w500,
                    color: c)),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          _side(const [0, 1]),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: center),
          _side(const [2, 3]),
        ],
      ),
    );
  }
}
