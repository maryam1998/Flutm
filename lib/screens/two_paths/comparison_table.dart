import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/jalali.dart';
import '../../services/app_prefs.dart';
import '../../services/floating_timer.dart';
import 'goal_colors.dart';
import '../../theme/web_palette.dart';
import 'kind_style.dart';
import 'peers_service.dart';
import 'rename.dart';
import 'task_branches.dart';
import 'task_done.dart';
import 'task_timer.dart';
import 'two_paths_data.dart';
import 'visual_board.dart';

/// جدولِ هدف (دو ستون) + کارهای شاخه‌ای، هر کدام با تقویمِ خودش.
const _key = 'two_paths_table_v3'; // فقط جدول‌های ویرایش‌شده
const _oldKey = 'two_paths_table_v2';
const _goalTasksKey = 'two_paths_goal_tasks_v1'; // کارهای هر هدف
const _hiddenKey = 'two_paths_hidden_rows_v1'; // کادرهای حذف‌شده‌ی هر هدف

typedef Sides = ({List<String> dims, List<String> act, List<String> no});

/// بُعدهای زندگی (سطرهای جدول)
const _dims = [
  'آزادی و محل زندگی',
  'احترام',
  'استقلال مالی',
  'آینده و خانواده',
  'کار و مهارت',
];

/// متنِ «اگر اقدام کنم» برای هر هدف، به ترتیبِ _dims
const Map<String, List<String>> _act = {
  'مهاجرت': [
    'امکان رفتن، استقلال از محیط فعلی',
    'نبودن در معرض تحقیر روزانه، دیده‌شدن به عنوان حرفه‌ای',
    'درآمد ارزی/شغل بهتر، وابستگی کمتر',
    'ساختن زندگی مستقل قبل از دیر شدن',
    'برنامه‌نویسی + زبان = پورتفولیو و مصاحبه‌ی بین‌المللی',
  ],
  'شغل بهتر': [
    'حقِ انتخابِ محلِ کار و زندگی',
    'احترامِ حرفه‌ای در کار',
    'حقوقِ بهتر و امنیتِ بیشتر',
    'مسیرِ شغلیِ روشن‌تر',
    'رزومه‌ی قوی و مصاحبه‌های بهتر',
  ],
  'درآمد بیشتر': [
    'دستِ بازتر برای انتخابِ محلِ زندگی',
    'تکیه بر توانِ خودت',
    'درآمدِ بیشتر و پس‌انداز',
    'برنامه‌ریزی برای آینده بدونِ اضطرار',
    'پروژه‌ها و مشتری‌های تازه',
  ],
  'استقلال': [
    'فضای خودت و تصمیمِ خودت',
    'احترام به مرزها و انتخاب‌هایت',
    'خرجِ زندگی با درآمدِ خودت',
    'ساختنِ خانه‌ی خودت',
    'مهارتی که روی پای خودت نگهت می‌دارد',
  ],
};

Sides _defaults(TwoPathsProfile p, String goal) {
  final dims = [..._dims];
  final act = [
    ...?_act[goal],
    if (!_act.containsKey(goal)) ...[
      'آزادیِ بیشتر در مسیرِ «$goal»',
      'احساسِ توانمندی و دیده‌شدن',
      'فرصت‌های مالیِ تازه',
      'آینده‌ای که خودت ساخته‌ای',
      'مهارت‌های تازه و نمونه‌کار',
    ],
  ];
  final no = [
    goal == 'مهاجرت'
        ? 'موندن در همین وضعیت و همین اتاق'
        : 'موندن در همین وضعیت',
    'ادامه‌ی همان تحقیرها؛ حتی بیشتر به خاطر عقب‌افتادن',
    'بی‌پولی و فشار مالی بیشتر',
    'ترس از تنها ماندن و از دست دادن فرصت',
    goal == 'مهاجرت'
        ? 'فقط برنامه‌نویسیِ بدون خروجی بیرونی (فرار به منطقه راحتی)'
        : 'تمرینِ بدون خروجی بیرونی (فرار به منطقه راحتی)',
  ];
  // ترس‌های دست‌نویس با همان کلماتِ کاربر
  for (final f in p.fears) {
    if (kFearOptions.contains(f)) continue;
    dims.add('ترسِ خودت');
    act.add('دور شدن از این ترس');
    no.add(f);
  }
  return (dims: dims, act: act, no: no);
}

