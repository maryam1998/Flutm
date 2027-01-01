import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../widgets/paywall.dart';
import 'map_tab.dart';
import 'two_paths/two_paths_screen.dart';

/// نقشه‌ی بیابان (سیستم هدف‌گذاریِ فعلی) فقط برای این ایمیل‌ها دیده می‌شود.
const Set<String> kDesertMapEmails = {'maryam.s.sharifiyan@gmail.com'};

bool get canSeeDesertMap {
  final email = AuthService.instance.user?.email?.trim().toLowerCase();
  return email != null && kDesertMapEmails.contains(email);
}

/// تبِ «هدف گذاری»: همه طرحِ «دو مسیر» را می‌بینند؛
/// فقط مدیر کلیدِ رفتن به نقشه‌ی بیابان را هم دارد.
class GoalGate extends StatelessWidget {
  const GoalGate({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      // برای بقیه، قفلِ اشتراک داخلِ خودِ صفحه است تا نوارها و تمرین‌ها بمانند
      builder: (context, _) => canSeeDesertMap
          ? const PremiumGate(title: 'هدف گذاری', child: _AdminGoals())
          : const TwoPathsScreen(tabsAtBottom: true),
    );
  }
}

class _AdminGoals extends StatefulWidget {
  const _AdminGoals();
  @override
  State<_AdminGoals> createState() => _AdminGoalsState();
}

class _AdminGoalsState extends State<_AdminGoals> {
  bool _desert = false;
  bool _desertBuilt = false; // نقشه فقط بعد از اولین انتخاب ساخته می‌شود

  Widget _page(bool visible, Widget child) => Offstage(
        offstage: !visible,
        child: TickerMode(enabled: visible, child: child),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('دو آینده')),
              ButtonSegment(value: true, label: Text('نقشه')),
            ],
            selected: {_desert},
            onSelectionChanged: (v) => setState(() {
              _desert = v.first;
              if (_desert) _desertBuilt = true;
            }),
          ),
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _page(!_desert, const TwoPathsScreen(tabsAtBottom: true)),
              if (_desertBuilt) _page(
                    _desert, const SafeArea(top: false, child: MapTab())),
            ],
          ),
        ),
      ],
    );
  }
}
