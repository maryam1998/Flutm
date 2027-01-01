import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/jalali.dart';
import '../../services/app_prefs.dart';
import '../../services/floating_timer.dart';
import '../../theme/web_palette.dart';
import 'goal_colors.dart';
import 'kind_style.dart';
import 'rename.dart';
import 'task_timer.dart';
import 'two_paths_data.dart';

/// زیرشاخه‌های هر کار (کار اصلی / وقفه / اسکرول) و خلاصه‌ی روزانه.
/// نوع و کارِ مادر داخلِ خودِ نامِ تایمر است: «زبان › 📱 اینستاگرام»
/// تا با حذفِ زیرشاخه هم ساعت‌های قبلی‌اش درست دسته‌بندی بمانند.
const _storeKey = 'two_paths_branches_v1';
const _sep = ' › ';
const mainMark = '🎯';
const _kinds = [
  (mark: mainMark, label: 'کار اصلی'),
  (mark: '⏸️', label: 'وقفه'),
  (mark: '📱', label: 'اسکرول'),
];

String parentOf(String id) => id.split(_sep).first;

/// ۰ = کار اصلی، ۱ = وقفه، ۲ = اسکرول
int kindOf(String id) {
  final at = id.indexOf(_sep);
  if (at < 0) return 0;
  final rest = id.substring(at + _sep.length);
  final i = _kinds.indexWhere((k) => rest.startsWith(k.mark));
  return i < 0 ? 0 : i;
}

String _title(String id) {
  final at = id.indexOf(_sep);
  if (at < 0) return id;
  return id.substring(at + _sep.length);
}

/// جلسه‌های ثبت‌شده به‌علاوه‌ی تایمرِ در حالِ اجرا
List<TimerSession> _allSessions() => [
      ...FloatingTimer.sessions,
      ...FloatingTimer.live(),
    ];

Duration _sum(Iterable<TimerSession> l) =>
    l.fold(Duration.zero, (a, s) => a + s.length);

class TaskBranches extends StatefulWidget {
  const TaskBranches({super.key, required this.parent});
  final String parent;

  @override
  State<TaskBranches> createState() => _TaskBranchesState();
}

class _TaskBranchesState extends State<TaskBranches> {
  List<String> _ids = [];
  EdgeDraggingAutoScroller? _scroller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _read() async {
    final p = await AppPrefs.getInstance();
    try {
      return jsonDecode(p.getString(_storeKey) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _load() async {
    final m = await _read();
    if (!mounted) return;
    setState(() => _ids = [
          for (final x in (m[widget.parent] as List? ?? const [])) x.toString()
        ]);
  }

  Future<void> _save(List<String> ids) async {
    setState(() => _ids = ids);
    final m = await _read();
    m[widget.parent] = ids;
    final p = await AppPrefs.getInstance();
    await p.setString(_storeKey, jsonEncode(m));
  }

  Future<void> _rename(String id) async {
    final mark = _kinds[kindOf(id)].mark;
    final old = _title(id).substring(mark.length).trim();
    final name = await askRename(context, 'ویرایشِ زیرشاخه', old);
    if (name == null || !mounted) return;
    final next = '${widget.parent}$_sep$mark $name';
    if (_ids.contains(next)) return;
    await renameTimerData(id, next);
    if (mounted) await _save([for (final x in _ids) x == id ? next : x]);
  }

  /// زیرشاخه‌ی کشیده‌شده جای زیرشاخه‌ی مقصد می‌نشیند
  Future<void> _move(String id, String target) async {
    final list = [..._ids];
    final from = list.indexOf(id), to = list.indexOf(target);
    if (from < 0 || to < 0 || from == to) return;
    list.insert(to, list.removeAt(from));
    HapticFeedback.mediumImpact();
    await _save(list);
  }

  /// نگه‌داشتنِ انگشت روی زیرشاخه و کشیدنِ آن روی زیرشاخه‌ی دیگرِ همان کار
  Widget _draggable(String id, Widget child) =>
      DragTarget<({String parent, String id})>(
        key: ValueKey(id),
        onWillAcceptWithDetails: (d) =>
            d.data.parent == widget.parent && d.data.id != id,
        onAcceptWithDetails: (d) => _move(d.data.id, id),
        builder: (context, over, _) =>
            LongPressDraggable<({String parent, String id})>(
          data: (parent: widget.parent, id: id),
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
              color: const Color(0xFF178A7C),
              elevation: 6,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(_title(id),
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: child),
          child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                  color: over.isEmpty
                      ? Colors.transparent
                      : const Color(0xFF178A7C).withValues(alpha: 0.12)),
              child: child),
        ),
      );

  Future<void> _add() async {
    var text = '';
    var kind = 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('زیرشاخه‌ی «${widget.parent}»'),
          content: StatefulBuilder(
            builder: (ctx, setS) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  autofocus: true,
                  maxLength: 40,
                  decoration: const InputDecoration(
                      hintText: 'مثلاً اینستاگرام یا غذا پختن'),
                  onChanged: (x) => text = x,
                ),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (var i = 0; i < _kinds.length; i++)
                    ChoiceChip(
                      label: Text('${_kinds[i].mark} ${_kinds[i].label}'),
                      selected: kind == i,
                      onSelected: (_) => setS(() => kind = i),
                    ),
                ]),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('انصراف')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('افزودن')),
          ],
        ),
      ),
    );
    final name = text.replaceAll('›', ' ').trim();
    if (ok != true || !mounted || name.isEmpty) return;
    final id = '${widget.parent}$_sep${_kinds[kind].mark} $name';
    if (!_ids.contains(id)) await _save([..._ids, id]);
  }

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final id in _ids)
          _draggable(id, Padding(
            padding: const EdgeInsetsDirectional.only(start: 14, top: 8),
            child: KindCard(
              kind: kindOf(id),
              id: id,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: InkWell(
                        onTap: () => _rename(id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(_title(id),
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: pal.textMain)),
                        ),
                      ),
                    ),
                  ),
                  Text(_kinds[kindOf(id)].label,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: GoalColors.text(context, id) ??
                              kindText(context, kindOf(id)))),
                  PaletteButton(id),
                  IconButton(
                    tooltip: 'حذفِ زیرشاخه',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close, size: 15, color: pal.textDim),
                    onPressed: () =>
                        _save(_ids.where((x) => x != id).toList()),
                  ),
                ]),
                TaskTimer(task: id),
              ],
            ),
            ),
          )),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add, size: 16),
            label: const Text('زیرشاخه (کار / وقفه / اسکرول)',
                style: TextStyle(fontSize: 12)),
          ),
        ),
      ],
    );
  }
}