/// کلیدِ ثابتِ هر سطر برای عکس‌ها.
/// ترس‌های دست‌نویس عنوانِ یکسان دارند؛ با متنِ خودِ ترس جدا می‌شوند.
List<String> mirrorRowKeys(TwoPathsProfile p, String goal, Sides sides) {
  final def = _defaults(p, goal);
  return [
    for (var i = 0; i < sides.dims.length; i++)
      // کلیدِ قدیمیِ سطرِ «احترام» حفظ می‌شود تا عکس‌های ذخیره‌شده گم نشوند
      sides.dims[i] == 'احترام'
          ? 'کرامت و احترام'
          : _dims.contains(sides.dims[i])
              ? sides.dims[i]
              : 'fear:${def.no[i]}',
  ];
}

Future<Map<String, dynamic>> _stored([String key = _key]) async {
  final s = await AppPrefs.getInstance();
  try {
    return jsonDecode(s.getString(key) ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return <String, dynamic>{};
  }
}

Future<Sides> loadSides(TwoPathsProfile p, String goal) async {
  final e = (await _stored())[goal];
  final old = (await _stored(_oldKey))[goal];
  final d = _defaults(p, goal);
  List<String> pick(String k, List<String> def) {
    var saved = e is Map ? e[k] : null;
    // ویرایش‌های قبلی، فقط اگر با پنج سطرِ جدول جور باشند
    if (saved == null && old is Map) {
      final o = old[k];
      if (o is List && o.length == _dims.length) saved = o;
    }
    return [
      for (var i = 0; i < def.length; i++)
        saved is List && i < saved.length ? saved[i].toString() : def[i],
    ];
  }

  return (dims: d.dims, act: pick('act', d.act), no: pick('no', d.no));
}

Future<void> _saveSides(String goal, List<String> act, List<String> no) async {
  final all = await _stored();
  all[goal] = {'act': act, 'no': no};
  final s = await AppPrefs.getInstance();
  await s.setString(_key, jsonEncode(all));
}

/// جمله‌ی روزانه از جدول
class FocusLine extends StatelessWidget {
  const FocusLine({super.key, required this.profile, required this.task});
  final TwoPathsProfile profile;
  final String task;

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    final d = DateTime.now().day;
    final goal = profile.goals[d % profile.goals.length];
    return FutureBuilder<Sides>(
      future: loadSides(profile, goal),
      builder: (context, snap) {
        final s = snap.data;
        if (s == null) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: pal.panelBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pal.accent, width: 1.4),
          ),
          child: Text(
              'امروز ${faNum(profile.minutes)} دقیقه «$task»:\nیک قدم به سوی «${s.act[d % s.act.length]}» و دورتر از «${s.no[d % s.no.length]}».',
              style: TextStyle(height: 1.8, color: pal.textMain)),
        );
      },
    );
  }
}

const _move = Color(0xFF178A7C);
const _stay = Color(0xFF8C5A43);
/// گرادیانِ ستونِ «اگر اقدام نکنم»
const _stayColors = [Color(0xFF9D174D), Color(0xFFF97316)];

LinearGradient _grad(List<Color> colors) => LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: colors);

class ComparisonTable extends StatefulWidget {
  const ComparisonTable(
      {super.key,
      required this.profile,
      required this.onProfile,
      this.visualMode});

  /// اگر داده شود، دکمه‌ی «نمای تصویری» بیرون از جدول است
  final ValueNotifier<bool>? visualMode;
  final TwoPathsProfile profile;
  final Future<void> Function(TwoPathsProfile) onProfile;
  @override
  State<ComparisonTable> createState() => _ComparisonTableState();
}

class _ComparisonTableState extends State<ComparisonTable> {
  Map<String, Sides>? _all; // جدولِ هر هدف
  String? _openGoal; // فقط یک کرکره باز است تا تمرکز بماند
  Map<String, dynamic> _log = {};
  Map<String, List<String>> _goalTasks = {};
  Map<String, Set<String>> _hidden = {};
  EdgeDraggingAutoScroller? _scroller;
  bool _tasksOpen = true;
  Map<String, int> _done = {}; // کارهای یک‌باره‌ی تمام‌شده
  bool _doneOpen = false;
  Map<String, Set<int>> _links = {}; // کار → بُعدهای وصل‌شده (از «پیشرفت»)
  // نمای تصویری به‌جای جدولِ متنی
  late final ValueNotifier<bool> _mode =
      widget.visualMode ?? ValueNotifier(false);
  bool get _visual => _mode.value;
  bool _showText = false; // متن زیرِ عکس‌ها در نمای تصویری
  final _open = <String>{}; // تقویم‌های باز

