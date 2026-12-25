import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';
import '../../theme/web_palette.dart';
import 'two_paths_data.dart';

/// جدولِ مقایسه‌ی هر هدف: «اگر اقدام کنم» در برابرِ «اگر اقدام نکنم».
class TableRowData {
  TableRowData(this.id, this.title, this.act, this.no, this.task);
  final String id, title;
  String act, no, task; // task = کاری که این ردیف را جلو می‌برد
}

const _key = 'two_paths_table_v1'; // فقط متن‌های ویرایش‌شده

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

List<TableRowData> _defaults(TwoPathsProfile p) {
  final a = _act[p.goal] ??
      [
        'آزادیِ بیشتر در مسیرِ «${p.goal}»',
        'احساسِ توانمندی و دیده‌شدن',
        'فرصت‌های مالیِ تازه',
        'آینده‌ای که خودت ساخته‌ای',
        'مهارتِ لازم برای «${p.goal}»',
      ];
  bool has(String f) => p.fears.contains(f);
  final liked = p.liked.isEmpty ? 'کارهای راحت' : p.liked.first;
  final base = [
    ('freedom', 'آزادی و محلِ زندگی', a[0],
        has('ماندن در همین وضعیت') ? 'ماندن در همین وضعیت' : 'همین محیط و همین محدودیت‌ها'),
    ('dignity', 'کرامت و احترام', a[1],
        has('تحقیر') ? 'ادامه‌ی همان تحقیرها' : 'دیده‌نشدنِ توانایی‌هایت'),
    ('money', 'استقلالِ مالی', a[2], [
      has('بی‌پولی') ? 'بی‌پولی و فشارِ مالی' : 'همین وضعِ مالی',
      if (has('وابستگی')) 'ادامه‌ی وابستگی',
    ].join('، ')),
    ('future', 'آینده و خانواده', a[3], 'از دست رفتنِ فرصت‌ها با گذشتِ زمان'),
    ('skill', 'کار و مهارت', a[4],
        'ماندن در «$liked» و عقب انداختنِ «${p.needed.join('، ')}»'),
  ];
  // ترس‌هایی که کاربر خودش نوشته، با همان کلمات یک ردیف می‌شوند
  final own = [
    for (final f in p.fears)
      if (!kFearOptions.contains(f))
        ('fear:$f', 'ترسِ تو', 'قدم برداشتن برای دور شدن از آن', f)
  ];
  final all = [...base, ...own];
  return [
    for (var i = 0; i < all.length; i++)
      TableRowData(all[i].$1, all[i].$2, all[i].$3, all[i].$4,
          p.needed[i % p.needed.length])
  ];
}

Future<Map<String, dynamic>> _stored() async {
  final s = await AppPrefs.getInstance();
  try {
    return jsonDecode(s.getString(_key) ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return <String, dynamic>{};
  }
}

Future<List<TableRowData>> loadRows(TwoPathsProfile p) async {
  final edits = (await _stored())[p.goal];
  final rows = _defaults(p);
  if (edits is Map) {
    for (final r in rows) {
      final e = edits[r.id];
      if (e is! Map) continue;
      r.act = e['act'] as String? ?? r.act;
      r.no = e['no'] as String? ?? r.no;
      if (p.needed.contains(e['task'])) r.task = e['task'] as String;
    }
  }
  return rows;
}

Future<void> _saveEdit(String goal, String id, Map<String, String>? v) async {
  final all = await _stored();
  final g = Map<String, dynamic>.from(all[goal] as Map? ?? {});
  if (v == null) {
    g.remove(id);
  } else {
    g[id] = v;
  }
  all[goal] = g;
  final s = await AppPrefs.getInstance();
  await s.setString(_key, jsonEncode(all));
}

/// جمله‌ی روزانه: هر روز یک ردیف از جدول، وصل به کارِ امروز
class FocusLine extends StatelessWidget {
  const FocusLine({super.key, required this.profile, required this.task});
  final TwoPathsProfile profile;
  final String task;

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    return FutureBuilder<List<TableRowData>>(
      future: loadRows(profile),
      builder: (context, snap) {
        final all = snap.data;
        if (all == null) return const SizedBox.shrink();
        final linked = all.where((r) => r.task == task).toList();
        final list = linked.isEmpty ? all : linked;
        final r = list[DateTime.now().day % list.length];
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: pal.panelBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: pal.accent, width: 1.4),
          ),
          child: Text(
              'امروز ${faNum(profile.minutes)} دقیقه «$task»، روی ردیفِ «${r.title}»:\nیک قدم به سوی «${r.act}» و دورتر از «${r.no}».',
              style: TextStyle(height: 1.8, color: pal.textMain)),
        );
      },
    );
  }
}

