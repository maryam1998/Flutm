import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/app_prefs.dart';
import '../../services/media_blob.dart';
import '../../theme/web_palette.dart';
import 'visual_scenes.dart';

/// سطرهای «نمای تصویری» جدولِ آینه‌ی تصمیم: برای هر خانه یک قابِ عکس.
/// مقدارِ هر قاب: `scene:<id>` (تصویرِ آماده) یا `mblob:...` (عکسِ کاربر).
const _imagesKey = 'two_paths_images_v1';
const _scene = 'scene:';

const Map<String, (String, String)> _labels = {
  'آزادی و محل زندگی': ('🏠', 'محل زندگی'),
  'کرامت و احترام': ('🛡️', 'احترام'),
  'استقلال مالی': ('💰', 'پول'),
  'آینده و خانواده': ('👨‍👩‍👧', 'خانواده'),
  'کار و مهارت': ('💻', 'کار'),
};

/// صحنه‌ی پیشنهادی برای پرامپت: (اقدام کنم، اقدام نکنم)
const Map<String, (String, String)> _promptScenes = {
  'آزادی و محل زندگی': (
    'a person walking freely in a bright open city at sunrise, airport or new apartment, hopeful',
    'a small dim bedroom with closed curtains, a person sitting alone on the bed, stuck',
  ),
  'کرامت و احترام': (
    'a confident professional being listened to and respected by colleagues in a modern office',
    'a person feeling small and belittled, looking down, cold muted light',
  ),
  'استقلال مالی': (
    'a calm person paying with ease, growing savings, warm natural light',
    'an empty wallet and unpaid bills on a table, worried hands',
  ),
  'آینده و خانواده': (
    'a warm independent home with lights on, loved ones sharing a meal',
    'a person alone by a rainy window while time passes',
  ),
  'کار و مهارت': (
    'a developer in an international video job interview, portfolio on screen, bright desk',
    'a developer coding late at night in a dark room, unpublished projects, isolated',
  ),
};

