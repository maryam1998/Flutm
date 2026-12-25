import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';
import '../../services/media_blob.dart';
import 'comparison_table.dart';
import 'mirror_cloud.dart';
import 'two_paths_data.dart';
import 'visual_board.dart';

/// «تلنگر» قبل از تمرین و «پاداشِ تصویری» بعد از آن.
const _levelKey = 'two_paths_flash_level_v1';
const _skipDayKey = 'two_paths_flash_skip_day_v1';

const _actColor = Color(0xFF2FB8A6);
const _stayColor = Color(0xFFD9A07F); // گرم و آرام، نه قرمزِ هشدار

/// شدت: (نامِ نمایشی، ثانیه‌ی رکود، ثانیه‌ی اقدام)
const Map<String, (String, int, int)> _levels = {
  'off': ('خاموش', 0, 0),
  'mild': ('ملایم', 0, 5),
  'medium': ('متوسط', 3, 5),
  'strong': ('شدید', 5, 5),
};

Future<String> _level() async {
  final s = await AppPrefs.getInstance();
  final v = s.getString(_levelKey);
  return _levels.containsKey(v) ? v! : 'medium';
}

/// سطری که بیشترین عکسِ خودِ کاربر را دارد (از سطرِ پیشنهادی شروع می‌شود)
int _bestRow(Map<String, String> images, List<String> keys, int row) {
  int count(int r) =>
      ['act', 'no'].where((s) => images.containsKey('${keys[r]}|$s')).length;
  var best = row;
  for (var n = 1; n < keys.length; n++) {
    final r = (row + n) % keys.length;
    if (count(r) > count(best)) best = r;
  }
  return best;
}

Future<Widget> _picture(
    Map<String, String> images, String key, String dim, bool act) async {
  final fallback = mirrorDefaultScene(dim, act);
  final value = images['$key|${act ? 'act' : 'no'}'] ?? fallback;
  Uint8List? bytes;
  if (MediaBlob.isRef(value)) bytes = await mirrorBytes(value);
  return mirrorPicture(value, bytes) ?? mirrorPicture(fallback, null)!;
}

/// یک سطرِ جدول با دو تصویرش
class _Pair {
  _Pair(this.goal, this.sides, this.key, this.row);
  final String goal, key;
  final Sides sides;
  final int row;
  Map<String, String> images = {};
  late Widget bad, good;

  static Future<_Pair> load(
      String goal, Sides sides, List<String> keys, int row) async {
    final i = _bestRow(await loadMirrorImages(goal), keys, row);
    final p = _Pair(goal, sides, keys[i], i);
    await p.reload();
    return p;
  }

  Future<void> reload() async {
    images = await loadMirrorImages(goal);
    bad = await _picture(images, key, sides.dims[row], false);
    good = await _picture(images, key, sides.dims[row], true);
  }

  Widget editButton(BuildContext context, bool act,
      {VoidCallback? before, required VoidCallback after}) {
    final slot = '$key|${act ? 'act' : 'no'}';
    return MirrorEditButton(
      empty: images[slot] == null,
      onTap: () => edit(context, act, before: before, after: after),
    );
  }

  Future<void> edit(BuildContext context, bool act,
      {VoidCallback? before, required VoidCallback after}) async {
    before?.call();
    await editMirrorImage(context,
        goal: goal,
        slot: '$key|${act ? 'act' : 'no'}',
        dim: sides.dims[row],
        text: act ? sides.act[row] : sides.no[row],
        act: act);
    await reload();
    after();
  }
}

/// تلنگر. true = تمرین شروع شود، false = کاربر بست.
Future<bool> showDecisionFlash(
  BuildContext context, {
  required String goal,
  required Sides sides,
  required List<String> rowKeys,
  required int row,
  required String task,
}) async {
  final _Pair pair;
  final String level;
  try {
    level = await _level();
    if (level == 'off') return true;
    final s = await AppPrefs.getInstance();
    if (s.getString(_skipDayKey) == TwoPathsLog.dayKey()) return true;
    pair = await _Pair.load(goal, sides, rowKeys, row);
  } catch (e) {
    // اگر تصویرها خوانده نشدند، تمرین متوقف نمی‌ماند
    debugPrint('showDecisionFlash failed: $e');
    return true;
  }
  if (!context.mounted) return false;
  final go = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Flash(pair: pair, level: level, task: task),
  );
  return go ?? false;
}

