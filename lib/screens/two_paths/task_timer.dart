import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/jalali.dart';
import '../../services/floating_timer.dart';
import '../../theme/web_palette.dart';
import 'two_paths_data.dart';

const _move = Color(0xFF178A7C);
const _stay = Color(0xFF8C5A43);

String _two(int n) => n.toString().padLeft(2, '0');
String _clock(DateTime d) => faNum2('${_two(d.hour)}:${_two(d.minute)}');
String _length(Duration d) => faNum2(
    '${_two(d.inHours)}:${_two(d.inMinutes % 60)}:${_two(d.inSeconds % 60)}');
String faNum2(String s) => s.replaceAllMapped(
    RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);

/// دکمه‌ی تایمرِ یک کار + جلسه‌های امروز و مجموعشان.
/// با task == null فقط مجموعِ امروزِ همه‌ی کارها را نشان می‌دهد.
class TaskTimer extends StatefulWidget {
  const TaskTimer({super.key, this.task, this.history = false});
  final String? task;
  final bool history; // روزهای قبل هم (وقتی تقویم باز است)

  @override
  State<TaskTimer> createState() => _TaskTimerState();
}

class _TaskTimerState extends State<TaskTimer> with WidgetsBindingObserver {
  Timer? _tick;

  bool get _running =>
      FloatingTimer.task != null &&
      (widget.task == null || FloatingTimer.task == widget.task);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FloatingTimer.changes.addListener(_changed);
    FloatingTimer.refresh(revive: true);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_running || !mounted) return;
      setState(() {});
      // توقف از روی تایمرِ شناور
      if (widget.task != null) FloatingTimer.refresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) FloatingTimer.refresh();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    FloatingTimer.changes.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _press() async {
    if (_running) return FloatingTimer.stop();
    final ok = await FloatingTimer.startFor(widget.task!);
    if (ok || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            'اجازه‌ی «نمایش روی برنامه‌های دیگر» را روشن کن و دوباره تایمر را بزن.',
            textDirection: TextDirection.rtl)));
  }

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    final now = DateTime.now();
    final list = [
      ...FloatingTimer.sessions,
      if (FloatingTimer.task != null)
        TimerSession(FloatingTimer.task!, FloatingTimer.start,
            now.millisecondsSinceEpoch),
    ];
    final today = FloatingTimer.total(list, now, widget.task);
    final dim = TextStyle(fontSize: 12, color: pal.textDim);
    final bold = TextStyle(
        fontSize: 13, fontWeight: FontWeight.w800, color: pal.textMain);

    if (widget.task == null) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Text('مجموعِ امروزِ همه‌ی کارها: ${_length(today)}',
            textAlign: TextAlign.center, style: bold),
      );
    }

    final mine = list.where((s) => s.task == widget.task).toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    final todayKey = TwoPathsLog.dayKey(now);
    final shown = widget.history
        ? mine
        : mine.where((s) => TwoPathsLog.dayKey(s.from) == todayKey).toList();

    final rows = <Widget>[];
    String? day;
    for (final s in shown) {
      final key = TwoPathsLog.dayKey(s.from);
      if (widget.history && key != day) {
        day = key;
        final j = toJalaali(s.from.year, s.from.month, s.from.day);
        rows.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
              '${faNum(j.jd)} ${kJalaliMonths[j.jm - 1]}  |  مجموع: ${_length(FloatingTimer.total(list, s.from, widget.task))}',
              style: bold),
        ));
      }
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
              child: Text('از ${_clock(s.from)} تا ${_clock(s.to)}',
                  style: dim)),
          Text(_length(s.length), style: dim),
        ]),
      ));
    }

    final color = _running ? _stay : _move;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: color.withValues(alpha: 0.12),
              foregroundColor: color,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: _press,
            icon: Icon(_running ? Icons.stop : Icons.play_arrow, size: 18),
            label: Text(_running
                ? 'توقف  ${_length(Duration(milliseconds: now.millisecondsSinceEpoch - FloatingTimer.start))}'
                : 'شروعِ تایمر'),
          ),
        ),
        ...rows,
        if (today > Duration.zero)
          Text('مجموعِ امروز: ${_length(today)}', style: bold),
      ],
    );
  }
}
