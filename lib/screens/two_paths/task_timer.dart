import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/jalali.dart';
import '../../services/floating_timer.dart';
import '../../theme/web_palette.dart';
import 'goal_colors.dart';
import 'kind_style.dart';
import 'task_branches.dart';
import 'two_paths_data.dart';


const _weekDays = [
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنجشنبه',
  'جمعه',
  'شنبه',
  'یکشنبه',
];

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
  bool _showDays = true;
  final _flipped = <String>{};

  /// ثبتِ دستی (old == null) یا ویرایشِ ساعتِ یک بازه
  Future<void> _pickRange(TimerSession? old) async {
    final now = DateTime.now();
    var day = old?.from;
    // انتخابِ روز با تاریخِ شمسی (دو هفته‌ی اخیر)
    day ??= await showDialog<DateTime>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SimpleDialog(
          title: const Text('کدام روز؟'),
          children: [
            for (var i = 0; i < 14; i++)
              Builder(builder: (_) {
                final d = DateTime(now.year, now.month, now.day - i);
                final j = toJalaali(d.year, d.month, d.day);
                return SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, d),
                  child: Text(
                      '${_weekDays[d.weekday - 1]} ${faNum(j.jd)} ${kJalaliMonths[j.jm - 1]}${i == 0 ? ' (امروز)' : ''}'),
                );
              }),
          ],
        ),
      ),
    );
    if (day == null || !mounted) return;
    final from = await showTimePicker(
      context: context,
      helpText: 'ساعتِ شروع',
      initialTime: TimeOfDay.fromDateTime(old?.from ?? now),
    );
    if (from == null || !mounted) return;
    final to = await showTimePicker(
      context: context,
      helpText: 'ساعتِ پایان',
      initialTime: TimeOfDay.fromDateTime(old?.to ?? now),
    );
    if (to == null || !mounted) return;
    final a = DateTime(day.year, day.month, day.day, from.hour, from.minute);
    var b = DateTime(day.year, day.month, day.day, to.hour, to.minute);
    if (b.isBefore(a)) b = b.add(const Duration(days: 1)); // از نیمه‌شب گذشته
    if (!b.isAfter(a) || b.isAfter(now)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('این بازه درست نیست (پایان باید بعد از شروع و تا الان باشد).',
              textDirection: TextDirection.rtl)));
      return;
    }
    await FloatingTimer.change(
        old: old,
        next: TimerSession(
            widget.task!, a.millisecondsSinceEpoch, b.millisecondsSinceEpoch));
  }

  bool get _running => widget.task == null
      ? FloatingTimer.running.isNotEmpty
      : FloatingTimer.running.containsKey(widget.task);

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
    if (_running) return FloatingTimer.stop(widget.task!);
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
      ...FloatingTimer.live(),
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
    // بازه‌ها به تفکیکِ تاریخ (تازه‌ترین اول)
    final days = <String, List<TimerSession>>{};
    for (final s in mine) {
      (days[TwoPathsLog.dayKey(s.from)] ??= []).add(s);
    }
    final todayKey = TwoPathsLog.dayKey(now);

    final dark = Theme.of(context).brightness == Brightness.dark;
    final sheet = dark ? const Color(0xFF161925) : Colors.white;
    // رنگِ کادرِ روزها همان رنگِ کارت: سبز / زرد / بنفش
    final k = kindOf(widget.task!);
    final own = GoalColors.of(widget.task!);
    final soft = own?[0].withValues(alpha: 0.14) ?? kindBg(context, k);
    final edge = own?[0].withValues(alpha: 0.4) ?? kindBorder(context, k);
    final strong = GoalColors.text(context, widget.task!) ?? kindText(context, k);

    final rows = <Widget>[];
    if (_showDays) {
      for (final e in days.entries) {
        // امروز باز است، روزهای قبل بسته؛ تپ برعکسش می‌کند
        final open = (e.key == todayKey) != _flipped.contains(e.key);
        final d = e.value.first.from;
        final j = toJalaali(d.year, d.month, d.day);
        // سربرگِ رنگیِ روز؛ وقتی باز است، ساعت‌ها زیرش روی سفید
        final header = InkWell(
          onTap: () => setState(() => _flipped.contains(e.key)
              ? _flipped.remove(e.key)
              : _flipped.add(e.key)),
          child: Container(
            color: soft,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Row(children: [
              Icon(open ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                  size: 20, color: pal.textDim),
              const SizedBox(width: 4),
              Expanded(
                  child: Text(
                      '${_weekDays[d.weekday - 1]} ${faNum(j.jd)} ${kJalaliMonths[j.jm - 1]}',
                      style: bold.copyWith(color: pal.textDim))),
              Text(_length(sum(e.value)), style: bold),
              const SizedBox(width: 32),
            ]),
          ),
        );
        final times = <Widget>[];
        if (open) {
          for (final s in e.value) {
            final live = FloatingTimer.running[s.task] == s.start;
            // آخرین تایمرِ ثبت‌شده: دایره‌ی رنگی؛ بقیه: سه‌نقطه در دایره
            final latest = s == mine.first;
            final mark = Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: soft),
              child: latest
                  ? Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle, color: strong))
                  : Icon(Icons.more_horiz, size: 16, color: pal.textDim),
            );
            times.add(SizedBox(
              height: 40,
              child: Row(children: [
                const SizedBox(width: 28),
                Expanded(
                  child: Text(
                      '${_clock(s.from)} - ${live ? '…' : _clock(s.to)}',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 13, color: pal.textMain)),
                ),
                Text(_length(s.length),
                    style: TextStyle(fontSize: 13, color: pal.textMain)),
                SizedBox(
                  width: 40,
                  child: live
                      ? Center(child: mark)
                      : PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          icon: mark,
                          onSelected: (v) => v == 'edit'
                              ? _pickRange(s)
                              : FloatingTimer.change(old: s),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'edit', child: Text('ویرایشِ ساعت')),
                            PopupMenuItem(value: 'del', child: Text('حذف')),
                          ],
                        ),
                ),
              ]),
            ));
          }
        }
        rows.add(Container(
          margin: const EdgeInsets.only(bottom: 4),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: sheet,
            borderRadius: BorderRadius.circular(10),
          ),
          foregroundDecoration: BoxDecoration(
            border: Border.all(color: edge),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [header, ...times],
          ),
        ));
      }
    }

    final kind = kindOf(widget.task!);
    final color = strong;
    final fill = GoalColors.gradient(widget.task!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton.icon(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => _pickRange(null),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('ثبتِ دستی', style: TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 6),
          DecoratedBox(
            decoration: ShapeDecoration(
                gradient: fill, shape: const StadiumBorder()),
            child: TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: fill == null
                  ? kindButton(context, kind)
                  : Colors.transparent,
              foregroundColor: fill == null ? color : Colors.white,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: _press,
            icon: Icon(_running ? Icons.stop : Icons.play_arrow, size: 18),
            label: Text(_running
                ? 'توقف  ${_length(Duration(milliseconds: now.millisecondsSinceEpoch - FloatingTimer.running[widget.task]!))}'
                : 'شروعِ تایمر'),
          )),
        ]),
        if (mine.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: sheet,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x1A2A2450),
                    blurRadius: 8,
                    offset: Offset(0, 2)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: () => setState(() => _showDays = !_showDays),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      Icon(_showDays ? Icons.expand_less : Icons.expand_more,
                          size: 18, color: pal.textDim),
                      const SizedBox(width: 4),
                      Expanded(child: Text('مجموعِ این کار', style: bold)),
                      Text(_length(sum(mine)),
                          style: bold.copyWith(fontSize: 15, color: color)),
                      const SizedBox(width: 32),
                    ]),
                  ),
                ),
                ...rows,
              ],
            ),
          ),
        ],
      ],
    );
  }
}
