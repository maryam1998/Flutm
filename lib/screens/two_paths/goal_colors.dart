import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';

/// رنگِ گرادیانیِ دلخواهِ هر هدف، کار و زیرشاخه
const kGradients = [
  [Color(0xFF0F766E), Color(0xFF22C55E)],
  [Color(0xFF1D4ED8), Color(0xFF06B6D4)],
  [Color(0xFF4338CA), Color(0xFFA855F7)],
  [Color(0xFF7E22CE), Color(0xFFEC4899)],
  [Color(0xFFBE123C), Color(0xFFFB7185)],
  [Color(0xFFC2410C), Color(0xFFF59E0B)],
  [Color(0xFFA16207), Color(0xFFEAB308)],
  [Color(0xFF9D174D), Color(0xFFF97316)],
  [Color(0xFF0E7490), Color(0xFF6366F1)],
  [Color(0xFF334155), Color(0xFF64748B)],
];

class GoalColors {
  static const _key = 'two_paths_colors_v1';
  static final changes = ValueNotifier<int>(0);
  static Map<String, int> _map = {};

  static String goal(String name) => 'goal:$name';

  /// null یعنی کاربر هنوز رنگی انتخاب نکرده (ظاهرِ قبلی می‌ماند)
  static List<Color>? of(String id) {
    final i = _map[id];
    return i == null || i < 0 || i >= kGradients.length ? null : kGradients[i];
  }

  static LinearGradient? gradient(String id, [double alpha = 1]) {
    final c = of(id);
    if (c == null) return null;
    return LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [for (final x in c) x.withValues(alpha: alpha)]);
  }

  /// رنگِ خوانا برای متن و آیکون در تمِ روشن و تیره
  static Color? text(BuildContext context, String id) {
    final c = of(id);
    if (c == null) return null;
    return Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(c[1], Colors.white, 0.4)
        : Color.lerp(c[0], Colors.black, 0.2);
  }

  static Future<void> load() async {
    final p = await AppPrefs.getInstance();
    try {
      final m = jsonDecode(p.getString(_key) ?? '{}') as Map<String, dynamic>;
      _map = {for (final e in m.entries) e.key: (e.value as num).toInt()};
    } catch (_) {
      _map = {};
    }
    changes.value++;
  }

  static Future<void> _save() async {
    changes.value++;
    final p = await AppPrefs.getInstance();
    await p.setString(_key, jsonEncode(_map));
  }

  /// بعد از تغییرِ اسم، رنگ (و رنگِ زیرشاخه‌ها) حفظ می‌شود
  static Future<void> rename(String from, String to) async {
    _map = {
      for (final e in _map.entries)
        e.key == from || e.key.startsWith('$from › ')
            ? to + e.key.substring(from.length)
            : e.key: e.value
    };
    await _save();
  }

  static Future<void> pick(BuildContext context, String id) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('انتخابِ رنگ', textDirection: TextDirection.rtl),
        content: Wrap(spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < kGradients.length; i++)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.pop(ctx, i),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: kGradients[i])),
                child: _map[id] == i
                    ? const Icon(Icons.check, color: Colors.white)
                    : null,
              ),
            ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, -1),
              child: const Text('رنگِ پیش‌فرض')),
        ],
      ),
    );
    if (picked == null) return;
    if (picked < 0) {
      _map.remove(id);
    } else {
      _map[id] = picked;
    }
    await _save();
  }
}

/// دکمه‌ی پالتِ رنگ
class PaletteButton extends StatelessWidget {
  const PaletteButton(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'انتخابِ رنگ',
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.palette_outlined,
            size: 18, color: GoalColors.text(context, id)),
        onPressed: () => GoalColors.pick(context, id),
      );
}
