import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
  static String? task;
  static int start = 0;
  static List<TimerSession> sessions = [];

  static bool get _native =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> _queue = Future.value();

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
    String? nextTask;
    var nextStart = 0;
    if (_native) {
      final state = await _channel
          .invokeMapMethod<String, dynamic>('state', {'revive': revive});
      nextTask = state?['task'] as String?;
      nextStart = (state?['start'] as num?)?.toInt() ?? 0;
      final finished = _decode(state?['finished'] as String?);
      if (finished.isNotEmpty) {
        await _add(all, finished);
        await _channel.invokeMethod('ack', {'count': finished.length});
        changed = true;
      }
    } else {
      final running = prefs.getString(_runningKey);
      if (running != null) {
        final m = jsonDecode(running) as Map;
        nextTask = m['task'] as String;
        nextStart = (m['start'] as num).toInt();
      }
    }
    if (nextTask != task || nextStart != start) changed = true;
    task = nextTask;
    start = nextStart;
    sessions = all;
    if (changed) changes.value++;
  }

  /// false یعنی باید اول اجازه‌ی نمایش روی برنامه‌ها داده شود
  static Future<bool> startFor(String name) async {
    var ok = true;
    await _serial(() async {
      if (_native) {
        ok = await _channel.invokeMethod<bool>('start', {'task': name}) ?? false;
      } else {
        await _stopLocal();
        final prefs = await AppPrefs.getInstance();
        await prefs.setString(
            _runningKey,
            jsonEncode({
              'task': name,
              'start': DateTime.now().millisecondsSinceEpoch,
            }));
      }
      await _refresh(false);
    });
    return ok;
  }

  static Future<void> stop() => _serial(() async {
        if (_native) {
          await _channel.invokeMethod('stop');
        } else {
          await _stopLocal();
        }
        await _refresh(false);
      });

  static Future<void> _stopLocal() async {
    final prefs = await AppPrefs.getInstance();
    final running = prefs.getString(_runningKey);
    if (running == null) return;
    final m = jsonDecode(running) as Map;
    final all = _decode(prefs.getString(_sessionsKey));
    await _add(all, [
      TimerSession(m['task'] as String, (m['start'] as num).toInt(),
          DateTime.now().millisecondsSinceEpoch)
    ]);
    await prefs.remove(_runningKey);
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
    final running = task;
    if (running != null &&
        (running == from || running.startsWith('$from › '))) {
      await stop();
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
