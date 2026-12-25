import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';
import '../../theme/web_palette.dart';
import 'comparison_table.dart';
import 'peers_card.dart';
import 'two_paths_data.dart';

/// مرحله‌ی ۳: فاصله از رکود، درهای فرصت، استریک، هزینه‌ی فرصت و «خودِ عقب‌مانده».
class CompareView extends StatefulWidget {
  const CompareView({super.key, required this.profile});
  final TwoPathsProfile profile;
  @override
  State<CompareView> createState() => _CompareViewState();
}

class _CompareViewState extends State<CompareView> {
  Map<String, dynamic>? _log;
  Sides? _sides;
  // هر کار روی کدام بُعدها اثر دارد (شماره‌ی بُعد)
  final _links = <String, Set<int>>{};
  static const _linksKey = 'two_paths_dims_v1';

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
    final prefs = await AppPrefs.getInstance();
    await prefs.setString(_linksKey,
        jsonEncode({for (final e in _links.entries) e.key: e.value.toList()}));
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
    final dimCount = sides.dims.length < 5 ? sides.dims.length : 5;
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

    Widget bar(String label, double value, Color color, String end) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text(label, style: body)),
                Text(end, style: dim),
              ]),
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

    final doors = {for (final g in p.goals) ...doorsFor(g)}.toList();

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
          for (var i = 0; i < dimCount; i++) ...[
            bar(sides.dims[i], dimValue(i) ?? 0, move,
                dimValue(i) == null ? 'کاری وصل نیست' : pct(dimValue(i)!)),
            Text(sides.act[i], style: dim),
          ],
        ]),
        card([
          Text('هر کار روی کدام بُعد اثر دارد؟', style: title),
          Text('درصدِ هر بُعد از دقیقه‌های کارهای وصل‌شده حساب می‌شود.',
              style: dim),
          for (final t in p.needed) ...[
            const SizedBox(height: 10),
            Text(t, style: body.copyWith(fontWeight: FontWeight.w700)),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (var i = 0; i < dimCount; i++)
                  FilterChip(
                    label: Text(sides.dims[i],
                        style: const TextStyle(fontSize: 12)),
                    selected: _links[t]?.contains(i) ?? false,
                    onSelected: (_) => _toggleLink(t, i),
                  ),
              ],
            ),
          ],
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
              return bar('${open >= 1 ? '🔓' : '🔒'} ${doors[i]}', open, move,
                  pct(open));
            }(),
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
