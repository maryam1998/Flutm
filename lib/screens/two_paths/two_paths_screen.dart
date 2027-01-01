import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/background_store.dart';
import '../../theme/web_palette.dart';
import '../../widgets/paywall.dart';
import '../settings_sheet.dart';
import 'admin_practice.dart';
import 'compare_view.dart';
import 'comparison_table.dart';
import 'goal_colors.dart';
import 'today_view.dart';
import 'two_paths_data.dart';

/// طرحِ «دو مسیر» — مرحله‌ی ۱: تنظیم اولیه و صفحه‌ی دو آینده.
class TwoPathsScreen extends StatefulWidget {
  const TwoPathsScreen({super.key, this.tabsAtBottom = false});

  /// نوارِ «خانه، دو آینده، ...» پایینِ صفحه باشد (فقط برای مدیر)
  final bool tabsAtBottom;
  @override
  State<TwoPathsScreen> createState() => _TwoPathsScreenState();
}

class _TwoPathsScreenState extends State<TwoPathsScreen>
    with WidgetsBindingObserver {
  TwoPathsProfile? _profile;
  bool _loading = true;
  bool _editing = false;
  int _view = 2; // ۰ امروز، ۱ مقایسه، ۲ جدول مقایسه

  final _goals = <String>{};
  final _fears = <String>{};
  final _liked = <String>{};
  final _needed = <String>{};
  int _minutes = 7;
  final _scroll = ScrollController();
  final _visualMode = ValueNotifier<bool>(false);
  int? _practice; // صفحه‌ی تمرینِ باز (فقط مدیر)
  final _practiceBuilt = <int>{};

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _visualMode.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  /// باز و بسته شدنِ کیبورد
  @override
  void didChangeMetrics() {
    if (widget.tabsAtBottom && mounted) setState(() {});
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
    // با باز شدنِ کیبورد، نوارهای پایینِ مدیر کنار می‌روند
    final keyboard = View.of(context).viewInsets.bottom > 0;
    final Widget list = ListView(
      // هر تب از بالای صفحه شروع شود
      key: ValueKey(form ? -1 : _view),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
      children: _loading
          ? const []
          : form
              ? _formItems(pal)
              : [
                  // تایمر ذخیره می‌شود و با برگشتن ادامه دارد
                  if (_view == 0) TodayView(profile: _profile!),
                  if (_view == 1)
                    CompareView(profile: _profile!, onProfile: _setProfile),
                  if (_view == 2) ...[
                    ComparisonTable(
                        profile: _profile!,
                        onProfile: _setProfile,
                        visualMode:
                            widget.tabsAtBottom ? _visualMode : null),
                    OutlinedButton(
                      onPressed: _edit,
                      child: const Text('ویرایش پاسخ‌ها'),
                    ),
                  ],
                ],
    );
    return ColoredBox(
      color: hasBg ? Colors.transparent : pal.bg2,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: _practice != null
            ? null
            : AppBar(
          title: Text(form
              ? 'تنظیم اولیه'
              : const ['خانه', 'پیشرفت', 'دو آینده: جدول مقایسه'][_view]),
          actions: [
            if (!_loading && _profile == null && !widget.tabsAtBottom)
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
                  if (_profile != null && !widget.tabsAtBottom)
                    _tabs(pal, form ? 2 : _tabOfView),
                  Expanded(
                    child: !widget.tabsAtBottom
                        ? list
                        : MediaQuery.removePadding(
                            context: context,
                            removeBottom: true,
                            child: IndexedStack(
                            sizing: StackFit.expand,
                            index: _practice == null ? 0 : _practice! + 1,
                            children: [
                              PremiumGate(title: 'هدف گذاری', child: list),
                              for (var i = 0; i < 5; i++)
                                _practiceBuilt.contains(i)
                                    ? TickerMode(
                                        enabled: _practice == i,
                                        child: AdminPracticePage(
                                            page: i,
                                            onOpenStore: () =>
                                                _openPractice(1)),
                                      )
                                    : const SizedBox.shrink(),
                            ],
                          )),
                  ),
                  if (widget.tabsAtBottom && !keyboard)
                    _practiceRow(),
                  if (!_loading && widget.tabsAtBottom && !keyboard)
                    _tabs(
                        pal,
                        _practice != null
                            ? -1
                            : form
                                ? 2
                                : _tabOfView),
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
    if (_practice != null) setState(() => _practice = null);
    // پیش از تنظیمِ اولیه، فقط از صفحه‌ی تمرین به فرم برمی‌گردد
    if (_profile == null) return;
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
    // آیکونِ «دو آینده» همیشه برمی‌گرداند به اول صفحه
    if (tab == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });
    }
  }

  void _openPractice(int page) {
    setState(() {
      _practice = page;
      _practiceBuilt.add(page);
    });
  }

  /// ردیفِ آیکون‌ها؛ «نمای تصویری» بینِ جدولِ متنی و تصویری جابه‌جا می‌کند
  Widget _practiceRow() => ValueListenableBuilder<bool>(
        valueListenable: _visualMode,
        builder: (context, on, _) {
          // فقط وقتی جدول دیده می‌شود، دکمه «جدول متنی» می‌شود
          final onTable = _practice == null && !_editing && _view == 2;
          final visual = on && onTable;
          return AdminPracticeRow(
            active: _practice,
            onTap: _openPractice,
            visual: visual,
            onVisual: () async {
              // پاسخ‌های کاملِ «اهداف» گم نشوند
              if (_editing && _ready) await _save();
              if (!mounted) return;
              setState(() {
                _practice = null;
                _editing = false;
                _view = 2;
              });
              _visualMode.value = !visual;
            },
          );
        },
      );

  Widget _tabs(WebPalette pal, int active) {
    const items = [
      (Icons.home_outlined, 'خانه'),
      (Icons.compare_arrows, 'دو آینده'),
      (Icons.track_changes, 'اهداف'),
      (Icons.bar_chart, 'پیشرفت'),
      (Icons.settings_outlined, 'تنظیمات'),
    ];
    const on = Color(0xFF178A7C);
    if (widget.tabsAtBottom) return _bottomTabs(items, active);
    return Container(
      margin: EdgeInsets.fromLTRB(10, widget.tabsAtBottom ? 6 : 0, 10, 8),
      decoration: BoxDecoration(
        color: pal.panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.panelBorder),
      ),
      child: Material(
        color: Colors.transparent,
        child: Row(
          children: [
            // ترتیبِ نمایش: «دو آینده» وسط، زیرِ دکمه‌ی «نمای تصویری»
            for (final i in const [0, 2, 1, 3, 4])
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

  /// نوارِ تهِ صفحه: تمام‌عرض با گوشه‌های گردِ بالا
  Widget _bottomTabs(List<(IconData, String)> items, int active) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFC9CBE0) : const Color(0xFF4F4D66);
    final strong = dark ? Colors.white : const Color(0xFF33314A);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF161925) : const Color(0xFFF9F8FD),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: const [
          BoxShadow(
              color: Color(0x1A2A2450), blurRadius: 10, offset: Offset(0, -2)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              6, 6, 6, 6 + MediaQuery.paddingOf(context).bottom),
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              for (final i in const [0, 2, 1, 3, 4])
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _openTab(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(items[i].$1,
                            size: 24, color: i == active ? strong : ink),
                        const SizedBox(height: 3),
                        Text(items[i].$2,
                            maxLines: 1,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: i == active
                                    ? FontWeight.w900
                                    : FontWeight.w500,
                                color: i == active ? strong : ink)),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// رنگِ ملایمِ هر سؤال در «تنظیم اولیه»
  static const _soft = [
    [Color(0xFF34D399), Color(0xFF38BDF8)],
    [Color(0xFFFB7185), Color(0xFFFDBA74)],
    [Color(0xFFA78BFA), Color(0xFFF0ABFC)],
    [Color(0xFF60A5FA), Color(0xFFA5B4FC)],
    [Color(0xFF2DD4BF), Color(0xFFA3E635)],
  ];

  LinearGradient _tint(WebPalette pal, List<Color> c, double alpha) =>
      LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            for (final x in c)
              Color.alphaBlend(x.withValues(alpha: alpha), pal.panelBg)
          ]);

  /// کادرِ گزینه با گرادیانِ ملایم
  Widget _pill(WebPalette pal, List<Color> c, String label,
          {required bool selected, IconData? icon, VoidCallback? onTap}) =>
      Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: _tint(pal, c, selected ? 0.45 : 0.08),
              borderRadius: BorderRadius.circular(14),
              border:
                  Border.all(color: c[0].withValues(alpha: selected ? 0.8 : 0.3)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (selected || icon != null) ...[
                    Icon(icon ?? Icons.check, size: 16, color: pal.textMain),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                selected ? FontWeight.w800 : FontWeight.w500,
                            color: pal.textMain)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _card(WebPalette pal, String title, List<Widget> children,
      {Color? border, List<Color>? tint}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pal.panelBg,
        gradient: tint == null ? null : _tint(pal, tint, 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: border ??
                tint?.first.withValues(alpha: 0.35) ??
                pal.panelBorder,
            width: 1.4),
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
      Set<String> selected, void Function(String) onToggle, List<Color> c) {
    final all = <String>{...options, ...selected};
    return _card(pal, title, tint: c, [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in all)
            _pill(pal, c, o,
                selected: selected.contains(o),
                onTap: () => setState(() => onToggle(o))),
          _pill(pal, c, 'خودم می‌نویسم', selected: false, icon: Icons.add,
              onTap: () async {
            final v = await _askCustom();
            if (v == null || v.isEmpty || !mounted) return;
            setState(() {
              if (!selected.contains(v)) onToggle(v);
            });
          }),
        ],
      ),
    ]);
  }

  void Function(String) _multi(Set<String> s) =>
      (o) => s.contains(o) ? s.remove(o) : s.add(o);

  List<Widget> _formItems(WebPalette pal) => [
        _question(pal, '۱. هدف بزرگت چیست؟', kGoalOptions,
            _goals, _multi(_goals), _soft[0]),
        _question(pal, '۲. از چه وضعیتی می‌ترسی؟', kFearOptions, _fears,
            _multi(_fears), _soft[1]),
        _question(pal, '۳. چه کارهایی را دوست داری؟', kLikedOptions, _liked,
            _multi(_liked), _soft[2]),
        _question(pal, '۴. چه کاری لازم است ولی دوستش نداری؟', kNeededOptions,
            _needed, _multi(_needed), _soft[3]),
        _card(pal, '۵. روزی چند دقیقه؟', tint: _soft[4], [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in const [5, 7, 10])
                _pill(pal, _soft[4], '${faNum(m)} دقیقه',
                    selected: _minutes == m,
                    onTap: () => setState(() => _minutes = m)),
            ],
          ),
        ]),
        Opacity(
          opacity: _ready ? 1 : 0.45,
          child: DecoratedBox(
            decoration: ShapeDecoration(
                gradient: LinearGradient(
                    begin: AlignmentDirectional.topStart,
                    end: AlignmentDirectional.bottomEnd,
                    colors: kGradients[0]),
                shape: const StadiumBorder()),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                foregroundColor: Colors.white,
                disabledForegroundColor: Colors.white,
                shadowColor: Colors.transparent,
                shape: const StadiumBorder(),
                minimumSize: const Size(0, 48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _ready ? _save : null,
              child: const Text('جدول مقایسه‌ام را بساز'),
            ),
          ),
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
              style: TextButton.styleFrom(
                  foregroundColor:
                      Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF5EEAD4)
                          : kGradients[0][0]),
              onPressed: () => setState(() => _editing = false),
              child: const Text('انصراف')),
      ];
}
