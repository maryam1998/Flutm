import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';
import '../../services/floating_timer.dart';
import 'goal_colors.dart';

/// ویرایشِ اسمِ هدف / کار / زیرشاخه؛ سابقه‌ی ساعت‌ها و عکس‌ها گم نمی‌شود.
Future<String?> askRename(BuildContext context, String title, String initial,
    {int maxLength = 40}) async {
  var text = initial;
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          autofocus: true,
          maxLength: maxLength > initial.length ? maxLength : initial.length,
          onChanged: (x) => text = x,
          onFieldSubmitted: (x) => Navigator.pop(ctx, x),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, text),
              child: const Text('ذخیره')),
        ],
      ),
    ),
  );
  final name = res?.replaceAll('›', ' ').trim();
  if (name == null || name.isEmpty || name == initial) return null;
  return name;
}

/// کلیدِ [from] در یک نقشه‌ی ذخیره‌شده به [to] تغییر می‌کند
Future<void> moveStoredKey(String store, String from, String to) async {
  final p = await AppPrefs.getInstance();
  try {
    final m = jsonDecode(p.getString(store) ?? '{}') as Map<String, dynamic>;
    if (!m.containsKey(from)) return;
    m[to] = m.remove(from);
    await p.setString(store, jsonEncode(m));
  } catch (_) {}
}

/// ساعت‌های ثبت‌شده و زیرشاخه‌های یک کار (یا خودِ یک زیرشاخه) با اسمِ تازه
Future<void> renameTimerData(String from, String to) async {
  await FloatingTimer.renameTask(from, to);
  await GoalColors.rename(from, to);
  const store = 'two_paths_branches_v1';
  final p = await AppPrefs.getInstance();
  try {
    final m = jsonDecode(p.getString(store) ?? '{}') as Map<String, dynamic>;
    final list = m.remove(from);
    if (list is List) {
      m[to] = [
        for (final x in list) x.toString().replaceFirst('$from › ', '$to › ')
      ];
      await p.setString(store, jsonEncode(m));
    }
  } catch (_) {}
}
