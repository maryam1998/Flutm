import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/media_blob.dart';
import 'comparison_table.dart';
import 'two_paths_data.dart';
import 'visual_board.dart';

const _phaseSeconds = 5;

/// «فلشِ تصمیم»: ۵ ثانیه تصویرِ رکود، ۵ ثانیه تصویرِ اقدام.
/// true = تمرین شروع شود (تمام شد یا «رد کردن»)، false = کاربر بست.
Future<bool> showDecisionFlash(
  BuildContext context, {
  required String goal,
  required Sides sides,
  required List<String> rowKeys,
  required int row,
  required String task,
}) async {
  var i = row;
  Widget? bad, good;
  try {
    final images = await loadMirrorImages(goal);
    // سطرِ امروز؛ اگر سطرِ دیگری عکسِ بیشتری از خودِ کاربر دارد، همان
    int count(int r) => ['act', 'no']
        .where((s) => images.containsKey('${rowKeys[r]}|$s'))
        .length;
    for (var n = 1; n < rowKeys.length; n++) {
      final r = (row + n) % rowKeys.length;
      if (count(r) > count(i)) i = r;
    }
    Future<Widget> picture(bool act) async {
      final fallback = mirrorDefaultScene(sides.dims[i], act);
      final value = images['${rowKeys[i]}|${act ? 'act' : 'no'}'] ?? fallback;
      Uint8List? bytes;
      if (MediaBlob.isRef(value)) bytes = await MediaBlob.readBytes(value);
      return mirrorPicture(value, bytes) ?? mirrorPicture(fallback, null)!;
    }

    bad = await picture(false);
    good = await picture(true);
  } catch (e) {
    debugPrint('showDecisionFlash failed: $e');
  }
  // اگر تصویرها خوانده نشدند، تمرین متوقف نمی‌ماند
  if (bad == null || good == null) return true;
  if (!context.mounted) return false;
  final go = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Flash(
      bad: bad!,
      good: good!,
      badText: sides.no[i],
      goodText: sides.act[i],
      task: task,
    ),
  );
  return go ?? false;
}

class _Flash extends StatefulWidget {
  const _Flash({
    required this.bad,
    required this.good,
    required this.badText,
    required this.goodText,
    required this.task,
  });
  final Widget bad, good;
  final String badText, goodText, task;

  @override
  State<_Flash> createState() => _FlashState();
}

class _FlashState extends State<_Flash> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(seconds: _phaseSeconds * 2),
    // با خاموش بودنِ انیمیشن‌های سیستم هم ۱۰ ثانیه بماند
    animationBehavior: AnimationBehavior.preserve,
  );

  @override
  void initState() {
    super.initState();
    _time.forward().whenComplete(() {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.pop(context, true);
      }
    });
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _time,
            builder: (context, _) {
              final t = _time.value * _phaseSeconds * 2;
              final act = t >= _phaseSeconds;
              final left = (_phaseSeconds * (act ? 2 : 1) - t)
                  .ceil()
                  .clamp(1, _phaseSeconds);
              final color =
                  act ? const Color(0xFF2FB8A6) : const Color(0xFFE0705A);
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
                    Text(act ? 'اگر اقدام کنی…' : 'اگر اقدام نکنی…',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: color,
                            fontSize: 20,
                            fontWeight: FontWeight.w900)),
                    const SizedBox(height: 12),
                    Expanded(
                      child: AnimatedSwitcher(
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
                          child: SizedBox.expand(
                              child: act ? widget.good : widget.bad),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(act ? widget.goodText : widget.badText,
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
                            fontSize: 28,
                            fontWeight: FontWeight.w900)),
                    TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: Colors.white70),
                      onPressed: () => Navigator.pop(context, true),
                      child: Text('رد کردن و شروع ${widget.task}'),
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
