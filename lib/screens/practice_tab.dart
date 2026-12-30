import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../state/background_store.dart';
import '../widgets/dark_adapt.dart';
import '../widgets/paywall.dart';
import '../widgets/web_tab_bars.dart';

import 'beliefs_tab.dart';
import 'friends_tab.dart';
import 'goal_gate.dart';
import 'gratitude_tab.dart';
import 'home_tab.dart';
import 'neuro_signal_tab.dart';
import 'store_tab.dart';

/// زیرتب «سیگنال» فعلاً مخفی است. برای برگرداندنش فقط این را true کن.
const bool kShowSignalSubTab = false;

/// تب «تمرین» با ۶ زیرتب:
///   [خانه] [بازی فراوانی] [شکرگذاری] [بازنویسی] [سیگنال] [دوستان]
/// ترتیب RTL: خانه سمت راست، دوستان (بخش اجتماعی) سمت چپ.
class PracticeTab extends StatefulWidget {
  const PracticeTab({super.key});

  @override
  State<PracticeTab> createState() => _PracticeTabState();
}

class _PracticeTabState extends State<PracticeTab> {
  // 2 = شکرگذاری (پیش‌فرض)
  int _sub = 2;

  // زیرتب‌ها تنبل ساخته می‌شن: فقط زیرتبِ فعال موقع ورود به «تمرین»؛ بقیه اولین
  // باری که بازشون کنی. (قبلاً هر ۴ زیرتب با عکس/GIF/صدا یک‌جا ساخته می‌شد و تب هنگ می‌کرد.)
  // بعد از اولین ساخت، زنده می‌مونن (حالت حفظ می‌شه).
  final Set<int> _built = <int>{2};

  // شماره‌ی زیرتب‌ها (۴ = سیگنال فقط وقتی kShowSignalSubTab روشن باشد)
  static const List<int> _visible = [
    0,
    1,
    2,
    3,
    if (kShowSignalSubTab) 4,
    5,
  ];

  Widget _lazy(int i, Widget Function() make) => _built.contains(i)
      ? TickerMode(enabled: i == _sub, child: make())
      : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      // مدیر: چهار صفحه‌ی تمرین به «هدف گذاری» رفته‌اند؛ اینجا فقط دوستان
      builder: (context, _) => canSeeDesertMap
          ? const Padding(
              padding: EdgeInsets.only(top: 14),
              child: PremiumGate(
                  title: 'دوستان هم‌فرکانسی', child: FriendsTab()),
            )
          : _tabs(context),
    );
  }

  Widget _tabs(BuildContext context) {
    // وب: #grat-root پس‌زمینه‌ی --paper دارد (سفید)، ولی وقتی پس‌زمینه‌ی
    // دلخواه (تصویر/ویدیو) فعاله شفاف می‌شه (body.bg-mode-image #grat-root).
    // محتوای زیرتب‌ها فعلاً روشنه، پس در تم تاریک همون کرم قبلی می‌مونه.
    final hasBg = context.watch<BackgroundStore>().overridesBackdrop;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    _built.add(_sub);
    final paper = hasBg
        ? Colors.transparent
        : (isDark ? const Color(0xFFFFFFFF) : Colors.white);

    return ColoredBox(
      color: paper,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: IndexedStack(
          index: _visible.indexOf(_sub),
          children: [
            // 0 = خانه
            _lazy(0, () => HomeTab(onOpenStore: () => setState(() => _sub = 1))),
            // 1 = بازی فراوانی
            _lazy(1, () => const StoreTab()),
            // 2 = شکرگذاری
            _lazy(2, () => const GratitudeTab()),
            // 3 = بازنویسی (باورها)
            _lazy(
                3,
                () => DarkAdapt(
                      child: ColoredBox(
                        color: hasBg ? Colors.transparent : Colors.white,
                        child: const BeliefsTab(),
                      ),
                    )),
            // 4 = سیگنال (فعلاً مخفی؛ kShowSignalSubTab)
            if (kShowSignalSubTab) _lazy(4, () => const NeuroSignalTab()),
            // 5 = دوستان هم‌فرکانسی
            _lazy(
                5,
                () => const PremiumGate(
                    title: 'دوستان هم‌فرکانسی', child: FriendsTab())),
          ],
        ),
        ),
        bottomNavigationBar: WebSubTabBar(
          index: _visible.indexOf(_sub),
          onTap: (i) => setState(() => _sub = _visible[i]),
          items: [
            WebTabItem(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home,
              label: 'خانه',
            ),
            WebTabItem(
              icon: Icons.shopping_bag_outlined,
              selectedIcon: Icons.shopping_bag,
              label: 'بازی فراوانی',
            ),
            WebTabItem(
              icon: Icons.volunteer_activism_outlined,
              selectedIcon: Icons.volunteer_activism,
              label: 'شکرگذاری',
            ),
            WebTabItem(
              icon: Icons.auto_fix_high_outlined,
              selectedIcon: Icons.auto_fix_high,
              label: 'بازنویسی',
            ),
            if (kShowSignalSubTab)
              WebTabItem(
                icon: Icons.bolt_outlined,
                selectedIcon: Icons.bolt,
                label: 'سیگنال',
              ),
            WebTabItem(
              icon: Icons.diversity_3_outlined,
              selectedIcon: Icons.diversity_3,
              label: 'دوستان',
            ),
          ],
        ),
      ),
    );
  }
}
