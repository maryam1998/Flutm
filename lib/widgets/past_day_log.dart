import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/abundance_models.dart';
import '../models/future_version.dart';
import '../services/premium_service.dart';
import '../services/quiet_snack.dart';
import '../state/abundance_store.dart';
import '../state/beliefs_store.dart';
import '../state/gratitude_store.dart';
import '../utils/money_format.dart';
import '../utils/thousands_input_formatter.dart';
import 'grat_period_calendar.dart';
import 'paywall.dart';

/// ثبت شکرگذاری / خواندن / خرید برای روزهای جاافتاده (تپ روی روز در تقویم)

DateTime _noon(DateTime d) => DateTime(d.year, d.month, d.day, 12);

void _say(ScaffoldMessengerState m, String text) {
  m.quietSnack(SnackBar(
    content: Text(text),
    duration: const Duration(milliseconds: 1800),
    behavior: SnackBarBehavior.floating,
  ));
}

Future<bool> _ask(BuildContext context, DateTime day, Widget body) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text('ثبت برای ${GratCal.fullDate(day)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(child: body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('انصراف')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ثبت')),
        ],
      ),
    ),
  );
  return ok == true;
}

Future<void> logPastGratitude(
    BuildContext context, GratitudeStore store, DateTime day) async {
  final messenger = ScaffoldMessenger.of(context);
  final ctrl = TextEditingController();
  final ok = await _ask(
    context,
    day,
    TextField(
      controller: ctrl,
      minLines: 3,
      maxLines: 7,
      autofocus: true,
      style: const TextStyle(fontSize: 13.5, height: 1.8),
      decoration: const InputDecoration(
        hintText: 'هر خط یک شکرگذاری…\n(خالی بذاری هم روز ثبت می‌شه)',
        border: OutlineInputBorder(),
      ),
    ),
  );
  if (!ok || !context.mounted) return;

  var lines = ctrl.text
      .split('\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (lines.isEmpty) lines = ['تو ذهنم شکرگذاری کردم'];

  final used = store.entries.where((e) => e.source == 'manual').length;
  if (!await premiumAllowOrPaywall(context,
      used: used + lines.length - 1,
      limit: kFreeGratitudeLimit,
      what: 'شکرگذاری')) {
    return;
  }
  for (final line in lines) {
    await store.add(text: line, at: _noon(day));
  }
  _say(messenger, 'ثبت شد 🙏');
}

Future<void> logPastReading(BuildContext context, DateTime day,
    {FutureReadCycle? cycle}) async {
  final store = context.read<BeliefsStore>();
  final messenger = ScaffoldMessenger.of(context);
  final ok = await _ask(
    context,
    day,
    const Text('متنم رو این روز خوندم.',
        style: TextStyle(fontSize: 13.5, height: 1.8)),
  );
  if (!ok) return;
  await store.markReadOn(_noon(day), cycle: cycle);
  _say(messenger, 'ثبت شد 🌱');
}

class _Row {
  final name = TextEditingController();
  final price = TextEditingController();
}

Future<void> logPastPurchase(
    BuildContext context, AbundanceStore store, DateTime day) async {
  final grat = context.read<GratitudeStore>();
  final messenger = ScaffoldMessenger.of(context);
  final rows = <_Row>[_Row()];
  final left = store.remainingOn(day);

  // اگر چیزی ناقص باشد، پنجره با همان نوشته‌ها دوباره باز می‌شود
  String? error;
  while (true) {
    if (!context.mounted) return;
    final ok = await _ask(
      context,
      day,
      StatefulBuilder(
        builder: (ctx, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('موجودی اون روز: ${formatMoney(left)}',
                style: const TextStyle(fontSize: 12)),
            if (error != null)
              Text(error!,
                  style: const TextStyle(fontSize: 12, color: Colors.red)),
            for (final r in rows) ...[
              const SizedBox(height: 10),
              TextField(
                controller: r.name,
                decoration: const InputDecoration(
                    labelText: 'چی خریدی؟',
                    isDense: true,
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: r.price,
                keyboardType: TextInputType.number,
                // 400000 ← 400,000 تا شمردنِ صفرها راحت باشد
                inputFormatters: [ThousandsInputFormatter()],
                decoration: const InputDecoration(
                    labelText: 'مبلغ',
                    isDense: true,
                    border: OutlineInputBorder()),
              ),
            ],
            TextButton.icon(
              onPressed: () => setState(() => rows.add(_Row())),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('یه خرید دیگه'),
            ),
          ],
        ),
      ),
    );
    if (!ok) return;

    final items = <PurchaseItem>[];
    error = null;
    for (final r in rows) {
      final name = r.name.text.trim();
      final price = parseMoneyInput(r.price.text);
      if (name.isEmpty && r.price.text.trim().isEmpty) continue;
      if (name.isEmpty || price <= 0) {
        error = 'نام و مبلغ معتبر وارد کن';
        break;
      }
      items.add(PurchaseItem(name: name, icon: '✨', qty: 1, price: price));
    }
    if (error == null && items.isEmpty) error = 'نام و مبلغ معتبر وارد کن';
    if (error == null &&
        items.fold<double>(0, (s, i) => s + i.price) > left) {
      error = 'جمع خریدها از موجودی اون روز بیشتره';
    }
    if (error != null) continue;

    if (!context.mounted) return;
    if (!await premiumAllowOrPaywall(context,
        used: store.history.length,
        limit: kFreeAbundanceLimit,
        what: 'بازی فراوانی')) {
      return;
    }
    store.addPastPurchase(items, _noon(day));
    // مثل تسویه‌ی سبد: هر قلم در فهرست شکرگذاری هم ثبت می‌شود
    for (final item in items) {
      await grat.add(
        text: item.name,
        icon: item.icon,
        amount: item.price,
        source: 'purchase',
        at: _noon(day),
      );
    }
    _say(messenger, 'خریدها ثبت شد 🛍️');
    return;
  }
}
