import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/background_store.dart';
import '../../theme/web_palette.dart';
import '../settings_sheet.dart';
import 'compare_view.dart';
import 'today_view.dart';
import 'two_paths_data.dart';

/// طرحِ «دو مسیر» — مرحله‌ی ۱: تنظیم اولیه و صفحه‌ی دو آینده.
class TwoPathsScreen extends StatefulWidget {
  const TwoPathsScreen({super.key});
  @override
  State<TwoPathsScreen> createState() => _TwoPathsScreenState();
}

class _TwoPathsScreenState extends State<TwoPathsScreen> {
  TwoPathsProfile? _profile;
  bool _loading = true;
  bool _editing = false;
  int _view = 0; // ۰ امروز، ۱ مقایسه، ۲ دو آینده

  String _goal = '';
  final _fears = <String>{};
  final _liked = <String>{};
  final _needed = <String>{};
  int _minutes = 7;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await TwoPathsProfile.load();
    if (!mounted) return;
    setState(() {
      _profile = p;
      _loading = false;
    });
  }

  void _edit() {
    final p = _profile!;
    setState(() {
      _goal = p.goal;
      _fears
        ..clear()
        ..addAll(p.fears);
      _liked
        ..clear()
        ..addAll(p.liked);
      _needed
        ..clear()
        ..addAll(p.needed);
      _minutes = p.minutes;
      _editing = true;
    });
  }

  bool get _ready =>
      _goal.isNotEmpty && _fears.isNotEmpty && _needed.isNotEmpty;

  Future<void> _save() async {
    final p = TwoPathsProfile(
      goal: _goal,
      fears: _fears.toList(),
      liked: _liked.toList(),
      needed: _needed.toList(),
      minutes: _minutes,
      createdAt: _profile?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );
    await p.save();
    if (!mounted) return;
    setState(() {
      _profile = p;
      _editing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    final hasBg = context.watch<BackgroundStore>().overridesBackdrop;
    final form = _profile == null || _editing;
    return ColoredBox(
      color: hasBg ? Colors.transparent : pal.bg2,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(form
              ? 'تنظیم اولیه'
              : const ['امروز', 'مقایسه', 'دو آینده'][_view]),
          actions: [
            IconButton(
              tooltip: 'تنظیمات',
              icon: const Icon(Icons.settings),
              onPressed: () => showSettingsSheet(context),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                children: form
                    ? _formItems(pal)
                    : [
                        Center(
                          child: SegmentedButton<int>(
                            segments: const [
                              ButtonSegment(value: 0, label: Text('امروز')),
                              ButtonSegment(value: 1, label: Text('مقایسه')),
                              ButtonSegment(value: 2, label: Text('دو آینده')),
                            ],
                            showSelectedIcon: false,
                            selected: {_view},
                            onSelectionChanged: (v) =>
                                setState(() => _view = v.first),
                          ),
                        ),
                        const SizedBox(height: 12),
                        // هر دو زنده می‌مانند تا تایمر با عوض‌کردنِ بخش قطع نشود
                        Offstage(
                          offstage: _view != 0,
                          child: TodayView(
                              key: const ValueKey('today'),
                              profile: _profile!),
                        ),
                        if (_view == 1) CompareView(profile: _profile!),
                        if (_view == 2) ..._futureItems(pal),
                      ],
              ),
      ),
    );
  }

  Widget _card(WebPalette pal, String title, List<Widget> children,
      {Color? border}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pal.panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border ?? pal.panelBorder, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: pal.textMain)),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Future<String?> _askCustom() {
    var text = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('گزینه‌ی خودت'),
        content: TextField(
          autofocus: true,
          maxLength: 40,
          onChanged: (v) => text = v,
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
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

  Widget _question(WebPalette pal, String title, List<String> options,
      Set<String> selected, void Function(String) onToggle) {
    final all = <String>{...options, ...selected};
    return _card(pal, title, [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final o in all)
            FilterChip(
              label: Text(o),
              selected: selected.contains(o),
              onSelected: (_) => setState(() => onToggle(o)),
            ),
          ActionChip(
            avatar: const Icon(Icons.add, size: 16),
            label: const Text('خودم می‌نویسم'),
            onPressed: () async {
              final v = await _askCustom();
              if (v == null || v.isEmpty || !mounted) return;
              setState(() {
                if (!selected.contains(v)) onToggle(v);
              });
            },
          ),
        ],
      ),
    ]);
  }

  void Function(String) _multi(Set<String> s) =>
      (o) => s.contains(o) ? s.remove(o) : s.add(o);

  List<Widget> _formItems(WebPalette pal) => [
        _question(pal, '۱. هدف بزرگت چیست؟', kGoalOptions,
            {if (_goal.isNotEmpty) _goal}, (o) => _goal = o),
        _question(pal, '۲. از چه وضعیتی می‌ترسی؟', kFearOptions, _fears,
            _multi(_fears)),
        _question(pal, '۳. چه کارهایی را دوست داری؟', kLikedOptions, _liked,
            _multi(_liked)),
        _question(pal, '۴. چه کاری لازم است ولی دوستش نداری؟', kNeededOptions,
            _needed, _multi(_needed)),
        _card(pal, '۵. روزی چند دقیقه؟', [
          Wrap(
            spacing: 8,
            children: [
              for (final m in const [5, 7, 10])
                ChoiceChip(
                  label: Text('${faNum(m)} دقیقه'),
                  selected: _minutes == m,
                  onSelected: (_) => setState(() => _minutes = m),
                ),
            ],
          ),
        ]),
        FilledButton(
          onPressed: _ready ? _save : null,
          child: const Text('دو آینده‌ام را بساز'),
        ),
        if (!_ready)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('سؤال‌های ۱، ۲ و ۴ را جواب بده.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: pal.textDim)),
          ),
        if (_editing)
          TextButton(
              onPressed: () => setState(() => _editing = false),
              child: const Text('انصراف')),
      ];

  List<Widget> _futureItems(WebPalette pal) {
    final p = _profile!;
    final task = p.needed.join('، ');
    final hours = faNum((p.minutes * 180 / 60).round());
    final doors = doorsFor(p.goal);
    Widget line(IconData icon, Color color, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(text,
                      style: TextStyle(height: 1.6, color: pal.textMain))),
            ],
          ),
        );
    const stay = Color(0xFF8A8F9E);
    const move = Color(0xFF178A7C);
    return [
      _card(
          pal,
          'مسیر رکود — ۶ ماه بعد',
          [
            line(Icons.pause_circle_outline, stay,
                '«$task» همان‌جایی است که امروز هست.'),
            line(Icons.warning_amber_rounded, stay,
                'نزدیک‌تر به: ${p.fears.join('، ')}'),
            for (final d in doors) line(Icons.lock_outline, stay, '$d بسته'),
          ],
          border: stay),
      _card(
          pal,
          'مسیر حرکت — ۶ ماه بعد',
          [
            line(Icons.timer_outlined, move,
                'روزی ${faNum(p.minutes)} دقیقه یعنی حدود $hours ساعت تمرینِ «$task».'),
            line(Icons.flag_outlined, move, 'یک قدمِ واقعی به سوی «${p.goal}».'),
            for (final d in doors)
              line(Icons.meeting_room_outlined, move, '$d در حالِ باز شدن'),
          ],
          border: move),
      OutlinedButton.icon(
        onPressed: _edit,
        icon: const Icon(Icons.edit_outlined, size: 18),
        label: const Text('ویرایش پاسخ‌ها'),
      ),
    ];
  }
}
