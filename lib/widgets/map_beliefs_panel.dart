import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' hide showDialog, showModalBottomSheet;
import 'package:provider/provider.dart';

import '../map/map_ops.dart' show footDoneOn, nodeFinished;
import '../models/constants.dart' show hexColor;
import '../models/jalali.dart';
import '../models/map_models.dart';
import '../services/data_url_cache.dart';
import '../state/goal_ops.dart' show collectNodes;
import '../state/map_store.dart';
import 'dark_dialogs.dart';

/// دکمه‌ی گرد + پنلِ شناورِ «تقویم اهداف» روی نقشه.
/// روزهایی که روی نقشه کاری انجام شده (نقشه سبز شده) با آیکونِ همان هدف
/// ثبت می‌شوند؛ آیکون هر بار از خودِ هدف خوانده می‌شود. تیکِ دستی هم دارد.
/// ذخیره: MapState.extra['goalCal'] = {days, start, ticks}
class MapBeliefsPanel extends StatefulWidget {
  const MapBeliefsPanel({super.key, required this.dark});
  final bool dark;

  @override
  State<MapBeliefsPanel> createState() => _MapBeliefsPanelState();
}

class _MapBeliefsPanelState extends State<MapBeliefsPanel> {
  static const _green = Color(0xFF2D6A4F);
  static const _greenDeep = Color(0xFF1F5A41);
  static const _gold = Color(0xFFD9A441);
  static const int _perMonth = 30;
  static const int _cols = 10;
  static const int _maxDays = 365;

  bool _open = false;
  Offset? _pos; // جای پنل (بعد از کشیدن با انگشت)
  Offset? _btn; // جای دکمه‌ی گرد (بعد از کشیدن با انگشت)
  double? _scale; // اندازه‌ی پنل (بعد از بزرگ/کوچک‌کردن با دو انگشت)
  final Map<int, Offset> _fingers = {};
  double _pinchDist = 0, _pinchScale = 1;
  bool _pinching = false;

  /// جا و اندازه را کنارِ بقیه‌ی تنظیماتِ تقویم ذخیره می‌کند
  void _save(MapStore s, Map<String, double> values) {
    final cal = _cal(s);
    cal.addAll(values);
    s.state.extra['goalCal'] = cal;
    s.touch();
  }

  double get _fingerDist {
    final p = _fingers.values.take(2).toList();
    return (p[0] - p[1]).distance;
  }

  void _fingerUp(MapStore s, int pointer) {
    _fingers.remove(pointer);
    if (_pinching && _fingers.length < 2) {
      final v = _scale;
      if (v != null) _save(s, {'s': v});
    }
    if (_pinching && _fingers.isEmpty) setState(() => _pinching = false);
  }

  static String _fa(int n) => n
      .toString()
      .replaceAllMapped(RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);
  static String _shortDate(DateTime d) {
    final j = toJalaali(d.year, d.month, d.day);
    return '${_fa(j.jd)} ${kJalaliMonths[j.jm - 1]}';
  }

  static const _ord = [
    'اول', 'دوم', 'سوم', 'چهارم', 'پنجم', 'ششم', 'هفتم', 'هشتم', 'نهم', 'دهم',
    'یازدهم', 'دوازدهم', 'سیزدهم'
  ];

  static DateTime _addDays(DateTime d, int n) =>
      DateTime(d.year, d.month, d.day + n);

  /// هدف‌های نقشه (به‌جز هدفِ وصل‌شده به «بازنویسی»)
  static Iterable<Goal> _goals(MapStore s) =>
      s.state.goals.where((g) => g.extra['linkedTab'] != 'beliefs');

  static bool _goalDoneOn(Goal g, DateTime d) {
    final jk = jKey(d);
    for (final a in collectNodes(g.actions)) {
      if (footDoneOn(a, jk)) return true;
      final at = a.extra['finishedAt'];
      if (nodeFinished(a) &&
          at is num &&
          jKey(DateTime.fromMillisecondsSinceEpoch(at.toInt())) == jk) {
        return true;
      }
    }
    return false;
  }

  /// تنظیماتِ تقویم؛ بار اول از اولین روزِ کارشده در ۹۰ روزِ اخیر شروع می‌شود
  Map<String, dynamic> _cal(MapStore s) {
    final old = s.state.extra['goalCal'];
    if (old is Map && old['start'] is String) {
      return Map<String, dynamic>.from(old);
    }
    final now = DateTime.now();
    var start = DateTime(now.year, now.month, now.day);
    for (var i = 89; i > 0; i--) {
      final d = DateTime(now.year, now.month, now.day - i);
      if (_goals(s).any((g) => _goalDoneOn(g, d))) {
        start = d;
        break;
      }
    }
    final m = <String, dynamic>{
      'days': 90,
      'start': localKey(start),
      'ticks': <String>[],
    };
    s.state.extra['goalCal'] = m;
    s.touch();
    return m;
  }

