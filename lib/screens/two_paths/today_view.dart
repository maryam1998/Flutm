import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';
import '../../theme/web_palette.dart';
import 'blend_ideas.dart';
import 'comparison_table.dart';
import 'decision_flash.dart';
import 'goal_colors.dart';
import 'mirror_cloud.dart';
import 'peers_service.dart';
import 'task_done.dart';
import 'two_paths_data.dart';
import 'visual_board.dart';

/// مرحله‌ی ۲: خانه‌ی امروز — آینه‌ی تصمیم، کارها با تایمر و وضعیتِ امروز.
class TodayView extends StatefulWidget {
  const TodayView({super.key, required this.profile});
  final TwoPathsProfile profile;
  @override
  State<TodayView> createState() => _TodayViewState();
}

class _TodayViewState extends State<TodayView> {
  Map<String, dynamic>? _log;
  int? _start;
  String? _running; // کاری که تایمرش روشن است
  Sides? _sides;
  Map<String, List<String>> _reward = {}; // کار ← نامِ بُعدهای وصل‌شده
  Map<String, int> _finished = {}; // نقاط عطفِ تمام‌شده

  /// کارهای در جریان (بدونِ تمام‌شده‌ها)
  List<String> get _tasks => [
        for (final t in widget.profile.needed)
          if (!_finished.containsKey(t)) t,
      ];
  int _idea = 0; // «پیشنهادِ دیگر»
  Timer? _tick;
  bool _flashing = false; // جلوی دو بار باز شدنِ فلش
  bool _rewarding = false;

  int get _target => widget.profile.minutes * 60;
  int get _elapsed => _start == null
      ? 0
      : (DateTime.now().millisecondsSinceEpoch - _start!) ~/ 1000;

  @override
  void initState() {
    super.initState();
    GoalColors.changes.addListener(_colorsChanged);
    GoalColors.load();
    _load();
  }

  @override
  void dispose() {
    GoalColors.changes.removeListener(_colorsChanged);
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
    var task = start == null ? null : await TwoPathsLog.timerTask();
    final finished = await TaskDone.load();
    // تایمرِ کاری که تمام شده، متوقف می‌شود
    if (start != null &&
        (finished.containsKey(task) ||
            widget.profile.needed.every(finished.containsKey))) {
      await TwoPathsLog.setTimer(null);
      start = null;
      task = null;
    }
    final goals = widget.profile.goals;
    final sides =
        await loadSides(widget.profile, goals[DateTime.now().day % goals.length]);
    final reward = await _loadReward(
        await loadSides(widget.profile, widget.profile.goal));
    if (!mounted) return;
    setState(() {
      _finished = finished;
      _running = task;
      _sides = sides;
      _reward = reward;
      _log = log;
      _start = start;
    });
    if (start != null) _run();
    // عکس‌ها از قبل آماده شوند؛ هماهنگیِ ابری پشتِ صحنه و بدونِ معطلی
    unawaited(prefetchMirrorImages(context, goals));
    unawaited(MirrorCloud.syncQuietly()
        .then((_) => mounted ? prefetchMirrorImages(context, goals) : null));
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

  Future<void> _startTimer(String task) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await TwoPathsLog.setTimerTask(task);
    setState(() {
      _running = task;
      _start = now;
    });
    _run();
    await TwoPathsLog.setTimer(now);
  }

  /// «فلشِ تصمیم»: ۵ ثانیه رکود، ۵ ثانیه اقدام، بعد شروعِ تایمر
  Future<void> _flashThenStart(String task) async {
    if (_flashing || _start != null) return;
    _flashing = true;
    try {
      final goals = widget.profile.goals;
      final goal = goals[DateTime.now().day % goals.length];
      final sides = await loadSides(widget.profile, goal);
      if (!mounted) return;
      final go = await showDecisionFlash(context,
          goal: goal,
          sides: sides,
          rowKeys: mirrorRowKeys(widget.profile, goal, sides),
          row: DateTime.now().day % sides.dims.length,
          task: task);
      if (go && mounted && _start == null) await _startTimer(task);
    } finally {
      _flashing = false;
    }
  }

  Future<void> _stopTimer() async {
    _tick?.cancel();
    setState(() => _start = null);
    await TwoPathsLog.setTimer(null);
  }