class _Flash extends StatefulWidget {
  const _Flash({required this.pair, required this.level, required this.task});
  final _Pair pair;
  final String level, task;

  @override
  State<_Flash> createState() => _FlashState();
}

class _FlashState extends State<_Flash> with SingleTickerProviderStateMixin {
  int get _staySec => _levels[widget.level]!.$2;
  int get _actSec => _levels[widget.level]!.$3;

  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: Duration(seconds: _staySec + _actSec),
    // با خاموش بودنِ انیمیشن‌های سیستم هم زمانش کوتاه نشود
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    _time.addStatusListener((status) {
      if (status == AnimationStatus.completed &&
          mounted &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.pop(context, true);
      }
    });
    _time.forward();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  Future<void> _skipToday() async {
    _time.stop();
    final s = await AppPrefs.getInstance();
    await s.setString(_skipDayKey, TwoPathsLog.dayKey());
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final pair = widget.pair;
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _time,
            builder: (context, _) {
              final total = _staySec + _actSec;
              final t = _time.value * total;
              final act = _staySec == 0 || t >= _staySec;
              final left =
                  ((act ? total : _staySec) - t).ceil().clamp(1, total);
              final color = act ? _actColor : _stayColor;
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                        child: LinearProgressIndicator(
                            value: _time.value,
                            color: color,
                            backgroundColor: Colors.white24),
                      ),
                      IconButton(
                        tooltip: 'بستن',
                        color: Colors.white70,
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context, false),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                        act
                            ? 'این مسیر را تو می‌سازی'
                            : 'این هنوز قطعی نیست؛ انتخاب دستِ توست',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: color,
                            fontSize: 19,
                            fontWeight: FontWeight.w900)),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Stack(fit: StackFit.expand, children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 600),
                          child: Container(
                            key: ValueKey(act),
                            clipBehavior: Clip.antiAlias,
                            foregroundDecoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: color, width: 3),
                            ),
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18)),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              // هنگام ویرایشِ عکس، شمارش می‌ایستد
                              onTap: () => pair.edit(context, act,
                                  before: _time.stop, after: () {
                                if (!mounted) return;
                                setState(() {});
                                _time.forward();
                              }),
                              child: SizedBox.expand(
                                  child: act ? pair.good : pair.bad),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 6,
                          left: 6,
                          // هنگام ویرایشِ عکس، شمارش می‌ایستد
                          child: pair.editButton(context, act,
                              before: _time.stop, after: () {
                            if (!mounted) return;
                            setState(() {});
                            _time.forward();
                          }),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Text(
                        act
                            ? pair.sides.act[pair.row]
                            : 'اگر متوقف بمانم: ${pair.sides.no[pair.row]}',
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 16, height: 1.7)),
                    const SizedBox(height: 8),
                    Text(faNum(left),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: color,
                            fontSize: 26,
                            fontWeight: FontWeight.w900)),
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF178A7C),
                          foregroundColor: Colors.white),
                      onPressed: () => Navigator.pop(context, true),
                      child: Text('رد کردن و شروع ${widget.task}'),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: Colors.white70),
                      onPressed: _skipToday,
                      child: const Text('امروز دیگه نشون نده'),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// جای پرده بر اساس روزهای تمرینِ هفت روزِ اخیر: هر روز ۱۰٪ روشن‌تر
double _staySplit(int days) => 0.85 - 0.1 * days;

/// پاداشِ تصویری: پرده یک قدم به سوی تصویرِ روشن می‌رود.
Future<void> showActionReward(
    BuildContext context, TwoPathsProfile profile) async {
  final _Pair pair;
  var days = 0;
  try {
    final log = await TwoPathsLog.load();
    final now = DateTime.now();
    for (var i = 0; i < 7; i++) {
      final key =
          TwoPathsLog.dayKey(DateTime(now.year, now.month, now.day - i));
      if (TwoPathsLog.tasksOf(log[key]).isNotEmpty) days++;
    }
    if (days == 0) return;
    final goal = profile.goals[now.day % profile.goals.length];
    final sides = await loadSides(profile, goal);
    pair = await _Pair.load(goal, sides, mirrorRowKeys(profile, goal, sides),
        now.day % sides.dims.length);
  } catch (e) {
    debugPrint('showActionReward failed: $e');
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _Reward(pair: pair, days: days),
  );
}

