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
String fmtLength(Duration d) => _length(d);
String faNum2(String s) => s.replaceAllMapped(
    RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);

/// دکمه‌ی تایمرِ یک کار + ساعت‌های ثبت‌شده‌ی هر تاریخ (جمع‌شونده) و مجموعشان.
/// با task == null فقط مجموعِ امروز و کلِ همه‌ی کارها را نشان می‌دهد.
class TaskTimer extends StatefulWidget {
  const TaskTimer({super.key, this.task});
  final String? task;

  @override
  State<TaskTimer> createState() => _TaskTimerState();
}

class _TaskTimerState extends State<TaskTimer> with WidgetsBindingObserver {
  Timer? _tick;
  bool _showDays = false;
  final _openDays = <String>{};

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
    Duration sum(Iterable<TimerSession> l) =>
        l.fold(Duration.zero, (a, s) => a + s.length);

    if (widget.task == null) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Column(children: [
          Text('مجموعِ امروزِ همه‌ی کارها: ${_length(today)}',
              textAlign: TextAlign.center, style: bold),
          const SizedBox(height: 4),
          Text('مجموعِ کلِ ساعت‌های همه‌ی کارها: ${_length(sum(list))}',
              textAlign: TextAlign.center, style: bold),
        ]),
      );
    }

    final mine = list.where((s) => s.task == widget.task).toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    // جلسه‌ها به تفکیکِ تاریخ (تازه‌ترین اول)
    final days = <String, List<TimerSession>>{};
    for (final s in mine) {
      (days[TwoPathsLog.dayKey(s.from)] ??= []).add(s);
    }

    Widget fold(bool open, String title, String value, TextStyle style,
            VoidCallback onTap) =>
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
            child: Row(children: [
              Icon(open ? Icons.expand_less : Icons.expand_more,
                  size: 18, color: pal.textDim),
              const SizedBox(width: 4),
              Expanded(child: Text(title, style: style)),
              Text(value, style: style),
            ]),
          ),
        );

    final rows = <Widget>[];
    if (_showDays) {
      for (final e in days.entries) {
        final open = _openDays.contains(e.key);
        final d = e.value.first.from;
        final j = toJalaali(d.year, d.month, d.day);
        rows.add(fold(
            open,
            '${faNum(j.jd)} ${kJalaliMonths[j.jm - 1]}',
            _length(sum(e.value)),
            bold,
            () => setState(() =>
                open ? _openDays.remove(e.key) : _openDays.add(e.key))));
        if (!open) continue;
        for (final s in e.value) {
          rows.add(Padding(
            padding: const EdgeInsetsDirectional.only(
                start: 26, end: 4, top: 2, bottom: 2),
            child: Row(children: [
              Expanded(
                  child: Text('از ${_clock(s.from)} تا ${_clock(s.to)}',
                      style: dim)),
              Text(_length(s.length), style: dim),
            ]),
          ));
        }
      }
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
        if (mine.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _move.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _move.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                fold(_showDays, 'مجموعِ این کار', _length(sum(mine)), bold,
                    () => setState(() => _showDays = !_showDays)),
                if (today > Duration.zero)
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.only(start: 26, end: 4),
                    child: Row(children: [
                      Expanded(child: Text('امروز', style: dim)),
                      Text(_length(today), style: dim),
                    ]),
                  ),
                if (rows.isNotEmpty) const Divider(height: 10),
                ...rows,
              ],
            ),
          ),
        ],
      ],
    );
  }
}
