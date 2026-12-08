import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' hide showDialog, showModalBottomSheet;
import 'package:provider/provider.dart';

import '../models/jalali.dart';
import '../state/beliefs_store.dart';
import 'dark_dialogs.dart';

/// دکمه‌ی گرد + پنلِ شناور و نیمه‌شفافِ «مسیر باورها» روی نقشه.
/// دکمه زیرِ دکمه‌ی صدا (بالا-راست) می‌نشیند؛ با لمس، پنل باز می‌شود و
/// با لمسِ دوباره (یا ✕) جمع می‌شود. نقشه زیرش دیده می‌شود (blur ملایم).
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

  bool _open = false;
  int? _page; // صفحه‌ی ماهِ نمایش‌داده‌شده (۰-پایه)

  static String _key(DateTime d) => '${d.year}-${d.month}-${d.day}';
  static String _fa(int n) => n
      .toString()
      .replaceAllMapped(RegExp(r'\d'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);
  static String _shortDate(DateTime d) {
    final j = toJalaali(d.year, d.month, d.day);
    return '${_fa(j.jd)} ${kJalaliMonths[j.jm - 1]}';
  }

  static const _ord = [
    'اول', 'دوم', 'سوم', 'چهارم', 'پنجم', 'ششم', 'هفتم', 'هشتم', 'نهم', 'دهم',
    'یازدهم', 'دوازدهم'
  ];

  @override
  Widget build(BuildContext context) {
    final store = context.watch<BeliefsStore>();
    final dark = widget.dark;
    final v = store.activeVersion;
    final total = store.cycleDays;

    final ink = dark ? const Color(0xFFEDE6D6) : const Color(0xFF2B2A24);
    final dim = dark ? const Color(0xFFB8AF9A) : const Color(0xFF6C6858);
    final panel = dark ? const Color(0xCC1F2420) : const Color(0xCCFFF8E6);
    final border = dark ? const Color(0x33FFFFFF) : const Color(0x66FFFFFF);

    // روزهای خوانده‌شده (هر دو قالبِ کلیدِ با/بدونِ صفرِ پیشوند)
    final done = <String>{};
    DateTime start = DateTime.now();
    if (v != null) {
      final sp = v.startDate.split('-').map((e) => int.tryParse(e) ?? 1).toList();
      if (sp.length == 3) start = DateTime(sp[0], sp[1], sp[2]);
      for (final k in v.readDays) {
        final p = k.split('-').map((e) => int.tryParse(e) ?? 1).toList();
        if (p.length == 3) done.add('${p[0]}-${p[1]}-${p[2]}');
      }
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = DateTime(start.year, start.month, start.day);
    var doneCount = 0;
    for (var i = 0; i < total; i++) {
      if (done.contains(_key(DateTime(first.year, first.month, first.day + i)))) {
        doneCount++;
      }
    }
    final pct = total == 0 ? 0 : (doneCount * 100 / total).round();
    final pages = (total / _perMonth).ceil().clamp(1, 12).toInt();
    final curDay = today.difference(first).inDays; // ۰-پایه
    final autoPage =
        (curDay < 0 ? 0 : curDay ~/ _perMonth).clamp(0, pages - 1).toInt();
    final page = (_page ?? autoPage).clamp(0, pages - 1).toInt();
    final from = page * _perMonth;
    final to = (from + _perMonth).clamp(0, total).toInt();
    final readToday = v != null && done.contains(_key(today));

    final w = (MediaQuery.sizeOf(context).width * 0.78).clamp(260.0, 320.0).toDouble();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── دکمه‌ی گرد ──
          GestureDetector(
            onTap: () => setState(() => _open = !_open),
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
          // ── پنل ──
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topRight,
            child: !_open
                ? const SizedBox(width: 0, height: 0)
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: Container(
                          width: w,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          decoration: BoxDecoration(
                            color: panel,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: border),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 24,
                                  offset: Offset(0, 8)),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // عنوان
                              Row(children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: _green.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: const Icon(Icons.calendar_month_rounded,
                                      size: 18, color: _green),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text('مسیر باورها',
                                      style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: ink)),
                                ),
                              ]),
                              const SizedBox(height: 8),
                              Text('${_fa(doneCount)} از ${_fa(total)} روز',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: ink)),
                              const SizedBox(height: 5),
                              Row(children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(
                                      value: total == 0 ? 0 : doneCount / total,
                                      minHeight: 7,
                                      backgroundColor: ink.withValues(alpha: 0.10),
                                      valueColor: const AlwaysStoppedAnimation(_gold),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text('${_fa(pct)}٪',
                                    style: TextStyle(fontSize: 11.5, color: dim)),
                              ]),
                              const SizedBox(height: 10),
                              // ماه + ناوبری
                              Row(children: [
                                _navBtn(Icons.chevron_right_rounded,
                                    page > 0 ? () => setState(() => _page = page - 1) : null, ink),
                                Expanded(
                                  child: Text(
                                    'ماه ${_ord[page.clamp(0, 11).toInt()]} '
                                    '(${_shortDate(DateTime(first.year, first.month, first.day + from))}'
                                    ' تا ${_shortDate(DateTime(first.year, first.month, first.day + to - 1))})',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: ink),
                                  ),
                                ),
                                _navBtn(Icons.chevron_left_rounded,
                                    page < pages - 1 ? () => setState(() => _page = page + 1) : null, ink),
                              ]),
                              const SizedBox(height: 8),
                              // شبکه‌ی روزها (۶ در هر ردیف)
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (var i = from; i < to; i++)
                                    _cell(
                                      i + 1,
                                      DateTime(first.year, first.month, first.day + i),
                                      done,
                                      today,
                                      ink,
                                      dim,
                                      (w - 28 - 6 * 5) / 6,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              // خلاصه + امروز
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: _green.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: _green.withValues(alpha: 0.25)),
                                ),
                                child: Row(children: [
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: _green,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text('خوانده شده:',
                                        style: TextStyle(fontSize: 12, color: dim)),
                                  ),
                                  Text('${_fa(doneCount)} روز',
                                      style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: ink)),
                                ]),
                              ),
                              const SizedBox(height: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: v == null || readToday
                                    ? null
                                    : () => context.read<BeliefsStore>().markReadToday(),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(children: [
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 180),
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: readToday ? _green : Colors.transparent,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                            color: readToday ? _green : _gold, width: 1.6),
                                      ),
                                      child: readToday
                                          ? const Icon(Icons.check_rounded,
                                              size: 16, color: Colors.white)
                                          : null,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        v == null
                                            ? 'اول متنِ خواسته‌ات را بنویس'
                                            : (readToday ? 'امروز خواندی ✓' : 'امروز خواندم — ثبت کن'),
                                        style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: ink),
                                      ),
                                    ),
                                  ]),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Center(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => _editDays(context),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.tune_rounded,
                                            size: 12, color: dim),
                                        const SizedBox(width: 4),
                                        Text('روزهای دوره (الان ${_fa(total)} روزه)',
                                            style: TextStyle(
                                                fontSize: 10.5, color: dim)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _editDays(BuildContext context) async {
    final store = context.read<BeliefsStore>();
    final ctrl = TextEditingController(text: _fa(store.cycleDays));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('دوره‌ی خواندن چند روزه باشه؟',
              style: TextStyle(fontSize: 15)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('بین ۱ تا ${_fa(kFutureMaxDays)} روز',
                  style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                    border: OutlineInputBorder(), isDense: true),
              ),
            ],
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
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    var t = ctrl.text.trim();
    for (var i = 0; i < 10; i++) {
      t = t.replaceAll(fa[i], '$i');
    }
    final n = int.tryParse(t);
    if (n == null || n < 1 || n > kFutureMaxDays) return;
    final changed = n != store.cycleDays;
    await store.setCycleDays(n);
    if (!changed || store.activeVersion == null || !context.mounted) return;
    final restart = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          content: const Text(
              'دوره از امروز از نو شروع بشه؟\nثبت‌های این دوره در تاریخچه‌ی همین نسخه نگه داشته می‌شن.',
              style: TextStyle(fontSize: 13, height: 1.8)),
          actions: [
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _gold),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('بله'),
            ),
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('نه')),
          ],
        ),
      ),
    );
    if (restart == true) await store.resetCalendar();
  }

  Widget _navBtn(IconData icon, VoidCallback? onTap, Color ink) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(icon,
              size: 22, color: onTap == null ? ink.withValues(alpha: 0.18) : ink),
        ),
      );

  Widget _cell(int index, DateTime d, Set<String> done, DateTime today, Color ink,
      Color dim, double size) {
    final isDone = done.contains(_key(d));
    final isToday = d == today;
    final future = d.isAfter(today);
    final Color bg = isDone
        ? _green
        : (widget.dark ? const Color(0x14FFFFFF) : const Color(0x8CFFFFFF));
    return SizedBox(
      width: size,
      height: size,
      child: Opacity(
        opacity: future && !isDone ? 0.55 : 1,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(size * 0.3),
            border: Border.all(
              color: isToday ? _gold : ink.withValues(alpha: isDone ? 0 : 0.10),
              width: isToday ? 2 : 1,
            ),
            boxShadow: isDone
                ? const [BoxShadow(color: Color(0x332D6A4F), blurRadius: 4, offset: Offset(0, 2))]
                : null,
          ),
          child: Text(_fa(index),
              style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w800,
                height: 1,
                color: isDone ? Colors.white : dim,
              )),
        ),
      ),
    );
  }
}
