import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/background_store.dart';
import '../../theme/web_palette.dart';
import '../settings_sheet.dart';
import 'compare_view.dart';
import 'comparison_table.dart';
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
  int _view = 2; // ۰ امروز، ۱ مقایسه، ۲ جدول مقایسه

  final _goals = <String>{};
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
      _goals
        ..clear()
        ..addAll(p.goals);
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
      _goals.isNotEmpty && _fears.isNotEmpty && _needed.isNotEmpty;

  Future<void> _save() async {
    final p = TwoPathsProfile(
      goals: _goals.toList(),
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
      _view = 2; // بعد از پاسخ‌ها، جدول
    });
  }

  Future<void> _setProfile(TwoPathsProfile p) async {
    await p.save();
    if (mounted) setState(() => _profile = p);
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
              ? 'تنظیم اهداف و محرک‌ها'
              : const ['خانه', 'پیشرفت', 'آینه‌ی تصمیم: جدول مقایسه'][_view]),
          actions: [
            if (!_loading && _profile == null)
              IconButton(
                tooltip: 'تنظیمات',
              icon: const Icon(Icons.settings),
              onPressed: () => showSettingsSheet(context),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  if (_profile != null) _tabs(pal, form ? 2 : _tabOfView),
                  Expanded(
                    child: ListView(
                      // هر تب از بالای صفحه شروع شود
                      key: ValueKey(form ? -1 : _view),
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                      children: form
                          ? _formItems(pal)
                          : [
                              // تایمر ذخیره می‌شود و با برگشتن ادامه دارد
                              if (_view == 0) TodayView(profile: _profile!),
                              if (_view == 1) CompareView(profile: _profile!),
                              if (_view == 2) ...[
                                ComparisonTable(
                                    profile: _profile!, onProfile: _setProfile),
                                OutlinedButton.icon(
                                  onPressed: _edit,
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  label: const Text('ویرایش پاسخ‌ها'),
                                ),
                              ],
                            ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// شماره‌ی تبِ هر نما (۰ امروز، ۱ مقایسه، ۲ جدول)
  int get _tabOfView => const [0, 3, 1][_view];

  Future<void> _openTab(int tab) async {
    if (tab == 4) {
      showSettingsSheet(context);
      return;
    }
    if (tab == 2) {
      if (!_editing) _edit();
      return;
    }
    // هنگامِ خروج از «اهداف»، پاسخ‌های کامل ذخیره می‌شوند
    if (_editing && _ready) await _save();
    if (!mounted) return;
    setState(() {
      _editing = false;
      _view = const [0, 2, 0, 1][tab];
    });
  }

  Widget _tabs(WebPalette pal, int active) {
    const items = [
      (Icons.home_outlined, 'خانه'),
      (Icons.compare_arrows, 'آینه تصمیم'),
      (Icons.track_changes, 'اهداف'),
      (Icons.bar_chart, 'پیشرفت'),
      (Icons.settings_outlined, 'تنظیمات'),
    ];
    const on = Color(0xFF178A7C);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      decoration: BoxDecoration(
        color: pal.panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.panelBorder),
      ),
      child: Material(
        color: Colors.transparent,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _openTab(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(children: [
                      Icon(items[i].$1,
                          size: 22, color: i == active ? on : pal.textDim),
                      const SizedBox(height: 2),
                      Text(items[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == active
                                  ? FontWeight.w900
                                  : FontWeight.w500,
                              color: i == active ? on : pal.textDim)),
                    ]),
                  ),
                ),
              ),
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

  static const _amber = Color(0xFFD08A1E);
  static const _red = Color(0xFFC0533F);
  static const _green = Color(0xFF178A7C);

  static const _fearBadges = {
    'ماندن در همین وضعیت': ('🚨 بحرانی', _red),
  };
  static const _neededBadges = {
    'زبان': ('سخت اما حیاتی', _red),
    'ساخت نمونه‌کار': ('بسیار ضروری', _red),
    'آزادسازی مدرک‌ها': ('بسیار ضروری', _red),
    'ایمیل زدن به استاد': ('چالش‌برانگیز', _amber),
    'مطالعه‌ی تخصصی': ('انضباط روزانه', _amber),
    'ورزش': ('انضباط روزانه', _amber),
  };

  Widget _badge(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w800, color: color)),
      );

  List<Widget> _checks(
          WebPalette pal,
          List<String> options,
          Set<String> selected,
          Map<String, (String, Color)> badges) =>
      [
        for (final o in <String>{...options, ...selected})
          InkWell(
            onTap: () => setState(() => _multi(selected)(o)),
            child: Row(children: [
              Checkbox(
                value: selected.contains(o),
                visualDensity: VisualDensity.compact,
                onChanged: (_) => setState(() => _multi(selected)(o)),
              ),
              Expanded(
                child: Text(o,
                    style: TextStyle(height: 1.6, color: pal.textMain)),
              ),
              if (badges[o] case final b?) _badge(b.$1, b.$2),
            ]),
          ),
      ];

  Future<void> _addFearOrTask() async {
    final target = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('چه چیزی اضافه می‌کنی؟'),
        children: [
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, _fears),
              child: const Text('ترسِ محرک')),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, _needed),
              child: const Text('کارِ ناخوشایند اما ضروری')),
        ],
      ),
    );
    if (target == null || !mounted) return;
    final v = await _askCustom();
    if (v == null || v.isEmpty || !mounted) return;
    setState(() => target.add(v));
  }

  List<Widget> _formItems(WebPalette pal) => [
        if (_goals.isNotEmpty)
          _card(pal, 'هدف فعال: ${_goals.join(' و ')} (۶ تا ۱۲ ماه بعد)', [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _ready
                  ? _badge('پیش‌نویس آینه: آماده', _green)
                  : _badge('پیش‌نویس آینه: ناقص', _amber),
            ),
          ]),
        _question(pal, '۱. هدف و آرزوی اصلی (می‌توانی چندتا انتخاب کنی)',
            kGoalOptions, _goals, _multi(_goals)),
        _card(pal, '۲. ترس‌های محرک (چه چیزی تو را به حرکت وامی‌دارد؟)',
            _checks(pal, kFearOptions, _fears, _fearBadges)),
        _card(
            pal,
            '⚠️ ۳. کارهای ناخوشایند اما ضروری (سدِ راهِ واقعی)',
            [
              Text(
                  'برای رسیدن به این هدف، چه کارهایی را دوست نداری اما باید انجام دهی؟',
                  style: TextStyle(
                      fontSize: 12, height: 1.6, color: pal.textDim)),
              const SizedBox(height: 6),
              ..._checks(pal, kNeededOptions, _needed, _neededBadges),
              const Divider(),
              Text('🔗 متصل به آینه‌ی تصمیم',
                  style: TextStyle(
                      fontWeight: FontWeight.w800, color: pal.textMain)),
              Text('کارهای بالا در آینه‌ی تصمیم، «مسیر اقدام» تو را می‌سازند.',
                  style: TextStyle(
                      fontSize: 12, height: 1.6, color: pal.textDim)),
            ],
            border: _amber),
        OutlinedButton.icon(
          onPressed: _addFearOrTask,
          icon: const Icon(Icons.add_circle_outline),
          label: const Text('افزودنِ ترس یا کارِ ناخوشایندِ جدید'),
        ),
        const SizedBox(height: 12),
        _question(pal, '۴. چه کارهایی را دوست داری؟', kLikedOptions, _liked,
            _multi(_liked)),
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
          child: const Text('جدول مقایسه‌ام را بساز'),
        ),
        if (!_ready)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('بخش‌های ۱، ۲ و ۳ را جواب بده.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: pal.textDim)),
          ),
        if (_editing)
          TextButton(
              onPressed: () => setState(() => _editing = false),
              child: const Text('انصراف')),
      ];
}