  Future<void> _done([String? picked]) async {
    final task = picked ?? _runningTask;
    if (_start != null && task == _runningTask) await _stopTimer();
    if (_rewarding) return;
    _rewarding = true;
    try {
      // پاداشِ تصویری فقط برای اولین تمرینِ کامل‌شده‌ی امروز
      final log = await TwoPathsLog.load();
      final first = TwoPathsLog.tasksOf(log[TwoPathsLog.dayKey()]).isEmpty;
      await _mark(task, widget.profile.minutes);
      if (first && mounted) await showActionReward(context, widget.profile);
    } finally {
      _rewarding = false;
    }
  }

  /// همیشه از نسخه‌ی تازه‌ی ثبت‌ها (تقویمِ جدول هم آن را تغییر می‌دهد)
  Future<void> _mark(String task, int? minutes) async {
    final log = await TwoPathsLog.load();
    TwoPathsLog.setTask(log, TwoPathsLog.dayKey(), task, minutes);
    await TwoPathsLog.save(log);
    if (mounted) {
      setState(() => _log = log);
    }
    unawaited(PeersService.syncQuietly());
  }

  bool _isDone(String task) => TwoPathsLog.tasksOf(_log?[TwoPathsLog.dayKey()])
      .containsKey(task);

  String get _runningTask =>
      _tasks.contains(_running) ? _running! : _tasks.first;

