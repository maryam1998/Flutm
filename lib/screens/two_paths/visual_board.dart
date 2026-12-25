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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _readAll() async {
    final s = await AppPrefs.getInstance();
    try {
      return jsonDecode(s.getString(_imagesKey) ?? '{}')
          as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _load() async {
    final g = (await _readAll())[widget.goal];
    final images = <String, String>{
      if (g is Map)
        for (final e in g.entries) '${e.key}': '${e.value}',
    };
    for (final v in images.values) {
      if (MediaBlob.isRef(v)) _bytes[v] = await MediaBlob.readBytes(v);
    }
    if (mounted) setState(() => _images = images);
  }

  /// value = null یعنی حذف
  Future<void> _set(String slot, String? value) async {
    final all = await _readAll();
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

  Widget _halves(Widget act, Widget no) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: act),
            Container(width: 1, color: widget.line),
            Expanded(child: no),
          ],
        ),
      );

  /// تصویرِ داخلِ قاب؛ null یعنی قاب خالی است
  Widget? _picture(String? value) {
    if (value == null) return null;
    if (value.startsWith(_scene)) {
      final id = value.substring(_scene.length);
      for (final s in kVisualScenes) {
        if (s.id == id) return SvgPicture.string(s.svg, fit: BoxFit.cover);
      }
      return null;
    }
    final b = _bytes[value];
    if (b == null) return null;
    return Image.memory(b,
        fit: BoxFit.cover, gaplessPlayback: true, cacheWidth: 700);
  }

  Widget _cell(WebPalette pal, int i, bool act) {
    final slot = '${widget.rowKeys[i]}|${act ? 'act' : 'no'}';
    final picture = _picture(_images[slot]);
    final color = act ? const Color(0xFF178A7C) : const Color(0xFF8C5A43);
    final radius = BorderRadius.circular(12);
    return Ink(
      color: act ? widget.actTint : widget.noTint,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: InkWell(
                borderRadius: radius,
                onTap: () => _menu(i, act, slot),
                child: picture != null
                    ? ClipRRect(
                        borderRadius: radius,
                        child: SizedBox.expand(child: picture))
                    : CustomPaint(
                        painter: _Dashed(color.withValues(alpha: 0.6)),
                        child: Center(
                            child: Icon(Icons.add, size: 30, color: color)),
                      ),
              ),
            ),
            if (widget.showText)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(act ? widget.act[i] : widget.no[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12, height: 1.6, color: pal.textMain)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _label(WebPalette pal, int i) {
    final (emoji, name) = _labels[widget.dims[i]] ?? ('😟', 'ترس');
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: _halves(
              Ink(color: widget.actTint), Ink(color: widget.noTint)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Material(
            color: pal.paper,
            shape: StadiumBorder(side: BorderSide(color: widget.line)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => widget.onEditRow(i),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                child: Text('$emoji $name',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: pal.textMain)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < widget.dims.length; i++)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _label(pal, i),
              _halves(_cell(pal, i, true), _cell(pal, i, false)),
              Divider(height: 1, thickness: 1, color: widget.line),
            ],
          ),
      ],
    );
  }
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
