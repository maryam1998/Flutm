import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../map/camera.dart';
import '../map/draw_utils.dart' show NodeImageCache, toFa;
import '../map/hit_registry.dart';
import '../map/map_painter.dart';
import '../map/world_painter.dart' show worldCutoffOrd;
import '../models/jalali.dart' show kJalaliMonths;
import '../models/map_models.dart';
import '../theme/web_palette.dart';

/// «رشدِ من»: نقشه در شروع در برابرِ امروز (حالتِ قبل و بعد) و تایم‌لاینِ رشد
/// (کشیدنِ اسلایدر یا پخشِ خودکار). فقط می‌خواند؛ چیزی در نقشه تغییر نمی‌کند.
class GrowthTimelinePage extends StatefulWidget {
  const GrowthTimelinePage({
    super.key,
    required this.state,
    required this.camX,
    required this.camY,
    required this.camScale,
    required this.isDark,
  });

  final MapState state;
  final double camX, camY, camScale;
  final bool isDark;

  @override
  State<GrowthTimelinePage> createState() => _GrowthTimelinePageState();
}

int _ord(String k) {
  final p = k.split('-');
  if (p.length != 3) return 0;
  return (int.tryParse(p[0]) ?? 0) * 10000 +
      (int.tryParse(p[1]) ?? 0) * 100 +
      (int.tryParse(p[2]) ?? 0);
}

void _collectDays(List<ActionNode> l, Set<String> out) {
  for (final a in l) {
    for (final e in a.time.entries) {
      final v = e.value;
      if (v is num && v > 0 && _ord(e.key) > 0) out.add(e.key);
    }
    _collectDays(a.children, out);
  }
}

double _secsUntil(List<ActionNode> l, int? cut) {
  var s = 0.0;
  for (final a in l) {
    for (final e in a.time.entries) {
      final v = e.value;
      if (v is! num) continue;
      if (cut != null && _ord(e.key) > cut) continue;
      s += v.toDouble();
    }
    s += _secsUntil(a.children, cut);
  }
  return s;
}

String _dateLabel(String jk) {
  final p = jk.split('-');
  if (p.length != 3) return jk;
  final y = int.tryParse(p[0]) ?? 0;
  final m = int.tryParse(p[1]) ?? 1;
  final d = int.tryParse(p[2]) ?? 1;
  final mn = (m >= 1 && m <= kJalaliMonths.length) ? kJalaliMonths[m - 1] : '';
  return '${toFa(d)} $mn ${toFa(y)}';
}

/// نقشه را با «سقفِ تاریخ» می‌کشد (فقط کارِ ثبت‌شده تا همان روز حساب می‌شود)
class _HistPainter extends CustomPainter {
  _HistPainter(this.inner, this.ord)
      : super(repaint: Listenable.merge([inner, ord]));
  final MapPainter inner;
  final ValueListenable<int?> ord;

  @override
  void paint(Canvas canvas, Size size) {
    worldCutoffOrd = ord.value;
    try {
      inner.paint(canvas, size);
    } finally {
      worldCutoffOrd = null;
    }
  }

  @override
  bool shouldRepaint(covariant _HistPainter old) => true;
}

class _RightPart extends CustomClipper<Rect> {
  _RightPart(this.x);
  final double x;
  @override
  Rect getClip(Size size) => Rect.fromLTRB(x, 0, size.width, size.height);
  @override
  bool shouldReclip(covariant _RightPart old) => old.x != x;
}

