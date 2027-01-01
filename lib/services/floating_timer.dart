import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../screens/two_paths/goal_colors.dart';
import '../screens/two_paths/peers_service.dart';
import '../screens/two_paths/task_branches.dart';
import '../screens/two_paths/two_paths_data.dart';
import 'app_prefs.dart';

/// یک جلسه‌ی تمرین: از چه ساعتی تا چه ساعتی
class TimerSession {
  const TimerSession(this.task, this.start, this.end);
  final String task;
  final int start, end;
  Duration get length => Duration(milliseconds: end - start);
  DateTime get from => DateTime.fromMillisecondsSinceEpoch(start);
  DateTime get to => DateTime.fromMillisecondsSinceEpoch(end);
}

/// تایمرِ هر کار. در اندروید شناور است و بیرون از برنامه هم کار می‌کند؛
/// در وب و ویندوز فقط داخلِ برنامه.
class FloatingTimer {
  static const _channel = MethodChannel('phanes/timer');
  static const _sessionsKey = 'two_paths_sessions_v1';
  static const _runningKey = 'two_paths_running_v1';

  static final changes = ValueNotifier<int>(0);
  /// تایمرهای روشن: کار ← زمانِ شروع (چندتا هم‌زمان)
  static Map<String, int> running = {};

  static List<TimerSession> live() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      for (final e in running.entries) TimerSession(e.key, e.value, now)
    ];
  }

  static Map<String, int> _decodeRunning(String? raw) {
    try {
      final m = jsonDecode(raw ?? '{}') as Map;
      // قالبِ قبلی: فقط یک تایمر
      if (m['task'] is String) {
        return {m['task'] as String: (m['start'] as num).toInt()};
      }
      return {
        for (final e in m.entries) e.key as String: (e.value as num).toInt()
      };
    } catch (_) {
      return {};
    }
  }
  static List<TimerSession> sessions = [];

  static bool get _native =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> _queue = Future.value();

  /// رنگِ هر کار/زیرشاخه به دکمه‌ی شناور فرستاده می‌شود
  static Future<void> syncColors() async {
    if (!_native) return;
    try {
      await _channel
          .invokeMethod('colors', {'json': await GoalColors.export()});
    } catch (e) {
      debugPrint('timer colors: $e');
    }
  }

  /// کارها پشتِ سرِ هم اجرا می‌شوند تا جلسه‌ای دوبار ثبت نشود
  static Future<void> _serial(Future<void> Function() job) =>
      _queue = _queue.then((_) => job()).catchError((Object e) {
        debugPrint('timer: $e');
      });

  static Future<void> refresh({bool revive = false}) =>
      _serial(() => _refresh(revive));

  static Future<void> _refresh(bool revive) async {
    final prefs = await AppPrefs.getInstance();
    final all = _decode(prefs.getString(_sessionsKey));
    var changed = all.length != sessions.length;
    Map<String, int> next;
    if (_native) {
      await syncColors();
      final state = await _channel
          .invokeMapMethod<String, dynamic>('state', {'revive': revive});
      next = _decodeRunning(state?['running'] as String?);
      final finished = _decode(state?['finished'] as String?);
      if (finished.isNotEmpty) {
        await _add(all, finished);
        await _channel.invokeMethod('ack', {'count': finished.length});
        changed = true;
      }
    } else {
      next = _decodeRunning(prefs.getString(_runningKey));
    }
    if (!mapEquals(next, running)) changed = true;
    running = next;
    sessions = all;
    if (changed) changes.value++;
  }

  /// false یعنی باید اول اجازه‌ی نمایش روی برنامه‌ها داده شود
  static Future<bool> startFor(String name) async {
    var ok = true;
    await _serial(() async {
      if (_native) {
        await syncColors();
        ok = await _channel.invokeMethod<bool>('start', {'task': name}) ?? false;
      } else {
        final prefs = await AppPrefs.getInstance();
        final map = _decodeRunning(prefs.getString(_runningKey));
        map.putIfAbsent(name, () => DateTime.now().millisecondsSinceEpoch);
        await prefs.setString(_runningKey, jsonEncode(map));
      }
      await _refresh(false);
    });
    return ok;
  }

  static Future<void> stop(String name) => _serial(() async {
        if (_native) {
          await _channel.invokeMethod('stop', {'task': name});
        } else {
          await _stopLocal(name);
        }
        await _refresh(false);
      });

  static Future<void> _stopLocal(String name) async {
    final prefs = await AppPrefs.getInstance();
    final map = _decodeRunning(prefs.getString(_runningKey));
    final from = map.remove(name);
    if (from == null) return;
    final all = _decode(prefs.getString(_sessionsKey));
    await _add(all, [
      TimerSession(name, from, DateTime.now().millisecondsSinceEpoch)
    ]);
    await prefs.setString(_runningKey, jsonEncode(map));
  }

  /// ویرایش / حذف / ثبتِ دستیِ یک بازه
  static Future<void> change({TimerSession? old, TimerSession? next}) =>
      _serial(() async {
        final prefs = await AppPrefs.getInstance();
        final all = _decode(prefs.getString(_sessionsKey));
        if (old != null) {
          all.removeWhere((x) => x.task == old.task && x.start == old.start);
        }
        if (next != null) {
          await _add(all, [next]);
        } else {
          await _write(all);
          await PeersService.syncQuietly();
        }
        await _refresh(false);
        changes.value++;
      });

  /// اسمِ کار عوض شد؛ جلسه‌های خودش و زیرشاخه‌هایش هم
  static Future<void> renameTask(String from, String to) async {
    await refresh();
    for (final id in running.keys.toList()) {
      if (id == from || id.startsWith('$from › ')) await stop(id);
    }
    await _serial(() async {
      final prefs = await AppPrefs.getInstance();
      final all = [
        for (final s in _decode(prefs.getString(_sessionsKey)))
          s.task == from || s.task.startsWith('$from › ')
              ? TimerSession(
                  to + s.task.substring(from.length), s.start, s.end)
              : s
      ];
      await _write(all);
      await _refresh(false);
      changes.value++;
    });
  }

  static Future<void> _write(List<TimerSession> all) async {
    final prefs = await AppPrefs.getInstance();
    await prefs.setString(
        _sessionsKey,
        jsonEncode([
          for (final s in all)
            {'task': s.task, 'start': s.start, 'end': s.end}
        ]));
  }

  static List<TimerSession> _decode(String? raw) {
    try {
      return [
        for (final m in jsonDecode(raw ?? '[]') as List)
          TimerSession(m['task'] as String, (m['start'] as num).toInt(),
              (m['end'] as num).toInt()),
      ];
    } catch (_) {
      return <TimerSession>[];
    }
  }

  /// ذخیره‌ی جلسه‌ها و تیک‌زدنِ همان روز در تقویمِ کار
  static Future<void> _add(
      List<TimerSession> all, List<TimerSession> fresh) async {
    final log = await TwoPathsLog.load();
    for (final s in fresh) {
      if (all.any((x) => x.start == s.start && x.task == s.task)) continue;
      all.add(s);
      final day = TwoPathsLog.dayKey(s.from);
      // وقفه و اسکرول پایبندی حساب نمی‌شوند
      if (kindOf(s.task) != 0) continue;
      // زیرشاخه‌ی «کار اصلی» روزِ کارِ مادر را سبز می‌کند
      final task = parentOf(s.task);
      // هر ثبتِ تایمر، حتی کمتر از یک دقیقه، آن روز را سبز می‌کند
      final spent = all
          .where((x) =>
              parentOf(x.task) == task &&
              kindOf(x.task) == 0 &&
              TwoPathsLog.dayKey(x.from) == day)
          .fold(Duration.zero, (a, x) => a + x.length);
      final minutes = spent.inSeconds > 0 && spent.inMinutes == 0
          ? 1
          : spent.inMinutes;
      final before = TwoPathsLog.tasksOf(log[day])[task] ?? 0;
      if (minutes > 0 && minutes > before) {
        TwoPathsLog.setTask(log, day, task, minutes);
      }
    }
    await _write(all);
    await TwoPathsLog.save(log);
    await PeersService.syncQuietly();
  }

  /// مجموعِ یک روز؛ بدونِ task یعنی همه‌ی کارها
  static Duration total(List<TimerSession> list, DateTime day, [String? task]) {
    final key = TwoPathsLog.dayKey(day);
    return list
        .where((s) =>
            (task == null || s.task == task) &&
            TwoPathsLog.dayKey(s.from) == key)
        .fold(Duration.zero, (a, s) => a + s.length);
  }
}
