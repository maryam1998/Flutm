import 'dart:convert';

import '../../services/app_prefs.dart';

/// پاسخ‌های «تنظیم اولیه»ی طرحِ دو مسیر.
class TwoPathsProfile {
  const TwoPathsProfile({
    required this.goals,
    required this.fears,
    required this.liked,
    required this.needed,
    required this.minutes,
    required this.createdAt,
  });

  final List<String> goals;

  /// هدفِ اول (هدفِ اصلی)
  String get goal => goals.first;
  final List<String> fears, liked, needed;
  final int minutes;
  final int createdAt;

  static const _key = 'two_paths_v1';

  static List<String> _list(Object? v) =>
      v is List ? v.map((e) => e.toString()).toList() : <String>[];

  Map<String, Object> toJson() => {
        'goal': goal,
        'goals': goals,
        'fears': fears,
        'liked': liked,
        'needed': needed,
        'minutes': minutes,
        'createdAt': createdAt,
      };

  static Future<TwoPathsProfile?> load() async {
    final p = await AppPrefs.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      // ذخیره‌های قبلی فقط یک «goal» دارند
      final goals = _list(j['goals']);
      return TwoPathsProfile(
        goals: goals.isNotEmpty ? goals : [j['goal'].toString()],
        fears: _list(j['fears']),
        liked: _list(j['liked']),
        needed: _list(j['needed']),
        minutes: (j['minutes'] as num).toInt(),
        createdAt: (j['createdAt'] as num).toInt(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> save() async {
    final p = await AppPrefs.getInstance();
    await p.setString(_key, jsonEncode(toJson()));
  }
}

const kGoalOptions = ['مهاجرت', 'شغل بهتر', 'درآمد بیشتر', 'استقلال'];
const kFearOptions = ['ماندن در همین وضعیت', 'بی‌پولی', 'وابستگی', 'تحقیر'];
const kLikedOptions = ['برنامه‌نویسی', 'طراحی', 'موسیقی', 'فیلم دیدن'];
const kNeededOptions = ['زبان', 'ورزش', 'مطالعه‌ی تخصصی', 'ساخت نمونه‌کار',
  'آزادسازی مدرک‌ها',
  'ایمیل زدن به استاد'
];

/// درهای فرصت بر اساسِ هدف
List<String> doorsFor(String goal) => switch (goal) {
      'مهاجرت' => ['درِ مهاجرت', 'درِ مصاحبه‌ی شغلی', 'درِ ارتباط با تیم خارجی'],
      'شغل بهتر' => ['درِ مصاحبه‌ی شغلی', 'درِ دیده‌شدن در جامعه‌ی حرفه‌ای'],
      'درآمد بیشتر' => ['درِ درآمد ارزی', 'درِ پروژه‌های تازه'],
      'استقلال' => ['درِ درآمدِ مستقل', 'درِ انتخابِ آزادتر'],
      _ => ['درِ «$goal»', 'درِ فرصت‌های تازه'],
    };

String faNum(num n) => n.toString().replaceAllMapped(
    RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);

/// ثبتِ روزانه (تاریخ → کارِ انجام‌شده و دقیقه) و تایمرِ در حالِ اجرا.
class TwoPathsLog {
  static const _key = 'two_paths_log_v1';
  static const _timerKey = 'two_paths_timer_v1';

  static String dayKey([DateTime? d]) {
    final t = d ?? DateTime.now();
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  static Future<Map<String, dynamic>> load() async {
    final p = await AppPrefs.getInstance();
    try {
      return jsonDecode(p.getString(_key) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<void> save(Map<String, dynamic> log) async {
    final p = await AppPrefs.getInstance();
    await p.setString(_key, jsonEncode(log));
  }

  /// کارهای انجام‌شده‌ی یک روز (سازگار با ثبت‌های قبلی)
  static Map<String, int> tasksOf(Object? v) {
    if (v is! Map) return <String, int>{};
    final t = v['tasks'];
    if (t is Map) {
      return {
        for (final e in t.entries) e.key.toString(): (e.value as num).toInt()
      };
    }
    return {v['task'].toString(): (v['minutes'] as num? ?? 0).toInt()};
  }

  /// minutes == null یعنی برداشتنِ تیک
  static void setTask(
      Map<String, dynamic> log, String day, String task, int? minutes) {
    final t = tasksOf(log[day]);
    if (minutes == null) {
      t.remove(task);
    } else {
      t[task] = minutes;
    }
    if (t.isEmpty) {
      log.remove(day);
    } else {
      log[day] = {
        'tasks': t,
        'minutes': t.values.fold<int>(0, (a, b) => a + b),
      };
    }
  }

  static const _timerTaskKey = 'two_paths_timer_task';

  static Future<String?> timerTask() async =>
      (await AppPrefs.getInstance()).getString(_timerTaskKey);

  static Future<void> setTimerTask(String task) async =>
      (await AppPrefs.getInstance()).setString(_timerTaskKey, task);

  /// زمانِ شروعِ تایمر (ساعتِ واقعی)؛ با بستنِ برنامه از بین نمی‌رود
  static Future<int?> timerStart() async =>
      (await AppPrefs.getInstance()).getInt(_timerKey);

  static Future<void> setTimer(int? ms) async {
    final p = await AppPrefs.getInstance();
    if (ms == null) {
      await p.remove(_timerKey);
    } else {
      await p.setInt(_timerKey, ms);
    }
  }
}
