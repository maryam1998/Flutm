import 'dart:convert';

import 'package:flutter/material.dart';

import '../../models/jalali.dart';
import '../../services/app_prefs.dart';
import '../../theme/web_palette.dart';
import 'peers_service.dart';
import 'two_paths_data.dart';

/// جدولِ هدف (دو ستون) + کارهای شاخه‌ای، هر کدام با تقویمِ خودش.
const _key = 'two_paths_table_v2'; // فقط فهرست‌های ویرایش‌شده

typedef Sides = ({List<String> act, List<String> no});

/// متنِ «اگر اقدام کنم» برای هر هدف: [آزادی، کرامت، مالی، آینده، مهارت]
const Map<String, List<String>> _act = {
  'مهاجرت': [
    'امکانِ رفتن و استقلال از محیطِ فعلی',
    'دیده‌شدن به‌عنوانِ یک حرفه‌ای',
    'درآمدِ ارزی و وابستگیِ کمتر',
    'ساختنِ زندگیِ مستقل، پیش از دیر شدن',
    'نمونه‌کار و مصاحبه‌ی بین‌المللی',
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

Sides _defaults(TwoPathsProfile p) {
  final act = _act[p.goal] ??
      [
        'آزادیِ بیشتر در مسیرِ «${p.goal}»',
        'احساسِ توانمندی و دیده‌شدن',
        'فرصت‌های مالیِ تازه',
        'آینده‌ای که خودت ساخته‌ای',
      ];
  bool has(String f) => p.fears.contains(f);
  final no = [
    has('ماندن در همین وضعیت')
        ? 'ماندن در همین وضعیت'
        : 'همین محیط و همین محدودیت‌ها',
    if (has('تحقیر')) 'ادامه‌ی همان تحقیرها',
    if (has('بی‌پولی')) 'بی‌پولی و فشارِ مالی',
    if (has('وابستگی')) 'ادامه‌ی وابستگی',
    // ترس‌های دست‌نویس با همان کلماتِ کاربر
    for (final f in p.fears)
      if (!kFearOptions.contains(f)) f,
    'از دست رفتنِ فرصت‌ها با گذشتِ زمان',
  ];
  return (act: act, no: no);
}

Future<Map<String, dynamic>> _stored() async {
  final s = await AppPrefs.getInstance();
  try {
    return jsonDecode(s.getString(_key) ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return <String, dynamic>{};
  }
}

Future<Sides> loadSides(TwoPathsProfile p) async {
  final e = (await _stored())[p.goal];
  final d = _defaults(p);
  List<String> pick(String k, List<String> def) => e is Map && e[k] is List
      ? (e[k] as List).map((x) => x.toString()).toList()
      : def;
  return (act: pick('act', d.act), no: pick('no', d.no));
}

/// lines == null یعنی برگشت به متنِ پیشنهادی
Future<void> _saveSide(String goal, String side, List<String>? lines) async {
  final all = await _stored();
  final g = Map<String, dynamic>.from(all[goal] as Map? ?? {});
  if (lines == null || lines.isEmpty) {
    g.remove(side);
  } else {
    g[side] = lines;
  }
  all[goal] = g;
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
    return FutureBuilder<Sides>(
      future: loadSides(profile),
      builder: (context, snap) {
        final s = snap.data;
        if (s == null) return const SizedBox.shrink();
        final d = DateTime.now().day;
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

class ComparisonTable extends StatefulWidget {
  const ComparisonTable(
      {super.key, required this.profile, required this.onProfile});
  final TwoPathsProfile profile;
  final Future<void> Function(TwoPathsProfile) onProfile;
  @override
  State<ComparisonTable> createState() => _ComparisonTableState();
}

class _ComparisonTableState extends State<ComparisonTable> {
  Sides? _sides;
  Map<String, dynamic> _log = {};
  final _open = <String>{}; // تقویم‌های باز

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ComparisonTable old) {
    super.didUpdateWidget(old);
    if (old.profile != widget.profile) _load();
  }

  Future<void> _load() async {
    final sides = await loadSides(widget.profile);
    final log = await TwoPathsLog.load();
    if (!mounted) return;
    setState(() {
      _sides = sides;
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

  Future<void> _editSide(String side, String title, List<String> lines) async {
    var text = lines.join('\n');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: text,
          minLines: 4,
          maxLines: 8,
          maxLength: 600,
          decoration: const InputDecoration(helperText: 'هر مورد در یک خط'),
          onChanged: (v) => text = v,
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
    await _saveSide(
        widget.profile.goal,
        side,
        result == 'reset'
            ? null
            : text
                .split('\n')
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList());
    await _load();
  }

  Future<void> _setTasks(List<String> tasks) {
    final p = widget.profile;
    return widget.onProfile(TwoPathsProfile(
      goal: p.goal,
      fears: p.fears,
      liked: p.liked,
      needed: tasks,
      minutes: p.minutes,
      createdAt: p.createdAt,
    ));
  }

  Future<void> _addTask() async {
    var text = '';
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('کارِ تازه'),
        content: TextField(
          autofocus: true,
          maxLength: 40,
          onChanged: (x) => text = x,
          onSubmitted: (x) => Navigator.pop(ctx, x),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, text),
              child: const Text('افزودن')),
        ],
      ),
    );
    final t = v?.trim() ?? '';
    if (t.isEmpty || widget.profile.needed.contains(t)) return;
    await _setTasks([...widget.profile.needed, t]);
  }

  Widget _column(WebPalette pal, String side, String title, Color color,
          List<String> lines) =>
      Expanded(
        child: InkWell(
          onTap: () => _editSide(side, title, lines),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                color: color,
                child: Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w900)),
              ),
              for (final l in lines)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(
                            color: color.withValues(alpha: 0.3))),
                  ),
                  child: Text(l,
                      style: TextStyle(
                          fontSize: 13, height: 1.6, color: pal.textMain)),
                ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(Icons.edit_outlined, size: 16, color: color),
              ),
            ],
          ),
        ),
      );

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
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? _move : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                  width: d == today ? 2 : 1,
                  color: d == today
                      ? pal.accent
                      : pal.textDim.withValues(alpha: active ? 0.6 : 0.2)),
            ),
            child: done
                ? const Icon(Icons.check, size: 20, color: Colors.white)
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

  Widget _taskCard(WebPalette pal, String task) {
    final now = DateTime.now();
    // هفته از شنبه
    final sat = now.day - (now.weekday + 1) % 7;
    final open = _open.contains(task);
    final count = _log.values
        .where((v) => TwoPathsLog.tasksOf(v).containsKey(task))
        .length;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: pal.panelBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.panelBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(task,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: pal.textMain)),
            ),
            Text('${faNum(count)} روز',
                style: TextStyle(fontSize: 12, color: pal.textDim)),
            if (widget.profile.needed.length > 1)
              IconButton(
                tooltip: 'حذفِ کار',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 16, color: pal.textDim),
                onPressed: () => _setTasks(
                    widget.profile.needed.where((t) => t != task).toList()),
              ),
          ]),
          for (var w = open ? 4 : 0; w >= 0; w--)
            Row(children: [
              for (var i = 0; i < 7; i++)
                _dayBox(pal, task,
                    DateTime(now.year, now.month, sat - w * 7 + i)),
            ]),
          TextButton.icon(
            onPressed: () => setState(
                () => open ? _open.remove(task) : _open.add(task)),
            icon: const Icon(Icons.calendar_month, size: 16),
            label: Text(open
                ? 'بستنِ تقویم'
                : 'تقویم · ${kJalaliMonths[toJalaali(now.year, now.month, now.day).jm - 1]}'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sides = _sides;
    if (sides == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final pal = WebPalette.of(context);
    final tasks = widget.profile.needed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('هدف: ${widget.profile.goal}',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: pal.textMain)),
        const SizedBox(height: 10),
        Material(
          color: pal.panelBg,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: pal.panelBorder)),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _column(pal, 'act', 'اگر اقدام کنم', _move, sides.act),
                Container(width: 2, color: pal.textDim),
                _column(pal, 'no', 'اگر اقدام نکنم', _stay, sides.no),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
                color: _move, borderRadius: BorderRadius.circular(20)),
            child: const Text('کارهایی که باید انجام بدهی',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ),
        for (var i = 0; i < tasks.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                    width: 26,
                    child: CustomPaint(
                        painter: _Branch(i == tasks.length - 1))),
                Expanded(child: _taskCard(pal, tasks[i])),
              ],
            ),
          ),
        TextButton.icon(
          onPressed: _addTask,
          icon: const Icon(Icons.add),
          label: const Text('افزودنِ کار'),
        ),
      ],
    );
  }
}

/// خطِ شاخه از «کارها» به هر کار (سمتِ راست)
class _Branch extends CustomPainter {
  const _Branch(this.last);
  final bool last;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _move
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
  bool shouldRepaint(_Branch old) => old.last != last;
}
