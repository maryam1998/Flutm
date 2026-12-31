import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/abundance_store.dart';
import '../theme/grat_palette.dart';
import '../utils/money_format.dart';
import '../widgets/abundance_card.dart';
import '../widgets/abundance_settings_sheet.dart';
import '../widgets/card_edit_sheet.dart';
import '../widgets/wave_slogan.dart';

/// سربرگِ «بازی فراوانی» (قبلاً بالای تب خانه):
/// کارت بانک → شعار → بنر امروز → تنظیم مبلغ شروع
class AbundanceHeader extends StatelessWidget {
  const AbundanceHeader({super.key});

  static const double _px = 2; // لیستِ بازی فراوانی خودش ۱۶ فاصله دارد

  @override
  Widget build(BuildContext context) {
    final pal = GratPalette.of(context);
    final store = context.watch<AbundanceStore>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // .bank-card  margin:14px 18px 6px
        Padding(
          padding: const EdgeInsets.fromLTRB(_px, 14, _px, 6),
          child: AbundanceCard(
            balance: store.balance,
            card: store.card,
            onEdit: () => CardEditSheet.show(
              context: context,
              initial: store.card,
              onSave: (c) => store.updateCard(c),
            ),
          ),
        ),
        // شعارِ موج جدید: زیرِ کارت
        const WaveSlogan(
            padding: EdgeInsets.fromLTRB(_px, 14, _px, 4), leaves: false),
        // .today-banner  margin:12px 18px 0
        Padding(
          padding: const EdgeInsets.fromLTRB(_px, 12, _px, 0),
          child: _todayBanner(pal, store),
        ),
        // .ghost-btn  margin:-4px 18px 10px
        Padding(
          padding: const EdgeInsets.fromLTRB(_px, 8, _px, 10),
          child: _ghostBtn(
            pal,
            '⚙️ تنظیم مبلغ شروع بازی فراوانی',
            () => AbundanceSettingsSheet.show(
              context: context,
              startAmount: store.settings.startAmount,
              step: store.settings.step,
              currency: store.settings.currency,
              onSave: (v) => store.updateSettings(
                startAmount: v.startAmount,
                step: v.step,
                currency: v.currency,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── .today-banner ───
  Widget _todayBanner(GratPalette pal, AbundanceStore store) {
    final isZero = store.balance <= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: pal.tint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.gold300),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              isZero
                  ? '🎉 امروز همه‌ی ${formatMoney(store.todayDeposit)} رو خرج کردی؛ فردا مبلغ بزرگ‌تری منتظرته'
                  : 'امروز ${formatMoney(store.todayDeposit)} به حسابت اضافه شد ✨ — باید همین امروز خرجش کنی',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: pal.gold600,
                height: 1.6,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: pal.gold500,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'روز ${toFaDigits(store.daysPassed.toString())}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── .ghost-btn ───
  Widget _ghostBtn(GratPalette pal, String text, VoidCallback onTap) {
    return Material(
      color: pal.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pal.line),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: pal.ink,
            ),
          ),
        ),
      ),
    );
  }
}
