import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../state/main_tab.dart';
import '../state/map_store.dart';
import 'camera.dart';
import 'draw_utils.dart';
import 'hit_registry.dart';
import 'map_interaction.dart';
import 'map_painter.dart';
import 'world_painter.dart' show WorldLayer;

class MapCanvas extends StatefulWidget {
  const MapCanvas({
    super.key,
    required this.cam,
    required this.boundsBox,
    required this.isResizeMode,
    required this.onEditMe,
    required this.onEditGoal,
    required this.onEditRing,
    required this.onEditAction,
    this.onTimeBranch,
    this.onShowBranchMenu,
    this.onWalkerPhotos,
    this.onFootStats,
    this.onBloomDay,
    this.onEditFootNote,
    this.isDark,
  });

  final CameraController cam;

  /// اگر داده شود (آسمانِ خودکار) به‌جای تمِ برنامه استفاده می‌شود
  final bool? isDark;
  final MapBoundsBox boundsBox;
  final bool Function() isResizeMode;
  final void Function() onEditMe;
  final void Function(String id) onEditGoal;
  final void Function(String id) onEditRing;
  final void Function(String hostId, String actionId) onEditAction;
  final void Function(String hostId, String actionId)? onTimeBranch;
  final void Function(String hostId, String actionId)? onShowBranchMenu;

  /// تپ روی پاها/قدم‌زن: کادر عکس‌ها (isWalker=true یعنی قدم‌زنِ خودِ هدف، actionId خالی)
  final void Function(String hostId, String actionId, bool isWalker)? onWalkerPhotos;

  /// تپ روی قدمِ شاخه: آمار دوره
  final void Function(String hostId, String actionId, String? jk)? onFootStats;
  final void Function(String hostId, String actionId, String? jk)? onBloomDay;
  final void Function(String hostId, String actionId, String jk)?
      onEditFootNote;

  @override
  State<MapCanvas> createState() => _MapCanvasState();
}

class _MapCanvasState extends State<MapCanvas>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  final NodeImageCache _images = NodeImageCache.shared; // مشترک؛ dispose نمی‌شه
  final HitRegistry _hits = HitRegistry();
  late final MapInteraction _touch;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6)..start();
    _touch = MapInteraction(
      cam: widget.cam,
      store: context.read<MapStore>(),
      hits: _hits,
      isResizeMode: widget.isResizeMode,
      onEditMe: widget.onEditMe,
      onEditGoal: widget.onEditGoal,
      onEditRing: widget.onEditRing,
      onEditAction: widget.onEditAction,
      onTimeBranch: widget.onTimeBranch,
      onShowBranchMenu: widget.onShowBranchMenu,
      onWalkerPhotos: widget.onWalkerPhotos,
      onFootStats: widget.onFootStats,
      onBloomDay: widget.onBloomDay,
      onEditFootNote: widget.onEditFootNote,
    );
    WidgetsBinding.instance.addObserver(this);
    // «دیده‌شدنِ رشد» ذخیره شود تا دفعه‌ی بعد انیمیشنِ تکراری نیاید
    final st = context.read<MapStore>();
    WorldLayer.onSeenChanged = st.touch;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) _touch.reset();
  }

  @override
  void dispose() {
    WorldLayer.onSeenChanged = null;
    WidgetsBinding.instance.removeObserver(this);
    _touch.reset();
    _touch.dispose();
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<MapStore>();
    final route = ModalRoute.of(context);
    return LayoutBuilder(builder: (context, box) {
      widget.cam.initCenter(Size(box.maxWidth, box.maxHeight));
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _touch.pointerDown,
        onPointerMove: _touch.pointerMove,
        onPointerUp: _touch.pointerUp,
        onPointerCancel: _touch.pointerCancel,
        onPointerSignal: (e) {
          if (e is PointerScrollEvent) _touch.scroll(e);
        },
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: MapPainter(
              isOnTop: () =>
                  (route?.isCurrent ?? true) && kMainTabIndex.value == 1,
              state: store.state,
              cam: widget.cam,
              time: _time,
              images: _images,
              boundsBox: widget.boundsBox,
              hits: _hits,
              isDark: widget.isDark ??
                  (Theme.of(context).brightness == Brightness.dark),
            ),
          ),
        ),
      );
    });
  }
}
