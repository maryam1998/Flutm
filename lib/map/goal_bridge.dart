import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// پلِ چوبیِ روی مسیرِ رسیدن به هدف، با نهرِ کوتاهی که از زیرش می‌گذرد.
class GoalBridge {
  GoalBridge._();

  static ui.Image? _img;
  static Future<void>? _loading;

  static Future<void> _load() async {
    try {
      final d = await rootBundle.load('assets/world/bridge_goal.png');
      final codec = await ui.instantiateImageCodec(
          d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      _img = (await codec.getNextFrame()).image;
    } catch (_) {}
  }

  static void paint(ui.Canvas c, ui.Path road, double roadW, {required bool dark}) {
    _loading ??= _load();
    final img = _img;
    if (img == null) return;
    final ms = road.computeMetrics().toList();
    if (ms.isEmpty) return;
    final m = ms.first;
    final w = roadW * 3.2;
    if (m.length < w * 1.4) return;
    final tg = m.getTangentForOffset(m.length * 0.55);
    if (tg == null) return;
    var v = tg.vector;
    if (v.dx < 0) v = -v;
    final o = tg.position;

    // نهر: عمود بر مسیر، با کمی پیچ
    final n = ui.Offset(-v.dy, v.dx);
    final a = o - n * (w * 0.85), b = o + n * (w * 0.85);
    final stream = ui.Path()
      ..moveTo(a.dx, a.dy)
      ..cubicTo(a.dx + n.dx * w * 0.5 + v.dx * w * 0.2, a.dy + n.dy * w * 0.5 + v.dy * w * 0.2,
          b.dx - n.dx * w * 0.5 - v.dx * w * 0.2, b.dy - n.dy * w * 0.5 - v.dy * w * 0.2,
          b.dx, b.dy);
    void line(ui.Color col, double sw) => c.drawPath(
        stream,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeCap = ui.StrokeCap.round
          ..strokeWidth = sw
          ..color = col);
    line(const ui.Color(0xFFE3C58A), w * 0.40);
    line(dark ? const ui.Color(0xFF35AFD6) : const ui.Color(0xFF45C4E8), w * 0.30);
    line(const ui.Color(0x8CA8E8F8), w * 0.10);

    // محورِ پل در تصویر حدودِ ۳۰ درجه است؛ برای مسیرِ رو به پایین آینه می‌شود
    final ang = math.atan2(v.dy, v.dx);
    final flip = ang > 0;
    const axis = math.pi / 6;
    final h = w * img.height / img.width;
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(flip ? ang - axis : ang + axis);
    if (flip) c.scale(-1, 1);
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.medium;
    if (dark) {
      paint.colorFilter =
          const ui.ColorFilter.mode(ui.Color(0xFFE0DCD4), ui.BlendMode.modulate);
    }
    c.drawImageRect(
        img,
        ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        ui.Rect.fromCenter(center: ui.Offset.zero, width: w, height: h),
        paint);
    c.restore();
  }
}