class _GrowthTimelinePageState extends State<GrowthTimelinePage>
    with TickerProviderStateMixin {
  final cam = CameraController();
  final ValueNotifier<double> _time = ValueNotifier(0);
  late final Ticker _ticker;
  late final AnimationController _play;
  final ValueNotifier<int?> _pastOrd = ValueNotifier<int?>(null);
  final ValueNotifier<int?> _todayOrd = ValueNotifier<int?>(null);
  late final _HistPainter _pastP;
  late final _HistPainter _todayP;
  late final List<String> _days;

  int _idx = 0;
  int _mode = 0; // ۰ = قبل و بعد، ۱ = تایم‌لاین
  double _f = 0.5; // جای خطِ جداکننده از چپ (۰..۱)؛ سمتِ راست = گذشته
  double _lastScale = 1;
  late final double _totalHours;

  @override
  void initState() {
    super.initState();
    cam.setView(widget.camX, widget.camY, widget.camScale);
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6)..start();
    final set = <String>{};
    for (final g in widget.state.goals) {
      _collectDays(g.actions, set);
    }
    for (final r in widget.state.rings) {
      _collectDays(r.actions, set);
    }
    _days = set.toList()..sort((a, b) => _ord(a).compareTo(_ord(b)));
    var secs = 0.0;
    for (final g in widget.state.goals) {
      secs += _secsUntil(g.actions, null);
    }
    for (final r in widget.state.rings) {
      secs += _secsUntil(r.actions, null);
    }
    _totalHours = secs / 3600.0;
    if (_days.isNotEmpty) _pastOrd.value = _ord(_days.first);

    _pastP = _HistPainter(_inner(), _pastOrd);
    _todayP = _HistPainter(_inner(), _todayOrd);

    _play = AnimationController(
        vsync: this, duration: const Duration(seconds: 14))
      ..addListener(() {
        if (_days.length < 2) return;
        final i = (_play.value * (_days.length - 1)).round();
        if (i != _idx) _setIdx(i);
      })
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed || s == AnimationStatus.dismissed) {
          if (mounted) setState(() {});
        }
      });
  }

  MapPainter _inner() => MapPainter(
        isOnTop: null,
        state: widget.state,
        cam: cam,
        time: _time,
        images: NodeImageCache.shared,
        boundsBox: MapBoundsBox(),
        hits: HitRegistry(),
        isDark: widget.isDark,
      );

  void _setIdx(int i) {
    setState(() => _idx = i.clamp(0, _days.length - 1));
    _pastOrd.value = _ord(_days[_idx]);
  }

  @override
  void dispose() {
    _play.dispose();
    _ticker.dispose();
    _time.dispose();
    _pastOrd.dispose();
    _todayOrd.dispose();
    super.dispose();
  }

  double _hoursAt(int ord) {
    var s = 0.0;
    for (final g in widget.state.goals) {
      s += _secsUntil(g.actions, ord);
    }
    for (final r in widget.state.rings) {
      s += _secsUntil(r.actions, ord);
    }
    return s / 3600.0;
  }

  String _hoursText(double h) {
    if (h < 0.05) return '۰ ساعت';
    if (h < 10) return '${toFa(h.toStringAsFixed(1))} ساعت';
    return '${toFa(h.round())} ساعت';
  }

  void _togglePlay() {
    if (_days.length < 2) return;
    if (_play.isAnimating) {
      _play.stop();
      setState(() {});
      return;
    }
    setState(() {
      _mode = 1;
      _f = 0.0;
    });
    if (_idx >= _days.length - 1) {
      _play.value = 0;
      _setIdx(0);
    } else {
      _play.value = _idx / (_days.length - 1);
    }
    _play.forward();
    setState(() {});
  }

  Widget _chip(String text, WebPalette wp, {bool strong = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: wp.panelBg.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: wp.panelBorder),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.5,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
            color: wp.textMain,
          ),
        ),
      );

  Widget _modeBtn(String label, int m, WebPalette wp) {
    final on = _mode == m;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          _play.stop();
          setState(() {
            _mode = m;
            _f = m == 0 ? 0.5 : 0.0;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: on ? const Color(0xFFC9962B) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: on ? Colors.white : wp.textMain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wp = widget.isDark ? WebPalette.dark : WebPalette.light;
    final bg = widget.isDark ? wp.bg1 : Colors.white;
    final hasDays = _days.isNotEmpty;
    final pastOrd = hasDays ? _ord(_days[_idx]) : 0;
    final pastHours = hasDays ? _hoursAt(pastOrd) : 0.0;
    final gained = (_totalHours - pastHours).clamp(0.0, 1e9).toDouble();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bg,
        body: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          cam.view = Size(w, h);
          final divX = _f * w;
          return Stack(
            fit: StackFit.expand,
            children: [
              // امروز (زیر)
              RepaintBoundary(
                child: CustomPaint(size: Size.infinite, painter: _todayP),
              ),
              // گذشته (روی، سمتِ راستِ خطِ جداکننده)
              if (hasDays)
                ClipRect(
                  clipper: _RightPart(divX),
                  child: RepaintBoundary(
                    child: ColoredBox(
                      color: bg,
                      child: CustomPaint(
                          size: Size.infinite, painter: _pastP),
                    ),
                  ),
                ),
              // حرکت و زومِ نقشه (هر دو لایه با هم)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onScaleStart: (_) => _lastScale = 1,
                  onScaleUpdate: (d) {
                    if (d.pointerCount >= 2) {
                      final k = d.scale / _lastScale;
                      _lastScale = d.scale;
                      cam.zoomAt(d.localFocalPoint, k);
                    }
                    cam.panBy(d.focalPointDelta);
                  },
                ),
              ),
              // خطِ جداکننده‌ی قبل/بعد
              if (hasDays && _mode == 0)
                Positioned(
                  left: divX - 22,
                  top: 0,
                  bottom: 0,
                  width: 44,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragUpdate: (d) => setState(() {
                      _f = ((divX + d.delta.dx) / w).clamp(0.02, 0.98).toDouble();
                    }),
                    child: Center(
                      child: Container(
                        width: 3,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 6),
                          ],
                        ),
                        child: OverflowBox(
                          maxWidth: 40,
                          maxHeight: 40,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFC9962B),
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.compare_arrows,
                                size: 20, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // نوارِ بالا
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Material(
                              color: wp.panelBg,
                              shape: CircleBorder(
                                  side: BorderSide(color: wp.panelBorder)),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () => Navigator.of(context).maybePop(),
                                child: SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Icon(Icons.arrow_forward,
                                      size: 20, color: wp.textMain),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'رشدِ نقشه‌ی من 🌱',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: wp.textMain,
                                  shadows: [
                                    Shadow(
                                        color: bg.withValues(alpha: 0.9),
                                        blurRadius: 6),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (hasDays) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: wp.panelBg.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: wp.panelBorder),
                            ),
                            child: Row(
                              children: [
                                _modeBtn('قبل و بعد', 0, wp),
                                _modeBtn('تایم‌لاین رشد', 1, wp),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              // راست = گذشته (فارسی از راست خوانده می‌شود)
                              _chip(
                                  'قبل · ${_dateLabel(_days[_idx])}\n${_hoursText(pastHours)} کار',
                                  wp,
                                  strong: true),
                              if (_mode == 0)
                                _chip(
                                    'امروز\n${_hoursText(_totalHours)} کار', wp,
                                    strong: true),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              // پایین: اسلایدر، خلاصه، پخش
              Positioned(
                left: 12,
                right: 12,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      decoration: BoxDecoration(
                        color: wp.panelBg.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: wp.panelBorder),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 24,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: !hasDays
                          ? Text(
                              'هنوز تمرینی ثبت نشده. بعد از چند روز تمرین، رشدِ نقشه‌ات را اینجا می‌بینی 🌱',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.8,
                                  color: wp.textMain),
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  gained < 0.05
                                      ? 'این همان امروزِ توست؛ اسلایدر را به عقب ببر.'
                                      : 'از ${_dateLabel(_days[_idx])} تا امروز: ${_hoursText(gained)} کار ثبت کرده‌ای، در ${toFa(_days.length)} روزِ فعال. این‌ها همه‌اش را خودت ساخته‌ای ✨',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      fontSize: 12,
                                      height: 1.8,
                                      color: wp.textMain),
                                ),
                                if (_days.length > 1)
                                  Row(
                                    children: [
                                      IconButton(
                                        onPressed: _togglePlay,
                                        icon: Icon(
                                          _play.isAnimating
                                              ? Icons.pause_circle_filled
                                              : Icons.play_circle_fill,
                                          size: 34,
                                          color: const Color(0xFFC9962B),
                                        ),
                                      ),
                                      Expanded(
                                        child: Directionality(
                                          // چپ = شروع، راست = امروز ← برعکسِ
                                          // خواندنِ فارسی نشود: راست = شروع
                                          textDirection: TextDirection.rtl,
                                          child: Slider(
                                            value: _idx.toDouble(),
                                            min: 0,
                                            max: (_days.length - 1).toDouble(),
                                            divisions: _days.length - 1,
                                            activeColor:
                                                const Color(0xFFC9962B),
                                            onChangeStart: (_) {
                                              _play.stop();
                                            },
                                            onChanged: (v) => _setIdx(v.round()),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