/// مجموعِ ساعتِ کارِ اصلیِ یک هدف، روبروی اسمِ هدف
class GoalTotal extends StatelessWidget {
  const GoalTotal({super.key, required this.tasks});
  final List<String> tasks;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: FloatingTimer.changes,
        builder: (context, _, __) {
          final mine = FloatingTimer.sessions.where(
              (s) => tasks.contains(parentOf(s.task)) && kindOf(s.task) == 0);
          if (mine.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsetsDirectional.only(start: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(fmtLength(_sum(mine)),
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: kindText(context, 0))),
              Text('مجموعِ کار',
                  style:
                      TextStyle(fontSize: 10, color: kindText(context, 0))),
            ]),
          );
        },
      );
}

/// با tasks: جمعِ امروزِ همان هدف به تفکیکِ سه دسته.
/// بدونِ tasks: خلاصه‌ی روزانه‌ی کل با ریزِ کارها و انتخابِ روز.
class DaySummary extends StatefulWidget {
  const DaySummary({super.key, this.tasks});
  final List<String>? tasks;

  @override
  State<DaySummary> createState() => _DaySummaryState();
}

class _DaySummaryState extends State<DaySummary> {
  Timer? _tick;
  int _back = 0; // چند روز قبل از امروز

  @override
  void initState() {
    super.initState();
    FloatingTimer.changes.addListener(_changed);
    FloatingTimer.refresh();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (FloatingTimer.running.isNotEmpty) _changed();
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tick?.cancel();
    FloatingTimer.changes.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    final detailed = widget.tasks == null;
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day - (detailed ? _back : 0));
    final key = TwoPathsLog.dayKey(day);
    final all = _allSessions();
    final list = all
        .where((s) =>
            TwoPathsLog.dayKey(s.from) == key &&
            (detailed || widget.tasks!.contains(parentOf(s.task))))
        .toList();
    final j = toJalaali(day.year, day.month, day.day);
    final date = '${faNum(j.jd)} ${kJalaliMonths[j.jm - 1]}';
    final bold = TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: totalText(context));
    final dim = TextStyle(fontSize: 12, color: pal.textDim);

    Widget line(String a, String b, TextStyle style,
            {double indent = 0, Color? dot}) =>
        Padding(
          padding: EdgeInsetsDirectional.only(
              start: indent, top: 2, bottom: 2),
          child: Row(children: [
            if (dot != null) ...[
              Icon(Icons.timer_outlined, size: 15, color: dot),
              const SizedBox(width: 4),
            ],
            Expanded(child: Text(a, style: style)),
            Text(b, style: style),
          ]),
        );

    final rows = <Widget>[];
    for (var k = 0; k < _kinds.length; k++) {
      final of = list.where((s) => kindOf(s.task) == k).toList();
      rows.add(line('${_kinds[k].mark} ${_kinds[k].label}',
          fmtLength(_sum(of)), bold.copyWith(color: kindText(context, k)),
          dot: kindText(context, k)));
      if (!detailed) continue;
      final names = <String, List<TimerSession>>{};
      for (final s in of) {
        (names[s.task] ??= []).add(s);
      }
      for (final e in names.entries) {
        final sub = e.key.contains(_sep);
        rows.add(line(
            sub ? '${_title(e.key)}  (${parentOf(e.key)})' : e.key,
            fmtLength(_sum(e.value)),
            dim,
            indent: 22));
      }
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        margin: const EdgeInsets.all(8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: totalBg(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: totalBorder(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (detailed)
              Row(children: [
                IconButton(
                  tooltip: 'روز قبل',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => _back++),
                ),
                Expanded(
                  child: Text(
                      'خلاصه‌ی روز — $date${_back == 0 ? ' (امروز)' : ''}',
                      textAlign: TextAlign.center,
                      style: bold),
                ),
                IconButton(
                  tooltip: 'روز بعد',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left),
                  onPressed:
                      _back == 0 ? null : () => setState(() => _back--),
                ),
              ])
            else
              Text('امروزِ این هدف — $date', style: bold),
            const SizedBox(height: 4),
            ...rows,
            const Divider(height: 12),
            line('مجموعِ روز', fmtLength(_sum(list)), bold),
            if (detailed)
              line('مجموعِ کلِ همه‌ی روزها', fmtLength(_sum(all)), dim),
          ],
        ),
      ),
    );
  }
}
