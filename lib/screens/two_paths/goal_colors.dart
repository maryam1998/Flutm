import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/app_prefs.dart';
import '../../services/floating_timer.dart';

/// رنگِ گرادیانیِ دلخواهِ هر هدف، کار و زیرشاخه
const kGradients = [
  [Color(0xFF0F766E), Color(0xFF22C55E)],
  [Color(0xFF1D4ED8), Color(0xFF06B6D4)],
  [Color(0xFF4338CA), Color(0xFFA855F7)],
  [Color(0xFF7E22CE), Color(0xFFEC4899)],
  [Color(0xFFBE123C), Color(0xFFFB7185)],
  [Color(0xFFC2410C), Color(0xFFF59E0B)],
  [Color(0xFFA16207), Color(0xFFEAB308)],
  [Color(0xFF9D174D), Color(0xFFF97316)],
  [Color(0xFF0E7490), Color(0xFF6366F1)],
  [Color(0xFF334155), Color(0xFF64748B)],
];

/// گرادیان از یک رنگِ دلخواه: رنگِ انتخابی + هم‌خانواده‌ی روشن‌ترش
List<Color> _gradientOf(Color c) {
  final h = HSVColor.fromColor(c);
  // سفید و خاکستریِ خیلی روشن روشن‌تر نمی‌شوند، پس به سمتِ نقره‌ای می‌روند
  if (h.saturation < 0.08 && h.value > 0.75) {
    return [c, Color.lerp(c, const Color(0xFF94A3B8), 0.55)!];
  }
  final dim = h.value < 0.75;
  final end = h
      .withHue((h.hue + 35) % 360)
      .withValue(dim ? h.value + 0.25 : h.value)
      .withSaturation(dim ? h.saturation : h.saturation * 0.55);
  return [c, end.toColor()];
}

/// رنگ‌های پایه‌ی آماده
const _kSolids = [
  Color(0xFFFF0000),
  Color(0xFF00FFFF),
  Color(0xFF0000FF),
  Color(0xFF00FF00),
  Color(0xFFFF00FF),
  Color(0xFFFFFF00),
  Color(0xFF000000),
  Color(0xFFFFFFFF),
  Color(0xFF9E9E9E),
  Color(0xFFF48FB1),
  Color(0xFF9C27B0),
  Color(0xFFFF9800),
];

class GoalColors {
  static const _key = 'two_paths_colors_v1';
  static final changes = ValueNotifier<int>(0);
  static Map<String, int> _map = {};

  static String goal(String name) => 'goal:$name';

  /// null یعنی کاربر هنوز رنگی انتخاب نکرده (ظاهرِ قبلی می‌ماند)
  static List<Color>? of(String id) {
    final i = _map[id];
    if (i == null || i < 0) return null;
    if (i < kGradients.length) return kGradients[i];
    // مقدارِ بزرگ‌تر یعنی رنگِ دلخواه (ARGB)
    return i < 0xFF000000 ? null : _gradientOf(Color(i));
  }

  static LinearGradient? gradient(String id, [double alpha = 1]) {
    final c = of(id);
    if (c == null) return null;
    return LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [for (final x in c) x.withValues(alpha: alpha)]);
  }

  /// رنگِ خوانا برای متن و آیکون در تمِ روشن و تیره
  static Color? text(BuildContext context, String id) {
    final c = of(id);
    if (c == null) return null;
    return Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(c[1], Colors.white, 0.4)
        : Color.lerp(c[0], Colors.black, 0.2);
  }

  static Future<void> load() async {
    final p = await AppPrefs.getInstance();
    try {
      final m = jsonDecode(p.getString(_key) ?? '{}') as Map<String, dynamic>;
      _map = {for (final e in m.entries) e.key: (e.value as num).toInt()};
    } catch (_) {
      _map = {};
    }
    changes.value++;
  }

  static Future<void> _save() async {
    changes.value++;
    final p = await AppPrefs.getInstance();
    await p.setString(_key, jsonEncode(_map));
    await FloatingTimer.syncColors();
  }

  /// گرادیانِ ذخیره‌شده‌ی همه‌ی کارها، برای دکمه‌ی شناورِ اندروید
  static Future<String> export() async {
    final p = await AppPrefs.getInstance();
    try {
      final m = jsonDecode(p.getString(_key) ?? '{}') as Map<String, dynamic>;
      final out = <String, List<int>>{};
      for (final e in m.entries) {
        final i = (e.value as num).toInt();
        final c = i >= 0 && i < kGradients.length
            ? kGradients[i]
            : (i >= 0xFF000000 ? _gradientOf(Color(i)) : null);
        if (c != null) out[e.key] = [for (final x in c) x.toARGB32()];
      }
      return jsonEncode(out);
    } catch (_) {
      return '{}';
    }
  }

  /// بعد از تغییرِ اسم، رنگ (و رنگِ زیرشاخه‌ها) حفظ می‌شود
  static Future<void> rename(String from, String to) async {
    _map = {
      for (final e in _map.entries)
        e.key == from || e.key.startsWith('$from › ')
            ? to + e.key.substring(from.length)
            : e.key: e.value
    };
    await _save();
  }

  static Future<void> pick(BuildContext context, String id) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (_) => _ColorDialog(_map[id]),
    );
    if (picked == null) return;
    if (picked < 0) {
      _map.remove(id);
    } else {
      _map[id] = picked;
    }
    await _save();
  }
}

