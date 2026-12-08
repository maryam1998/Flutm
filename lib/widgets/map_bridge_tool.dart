import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../map/camera.dart';
import '../map/user_bridges.dart';
import '../state/map_store.dart';

/// دکمه‌ی «پل» کنارِ نقشه: لمسِ مسیر = گذاشتنِ پل، کشیدن = جابه‌جایی، لمسِ پل = حذف
class MapBridgeTool extends StatefulWidget {
  const MapBridgeTool({super.key, required this.cam});
  final CameraController cam;

  @override
  State<MapBridgeTool> createState() => _MapBridgeToolState();
}

class _MapBridgeToolState extends State<MapBridgeTool> {
  bool _on = false;
  int? _drag;

  List<dynamic> _list(MapStore s) {
    final v = s.state.extra['bridges'];
    return v is List ? List<dynamic>.from(v) : <dynamic>[];
  }

  void _set(MapStore s, List<dynamic> l) {
    s.state.extra['bridges'] = l;
    s.changed();
  }

  int? _hit(List<dynamic> l, Offset world) {
    for (var i = l.length - 1; i >= 0; i--) {
      final b = l[i];
      if (b is! Map) continue;
      final tg = UserBridges.tangent(
          '${b['key']}', (b['t'] as num?)?.toDouble() ?? 0.5);
      if (tg != null &&
          (tg.position - world).distance < UserBridges.width * 0.5) {
        return i;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<MapStore>();
    final cam = widget.cam;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(children: [
      if (_on)
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final w = cam.screenToWorld(d.localPosition);
              final l = _list(store);
              final i = _hit(l, w);
              if (i != null) {
                l.removeAt(i);
              } else {
                final s = UserBridges.snap(w, 60 / cam.scale);
                if (s == null) return;
                l.add({'key': s.key, 't': s.t});
              }
              _set(store, l);
            },
            onPanStart: (d) => _drag =
                _hit(_list(store), cam.screenToWorld(d.localPosition)),
            onPanUpdate: (d) {
              final i = _drag;
              if (i == null) {
                cam.panBy(d.delta);
                return;
              }
              final s = UserBridges.snap(
                  cam.screenToWorld(d.localPosition), 90 / cam.scale);
              final l = _list(store);
              if (s == null || i >= l.length) return;
              l[i] = {'key': s.key, 't': s.t};
              _set(store, l);
            },
            onPanEnd: (_) => _drag = null,
          ),
        ),
      if (_on)
        Positioned(
          top: top + 20,
          left: 70,
          right: 70,
          child: const IgnorePointer(
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: Text('لمسِ مسیر: پل · کشیدن: جابه‌جایی · لمسِ پل: حذف',
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11)),
              ),
            ),
          ),
        ),
      Positioned(
        left: 16,
        top: top + 68,
        child: GestureDetector(
          onTap: () => setState(() => _on = !_on),
          child: Container(
            width: 46,
            height: 46,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _on ? const Color(0xFF2D6A4F) : const Color(0xE6FFF8E6),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 12,
                    offset: Offset(0, 4)),
              ],
            ),
            child: _on
                ? const Icon(Icons.check_rounded, color: Colors.white)
                : Image.asset('assets/world/bridge_wood.png'),
          ),
        ),
      ),
    ]);
  }
}
