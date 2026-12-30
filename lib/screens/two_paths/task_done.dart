import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/jalali.dart';
import '../../services/app_prefs.dart';
import '../../theme/web_palette.dart';
import 'two_paths_data.dart';

/// کارهای یک‌باره (نقطه عطف) که تمام شده‌اند: نامِ کار → زمانِ انجام.
class TaskDone {
  static const _key = 'two_paths_done_v1';

  static Future<Map<String, int>> load() async {
    final p = await AppPrefs.getInstance();
    try {
      final j = jsonDecode(p.getString(_key) ?? '{}') as Map<String, dynamic>;
      return {for (final e in j.entries) e.key: (e.value as num).toInt()};
    } catch (_) {
      return <String, int>{};
    }
  }

  static Future<void> save(Map<String, int> done) async {
    final p = await AppPrefs.getInstance();
    await p.setString(_key, jsonEncode(done));
  }
}

String _date(DateTime d) {
  final j = toJalaali(d.year, d.month, d.day);
  return '${faNum(j.jd)} ${kJalaliMonths[j.jm - 1]}';
}

/// انتخابِ تاریخِ انجام (شمسی، تا ۶۰ روزِ اخیر)
Future<DateTime?> pickDoneDate(BuildContext context) {
  final now = DateTime.now();
  return showDialog<DateTime>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: SimpleDialog(
        title: const Text('تاریخِ انجام'),
        children: [
          for (var i = 0; i < 60; i++)
            () {
              final d = DateTime(now.year, now.month, now.day - i);
              return SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, d),
                child: Text('${_date(d)}${i == 0 ? ' (امروز)' : ''}'),
              );
            }(),
        ],
      ),
    ),
  );
}

/// پیامِ جشنِ تکمیل. true یعنی «افزودن گام بعدی»
Future<bool> celebrateDone(
    BuildContext context, String task, List<String> dims) async {
  HapticFeedback.mediumImpact();
  final next = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.elasticOut,
                builder: (_, v, child) =>
                    Transform.scale(scale: v, child: child),
                child: const Text('🎉', style: TextStyle(fontSize: 56)),
              ),
              const SizedBox(height: 10),
              const Text('یک نقطه عطف ثبت شد',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text('«$task» کامل شد ✓',
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.7)),
              Text(
                  dims.isEmpty
                      ? 'برای دیدنِ ✅ در جدول، این کار را در «پیشرفت» به یک بُعد وصل کن.'
                      : '✅ ${dims.join('، ')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, height: 1.7)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('بستن')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('افزودن گام بعدی')),
        ],
      ),
    ),
  );
  return next ?? false;
}

/// ردیفِ فشرده‌ی کارِ تمام‌شده
class DoneTaskRow extends StatelessWidget {
  const DoneTaskRow({
    super.key,
    required this.title,
    required this.doneAt,
    required this.days,
    required this.onReopen,
    required this.onEditDate,
    this.note,
  });

  final String title;
  final int doneAt, days;
  final VoidCallback onReopen, onEditDate;
  final String? note; // مثلاً بُعدِ مرتبط

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF178A7C);
    final pal = WebPalette.of(context);
    final date = _date(DateTime.fromMillisecondsSinceEpoch(doneAt));
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsetsDirectional.only(start: 12, top: 6, bottom: 6),
      decoration: BoxDecoration(
        color: green.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: green.withValues(alpha: 0.45)),
      ),
      child: Row(children: [
        const Icon(Icons.verified, color: green, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: pal.textMain)),
              Text(
                  'تکمیل شد ✓  $date${days > 0 ? '  •  ${faNum(days)} روز پیگیری' : ''}',
                  style: TextStyle(fontSize: 12, color: pal.textDim)),
              if (note != null)
                Text(note!,
                    style: TextStyle(fontSize: 12, color: pal.textDim)),
            ],
          ),
        ),
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert, size: 18, color: pal.textDim),
          onSelected: (v) => v == 'date' ? onEditDate() : onReopen(),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'date', child: Text('ویرایشِ تاریخِ انجام')),
            PopupMenuItem(value: 'open', child: Text('بازگشت به در جریان')),
          ],
        ),
      ]),
    );
  }
}