class _Reward extends StatefulWidget {
  const _Reward({required this.pair, required this.days});
  final _Pair pair;
  final int days;

  @override
  State<_Reward> createState() => _RewardState();
}

class _RewardState extends State<_Reward> {
  @override
  Widget build(BuildContext context) {
    final pair = widget.pair;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('امروز یک قدم برداشتی 🌱',
            textAlign: TextAlign.center),
        contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: LayoutBuilder(
                  builder: (context, box) => GestureDetector(
                    // لمسِ هر طرفِ پرده، عکسِ همان طرف را عوض می‌کند
                    onTapUp: (d) => pair.edit(
                        context,
                        d.localPosition.dx >=
                            box.maxWidth * _staySplit(widget.days),
                        after: () {
                      if (mounted) setState(() {});
                    }),
                    child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(fit: StackFit.expand, children: [
                          pair.good,
                          TweenAnimationBuilder<double>(
                            tween: Tween(
                                begin: _staySplit(widget.days - 1),
                                end: _staySplit(widget.days)),
                            duration: const Duration(milliseconds: 1800),
                            curve: Curves.easeInOut,
                            builder: (context, p, _) => Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipRect(clipper: _Left(p), child: pair.bad),
                                Align(
                                  alignment: Alignment(p * 2 - 1, 0),
                                  child: const ColoredBox(
                                      color: Colors.white,
                                      child: SizedBox(
                                          width: 3, height: double.infinity)),
                                ),
                              ],
                            ),
                          ),
                          for (final act in const [true, false])
                            Positioned(
                              top: 0,
                              right: act ? 0 : null,
                              left: act ? null : 0,
                              child: pair.editButton(context, act, after: () {
                                if (mounted) setState(() {});
                              }),
                            ),
                        ]),
                      ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text('امروز یک قدم دور شدی از: «${pair.sides.no[pair.row]}»',
                  textAlign: TextAlign.center,
                  style: const TextStyle(height: 1.8)),
              const SizedBox(height: 4),
              Text(
                  'در ۷ روزِ اخیر ${faNum(widget.days)} روز تمرین کردی. این را خودت ساختی.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, height: 1.8)),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('ادامه')),
        ],
      ),
    );
  }
}

class _Left extends CustomClipper<Rect> {
  const _Left(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_Left old) => old.fraction != fraction;
}

/// کارتِ «تلنگرِ قبل از تمرین» در تنظیمات (همان‌لحظه ذخیره می‌شود)
class FlashSettingsCard extends StatefulWidget {
  const FlashSettingsCard({super.key});

  @override
  State<FlashSettingsCard> createState() => _FlashSettingsCardState();
}

class _FlashSettingsCardState extends State<FlashSettingsCard> {
  String? _value;

  @override
  void initState() {
    super.initState();
    _level().then((v) {
      if (mounted) setState(() => _value = v);
    });
  }

  Future<void> _set(String v) async {
    setState(() => _value = v);
    final s = await AppPrefs.getInstance();
    await s.setString(_levelKey, v);
    // تغییرِ تنظیم، «امروز نشون نده» را هم برمی‌دارد
    await s.remove(_skipDayKey);
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF000000);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color.fromRGBO(23, 138, 124, 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('🪞 تلنگرِ تصویریِ قبل از تمرین',
              style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(
              'ملایم: فقط تصویرِ اقدام · متوسط: ۳ ثانیه رکود و ۵ ثانیه اقدام · شدید: ۵ و ۵',
              style: TextStyle(
                  color: Color(0xFF5B5F77), fontSize: 12, height: 1.7)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in _levels.entries)
                ChoiceChip(
                  label: Text(e.value.$1),
                  labelStyle: const TextStyle(color: ink),
                  backgroundColor: const Color(0xFFF4F5FA),
                  selectedColor: const Color(0xFFCDEBE4),
                  selected: _value == e.key,
                  onSelected: (_) => _set(e.key),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const MirrorCloudSwitch(),
        ],
      ),
    );
  }
}
