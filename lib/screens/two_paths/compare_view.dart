import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';
import '../../theme/web_palette.dart';
import 'comparison_table.dart';
import 'peers_card.dart';
import 'rename.dart';
import 'task_done.dart';
import 'two_paths_data.dart';

/// مرحله‌ی ۳: فاصله از رکود، درهای فرصت، استریک، هزینه‌ی فرصت و «خودِ عقب‌مانده».
class CompareView extends StatefulWidget {
  const CompareView(
      {super.key, required this.profile, required this.onProfile});
  final TwoPathsProfile profile;
  final Future<void> Function(TwoPathsProfile) onProfile;
  @override
  State<CompareView> createState() => _CompareViewState();
}

class _CompareViewState extends State<CompareView> {
  Map<String, dynamic>? _log;
  Sides? _sides;
  // هر کار روی کدام بُعدها اثر دارد (شماره‌ی بُعد)
  final _links = <String, Set<int>>{};
  static const _linksKey = 'two_paths_dims_v1';
  // تغییرهای کاربر روی بُعدها (جدا برای هر هدف) و روی درها
  static const _dimEditsKey = 'two_paths_progress_dims_v1';
  static const _doorsKey = 'two_paths_doors_v1';
  static const _goalTasksKey = 'two_paths_goal_tasks_v1';
  Map<String, dynamic> _dimEdits = {};
  Map<String, dynamic> _doorEdits = {};
  Map<String, int> _done = {}; // کارهای یک‌باره‌ی تمام‌شده

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final log = await TwoPathsLog.load();
    final sides = await loadSides(widget.profile, widget.profile.goal);
    final prefs = await AppPrefs.getInstance();
    try {
      final j = jsonDecode(prefs.getString(_linksKey) ?? '{}')
          as Map<String, dynamic>;
      for (final e in j.entries) {
        _links[e.key] = {for (final i in e.value as List) (i as num).toInt()};
      }
    } catch (_) {}
    Map<String, dynamic> read(String key) {
      try {
        return jsonDecode(prefs.getString(key) ?? '{}') as Map<String, dynamic>;
      } catch (_) {
        return <String, dynamic>{};
      }
    }