  @override
  void initState() {
    super.initState();
    _openGoal = widget.profile.goal;
    FloatingTimer.changes.addListener(_timerChanged);
    _mode.addListener(_modeChanged);
    GoalColors.changes.addListener(_modeChanged);
    GoalColors.load();
    _load();
  }

  @override
  void didUpdateWidget(ComparisonTable old) {
    super.didUpdateWidget(old);
    if (old.profile != widget.profile) _load();
  }

  void _modeChanged() => setState(() {});

  /// جلسه‌ی تازه‌ی تایمر، تقویمِ کار را هم به‌روز می‌کند
  Future<void> _timerChanged() async {
    final log = await TwoPathsLog.load();
    if (mounted) setState(() => _log = log);
  }

  @override
  void dispose() {
    FloatingTimer.changes.removeListener(_timerChanged);
    _mode.removeListener(_modeChanged);
    GoalColors.changes.removeListener(_modeChanged);
    if (widget.visualMode == null) _mode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final profile = widget.profile;
    final all = <String, Sides>{
      for (final g in profile.goals) g: await loadSides(profile, g),
    };
    final log = await TwoPathsLog.load();
    final stored = await _stored(_goalTasksKey);
    final goalTasks = <String, List<String>>{
      for (final e in stored.entries)
        if (e.value is List)
          e.key: (e.value as List).map((x) => x.toString()).toList(),
    };
    final hidden = <String, Set<String>>{
      for (final e in (await _stored(_hiddenKey)).entries)
        if (e.value is List)
          e.key: {for (final x in e.value as List) x.toString()},
    };
    final done = await TaskDone.load();
    final links = <String, Set<int>>{
      for (final e in (await _stored('two_paths_dims_v1')).entries)
        if (e.value is List)
          e.key: {for (final i in e.value as List) (i as num).toInt()},
    };
    if (!mounted || profile != widget.profile) return;
    setState(() {
      _done = done;
      _links = links;
      _hidden = hidden;
      _goalTasks = goalTasks;
      _all = all;
      _log = log;
    });
  }

  Future<void> _toggle(String task, DateTime d) async {
    final day = TwoPathsLog.dayKey(d);
    final has = TwoPathsLog.tasksOf(_log[day]).containsKey(task);
    setState(() => TwoPathsLog.setTask(
        _log, day, task, has ? null : widget.profile.minutes));
    await TwoPathsLog.save(_log);
    await PeersService.syncQuietly();
  }

  /// at == null یعنی بازگشت به «در جریان»
  Future<void> _setDone(String task, DateTime? at) async {
    final map = {..._done};
    if (at == null) {
      map.remove(task);
    } else {
      map[task] = at.millisecondsSinceEpoch;
      for (final id in FloatingTimer.running.keys.toList()) {
        if (parentOf(id) == task) await FloatingTimer.stop(id);
      }
    }
    if (!mounted) return;
    setState(() => _done = map);
    await TaskDone.save(map);
  }

  /// تیکِ نهایی: ثبت، پیامِ جشن و در صورتِ خواستن، گامِ بعدی
  Future<void> _finishTask(String goal, String task) async {
    await _setDone(task, DateTime.now());
    if (!mounted) return;
    final addNext = await celebrateDone(context, task, [
      for (var i = 0; i < _dims.length; i++)
        if (_links[task]?.contains(i) ?? false) _dims[i],
    ]);
    if (addNext && mounted) await _addTask(goal);
  }

  /// بُعدهایی (شماره‌ی سطر) که در این هدف نقطه عطفِ انجام‌شده دارند.
  /// سطرهای «ترسِ خودت» شامل نمی‌شوند.
  Set<int> _doneDims(String goal) => {
        for (final t in _tasksFor(goal))
          if (_done.containsKey(t))
            for (final i in _links[t] ?? const <int>{})
              if (i < _dims.length) i,
      };

  Future<void> _editDoneDate(String task) async {
    final d = await pickDoneDate(context);
    if (d != null && mounted) await _setDone(task, d);
  }

  /// تعدادِ روزهایی که برای این کار ثبت شده
  int _daysOf(String task) => _log.values
      .where((v) => TwoPathsLog.tasksOf(v).containsKey(task))
      .length;