  static Set<String> _ticks(Map<String, dynamic> cal) => {
        for (final e in (cal['ticks'] is List ? cal['ticks'] as List : const []))
          '$e'
      };

  void _toggleTick(MapStore s, DateTime d) {
    final cal = _cal(s);
    final t = _ticks(cal);
    final k = localKey(d);
    if (!t.remove(k)) t.add(k);
    cal['ticks'] = t.toList()..sort();
    s.state.extra['goalCal'] = cal;
    s.changed();
  }

  @override
  Widget build(BuildContext context) {
    // با هر تغییرِ نقشه (انجامِ کار یا عوض‌شدنِ آیکون) دوباره ساخته می‌شود
    final store = context.watch<MapStore>();
    final dark = widget.dark;

    final ink = dark ? const Color(0xFFEDE6D6) : const Color(0xFF2B2A24);
    final dim = dark ? const Color(0xFFB8AF9A) : const Color(0xFF6C6858);
    final panel = dark ? const Color(0xE61F2420) : const Color(0xE6FFF8E6);
    final border = dark ? const Color(0x33FFFFFF) : const Color(0x66FFFFFF);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // محاسبه فقط وقتی پنل باز است
    var total = 90;
    var first = today;
    var ticks = <String>{};
    final marks = <int, List<Goal>>{}; // شماره‌ی روز → هدف‌های کارشده
    var doneCount = 0;
    if (_open) {
      final cal = _cal(store);
      total = ((cal['days'] as num?)?.toInt() ?? 90).clamp(1, _maxDays).toInt();
      first = parseLocalKey(cal['start'] as String);
      ticks = _ticks(cal);
      final goals = _goals(store).toList();
      for (var i = 0; i < total; i++) {
        final d = _addDays(first, i);
        if (!d.isAfter(today)) {
          final l = [for (final g in goals) if (_goalDoneOn(g, d)) g];
          if (l.isNotEmpty) marks[i] = l;
        }
        if (marks.containsKey(i) || ticks.contains(localKey(d))) doneCount++;
      }
    }
    final pct = (doneCount * 100 / total).round();
    final todayTicked = ticks.contains(localKey(today));
    final todayAuto = marks.entries.any((e) => _addDays(first, e.key) == today);
    final todayDone = todayTicked || todayAuto;

    final screen = MediaQuery.sizeOf(context);
    final w = (screen.width * 0.56).clamp(200.0, 220.0).toDouble();
    final cell = (w - 20 - 2 - 2 * (_cols - 1)) / _cols;
    // اگر صفحه کوتاه یا دوره خیلی بلند بود، فقط پنل اسکرول می‌شود
    final maxH = math.max(
        220.0, screen.height - MediaQuery.paddingOf(context).top - 260);

    final btnTop = MediaQuery.paddingOf(context).top + 16 + 52;

    // جای دکمه و پنل: آخرین جایی که کشیده شده
    final saved = store.state.extra['goalCal'];
    double? read(String k) {
      final v = saved is Map ? saved[k] : null;
      return v is num ? v.toDouble() : null;
    }

    final sx = read('x'), sy = read('y');
    final bx = read('bx'), by = read('by');

    return Directionality(
      textDirection: TextDirection.rtl,
      child: LayoutBuilder(builder: (context, area) {
        final top = MediaQuery.paddingOf(context).top;
        Offset clampBtn(Offset o) => Offset(
              o.dx.clamp(0.0, math.max(0.0, area.maxWidth - 46)).toDouble(),
              o.dy
                  .clamp(top, math.max(top, area.maxHeight - 46))
                  .toDouble(),
            );
        final btn = clampBtn(_btn ??
            (bx != null && by != null
                ? Offset(bx, by)
                : Offset(area.maxWidth - 16 - 46, btnTop)));

        final maxScale = math.max(0.7, math.min(2.0, area.maxWidth / w));
        final scale =
            (_scale ?? read('s') ?? 1.0).clamp(0.7, maxScale).toDouble();

        // پنل هیچ‌وقت کامل از صفحه بیرون نمی‌رود
        Offset clampPos(Offset o) => Offset(
              o.dx
                  .clamp(0.0, math.max(0.0, area.maxWidth - w * scale))
                  .toDouble(),
              o.dy.clamp(top, math.max(top, area.maxHeight - 120)).toDouble(),
            );
        // بارِ اول زیرِ دکمه باز می‌شود
        final pos = clampPos(_pos ??
            (sx != null && sy != null
                ? Offset(sx, sy)
                : Offset(btn.dx + 46 - w * scale, btn.dy + 56)));

        return Stack(
          children: [
            Positioned(
              left: btn.dx,
              top: btn.dy,
              child: // ── دکمه‌ی گرد ──
          GestureDetector(
            onTap: () => setState(() => _open = !_open),
            onPanUpdate: (d) =>
                setState(() => _btn = clampBtn((_btn ?? btn) + d.delta)),
            onPanEnd: (_) {
              final p = _btn;
              if (p != null) _save(store, {'bx': p.dx, 'by': p.dy});
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: _open
                      ? const [_greenDeep, _green]
                      : const [Color(0xFF3C8564), _green],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.4),
                boxShadow: const [
                  BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 4)),
                ],
              ),
              child: Icon(_open ? Icons.close_rounded : Icons.calendar_month_rounded,
                  color: Colors.white, size: 24),
            ),
          ),
            ),
            Positioned(
              left: pos.dx,
              top: pos.dy,
              // دو انگشت = بزرگ/کوچک ، یک انگشت = جابه‌جایی
              child: Listener(
                onPointerDown: (e) {
                  _fingers[e.pointer] = e.position;
                  if (_fingers.length == 2) {
                    _pinchDist = _fingerDist;
                    _pinchScale = scale;
                    setState(() => _pinching = true);
                  }
                },
                onPointerMove: (e) {
                  if (!_fingers.containsKey(e.pointer)) return;
                  _fingers[e.pointer] = e.position;
                  if (_fingers.length >= 2 && _pinchDist > 10) {
                    setState(() => _scale =
                        (_pinchScale * _fingerDist / _pinchDist)
                            .clamp(0.7, maxScale)
                            .toDouble());
                  }
                },
                onPointerUp: (e) => _fingerUp(store, e.pointer),
                onPointerCancel: (e) => _fingerUp(store, e.pointer),
                child: GestureDetector(
                behavior: HitTestBehavior.deferToChild,
                onPanUpdate: (d) {
                  if (_pinching) return;
                  setState(() =>
                      _pos = clampPos((_pos ?? pos) + d.delta));
                },
                onPanEnd: (_) {
                  final p = _pos;
                  if (p != null) _save(store, {'x': p.dx, 'y': p.dy});
                },
                child: AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topRight,
            child: !_open
                ? const SizedBox(width: 0, height: 0)
                : SizedBox(
                    width: w * scale,
                    child: FittedBox(
                    fit: BoxFit.fitWidth,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: Container(
                          width: w,
                          constraints: BoxConstraints(maxHeight: maxH / scale),
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                          decoration: BoxDecoration(
                            color: panel,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: border),
                          ),
                          child: SingleChildScrollView(
                            physics: _pinching
                                ? const NeverScrollableScrollPhysics()
                                : null,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(children: [
                                  Expanded(
                                    child: Text('تقویم اهداف',
                                        style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: ink)),
                                  ),
                                  Text(
                                      '${_fa(doneCount)} از ${_fa(total)} روز · ${_fa(pct)}٪',
                                      style: TextStyle(fontSize: 10.5, color: dim)),
                                ]),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: doneCount / total,
                                  minHeight: 4,
                                  backgroundColor: ink.withValues(alpha: 0.10),
                                  valueColor: const AlwaysStoppedAnimation(_gold),
                                ),
                                // همه‌ی روزهای دوره، ماه به ماه
                                for (var m = 0; m * _perMonth < total; m++) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(top: 5, bottom: 3),
                                    child: Row(children: [
                                      Expanded(
                                        child: Text('ماه ${_ord[m]}',
                                            style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: ink)),
                                      ),
                                      Text(
                                          '${_shortDate(_addDays(first, m * _perMonth))} تا '
                                          '${_shortDate(_addDays(first, math.min(total, (m + 1) * _perMonth) - 1))}',
                                          style: TextStyle(fontSize: 9, color: dim)),
                                    ]),
                                  ),
                                  Wrap(
                                    spacing: 2,
                                    runSpacing: 2,
                                    children: [
                                      for (var i = m * _perMonth;
                                          i < math.min(total, (m + 1) * _perMonth);
                                          i++)
                                        _cell(store, i, _addDays(first, i), today,
                                            marks[i], ticks, ink, dim, cell),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 6),
                                Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                  InkWell(
                                    onTap: todayAuto
                                        ? null
                                        : () => _toggleTick(store, today),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 3),
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        Icon(
                                            todayDone
                                                ? Icons.check_box_rounded
                                                : Icons.check_box_outline_blank_rounded,
                                            size: 18,
                                            color: todayDone ? _green : _gold),
                                        const SizedBox(width: 4),
                                        Text('امروز انجام شد',
                                            style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: ink)),
                                      ]),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => _editDays(context),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      child: Text('⚙️ دوره ${_fa(total)} روزه',
                                          style: TextStyle(fontSize: 10, color: dim)),
                                    ),
                                  ),
                                ]),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    ),
                  ),
          ),
              ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Future<void> _editDays(BuildContext context) async {
    final store = context.read<MapStore>();
    final cal = _cal(store);
    final now = DateTime.now();
    final first = parseLocalKey(cal['start'] as String);
    final dayNow = DateTime.utc(now.year, now.month, now.day)
            .difference(DateTime.utc(first.year, first.month, first.day))
            .inDays +
        1;
    final days = TextEditingController(text: _fa((cal['days'] as num).toInt()));
    final cur = TextEditingController(text: _fa(math.max(1, dayNow)));

    Widget field(String label, TextEditingController c) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
                labelText: label,
                border: const OutlineInputBorder(),
                isDense: true),
          ),
        );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('دوره‌ی تقویم اهداف', style: TextStyle(fontSize: 15)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                field('تعداد روزهای دوره', days),
                field('امروز روزِ چندمِ دوره است؟', cur),
              ],
            ),
          ),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _gold),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ذخیره'),
            ),
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('لغو')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    int? parse(String s) {
      var t = s.trim();
      const fa = '۰۱۲۳۴۵۶۷۸۹';
      const ar = '٠١٢٣٤٥٦٧٨٩';
      for (var i = 0; i < 10; i++) {
        t = t.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
      }
      return int.tryParse(t);
    }

    final n = parse(days.text);
    final c = parse(cur.text);
    if (n == null || n < 1 || n > _maxDays || c == null || c < 1 || c > n) return;
    cal['days'] = n;
    cal['start'] = localKey(DateTime(now.year, now.month, now.day - (c - 1)));
    store.state.extra['goalCal'] = cal;
    store.changed();
  }

  /// آیکونِ فعلیِ هدف: عکس، وگرنه ایموجی/نوشته، وگرنه دایره‌ی رنگی
  Widget _goalIcon(Goal g, double size) {
    final icon = g.icon.trim();
    final Widget text = icon.isEmpty
        ? Icon(Icons.circle, size: size * 0.6, color: hexColor(g.color, _gold))
        : Text(icon.characters.first,
            style: TextStyle(fontSize: size * 0.72, height: 1.1, color: Colors.white));
    final bytes =
        g.images.isEmpty ? null : DataUrlCache.bytes(g.images.first.src);
    if (bytes == null) return text;
    return ClipOval(
      child: Image.memory(bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: 64,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => text),
    );
  }

  Widget _cell(MapStore store, int i, DateTime d, DateTime today,
      List<Goal>? goals, Set<String> ticks, Color ink, Color dim, double size) {
    final ticked = ticks.contains(localKey(d));
    final isDone = goals != null || ticked;
    final isToday = d == today;
    final future = d.isAfter(today);

    final Widget child = goals != null
        ? Stack(alignment: Alignment.center, children: [
            _goalIcon(goals.first, size - 4),
            if (goals.length > 1)
              Positioned(
                left: 0,
                bottom: 0,
                child: Text('+${_fa(goals.length - 1)}',
                    style: const TextStyle(
                        fontSize: 7,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ),
          ])
        : Text(_fa(i + 1),
            style: TextStyle(
                fontSize: size * 0.45,
                fontWeight: FontWeight.w800,
                height: 1,
                color: ticked ? Colors.white : dim));

    final box = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDone
            ? _green
            : (widget.dark ? const Color(0x14FFFFFF) : const Color(0x8CFFFFFF)),
        borderRadius: BorderRadius.circular(size * 0.25),
        border: Border.all(
          color: isToday ? _gold : ink.withValues(alpha: isDone ? 0 : 0.10),
          width: isToday ? 2 : 1,
        ),
      ),
      child: child,
    );

    // روزِ ثبت‌شده از روی نقشه: لمس = نامِ هدف‌ها
    if (goals != null) {
      return Tooltip(
        triggerMode: TooltipTriggerMode.tap,
        message:
            'روز ${_fa(i + 1)}: ${goals.map((g) => g.name.isEmpty ? 'بدون نام' : g.name).join('، ')}',
        child: box,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: future ? null : () => _toggleTick(store, d),
      child: Opacity(opacity: future ? 0.55 : 1, child: box),
    );
  }
}