class ComparisonTable extends StatefulWidget {
  const ComparisonTable({super.key, required this.profile});
  final TwoPathsProfile profile;
  @override
  State<ComparisonTable> createState() => _ComparisonTableState();
}

class _ComparisonTableState extends State<ComparisonTable> {
  List<TableRowData>? _rows;
  Map<String, dynamic> _log = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await loadRows(widget.profile);
    final log = await TwoPathsLog.load();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _log = log;
    });
  }

  double _progress(String task) {
    var m = 0;
    for (final v in _log.values) {
      if (v is Map && v['task'] == task) {
        m += (v['minutes'] as num? ?? 0).toInt();
      }
    }
    return (m / (widget.profile.minutes * 180)).clamp(0.0, 1.0).toDouble();
  }

  Future<void> _edit(TableRowData r) async {
    var act = r.act, no = r.no, task = r.task;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(r.title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: act,
                  maxLines: null,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'اگر اقدام کنم'),
                  onChanged: (v) => act = v,
                ),
                TextFormField(
                  initialValue: no,
                  maxLines: null,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'اگر اقدام نکنم'),
                  onChanged: (v) => no = v,
                ),
                const Text('کدام کار این ردیف را جلو می‌برد؟'),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final t in widget.profile.needed)
                      ChoiceChip(
                        label: Text(t),
                        selected: t == task,
                        onSelected: (_) => set(() => task = t),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'reset'),
                child: const Text('متنِ پیشنهادی')),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('انصراف')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, 'save'),
                child: const Text('ذخیره')),
          ],
        ),
      ),
    );
    if (result == null) return;
    await _saveEdit(
        widget.profile.goal,
        r.id,
        result == 'reset'
            ? null
            : {
                'act': act.trim().isEmpty ? r.act : act.trim(),
                'no': no.trim().isEmpty ? r.no : no.trim(),
                'task': task,
              });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final pal = WebPalette.of(context);
    const move = Color(0xFF178A7C);
    const stay = Color(0xFF7A5C45);

    Widget cell(String text, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.withValues(alpha: 0.6)),
            ),
            child: Text(text,
                style: TextStyle(height: 1.6, color: pal.textMain)),
          ),
        );
    Widget head(String text, Color c) => Expanded(
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w900, color: c)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
              color: pal.panelBg, borderRadius: BorderRadius.circular(12)),
          child: Column(
            children: [
              Text('هدف: ${widget.profile.goal} (۶ تا ۱۲ ماه بعد)',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: pal.textMain)),
              const SizedBox(height: 8),
              Row(children: [
                head('اگر اقدام کنم', move),
                const SizedBox(width: 8),
                head('اگر اقدام نکنم', stay),
              ]),
            ],
          ),
        ),
        for (final r in rows)
          Card(
            color: pal.panelBg,
            margin: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: () => _edit(r),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text('${r.title} · کار: ${r.task}',
                              style: TextStyle(
                                  fontSize: 12, color: pal.textDim))),
                      Icon(Icons.edit_outlined, size: 16, color: pal.textDim),
                    ]),
                    const SizedBox(height: 6),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          cell(r.act, move),
                          const SizedBox(width: 8),
                          cell(r.no, stay),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _progress(r.task),
                      minHeight: 7,
                      color: move,
                      backgroundColor: stay.withValues(alpha: 0.35),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