  Future<void> _editRow(String goal, int i) async {
    final sides = _all![goal]!;
    var act = sides.act[i];
    var no = sides.no[i];
    Widget field(String label, String value, void Function(String) onChanged) =>
        TextFormField(
          initialValue: value,
          minLines: 2,
          maxLines: 4,
          maxLength: 200,
          decoration: InputDecoration(labelText: label),
          onChanged: onChanged,
        );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(sides.dims[i]),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              field('اگر اقدام کنم', act, (v) => act = v),
              const SizedBox(height: 10),
              field('اگر اقدام نکنم', no, (v) => no = v),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'reset'),
              child: const Text('متنِ پیشنهادی')),
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('ذخیره')),
        ],
      ),
    );
    if (result == null) return;
    if (result == 'reset') {
      final d = _defaults(widget.profile, goal);
      act = d.act[i];
      no = d.no[i];
    }
    final acts = [...sides.act]..[i] = act.trim();
    final nos = [...sides.no]..[i] = no.trim();
    await _saveSides(goal, acts, nos);
    await _load();
  }

  Future<void> _setHidden(String goal, Set<String> keys) async {
    setState(() => _hidden = {..._hidden, goal: keys});
    final s = await AppPrefs.getInstance();
    await s.setString(_hiddenKey,
        jsonEncode({for (final e in _hidden.entries) e.key: [...e.value]}));
  }

  Future<void> _deleteRow(String goal, String key, String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذفِ کادر'),
          content: Text('کادرِ «$title» حذف شود؟'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('انصراف')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حذف')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _setHidden(goal, {...?_hidden[goal], key});
  }

  /// کارِ کشیده‌شده جای کارِ مقصد می‌نشیند
  Future<void> _moveTask(String goal, int from, int to) async {
    final map = {
      for (final g in widget.profile.goals) g: [..._tasksFor(g)],
    };
    final list = map[goal]!;
    if (from >= list.length || to >= list.length) return;
    list.insert(to, list.removeAt(from));
    HapticFeedback.mediumImpact();
    setState(() => _goalTasks = map);
    final s = await AppPrefs.getInstance();
    await s.setString(_goalTasksKey, jsonEncode(map));
  }

  /// نگه‌داشتنِ انگشت روی کار و کشیدنِ آن روی کارِ دیگر
  Widget _draggableTask(
          WebPalette pal, String goal, int i, String task, Widget child) =>
      DragTarget<(String, int)>(
        key: ValueKey('task-$goal-$task'),
        onWillAcceptWithDetails: (d) => d.data.$1 == goal && d.data.$2 != i,
        onAcceptWithDetails: (d) => _moveTask(goal, d.data.$2, i),
        builder: (context, over, _) => LongPressDraggable<(String, int)>(
          data: (goal, i),
          dragAnchorStrategy: pointerDragAnchorStrategy,
          onDragStarted: () {
            HapticFeedback.mediumImpact();
            _scroller = EdgeDraggingAutoScroller(Scrollable.of(this.context),
                velocityScalar: 30);
          },
          onDragUpdate: (d) => _scroller?.startAutoScrollIfNecessary(
              Rect.fromCenter(
                  center: d.globalPosition, width: 40, height: 100)),
          onDragEnd: (_) => _scroller?.stopAutoScroll(),
          feedback: FractionalTranslation(
            translation: const Offset(-0.5, -0.5),
            child: Material(
              color: _move,
              elevation: 6,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(task,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: child),
          child: ColoredBox(
              color: over.isEmpty
                  ? Colors.transparent
                  : _move.withValues(alpha: 0.12),
              child: child),
        ),
      );

  /// کارهای یک هدف؛ کاری که به هیچ هدفی وصل نشده زیرِ همه دیده می‌شود
  List<String> _tasksFor(String goal) {
    final needed = widget.profile.needed;
    final own = _goalTasks[goal];
    if (own == null) return needed;
    final assigned = {
      for (final g in widget.profile.goals) ...?_goalTasks[g],
    };
    // ترتیبِ دلخواهِ کاربر، بعد کارهایی که به هیچ هدفی وصل نیستند
    return [
      for (final t in own)
        if (needed.contains(t)) t,
      for (final t in needed)
        if (!own.contains(t) && !assigned.contains(t)) t,
    ];
  }

  Future<void> _changeTasks(String goal, {String? add, String? remove}) async {
    final p = widget.profile;
    final map = {
      for (final g in p.goals) g: [..._tasksFor(g)],
    };
    final list = map[goal]!;
    if (add != null && !list.contains(add)) list.add(add);
    if (remove != null) list.remove(remove);
    var needed = p.needed;
    if (add != null && !needed.contains(add)) needed = [...needed, add];
    // کاری که زیرِ هیچ هدفی نماند، از فهرستِ کلی هم برداشته می‌شود
    if (remove != null && !map.values.any((l) => l.contains(remove))) {
      needed = needed.where((t) => t != remove).toList();
    }
    setState(() => _goalTasks = map);
    if (remove != null &&
        !needed.contains(remove) &&
        _done.remove(remove) != null) {
      await TaskDone.save(_done);
    }
    final s = await AppPrefs.getInstance();
    await s.setString(_goalTasksKey, jsonEncode(map));
    if (!mounted || needed.length == p.needed.length) return;
    await widget.onProfile(TwoPathsProfile(
      goals: p.goals,
      fears: p.fears,
      liked: p.liked,
      needed: needed,
      minutes: p.minutes,
      createdAt: p.createdAt,
    ));
  }

  Future<String?> _askText(String title, int maxLength) {
    var text = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          maxLength: maxLength,
          onChanged: (x) => text = x,
          onSubmitted: (x) => Navigator.pop(ctx, x.trim()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, text.trim()),
              child: const Text('افزودن')),
        ],
      ),
    );
  }

  Future<void> _addTask(String goal) async {
    final t = await _askText('کارِ تازه', 40) ?? '';
    if (!mounted || t.isEmpty) return;
    await _changeTasks(goal, add: t);
  }

  Future<void> _addGoal() async {
    final g = await _askText('هدفِ تازه', 80) ?? '';
    if (!mounted || g.isEmpty) return;
    setState(() => _openGoal = g);
    final p = widget.profile;
    if (p.goals.contains(g)) return;
    await widget.onProfile(TwoPathsProfile(
      goals: [...p.goals, g],
      fears: p.fears,
      liked: p.liked,
      needed: p.needed,
      minutes: p.minutes,
      createdAt: p.createdAt,
    ));
  }

  bool _taken(bool taken) {
    if (taken) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('با این اسم از قبل هست',
              textDirection: TextDirection.rtl)));
    }
    return taken;
  }

  Future<void> _renameTask(String task) async {
    final to = await askRename(context, 'ویرایشِ کار', task);
    final p = widget.profile;
    if (to == null || !mounted || _taken(p.needed.contains(to))) return;
    final map = {
      for (final g in p.goals)
        g: [for (final t in _tasksFor(g)) t == task ? to : t],
    };
    await renameTimerData(task, to);
    final log = await TwoPathsLog.load();
    for (final day in log.keys.toList()) {
      final minutes = TwoPathsLog.tasksOf(log[day])[task];
      if (minutes == null) continue;
      TwoPathsLog.setTask(log, day, task, null);
      TwoPathsLog.setTask(log, day, to, minutes);
    }
    await TwoPathsLog.save(log);
    await moveStoredKey('two_paths_dims_v1', task, to);
    final at = _done.remove(task);
    if (at != null) {
      _done[to] = at;
      await TaskDone.save(_done);
    }
    if (await TwoPathsLog.timerTask() == task) {
      await TwoPathsLog.setTimerTask(to);
    }
    final s = await AppPrefs.getInstance();
    await s.setString(_goalTasksKey, jsonEncode(map));
    if (!mounted) return;
    setState(() {
      _goalTasks = map;
      _log = log;
    });
    await widget.onProfile(TwoPathsProfile(
      goals: p.goals,
      fears: p.fears,
      liked: p.liked,
      needed: [for (final t in p.needed) t == task ? to : t],
      minutes: p.minutes,
      createdAt: p.createdAt,
    ));
    await PeersService.syncQuietly();
  }

  Future<void> _renameGoal(String goal) async {
    final to = await askRename(context, 'ویرایشِ هدف', goal, maxLength: 80);
    final p = widget.profile;
    if (to == null || !mounted || _taken(p.goals.contains(to))) return;
    // متنِ جدولِ فعلی با اسمِ تازه می‌ماند
    final sides = _all![goal]!;
    await _saveSides(to, sides.act, sides.no);
    for (final store in [
      _goalTasksKey,
      _hiddenKey,
      'two_paths_images_v1',
      'two_paths_titles_v1',
      'two_paths_captions_v1',
    ]) {
      await moveStoredKey(store, goal, to);
    }
    if (!mounted) return;
    await GoalColors.rename(GoalColors.goal(goal), GoalColors.goal(to));
    if (!mounted) return;
    setState(() => _openGoal = to);
    await widget.onProfile(TwoPathsProfile(
      goals: [for (final g in p.goals) g == goal ? to : g],
      fears: p.fears,
      liked: p.liked,
      needed: p.needed,
      minutes: p.minutes,
      createdAt: p.createdAt,
    ));
  }

  Widget _twoCells(Widget act, Widget no, Color divider) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: act),
            Container(width: 1, color: divider),
            Expanded(child: no),
          ],
        ),
      );

  Widget _table(WebPalette pal, String goal, Sides sides) {
    final line = pal.textDim.withValues(alpha: 0.25);
    Widget head(String title, List<Color> colors) => Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(gradient: _grad(colors)),
          child: Text('$title\n(۶ تا ۱۲ ماه بعد)',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white,
                  height: 1.6,
                  fontSize: 14,
                  fontWeight: FontWeight.w900)),
        );
    // ته‌رنگِ ملایمِ هر ستون (در حالتِ تیره، همان رنگِ سرستون با شفافیت)
    final dark = Theme.of(context).brightness == Brightness.dark;
    // رنگِ خودِ هدف، وگرنه سبزِ گرادیانی
    final actColors = GoalColors.of(GoalColors.goal(goal)) ?? kGradients[0];
    Color mix(Color c) => dark
        ? c.withValues(alpha: 0.18)
        : Color.alphaBlend(c.withValues(alpha: 0.10), Colors.white);
    final actTint = mix(actColors[0]);
    final noTint = mix(_stayColors[1]);
    final actFill = _grad([mix(actColors[0]), mix(actColors[1])]);
    final noFill = _grad([mix(_stayColors[0]), mix(_stayColors[1])]);
    // Ink تا افکتِ لمسِ سطر روی رنگ هم دیده شود
    Widget cell(String text, Gradient fill) => Ink(
          decoration: BoxDecoration(gradient: fill),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Center(
              child: Text(text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, height: 1.6, color: pal.textMain)),
            ),
          ),
        );
    // نوارِ زیرِ سرستون‌ها با نشانِ ⚖️ در مرزِ دو ستون
    Widget versus() => Stack(
          alignment: Alignment.center,
          children: [
            _twoCells(
                Ink(height: 34, decoration: BoxDecoration(gradient: actFill)),
                Ink(height: 34, decoration: BoxDecoration(gradient: noFill)),
                line),
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: pal.paper,
                shape: BoxShape.circle,
                border: Border.all(color: line),
              ),
              child: const Text('⚖️',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: 15, height: 1.2)),
            ),
          ],
        );
    final marked = _doneDims(goal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _twoCells(head('🌱 اگر اقدام کنم', actColors),
            head('⚠️ اگر اقدام نکنم', _stayColors), line),
        if (!_visual) versus(),
        if (_visual) _visualRows(goal, sides, actTint, noTint, line),
        for (var i = 0; !_visual && i < sides.dims.length; i++)
          if (!(_hidden[goal]?.contains(
                  mirrorRowKeys(widget.profile, goal, sides)[i]) ??
              false))
          InkWell(
            onTap: () => _editRow(goal, i),
            child: DecoratedBox(
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: line))),
              child: _twoCells(
                  cell(
                      '${sides.act[i]}\n(${sides.dims[i]}${marked.contains(i) ? ' ✅' : ''})',
                      actFill),
                  cell(sides.no[i], noFill),
                  line),
            ),
          ),
        if (_hidden[goal]?.isNotEmpty ?? false)
          TextButton.icon(
            style: TextButton.styleFrom(
                foregroundColor:
                    GoalColors.text(context, GoalColors.goal(goal)) ??
                        (dark ? const Color(0xFF5EEAD4) : kGradients[0][0])),
            onPressed: () => _setHidden(goal, {}),
            icon: const Icon(Icons.restore),
            label: const Text('بازگرداندنِ کادرهای حذف‌شده',
                textDirection: TextDirection.rtl),
          ),
      ],
    );
  }

  Widget _visualRows(
      String goal, Sides sides, Color actTint, Color noTint, Color line) {
    return VisualRows(
      key: ValueKey('visual-$goal'),
      goal: goal,
      dims: sides.dims,
      rowKeys: mirrorRowKeys(widget.profile, goal, sides),
      act: sides.act,
      no: sides.no,
      showText: _showText,
      actTint: actTint,
      noTint: noTint,
      line: line,
      onEditRow: (i) => _editRow(goal, i),
      hidden: _hidden[goal] ?? const {},
      marked: _doneDims(goal),
      onDeleteRow: (i) => _deleteRow(goal,
          mirrorRowKeys(widget.profile, goal, sides)[i], sides.dims[i]),
    );
  }

  Widget _viewSwitch() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (widget.visualMode == null)
            FilledButton.tonalIcon(
              onPressed: () => _mode.value = !_visual,
              icon: Icon(_visual
                  ? Icons.table_rows_outlined
                  : Icons.image_outlined),
              label: Text(_visual ? 'جدول متنی' : 'نمای تصویری'),
            ),
            if (_visual)
              TextButton(
                onPressed: () => setState(() => _showText = !_showText),
                child: Text(_showText ? 'پنهان کردن متن' : 'نمایش متن'),
              ),
          ],
        ),
      );

  Widget _goalPanel(WebPalette pal, String goal, Sides sides) {
    final open = _openGoal == goal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: pal.panelBg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
                color: open
                    ? GoalColors.of(GoalColors.goal(goal))?.first ?? _move
                    : pal.panelBorder,
                width: open ? 1.6 : 1)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _openGoal = open ? null : goal),
              child: Ink(
                decoration: BoxDecoration(
                    gradient: GoalColors.gradient(GoalColors.goal(goal), 0.22)),
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  // تپ روی اسم: ویرایش — بقیه‌ی کادر: باز و بسته
                  Expanded(
                    child: Center(
                      child: GestureDetector(
                        onTap: () => _renameGoal(goal),
                        child: Text(
                            'هدف: $goal${goal.contains('مهاجرت') ? ' ✈️' : ''}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: pal.textMain)),
                      ),
                    ),
                  ),
                  GoalTotal(tasks: _tasksFor(goal)),
                  PaletteButton(GoalColors.goal(goal)),
                  Icon(open ? Icons.expand_less : Icons.expand_more,
                      color: pal.textDim),
                ]),
              ),
            ),
            // بدونِ AnimatedSize: بعد از بستن، ارتفاعِ قبلی به شکلِ کادرِ سفید نماند
            if (open) ...[
              _table(pal, goal, sides),
              _tasksSection(pal, goal),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dayBox(WebPalette pal, String task, DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final c = DateTime.fromMillisecondsSinceEpoch(widget.profile.createdAt);
    final first = DateTime(c.year, c.month, c.day);
    final active = !d.isBefore(first) && !d.isAfter(today);
    final done =
        TwoPathsLog.tasksOf(_log[TwoPathsLog.dayKey(d)]).containsKey(task);
    final j = toJalaali(d.year, d.month, d.day);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: InkWell(
          onTap: active ? () => _toggle(task, d) : null,
          child: Container(
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? _move : Colors.transparent,
              gradient: done ? GoalColors.gradient(task) : null,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  width: d == today ? 2 : 1,
                  color: d == today
                      ? pal.accent
                      : pal.textDim.withValues(alpha: active ? 0.6 : 0.2)),
            ),
            child: done
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(faNum(j.jd),
                    style: TextStyle(
                        fontSize: 12,
                        color: pal.textDim
                            .withValues(alpha: active ? 1 : 0.35))),
          ),
        ),
      ),
    );
  }

  static String _emoji(String task) {
    const map = {
      'زبان': '🗣️',
      'مدرک': '🎓',
      'ایمیل': '✉️',
      'ورزش': '🏃',
      'نمونه': '💼',
      'مطالعه': '📚',
    };
    for (final e in map.entries) {
      if (task.contains(e.key)) return ' ${e.value}';
    }
    return '';
  }

  Widget _taskCard(WebPalette pal, String goal, String task) {
    final now = DateTime.now();
    // هفته از شنبه
    final sat = now.day - (now.weekday + 1) % 7;
    final open = _open.contains(task);
    final count = _log.values
        .where((v) => TwoPathsLog.tasksOf(v).containsKey(task))
        .length;
    final month = kJalaliMonths[toJalaali(now.year, now.month, now.day).jm - 1];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KindCard(
            kind: 0,
            id: task,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          Row(children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: InkWell(
                  onTap: () => _renameTask(task),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('$task${_emoji(task)}',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: pal.textMain)),
                  ),
                ),
              ),
            ),
            PaletteButton(task),
            if (_tasksFor(goal).length > 1)
              IconButton(
                tooltip: 'حذفِ کار',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 16, color: pal.textDim),
                onPressed: () => _changeTasks(goal, remove: task),
              ),
          ]),
          InkWell(
            onTap: () => setState(
                () => open ? _open.remove(task) : _open.add(task)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                  '${faNum(count)} روز پایبندی  |  📅 ${open ? 'بستنِ تقویم' : 'تقویم: $month'}',
                  style: TextStyle(fontSize: 12, color: pal.textDim)),
            ),
          ),
          for (var w = open ? 4 : 0; w >= 0; w--)
            Row(children: [
              for (var i = 0; i < 7; i++)
                _dayBox(pal, task,
                    DateTime(now.year, now.month, sat - w * 7 + i)),
            ]),
          TaskTimer(key: ValueKey(task), task: task),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                  foregroundColor: GoalColors.text(context, task) ?? _move),
              onPressed: () => _finishTask(goal, task),
              icon: const Icon(Icons.task_alt, size: 16),
              label: const Text('این کار کامل تمام شد',
                  style: TextStyle(fontSize: 12)),
            ),
          ),
              ],
            ),
          ),
          TaskBranches(key: ValueKey('branches-$task'), parent: task),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final pal = WebPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _viewSwitch(),
        for (final g in widget.profile.goals)
          if (all[g] != null) _goalPanel(pal, g, all[g]!),
        TextButton.icon(
          onPressed: _addGoal,
          icon: const Icon(Icons.add),
          label: const Text('افزودنِ هدف'),
        ),
        const DaySummary(key: ValueKey('sum-all')),
      ],
    );
  }

  Widget _tasksSection(WebPalette pal, String goal) {
    final tasks = _tasksFor(goal);
    final active = [
      for (var i = 0; i < tasks.length; i++)
        if (!_done.containsKey(tasks[i])) i,
    ];
    final finished = [
      for (final t in tasks)
        if (_done.containsKey(t)) t,
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, end: 4),
              child: Material(
                color: _move,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => setState(() => _tasksOpen = !_tasksOpen),
                  child: Ink(
                    decoration: BoxDecoration(
                        gradient: GoalColors.gradient(GoalColors.goal(goal)) ??
                            _grad(kGradients[0])),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(children: [
                      const Expanded(
                        child: Text(
                            'کارهایی که باید انجام بدهی (برای رسیدن به هدف)',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800)),
                      ),
                      Icon(_tasksOpen ? Icons.expand_less : Icons.expand_more,
                          color: Colors.white),
                    ]),
                  ),
                ),
              ),
            ),
            if (_tasksOpen) ...[
              for (final i in active)
                _draggableTask(pal, goal, i, tasks[i], IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                          width: 30,
                          child: CustomPaint(
                              painter: _Branch(
                                  i == active.last,
                                  GoalColors.of(GoalColors.goal(goal))?[0] ??
                                      _move))),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(end: 10),
                          child: _taskCard(pal, goal, tasks[i]),
                        ),
                      ),
                    ],
                  ),
                )),
              DaySummary(key: ValueKey('sum-$goal'), tasks: tasks),
              TextButton.icon(
                onPressed: () => _addTask(goal),
                icon: const Icon(Icons.add),
                label: const Text('افزودنِ کار'),
              ),
              if (finished.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            setState(() => _doneOpen = !_doneOpen),
                        icon: Icon(_doneOpen
                            ? Icons.expand_less
                            : Icons.expand_more),
                        label: Text('انجام‌شده‌ها (${faNum(finished.length)})'),
                      ),
                      if (_doneOpen)
                        for (final t in finished)
                          DoneTaskRow(
                            key: ValueKey('done-$goal-$t'),
                            title: '$t${_emoji(t)}',
                            doneAt: _done[t]!,
                            days: _daysOf(t),
                            onReopen: () => _setDone(t, null),
                            onEditDate: () => _editDoneDate(t),
                          ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// خطِ شاخه از «کارها» به هر کار (سمتِ راست)
class _Branch extends CustomPainter {
  const _Branch(this.last, this.color);
  final bool last;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;
    final x = size.width / 2;
    const y = 30.0;
    canvas.drawLine(Offset(x, 0), Offset(x, last ? y - 10 : size.height), paint);
    canvas.drawPath(
        Path()
          ..moveTo(x, y - 10)
          ..quadraticBezierTo(x, y, 0, y),
        paint);
  }

  @override
  bool shouldRepaint(_Branch old) => old.last != last || old.color != color;
}