Future<Map<String, dynamic>> _readImages() async {
  final s = await AppPrefs.getInstance();
  try {
    return jsonDecode(s.getString(_imagesKey) ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return <String, dynamic>{};
  }
}

/// عکس‌های یک هدف: «کلیدِ سطر|act یا no» ← مقدارِ قاب
Future<Map<String, String>> loadMirrorImages(String goal) async {
  final g = (await _readImages())[goal];
  return {
    if (g is Map)
      for (final e in g.entries) '${e.key}': '${e.value}',
  };
}

/// تصویرِ داخلِ قاب؛ null یعنی قاب خالی است
Widget? mirrorPicture(String? value, Uint8List? bytes) {
  if (value == null) return null;
  if (value.startsWith(_scene)) {
    final id = value.substring(_scene.length);
    for (final s in kVisualScenes) {
      if (s.id == id) return SvgPicture.string(s.svg, fit: BoxFit.cover);
    }
    return null;
  }
  if (bytes == null) return null;
  return Image.memory(bytes,
      fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 900);
}

/// تصویرِ پیش‌فرض وقتی کاربر هنوز برای این بُعد عکسی نگذاشته
String mirrorDefaultScene(String dim, bool act) {
  final side = kVisualScenes.where((s) => s.act == act);
  final match = side.where((s) => s.dim == dim);
  return '$_scene${(match.isEmpty ? side.first : match.first).id}';
}

class VisualRows extends StatefulWidget {
  const VisualRows({
    super.key,
    required this.goal,
    required this.dims,
    required this.rowKeys,
    required this.act,
    required this.no,
    required this.showText,
    required this.actTint,
    required this.noTint,
    required this.line,
    required this.onEditRow,
  });

  final String goal;
  final List<String> dims, rowKeys, act, no;
  final bool showText;
  final Color actTint, noTint, line;
  final void Function(int) onEditRow;

  @override
  State<VisualRows> createState() => _VisualRowsState();
}

class _VisualRowsState extends State<VisualRows> {
  Map<String, String> _images = {};
  final _bytes = <String, Uint8List?>{};
  bool _curtain = false; // false = کنار هم، true = پرده
  final _split = <int, double>{}; // جای پرده‌ی هر کارت (سهمِ تصویرِ رکود)

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final images = await loadMirrorImages(widget.goal);
    for (final v in images.values) {
      if (MediaBlob.isRef(v)) _bytes[v] = await MediaBlob.readBytes(v);
    }
    if (mounted) setState(() => _images = images);
  }

  /// value = null یعنی حذف
  Future<void> _set(String slot, String? value) async {
    final all = await _readImages();
    final g = <String, dynamic>{
      if (all[widget.goal] is Map) ...all[widget.goal] as Map,
    };
    final old = g[slot];
    if (value == null) {
      g.remove(slot);
    } else {
      g[slot] = value;
    }
    all[widget.goal] = g;
    final s = await AppPrefs.getInstance();
    await s.setString(_imagesKey, jsonEncode(all));
    if (old is String && old != value && MediaBlob.isRef(old)) {
      await MediaBlob.delete(old);
    }
    if (mounted) {
      setState(() => _images = {for (final e in g.entries) e.key: '${e.value}'});
    }
  }

  Future<void> _pick(String slot, ImageSource source) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final f = await ImagePicker().pickImage(
          source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      final png = bytes.length > 1 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final ref = await MediaBlob.saveBytes(bytes,
          name: png ? 'mirror.png' : 'mirror.jpg',
          mime: png ? 'image/png' : 'image/jpeg');
      _bytes[ref] = bytes;
      await _set(slot, ref);
    } catch (e) {
      debugPrint('VisualRows pick failed: $e');
      messenger.showSnackBar(const SnackBar(content: Text('عکس اضافه نشد')));
    }
  }

  Future<void> _menu(int i, bool act, String slot) async {
    final canCamera = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final has = _images[slot] != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) {
        Widget item(String id, IconData icon, String title) => ListTile(
              leading: Icon(icon),
              title: Text(title),
              onTap: () => Navigator.pop(ctx, id),
            );
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                item('gallery', Icons.photo_library_outlined, 'آپلود از گالری'),
                if (canCamera)
                  item('camera', Icons.photo_camera_outlined, 'گرفتن با دوربین'),
                item('library', Icons.collections_outlined,
                    'انتخاب از کتابخانه‌ی آماده'),
                item('prompt', Icons.auto_awesome_outlined,
                    'ساخت تصویر با پرامپت'),
                if (has) item('delete', Icons.delete_outline, 'حذف تصویر'),
              ]),
            ),
          ),
        );
      },
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'gallery':
        await _pick(slot, ImageSource.gallery);
      case 'camera':
        await _pick(slot, ImageSource.camera);
      case 'library':
        await _library(i, act, slot);
      case 'prompt':
        await _prompt(i, act, slot);
      case 'delete':
        await _set(slot, null);
    }
  }

  Future<void> _library(int i, bool act, String slot) async {
    final dim = widget.dims[i];
    // تصویرهای همین بُعد اول می‌آیند
    final side = kVisualScenes.where((s) => s.act == act);
    final list = [
      ...side.where((s) => s.dim == dim),
      ...side.where((s) => s.dim != dim),
    ];
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.65,
            child: GridView.count(
              crossAxisCount: 2,
              padding: const EdgeInsets.all(12),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.1,
              children: [
                for (final s in list)
                  InkWell(
                    onTap: () => Navigator.pop(ctx, s.id),
                    child: Column(children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SvgPicture.string(s.svg,
                              width: double.infinity, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12)),
                    ]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (id != null && mounted) await _set(slot, '$_scene$id');
  }

  Future<void> _prompt(int i, bool act, String slot) async {
    final messenger = ScaffoldMessenger.of(context);
    final text = act ? widget.act[i] : widget.no[i];
    final scenes = _promptScenes[widget.dims[i]];
    final scene = scenes == null
        ? (act
            ? 'a person feeling free and relieved, warm light'
            : 'a person facing their fear alone, muted light')
        : (act ? scenes.$1 : scenes.$2);
    final prompt =
        'Photorealistic emotional photograph, 4:3, no text in image: $scene. '
        'Personal context (Persian): $text';
    final upload = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('ساخت تصویر با پرامپت'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text(
                  'پرامپت را کپی کن، در ابزارِ ساختِ تصویر عکس بساز و بعد همین‌جا آپلودش کن.'),
              const SizedBox(height: 10),
              SelectableText(prompt, textDirection: TextDirection.ltr),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: prompt));
                messenger.showSnackBar(
                    const SnackBar(content: Text('پرامپت کپی شد')));
              },
              child: const Text('کپی'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('آپلود عکس'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('بستن'),
            ),
          ],
        ),
      ),
    );
    if (upload == true && mounted) await _pick(slot, ImageSource.gallery);
  }

  String _slot(int i, bool act) => '${widget.rowKeys[i]}|${act ? 'act' : 'no'}';

  static const _move = Color(0xFF178A7C);
  static const _stay = Color(0xFF8C5A43);

  /// یک طرف: عکس یا قابِ خالی با +
  Widget _side(int i, bool act, {Alignment plus = Alignment.center}) {
    final value = _images[_slot(i, act)];
    final picture = mirrorPicture(value, _bytes[value]);
    if (picture != null) return SizedBox.expand(child: picture);
    final color = act ? _move : _stay;
    return ColoredBox(
      color: act ? widget.actTint : widget.noTint,
      child: CustomPaint(
        painter: _Dashed(color.withValues(alpha: 0.6)),
        child: Align(
            alignment: plus, child: Icon(Icons.add, size: 30, color: color)),
      ),
    );
  }

  Widget _badge(String text, Color color) => IgnorePointer(
        child: Container(
          margin: const EdgeInsets.all(6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(10)),
          child: Text(text,
              textDirection: TextDirection.rtl,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w800)),
        ),
      );

  Widget _round(WebPalette pal, Widget child) => Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pal.paper,
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
        ),
        child: child,
      );

  /// دو عکسِ چسبیده به هم با خطِ وسط و VS (راست = اقدام، چپ = رکود)
  Widget _versus(WebPalette pal, int i) {
    Widget tap(bool act) => Expanded(
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _menu(i, act, _slot(i, act)),
              child: Stack(fit: StackFit.expand, children: [
                _side(i, act),
                Align(
                  alignment:
                      act ? Alignment.bottomRight : Alignment.bottomLeft,
                  child: _badge(act ? 'اقدام' : 'رکود', act ? _move : _stay),
                ),
              ]),
            ),
          ),
        );
    return Stack(alignment: Alignment.center, children: [
      Row(
        textDirection: TextDirection.ltr,
        children: [
          tap(false),
          const SizedBox(width: 2),
          tap(true),
        ],
      ),
      IgnorePointer(
        child: _round(
            pal,
            Text('VS',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: pal.textMain))),
      ),
    ]);
  }

  /// پرده: دستگیره به چپ کشیده شود، آینده‌ی خوب بیشتر دیده می‌شود
  Widget _curtainView(WebPalette pal, int i) {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final p = _split[i] ?? 0.5;
        void move(Offset at) =>
            setState(() => _split[i] = (at.dx / w).clamp(0.0, 1.0).toDouble());
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => move(d.localPosition),
          onHorizontalDragUpdate: (d) => move(d.localPosition),
          child: Stack(fit: StackFit.expand, children: [
            _side(i, true, plus: const Alignment(0.5, 0)),
            ClipRect(
              clipper: _LeftPart(p),
              child: _side(i, false, plus: const Alignment(-0.5, 0)),
            ),
            Align(
              alignment: Alignment.bottomRight,
              child: _badge('مسیر اقدام', _move),
            ),
            if (p > 0.3)
              Align(
                alignment: Alignment.bottomLeft,
                child: _badge('مسیر رکود', _stay),
              ),
            Positioned(
              left: w * p - 1.5,
              top: 0,
              bottom: 0,
              width: 3,
              child: const ColoredBox(color: Colors.white),
            ),
            Positioned(
              left: (w * p - 17).clamp(0.0, w - 34).toDouble(),
              top: 0,
              bottom: 0,
              child: Center(
                child: _round(
                    pal, Icon(Icons.code, size: 20, color: pal.textMain)),
              ),
            ),
          ]),
        );
      }),
    );
  }

  /// هر سطر یک کارتِ مستقل
  Widget _rowCard(WebPalette pal, int i) {
    final (emoji, _) = _labels[widget.dims[i]] ?? ('😟', 'ترس');
    Widget text(bool act) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Text(act ? widget.act[i] : widget.no[i],
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                    fontSize: 12, height: 1.6, color: pal.textMain)),
          ),
        );
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 10, 8, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: pal.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: widget.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onEditRow(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              child: Text('$emoji ${widget.dims[i]}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: pal.textMain)),
            ),
          ),
          _curtain ? _curtainView(pal, i) : _versus(pal, i),
          if (_curtain)
            Row(
              textDirection: TextDirection.ltr,
              children: [
                for (final act in const [false, true])
                  Expanded(
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                          foregroundColor: act ? _move : _stay),
                      onPressed: () => _menu(i, act, _slot(i, act)),
                      icon: const Icon(Icons.add_photo_alternate_outlined,
                          size: 18),
                      label: Text(act ? 'عکسِ اقدام' : 'عکسِ رکود'),
                    ),
                  ),
              ],
            ),
          if (widget.showText)
            Row(
              textDirection: TextDirection.ltr,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text(false), text(true)],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Center(
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('کنار هم')),
                  ButtonSegment(value: true, label: Text('پرده')),
                ],
                selected: {_curtain},
                onSelectionChanged: (s) => setState(() => _curtain = s.first),
              ),
            ),
          ),
          for (var i = 0; i < widget.dims.length; i++) _rowCard(pal, i),
        ],
      ),
    );
  }
}

/// بخشِ چپِ تصویر (برای پرده)
class _LeftPart extends CustomClipper<Rect> {
  const _LeftPart(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftPart old) => old.fraction != fraction;
}

/// حاشیه‌ی خط‌چینِ قابِ خالی
class _Dashed extends CustomPainter {
  const _Dashed(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1), const Radius.circular(12)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color;
}