/// پنجره‌ی انتخابِ رنگ: رنگ‌های آماده و حالتِ پیشرفته
class _ColorDialog extends StatefulWidget {
  const _ColorDialog(this.current);
  final int? current;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  bool _advanced = false;
  late int? _value = widget.current;
  late HSVColor _hsv = HSVColor.fromColor(_color);

  Color get _color {
    final v = _value;
    if (v == null || v < 0) return const Color(0xFFC99A2E);
    return v < kGradients.length ? kGradients[v][0] : Color(v);
  }

  void _select(int v) => setState(() {
        _value = v;
        _hsv = HSVColor.fromColor(_color);
      });

  void _slide(HSVColor c) => setState(() {
        _hsv = c;
        _value = c.toColor().toARGB32();
      });

  Widget _swatch(int v, List<Color> colors, double size, bool circle) =>
      GestureDetector(
        onTap: () => _select(v),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
              shape: circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: circle ? null : BorderRadius.circular(8),
              border: Border.all(color: Colors.black26),
              gradient: LinearGradient(colors: colors)),
          child: _value == v
              ? Icon(Icons.check,
                  color: colors[0].computeLuminance() > 0.5
                      ? Colors.black
                      : Colors.white)
              : null,
        ),
      );

  Widget _slider(String label, double width, double pos, List<Color> colors,
      ValueChanged<double> onChanged) {
    void at(double dx) =>
        onChanged(((dx - 13) / (width - 26)).clamp(0.0, 1.0));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, textDirection: TextDirection.rtl),
        const SizedBox(height: 6),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => at(d.localPosition.dx),
          onHorizontalDragStart: (d) => at(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
          child: SizedBox(
            width: width,
            height: 28,
            child: Stack(children: [
              Positioned.fill(
                top: 2,
                bottom: 2,
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        border: Border.all(color: Colors.black26),
                        gradient: LinearGradient(colors: colors))),
              ),
              Positioned(
                left: pos * (width - 26),
                top: 1,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Colors.black45, blurRadius: 4)
                      ]),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.sizeOf(context).width - 128).clamp(200.0, 300.0);
    final size = (w - 30) / 4;
    final hex =
        '#${_color.toARGB32().toRadixString(16).substring(2).toUpperCase()}';
    return AlertDialog(
      title: const Text('انتخابِ رنگ', textDirection: TextDirection.rtl),
      content: SizedBox(
        width: w,
        child: SingleChildScrollView(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_advanced) ...[
                _slider(
                    'فام (Hue)',
                    w,
                    _hsv.hue / 360,
                    [
                      for (var h = 0; h <= 360; h += 60)
                        HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor()
                    ],
                    (t) => _slide(_hsv.withHue(t * 360))),
                _slider(
                    'اشباع (Saturation)',
                    w,
                    _hsv.saturation,
                    [
                      _hsv.withSaturation(0).toColor(),
                      _hsv.withSaturation(1).toColor()
                    ],
                    (t) => _slide(_hsv.withSaturation(t))),
                _slider(
                    'روشنایی (Value)',
                    w,
                    _hsv.value,
                    [Colors.black, _hsv.withValue(1).toColor()],
                    (t) => _slide(_hsv.withValue(t))),
              ] else ...[
                Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (var i = 0; i < kGradients.length; i++)
                        _swatch(i, kGradients[i], (w - 40) / 5, true),
                    ]),
                const SizedBox(height: 14),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final c in _kSolids)
                    _swatch(c.toARGB32(), _gradientOf(c), size, false),
                ]),
              ],
              const SizedBox(height: 14),
              Row(children: [
                TextButton(
                    onPressed: () => setState(() => _advanced = !_advanced),
                    child: Text(_advanced ? 'رنگ‌های آماده' : 'پیشرفته')),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('رنگ انتخاب‌شده',
                            textDirection: TextDirection.rtl),
                        Text(hex),
                      ]),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          colors: _value != null &&
                                  _value! >= 0 &&
                                  _value! < kGradients.length
                              ? kGradients[_value!]
                              : _gradientOf(_color)),
                      border: Border.all(color: Colors.black26),
                      borderRadius: BorderRadius.circular(8)),
                ),
              ]),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, -1),
            child: const Text('رنگِ پیش‌فرض')),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('لغو')),
        TextButton(
            onPressed: () => Navigator.pop(context, _value),
            child: const Text('تأیید')),
      ],
    );
  }
}

/// دکمه‌ی پالتِ رنگ
class PaletteButton extends StatelessWidget {
  const PaletteButton(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'انتخابِ رنگ',
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.palette_outlined,
            size: 18, color: GoalColors.text(context, id)),
        onPressed: () => GoalColors.pick(context, id),
      );
}
