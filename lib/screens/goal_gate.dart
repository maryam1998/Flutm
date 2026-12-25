import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../state/background_store.dart';
import '../theme/web_palette.dart';
import '../widgets/paywall.dart';
import 'map_tab.dart';
import 'settings_sheet.dart';

/// نقشه‌ی بیابان (سیستم هدف‌گذاریِ فعلی) فقط برای این ایمیل‌ها دیده می‌شود.
const Set<String> kDesertMapEmails = {'maryam.s.sharifiyan@gmail.com'};

bool get canSeeDesertMap {
  final email = AuthService.instance.user?.email?.trim().toLowerCase();
  return email != null && kDesertMapEmails.contains(email);
}

/// تبِ «هدف گذاری»: صاحبِ دسترسی نقشه را می‌بیند؛ بقیه پیامِ «به‌زودی».
class GoalGate extends StatelessWidget {
  const GoalGate({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) => canSeeDesertMap
          ? const PremiumGate(title: 'هدف گذاری', child: MapTab())
          : const _ComingSoon(),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon();

  @override
  Widget build(BuildContext context) {
    final p = WebPalette.of(context);
    final hasBg = context.watch<BackgroundStore>().overridesBackdrop;
    return ColoredBox(
      color: hasBg ? Colors.transparent : p.bg2,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('هدف گذاری'),
          actions: [
            // تنظیمات (و خروج از حساب) فقط از همین تب باز می‌شود
            IconButton(
              tooltip: 'تنظیمات',
              icon: const Icon(Icons.settings),
              onPressed: () => showSettingsSheet(context),
            ),
          ],
        ),
        body: Center(
          child: Text(
            'سیستم جدید هدف‌گذاری به‌زودی…',
            style: TextStyle(color: p.textDim),
          ),
        ),
      ),
    );
  }
}
