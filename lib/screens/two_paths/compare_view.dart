import 'package:flutter/material.dart';

import '../../theme/web_palette.dart';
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

  @override
  void initState() {
    super.initState();
    TwoPathsLog.load().then((v) {
      if (mounted) setState(() => _log = v);
    });
  }

  static int _min(Object? v) =>
      v is Map ? (v['minutes'] as num? ?? 0).toInt() : 0;

  @override
  Widget build(BuildContext context) {
    final log = _log;
    if (log == null) {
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
        card([
          Text('فاصله از رکود: ${pct(progress)}', style: title),
          Text(
              doneToday
                  ? 'امروز ${faNum(todayMin)} دقیقه: ${pct((todayMin / goalMin).clamp(0.0, 1.0).toDouble())} از رکود دورتر شدی.'
                  : 'امروز هنوز ثبتی نیست؛ فاصله ثابت مانده.',
              style: body),
          bar('مسیر حرکت', progress, move, '${faNum(total)} دقیقه'),
          bar('مسیر رکود', 0, stay, '${faNum(0)} دقیقه'),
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
