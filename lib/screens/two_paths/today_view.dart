import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/web_palette.dart';
import 'blend_ideas.dart';
import 'comparison_table.dart';
import 'peers_service.dart';
import 'two_paths_data.dart';

/// مرحله‌ی ۲: کارِ کوچکِ امروز + تایمر + «اگر انجام بدی / ندی».
class TodayView extends StatefulWidget {
  const TodayView({super.key, required this.profile});
  final TwoPathsProfile profile;
  @override
  State<TodayView> createState() => _TodayViewState();
}

class _TodayViewState extends State<TodayView> {
  Map<String, dynamic>? _log;
  int? _start;
  String? _task;
  int _idea = 0; // «پیشنهادِ دیگر»
  Timer? _tick;

  int get _target => widget.profile.minutes * 60;
  int get _elapsed => _start == null
      ? 0
      : (DateTime.now().millisecondsSinceEpoch - _start!) ~/ 1000;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final log = await TwoPathsLog.load();
    var start = await TwoPathsLog.timerStart();
    // تایمرِ مانده از روزِ قبل برای امروز حساب نمی‌شود
    if (start != null &&
        TwoPathsLog.dayKey(DateTime.fromMillisecondsSinceEpoch(start)) !=
            TwoPathsLog.dayKey()) {
      await TwoPathsLog.setTimer(null);
      start = null;
    }
    if (!mounted) return;
    setState(() {
      _log = log;
      _start = start;
    });
    if (start != null) _run();
  }

  void _run() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_elapsed >= _target) {
        _done();
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _startTimer() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    setState(() => _start = now);
    _run();
    await TwoPathsLog.setTimer(now);
  }

  Future<void> _stopTimer() async {
    _tick?.cancel();
    setState(() => _start = null);
    await TwoPathsLog.setTimer(null);
  }

  Future<void> _done() async {
    await _stopTimer();
    _log![TwoPathsLog.dayKey()] = {
      'task': _currentTask,
      'minutes': widget.profile.minutes,
    };
    if (mounted) setState(() {});
    await TwoPathsLog.save(_log!);
    unawaited(PeersService.syncQuietly());
  }

  Future<void> _undo() async {
    setState(() => _log!.remove(TwoPathsLog.dayKey()));
    await TwoPathsLog.save(_log!);
    unawaited(PeersService.syncQuietly());
  }

  String get _currentTask {
    final list = widget.profile.needed;
    if (_task != null && list.contains(_task)) return _task!;
    // چند کار: هر روز نوبتِ یکی
    return list[DateTime.now().day % list.length];
  }

  /// روزِ چندم از ۱۸۰ روز
  int get _day {
    final c = DateTime.fromMillisecondsSinceEpoch(widget.profile.createdAt);
    final n = DateTime.now();
    final d = DateTime.utc(n.year, n.month, n.day)
        .difference(DateTime.utc(c.year, c.month, c.day))
        .inDays;
    return (d + 1).clamp(1, 180).toInt();
  }

  Widget _card(WebPalette pal, Color border, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: pal.panelBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.4),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  @override
  Widget build(BuildContext context) {
    final log = _log;
    if (log == null) {
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final pal = WebPalette.of(context);
    const stay = Color(0xFF8A8F9E);
    const move = Color(0xFF178A7C);
    final done = log.containsKey(TwoPathsLog.dayKey());
    final total = log.values.fold<int>(
        0, (s, v) => s + (v is Map ? (v['minutes'] as num? ?? 0).toInt() : 0));
    final left = (_start == null ? _target : _target - _elapsed)
        .clamp(0, _target)
        .toInt();
    final clock =
        '${faNum(left ~/ 60)}:${faNum(left % 60).padLeft(2, '۰')}';
    final title = TextStyle(
        fontWeight: FontWeight.w800, fontSize: 15, color: pal.textMain);
    final body = TextStyle(height: 1.7, color: pal.textMain);
    final ideas = blendIdeas(_currentTask, widget.profile.liked);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(pal, done ? move : pal.panelBorder, [
          Text('روز ${faNum(_day)} از ${faNum(180)}',
              style: TextStyle(fontSize: 12, color: pal.textDim)),
          const SizedBox(height: 4),
          if (done) ...[
            Text('امروز انجام شد ✅', style: title),
            Text('مجموعِ تمرینِ تو: ${faNum(total)} دقیقه', style: body),
            TextButton(onPressed: _undo, child: const Text('لغوِ ثبتِ امروز')),
          ] else ...[
            Text('فقط ${faNum(widget.profile.minutes)} دقیقه «$_currentTask»',
                style: title),
            if (widget.profile.needed.length > 1 && _start == null)
              Wrap(
                spacing: 8,
                children: [
                  for (final t in widget.profile.needed)
                    ChoiceChip(
                      label: Text(t),
                      selected: t == _currentTask,
                      onSelected: (_) => setState(() => _task = t),
                    ),
                ],
              ),
            const SizedBox(height: 10),
            Text(clock,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w900,
                    color: pal.textMain)),
            const SizedBox(height: 8),
            if (_start == null)
              FilledButton.icon(
                onPressed: _startTimer,
                icon: const Icon(Icons.play_arrow),
                label: const Text('همین الان شروع کن'),
              )
            else
              OutlinedButton.icon(
                onPressed: _stopTimer,
                icon: const Icon(Icons.stop),
                label: const Text('توقف (ثبت نمی‌شود)'),
              ),
            TextButton(
                onPressed: _done, child: const Text('بدون تایمر انجامش دادم')),
          ],
        ]),
        if (!done) ...[
          FocusLine(profile: widget.profile, task: _currentTask),
          _card(pal, pal.panelBorder, [
            Text('با کاری که دوست داری', style: title),
            if (ideas.isEmpty)
              Text(
                  'در «جدول ← ویرایش پاسخ‌ها» کارهای دوست‌داشتنی‌ات را اضافه کن.',
                  style: body)
            else ...[
              Text(ideas[(DateTime.now().day + _idea) % ideas.length],
                  style: body),
              if (ideas.length > 1)
                TextButton.icon(
                  onPressed: () => setState(() => _idea++),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('پیشنهادِ دیگر'),
                ),
            ],
          ]),
          _card(pal, move, [
            Text('اگر امروز انجام بدی', style: title),
            Text(
                'مجموعِ تمرینت ${faNum(total + widget.profile.minutes)} دقیقه می‌شود و یک قدم به «${widget.profile.goal}» نزدیک‌تر می‌شوی.',
                style: body),
          ]),
          _card(pal, stay, [
            Text('اگر امروز انجام ندی', style: title),
            Text(
                'مجموعت ${faNum(total)} دقیقه می‌ماند و یکی از ${faNum(180 - _day + 1)} روزِ باقی‌مانده بدونِ قدم می‌گذرد. فردا هم می‌شود ادامه داد.',
                style: body),
          ]),
        ],
      ],
    );
  }
}