  /// کارِ بعدی: چند کار نوبتی؛ اول آن‌که امروز تیک نخورده
  String get _nextTask {
    final list = _tasks;
    final d = DateTime.now().day % list.length;
    final order = [...list.sublist(d), ...list.sublist(0, d)];
    return order.firstWhere((t) => !_isDone(t), orElse: () => order.first);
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

  static String _pct(double v) {
    final x = v * 100;
    return '${faNum(x >= 10 || x == 0 ? x.round() : double.parse(x.toStringAsFixed(1)))}٪';
  }

  static const _move = Color(0xFF178A7C);
  static const _stay = Color(0xFFC0533F);

  Widget _chip(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20)),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w800, color: color)),
      );

  Widget _mirror(WebPalette pal, int k) {
    final sides = _sides!;
    final allDone = _tasks.every(_isDone);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.panelBorder),
        gradient: LinearGradient(
          begin: AlignmentDirectional.centerEnd,
          end: AlignmentDirectional.centerStart,
          colors: [
            Color.alphaBlend(_move.withValues(alpha: 0.18), pal.panelBg),
            Color.alphaBlend(_stay.withValues(alpha: 0.18), pal.panelBg),
          ],
        ),
      ),
      child: Column(children: [
        Text('آینه‌ی امروز: یک تصمیم کوچک',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: pal.textMain)),
        const SizedBox(height: 8),
        Text(
            allDone
                ? 'امروز قدم‌هایت را برداشتی؛ یک روز نزدیک‌تر به «${sides.act[k]}».'
                : 'اگر امروز ${faNum(widget.profile.minutes)} دقیقه «$_nextTask» را تحمل نکنی، فردا باید «${widget.profile.fears.join('، ')}» را حتی بیشتر تحمل کنی، آن هم فقط به‌خاطرِ عقب انداختنِ همین کار.',
            textAlign: TextAlign.center,
            style: TextStyle(height: 1.8, color: pal.textMain)),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _chip('مسیر اقدام', _move),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('vs', style: TextStyle(color: pal.textDim)),
          ),
          _chip('مسیر رکود', _stay),
        ]),
      ]),
    );
  }

  /// بُعدهایی که کاربر در «پیشرفت» به هر کار وصل کرده (با عنوان‌های ویرایش‌شده)
  Future<Map<String, List<String>>> _loadReward(Sides sides) async {
    final prefs = await AppPrefs.getInstance();
    try {
      final links = jsonDecode(prefs.getString('two_paths_dims_v1') ?? '{}')
          as Map<String, dynamic>;
      final all = jsonDecode(
              prefs.getString('two_paths_progress_dims_v1') ?? '{}')
          as Map<String, dynamic>;
      final g = all[widget.profile.goal] as Map? ?? {};
      final edits = g['edits'] as Map? ?? {};
      final removed = g['removed'] as List? ?? [];
      final count = sides.dims.length < 5 ? sides.dims.length : 5;
      final titles = <int, String>{};
      for (final i in [
        for (var i = 0; i < count; i++) i,
        for (final a in g['added'] as List? ?? []) (a as num).toInt(),
      ]) {
        if (removed.contains(i)) continue;
        final title =
            '${(edits['$i'] as Map?)?['t'] ?? (i < count ? sides.dims[i] : '')}'
                .replaceAll('کرامت و احترام', 'احترام');
        if (title.isNotEmpty) titles[i] = title;
      }
      return {
        for (final e in links.entries)
          e.key: [
            for (final i in e.value as List)
              if (titles.containsKey((i as num).toInt())) titles[i.toInt()]!,
          ],
      };
    } catch (_) {
      return {};
    }
  }

  String _rewardText(String task) {
    final from = widget.profile.fears.join('، ');
    final dims = _reward[task] ?? const <String>[];
    final to = dims.isEmpty ? 'استقلال' : dims.join('، ');
    return 'پاداش: یک قدم دورتر از «$from» و نزدیک‌تر به «$to»';
  }

  void _colorsChanged() {
    if (mounted) setState(() {});
  }

  /// دکمه‌ی «شروع» با گرادیانی که کاربر در «دو آینده» برای کار انتخاب کرده
  Widget _startButton(String task) => Opacity(
        opacity: _start == null ? 1 : 0.45,
        child: DecoratedBox(
          decoration: ShapeDecoration(
              gradient: GoalColors.gradient(task) ??
                  LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: kGradients[0]),
              shape: const StadiumBorder()),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              disabledBackgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white,
              shadowColor: Colors.transparent,
              shape: const StadiumBorder(),
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: _start == null ? () => _flashThenStart(task) : null,
            icon: const Icon(Icons.rocket_launch_outlined, size: 18),
            label: Text('شروع $task'),
          ),
        ),
      );

  /// رنگِ دکمه‌های متنیِ زیرِ «شروع»
  ButtonStyle _linkStyle(String task) => TextButton.styleFrom(
      foregroundColor: GoalColors.text(context, task) ?? _move);

  Widget _taskCard(WebPalette pal, String task, int k) {
    final done = _isDone(task);
    final running = _start != null && task == _runningTask;
    final left = (running ? _target - _elapsed : _target)
        .clamp(0, _target)
        .toInt();
    final clock =
        '${faNum(left ~/ 60)}:${faNum(left % 60).padLeft(2, '۰')}';
    return _card(pal, done ? _move : pal.panelBorder, [
      Text('$task (${faNum(widget.profile.minutes)} دقیقه)',
          style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: pal.textMain)),
      const SizedBox(height: 4),
      Text(
          _rewardText(task),
          style: TextStyle(fontSize: 13, height: 1.7, color: pal.textDim)),
      const SizedBox(height: 6),
      Row(children: [
        Icon(Icons.circle,
            size: 10,
            color: done
                ? _move
                : running
                    ? const Color(0xFFE0A030)
                    : pal.textDim),
        const SizedBox(width: 6),
        Text(
            done
                ? 'امروز انجام شد'
                : running
                    ? 'در حال انجام'
                    : 'انجام نشده',
            style: TextStyle(fontSize: 12, color: pal.textDim)),
      ]),
      if (running)
        Text(clock,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                color: pal.textMain)),
      const SizedBox(height: 8),
      if (done)
        TextButton(
            style: _linkStyle(task),
            onPressed: () => _mark(task, null),
            child: const Text('لغوِ ثبتِ امروز'))
      else ...[
        if (running)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                foregroundColor: GoalColors.text(context, task) ?? _move),
            onPressed: _stopTimer,
            icon: const Icon(Icons.stop),
            label: const Text('توقف (ثبت نمی‌شود)'),
          )
        else
          _startButton(task),
        TextButton(
            style: _linkStyle(task),
            onPressed: () => _done(task),
            child: const Text('بدون تایمر انجامش دادم')),
      ],
    ]);
  }

  Widget _stat(WebPalette pal, String label, String value) => Expanded(
        child: _card(pal, pal.panelBorder, [
          Text(label, style: TextStyle(fontSize: 12, color: pal.textDim)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  height: 1.6,
                  fontWeight: FontWeight.w800,
                  color: pal.textMain)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final log = _log;
    if (log == null || _sides == null) {
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final pal = WebPalette.of(context);
    final p = widget.profile;
    int minutesOf(Object? v) =>
        v is Map ? (v['minutes'] as num? ?? 0).toInt() : 0;
    final now = DateTime.now();
    final total = log.values.fold<int>(0, (s, v) => s + minutesOf(v));
    final goalMin = p.minutes * 180;
    final progress = (total / goalMin).clamp(0.0, 1.0).toDouble();
    final todayGain = (minutesOf(log[TwoPathsLog.dayKey()]) / goalMin)
        .clamp(0.0, 1.0)
        .toDouble();
    bool did(int ago) => log.containsKey(
        TwoPathsLog.dayKey(DateTime(now.year, now.month, now.day - ago)));
    var streak = 0;
    for (var i = did(0) ? 0 : 1; did(i); i++) {
      streak++;
    }
    final steps = log.values
        .fold<int>(0, (s, v) => s + TwoPathsLog.tasksOf(v).length);
    final k = now.day % _sides!.dims.length;
    final open = _tasks;
    final ideas =
        open.isEmpty ? const <String>[] : blendIdeas(_nextTask, p.liked);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          CircleAvatar(
              backgroundColor: _move.withValues(alpha: 0.15),
              child: const Icon(Icons.person, color: _move)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('سلام',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: pal.textMain)),
                Text('امروز چه قدمی برمی‌داری؟',
                    style: TextStyle(fontSize: 12, color: pal.textDim)),
              ],
            ),
          ),
          _chip('🔥 ${faNum(streak)} روز متوالی', const Color(0xFFC9701C)),
        ]),
        const SizedBox(height: 12),
        if (open.isEmpty)
          _card(pal, _move, [
            Text(
                '🏁 همه‌ی کارهایت تکمیل شده‌اند.\nاز «دو آینده» گام بعدی را اضافه کن.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    height: 1.8,
                    fontWeight: FontWeight.w800,
                    color: pal.textMain)),
          ])
        else ...[
          _mirror(pal, k),
          for (final t in open) _taskCard(pal, t, k),
        ],
        _card(pal, pal.panelBorder, [
          SizedBox(
            height: 130,
            child: CustomPaint(
              painter: _Gauge(progress, pal.textDim.withValues(alpha: 0.2)),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('وضعیت امروز:',
                      style: TextStyle(fontSize: 12, color: pal.textDim)),
                  Text('+${_pct(todayGain)} به سمت آزادی',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: pal.textMain)),
                  Text('فاصله از رکود: ${_pct(progress)}',
                      style: const TextStyle(fontSize: 13, color: _stay)),
                ]),
              ),
            ),
          ),
        ]),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (open.isNotEmpty) ...[
                _stat(pal, 'تعهد هفته:', 'تمرین روزانه‌ی $_nextTask'),
                const SizedBox(width: 10),
              ],
              _stat(pal, 'مسیر اقدام:', '${faNum(steps)} گام برداشته‌شده'),
            ],
          ),
        ),
        if (ideas.isNotEmpty)
          _card(pal, pal.panelBorder, [
            Text('با کاری که دوست داری',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: pal.textMain)),
            Text(ideas[(now.day + _idea) % ideas.length],
                style: TextStyle(height: 1.7, color: pal.textMain)),
            if (ideas.length > 1)
              TextButton.icon(
                onPressed: () => setState(() => _idea++),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('پیشنهادِ دیگر'),
              ),
          ]),
        Text('روز ${faNum(_day)} از ${faNum(180)}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: pal.textDim)),
      ],
    );
  }
}

/// نیم‌دایره‌ی فاصله از رکود
class _Gauge extends CustomPainter {
  const _Gauge(this.value, this.track);
  final double value;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width / 2 - 8, size.height - 8);
    final rect = Rect.fromCircle(
        center: Offset(size.width / 2, size.height - 4), radius: r);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, math.pi, math.pi, false, paint);
    if (value <= 0) return;
    paint.shader = const LinearGradient(
        colors: [Color(0xFF2FB8A6), Color(0xFF6BBF7A)]).createShader(rect);
    canvas.drawArc(rect, math.pi, math.pi * value, false, paint);
  }

  @override
  bool shouldRepaint(_Gauge old) => old.value != value || old.track != track;
}