    _dimEdits = read(_dimEditsKey);
    _doorEdits = read(_doorsKey);
    _done = await TaskDone.load();
    if (!mounted) return;
    setState(() {
      _log = log;
      _sides = sides;
    });
  }

  Future<void> _toggleLink(String task, int dim) async {
    setState(() {
      final set = _links.putIfAbsent(task, () => <int>{});
      set.contains(dim) ? set.remove(dim) : set.add(dim);
    });
    await _saveLinks();
  }

  Future<void> _saveLinks() async {
    final prefs = await AppPrefs.getInstance();
    await prefs.setString(_linksKey,
        jsonEncode({for (final e in _links.entries) e.key: e.value.toList()}));
  }

  Future<void> _saveJson(String key, Object value) async {
    final prefs = await AppPrefs.getInstance();
    await prefs.setString(key, jsonEncode(value));
  }

  /// پنجره‌ی افزودن/ویرایش. null = انصراف، delete = حذف
  Future<({bool delete, String title, String desc})?> _form(
    String heading, {
    String title = '',
    String? desc,
    bool canDelete = false,
  }) async {
    var t = title;
    var d = desc ?? '';
    final result = await showDialog<({bool delete, String title, String desc})>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(heading),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              initialValue: t,
              autofocus: true,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'عنوان'),
              onChanged: (v) => t = v,
            ),
            if (desc != null)
              TextFormField(
                initialValue: d,
                minLines: 2,
                maxLines: 4,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'توضیح'),
                onChanged: (v) => d = v,
              ),
          ]),
        ),
        actions: [
          if (canDelete)
            TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, (delete: true, title: '', desc: '')),
                child: const Text('حذف')),
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          TextButton(
              onPressed: () => Navigator.pop(
                  ctx, (delete: false, title: t.trim(), desc: d.trim())),
              child: const Text('ذخیره')),
        ],
      ),
    );
    if (!mounted || result == null) return null;
    if (!result.delete) return result.title.isEmpty ? null : result;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('«$title» حذف شود؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('نه')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    return mounted && sure == true ? result : null;
  }

  Map<String, dynamic> get _goalDims {
    final g = _dimEdits[widget.profile.goal];
    return g is Map ? Map<String, dynamic>.from(g) : <String, dynamic>{};
  }

  /// بُعدهای صفحه‌ی پیشرفت: پنج بُعدِ پیش‌فرض + تغییرهای کاربر
  List<({int id, String title, String desc})> _dims(Sides sides) {
    final g = _goalDims;
    final edits = g['edits'] as Map? ?? {};
    final removed = g['removed'] as List? ?? [];
    final count = sides.dims.length < 5 ? sides.dims.length : 5;
    final ids = [
      for (var i = 0; i < count; i++) i,
      for (final a in g['added'] as List? ?? []) (a as num).toInt(),
    ];
    return [
      for (final i in ids)
        if (!removed.contains(i))
          (
            id: i,
            title: '${(edits['$i'] as Map?)?['t'] ?? (i < count ? sides.dims[i] : '')}'
                .replaceAll('کرامت و احترام', 'احترام'),
            desc: '${(edits['$i'] as Map?)?['d'] ?? (i < count ? sides.act[i] : '')}',
          ),
    ];
  }

  /// dim == null یعنی بُعدِ تازه
  Future<void> _editDim(({int id, String title, String desc})? dim) async {
    final res = await _form(dim == null ? 'بُعدِ تازه' : 'ویرایشِ بُعد',
        title: dim?.title ?? '',
        desc: dim?.desc ?? '',
        canDelete: dim != null);
    if (res == null) return;
    final g = _goalDims;
    final edits = Map<String, dynamic>.from(g['edits'] as Map? ?? {});
    final removed = [...g['removed'] as List? ?? []];
    final added = [...g['added'] as List? ?? []];
    var id = dim?.id;
    if (id == null) {
      // شماره‌ی تازه بینِ همه‌ی هدف‌ها یکتاست (اتصالِ کارها مشترک است)
      id = 5;
      for (final other in _dimEdits.values) {
        for (final a in (other as Map)['added'] as List? ?? []) {
          if ((a as num).toInt() >= id!) {
            id = a.toInt() + 1;
          }
        }
      }
      added.add(id);
    }
    if (res.delete) {
      removed.add(id);
    } else {
      edits['$id'] = {'t': res.title, 'd': res.desc};
    }
    setState(() => _dimEdits[widget.profile.goal] = {
          'edits': edits,
          'removed': removed,
          'added': added,
        });
    await _saveJson(_dimEditsKey, _dimEdits);
  }

  TwoPathsProfile _withNeeded(List<String> needed) {
    final p = widget.profile;
    return TwoPathsProfile(
      goals: p.goals,
      fears: p.fears,
      liked: p.liked,
      needed: needed,
      minutes: p.minutes,
      createdAt: p.createdAt,
    );
  }

  /// task == null یعنی کارِ تازه
  Future<void> _editTask(String? task) async {
    final needed = widget.profile.needed;
    final res = await _form(task == null ? 'کارِ تازه' : 'ویرایشِ کار',
        title: task ?? '', canDelete: task != null && needed.length > 1);
    if (res == null) return;
    if (res.delete) {
      _links.remove(task);
      await _saveLinks();
      if (_done.remove(task) != null) await TaskDone.save(_done);
      await widget.onProfile(
          _withNeeded(needed.where((t) => t != task).toList()));
      return;
    }
    final name = res.title;
    if (name == task) return;
    if (needed.contains(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('کاری با این نام هست')));
      return;
    }
    if (task == null) {
      await widget.onProfile(_withNeeded([...needed, name]));
      return;
    }
    await _renameTask(task, name);
    await widget
        .onProfile(_withNeeded([for (final t in needed) t == task ? name : t]));
  }

  /// سابقه‌ی تمرین و اتصال‌ها با نامِ تازه می‌مانند
  Future<void> _renameTask(String from, String to) async {
    await renameTimerData(from, to); // ساعت‌ها و زیرشاخه‌ها
    final log = await TwoPathsLog.load();
    for (final day in log.keys.toList()) {
      final minutes = TwoPathsLog.tasksOf(log[day])[from];
      if (minutes == null) continue;
      TwoPathsLog.setTask(log, day, from, null);
      TwoPathsLog.setTask(log, day, to, minutes);
    }
    await TwoPathsLog.save(log);
    final links = _links.remove(from);
    if (links != null) _links[to] = links;
    await _saveLinks();
    final at = _done.remove(from);
    if (at != null) {
      _done[to] = at;
      await TaskDone.save(_done);
    }

    final prefs = await AppPrefs.getInstance();
    try {
      final j = jsonDecode(prefs.getString(_goalTasksKey) ?? '{}')
          as Map<String, dynamic>;
      await _saveJson(_goalTasksKey, {
        for (final e in j.entries)
          e.key: [for (final t in e.value as List) t == from ? to : t],
      });
    } catch (_) {}
    if (await TwoPathsLog.timerTask() == from) {
      await TwoPathsLog.setTimerTask(to);
    }
    if (mounted) setState(() => _log = log);
  }

  /// درها: پیش‌فرض‌های هدف‌ها + تغییرهای کاربر
  List<({String? base, int added, String label})> _doors() {
    final removed = _doorEdits['removed'] as List? ?? [];
    final renamed = _doorEdits['renamed'] as Map? ?? {};
    final added = _doorEdits['added'] as List? ?? [];
    return [
      for (final d in {for (final g in widget.profile.goals) ...doorsFor(g)})
        if (!removed.contains(d))
          (base: d, added: -1, label: '${renamed[d] ?? d}'),
      for (var i = 0; i < added.length; i++)
        (base: null, added: i, label: '${added[i]}'),
    ];
  }

  /// door == null یعنی درِ تازه
  Future<void> _editDoor(({String? base, int added, String label})? door) async {
    final res = await _form(door == null ? 'درِ تازه' : 'ویرایشِ در',
        title: door?.label ?? '', canDelete: door != null);
    if (res == null) return;
    final removed = [..._doorEdits['removed'] as List? ?? []];
    final renamed =
        Map<String, dynamic>.from(_doorEdits['renamed'] as Map? ?? {});
    final added = [..._doorEdits['added'] as List? ?? []];
    if (door == null) {
      added.add(res.title);
    } else if (door.base != null) {
      if (res.delete) {
        removed.add(door.base);
      } else {
        renamed[door.base!] = res.title;
      }
    } else if (res.delete) {
      added.removeAt(door.added);
    } else {
      added[door.added] = res.title;
    }
    setState(() => _doorEdits = {
          'removed': removed,
          'renamed': renamed,
          'added': added,
        });
    await _saveJson(_doorsKey, _doorEdits);
  }

  /// at == null یعنی بازگشت به «در جریان»
  Future<void> _setDone(String task, DateTime? at) async {
    setState(() {
      if (at == null) {
        _done.remove(task);
      } else {
        _done[task] = at.millisecondsSinceEpoch;
      }
    });
    await TaskDone.save(_done);
  }

  static int _min(Object? v) =>
      v is Map ? (v['minutes'] as num? ?? 0).toInt() : 0;

  @override
  Widget build(BuildContext context) {
    final log = _log;
    final sides = _sides;
    if (log == null || sides == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final pal = WebPalette.of(context);
    const stay = Color(0xFF8A8F9E);
    const move = Color(0xFF178A7C);

    final p = widget.profile;
    final now = DateTime.now();
    // تقویمی (بدونِ خطای تغییرِ ساعت)
    final today = DateTime.utc(now.year, now.month, now.day);
    final c = DateTime.fromMillisecondsSinceEpoch(p.createdAt);
    final start = DateTime.utc(c.year, c.month, c.day);
    final day = (today.difference(start).inDays + 1).clamp(1, 180).toInt();
    DateTime ago(int n) => today.subtract(Duration(days: n));
    bool did(DateTime d) => log.containsKey(TwoPathsLog.dayKey(d));

    final total = log.values.fold<int>(0, (s, v) => s + _min(v));
    final goalMin = p.minutes * 180;
    final progress = (total / goalMin).clamp(0.0, 1.0).toDouble();
    final doneToday = did(today);
    final todayMin = _min(log[TwoPathsLog.dayKey(today)]);

    var streak = 0;
    for (var i = doneToday ? 0 : 1; did(ago(i)); i++) {
      streak++;
    }
    // امروز هنوز تمام نشده؛ جزو روزهای ازدست‌رفته نیست
    var missed = 0;
    for (var i = 1; i < day; i++) {
      if (!did(ago(i))) missed++;
    }
    final projected = (total / day * 180).round();

    // ۲۹ نقطه: پیشرفتِ تجمعی در ۴ هفته‌ی گذشته
    final series = <double>[
      for (var n = 28; n >= 0; n--)
        (log.entries
                    .where((e) =>
                        e.key.compareTo(TwoPathsLog.dayKey(ago(n))) <= 0)
                    .fold<int>(0, (s, e) => s + _min(e.value)) /
                goalMin)
            .clamp(0.0, 1.0)
            .toDouble(),
    ];
    final weekGain = series.last - series[series.length - 8];

    // درصدِ هر بُعد: دقیقه‌ی کارهای وصل‌شده از تعهدِ ۱۸۰ روزه‌شان
    final dims = _dims(sides);
    double? dimValue(int i) {
      final tasks =
          p.needed.where((t) => _links[t]?.contains(i) ?? false).toList();
      if (tasks.isEmpty) return null;
      var sum = 0;
      for (final v in log.values) {
        final done = TwoPathsLog.tasksOf(v);
        for (final t in tasks) {
          sum += done[t] ?? 0;
        }
      }
      return (sum / (goalMin * tasks.length)).clamp(0.0, 1.0).toDouble();
    }

    String pct(double v) {
      final x = v * 100;
      return '${faNum(x >= 10 || x == 0 ? x.round() : double.parse(x.toStringAsFixed(1)))}٪';
    }

    final title = TextStyle(
        fontWeight: FontWeight.w800, fontSize: 15, color: pal.textMain);
    final body = TextStyle(height: 1.7, color: pal.textMain);
    final dim = TextStyle(fontSize: 12, height: 1.6, color: pal.textDim);

    Widget card(List<Widget> children, {Color? border}) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: pal.panelBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border ?? pal.panelBorder, width: 1.4),
          ),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        );

    Widget addButton(String label, VoidCallback onTap) => TextButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.add),
          label: Text(label),
        );

    Widget bar(String label, double value, Color color, String end,
            VoidCallback onEdit) =>
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Expanded(child: Text(label, style: body)),
                    Text(end, style: dim),
                  ]),
                ),
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: value,
                minHeight: 10,
                color: color,
                backgroundColor: stay.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(8),
              ),
            ],
          ),
        );

    final doors = _doors();
    // تازه‌ترین اول
    final finished = [
      for (final t in p.needed)
        if (_done.containsKey(t)) t,
    ]..sort((a, b) => _done[b]!.compareTo(_done[a]!));
    int finishedIn(int dim) =>
        finished.where((t) => _links[t]?.contains(dim) ?? false).length;
    String dimsOf(String task) {
      final names = [
        for (final d in dims)
          if (_links[task]?.contains(d.id) ?? false) d.title,
      ];
      return names.isEmpty ? 'بُعدی وصل نیست' : 'بُعد: ${names.join('، ')}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('گزارش پیشرفت و فاصله از رکود',
            style: title.copyWith(fontSize: 18)),
        Text('روندِ حرکت به سمتِ آینده‌ی دلخواه', style: dim),
        const SizedBox(height: 10),
        card([
          Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('فاصله از مسیرِ رکود: ${pct(progress)}',
                      style: title.copyWith(fontSize: 19)),
                  Text('تغییرِ این هفته: ${pct(weekGain)} به سمتِ اقدام',
                      style: body.copyWith(color: move)),
                  Text('${faNum(streak)} روز پایبندیِ مداوم', style: dim),
                ],
              ),
            ),
            SizedBox(
              width: 64,
              height: 64,
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 8,
                color: move,
                backgroundColor: stay.withValues(alpha: 0.2),
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('مسیر اقدام', style: dim.copyWith(color: move)),
              Text('امروز: ${pct(progress)}', style: dim),
            ],
          ),
          SizedBox(
            height: 130,
            child: CustomPaint(painter: _Chart(series)),
          ),
          Row(
            textDirection: TextDirection.ltr,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var w = 1; w <= 4; w++)
                Text('هفته ${faNum(w)}', style: dim),
            ],
          ),
          Text('مسیر رکود (بدونِ اقدام)',
              textAlign: TextAlign.center,
              style: dim.copyWith(color: _Chart.stayColor)),
        ]),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('پیشرفت به تفکیکِ ابعادِ زندگی', style: title),
        ),
        card([
          for (final d in dims) ...[
            bar(
                d.title,
                dimValue(d.id) ?? 0,
                move,
                dimValue(d.id) == null ? 'کاری وصل نیست' : pct(dimValue(d.id)!),
                () => _editDim(d)),
            Text(d.desc, style: dim),
            if (finishedIn(d.id) > 0)
              Text('✅ ${faNum(finishedIn(d.id))} نقطه عطف انجام شده',
                  style: dim.copyWith(
                      color: move, fontWeight: FontWeight.w800)),
          ],
          addButton('افزودنِ بُعد', () => _editDim(null)),
        ]),
        card([
          Text('هر کار روی کدام بُعد اثر دارد؟', style: title),
          Text('درصدِ هر بُعد از دقیقه‌های کارهای وصل‌شده حساب می‌شود.',
              style: dim),
          for (final t in p.needed) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _editTask(t),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(t,
                    style: body.copyWith(fontWeight: FontWeight.w700)),
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final d in dims)
                  FilterChip(
                    label:
                        Text(d.title, style: const TextStyle(fontSize: 12)),
                    selected: _links[t]?.contains(d.id) ?? false,
                    onSelected: (_) => _toggleLink(t, d.id),
                  ),
              ],
            ),
          ],
          addButton('افزودنِ کار', () => _editTask(null)),
        ]),
        card([
          Text('📈 تحلیل', style: title),
          Text(
              total == 0
                  ? 'هنوز قدمی ثبت نشده؛ با اولین تمرین، خطِ اقدام از رکود جدا می‌شود.'
                  : '${faNum(day)} روز از شروع گذشته و ${faNum(total)} دقیقه ثبت کرده‌ای. '
                      '${doneToday ? 'قدمِ امروز برداشته شد.' : 'تمرینِ امروز این حرکت را ادامه می‌دهد.'}',
              style: body),
        ], border: move),
        card([
          Text('درهای فرصت', style: title),
          // درها به ترتیب باز می‌شوند
          for (var i = 0; i < doors.length; i++)
            () {
              final open = (progress * doors.length - i).clamp(0.0, 1.0).toDouble();
              return bar('${open >= 1 ? '🔓' : '🔒'} ${doors[i].label}', open,
                  move, pct(open), () => _editDoor(doors[i]));
            }(),
          addButton('افزودنِ در', () => _editDoor(null)),
          const SizedBox(height: 8),
          Text('درها نمادین‌اند و با دقیقه‌های تمرینِ خودت پر می‌شوند.',
              style: dim),
        ]),
        card([
          Text('استریک و هزینه‌ی فرصت', style: title),
          Text('🔥 ${faNum(streak)} روزِ پشتِ سر هم', style: body),
          Text(
              '${faNum(missed)} روزِ گذشته بدونِ قدم (${faNum(missed * p.minutes)} دقیقه). ${faNum(180 - day + 1)} روز هنوز پیشِ روست.',
              style: body),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 6; i >= 0; i--)
                Icon(
                  did(ago(i))
                      ? Icons.check_circle
                      : Icons.circle_outlined,
                  color: did(ago(i)) ? move : stay,
                  // روزهای قبل از شروع کم‌رنگ‌اند
                  size: ago(i).isBefore(start) ? 12 : 24,
                ),
            ],
          ),
          Text('۷ روزِ اخیر (آخری: امروز)', style: dim),
        ]),
        if (finished.isNotEmpty)
          card([
            Text('🏁 نقاط عطف انجام‌شده (${faNum(finished.length)})',
                style: title),
            for (final t in finished)
              DoneTaskRow(
                key: ValueKey('milestone-$t'),
                title: t,
                doneAt: _done[t]!,
                days: log.values
                    .where((v) => TwoPathsLog.tasksOf(v).containsKey(t))
                    .length,
                note: dimsOf(t),
                onReopen: () => _setDone(t, null),
                onEditDate: () async {
                  final d = await pickDoneDate(context);
                  if (d != null && mounted) await _setDone(t, d);
                },
              ),
          ], border: move),
        const PeersCard(),
        card([
          Text('تو و «خودِ عقب‌مانده»، پایانِ ۶ ماه', style: title),
          Text('نسخه‌ای که کاری نکرد: ${faNum(0)} دقیقه.', style: body),
          Text(
              'تو با همین ریتم: حدود ${faNum(projected)} دقیقه (${faNum((projected / 60).round())} ساعت).',
              style: body),
          Text('برآورد از میانگینِ روزهایی که تا حالا گذشته.', style: dim),
        ]),
      ],
    );
  }
}

/// خطِ اقدام (تجمعی) در برابرِ خطِ رکود؛ زمان از چپ به راست
class _Chart extends CustomPainter {
  const _Chart(this.values);
  final List<double> values;

  static const moveColor = Color(0xFF178A7C);
  static const stayColor = Color(0xFFC0533F);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0x22808080)
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = size.height * i / 4 + 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    // مقیاس با بیشترین مقدار، تا پیشرفتِ کم هم دیده شود
    final top = values.last > 0 ? values.last : 1.0;
    final base = size.height - 6;
    final line = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = base - (values[i] / top) * (size.height - 16);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final area = Path.from(line)
      ..lineTo(size.width, base)
      ..lineTo(0, base)
      ..close();
    canvas.drawPath(area, Paint()..color = moveColor.withValues(alpha: 0.15));
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = moveColor;
    canvas.drawPath(line, stroke);
    canvas.drawLine(Offset(0, base), Offset(size.width, base),
        stroke..color = stayColor);
    canvas.drawCircle(
        Offset(size.width, base - (values.last / top) * (size.height - 16)),
        4,
        Paint()..color = moveColor);
  }

  @override
  bool shouldRepaint(_Chart old) => true;
}
