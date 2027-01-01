import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/app_prefs.dart';
import '../../services/media_blob.dart';
import '../../services/media_kind.dart';
import '../../services/img_downscale.dart';
import '../../services/webp.dart';
import '../../theme/web_palette.dart';
import 'mirror_cloud.dart';
import 'mirror_video.dart';
import 'photo_viewer.dart';
import 'visual_scenes.dart';

/// سطرهای «نمای تصویری» جدولِ آینه‌ی تصمیم: برای هر خانه یک قابِ عکس.
/// مقدارِ هر قاب: `scene:<id>` (تصویرِ آماده) یا `mblob:...` (عکسِ کاربر).
const _imagesKey = 'two_paths_images_v1';
const _scene = 'scene:';

/// عنوان‌های دلخواهِ کاربر در نمای تصویری: هدف ← (کلیدِ سطر ← عنوان)
const _titlesKey = 'two_paths_titles_v1';

/// متنِ دلخواهِ روی هر عکس: هدف ← (خانه ← متن)
const _captionsKey = 'two_paths_captions_v1';

Future<Map<String, String>> _loadCaptions(String goal) async {
  final s = await AppPrefs.getInstance();
  try {
    final g = (jsonDecode(s.getString(_captionsKey) ?? '{}') as Map)[goal];
    return {
      if (g is Map)
        for (final e in g.entries) '${e.key}': '${e.value}',
    };
  } catch (_) {
    return <String, String>{};
  }
}

/// مقدارِ null یا خالی یعنی حذفِ متن
Future<void> _setCaptions(String goal, Map<String, String?> changes) async {
  final s = await AppPrefs.getInstance();
  var all = <String, dynamic>{};
  try {
    all = jsonDecode(s.getString(_captionsKey) ?? '{}') as Map<String, dynamic>;
  } catch (_) {}
  final g = <String, dynamic>{
    if (all[goal] is Map) ...all[goal] as Map,
  };
  for (final e in changes.entries) {
    final v = e.value?.trim() ?? '';
    if (v.isEmpty) {
      g.remove(e.key);
    } else {
      g[e.key] = v;
    }
  }
  all[goal] = g;
  await s.setString(_captionsKey, jsonEncode(all));
}

Future<Map<String, dynamic>> _readTitles() async {
  final s = await AppPrefs.getInstance();
  try {
    return jsonDecode(s.getString(_titlesKey) ?? '{}') as Map<String, dynamic>;
  } catch (_) {
    return <String, dynamic>{};
  }
}

const Map<String, (String, String)> _labels = {
  'آزادی و محل زندگی': ('🏠', 'محل زندگی'),
  'احترام': ('🛡️', 'احترام'),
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
  'احترام': (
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

/// با هر تغییرِ عکس‌ها بالا می‌رود تا نمای باز دوباره بخواند
final mirrorImagesVersion = ValueNotifier<int>(0);
final _byteCache = <String, Uint8List>{};

/// بایت‌های عکس از حافظه؛ بارِ اول از دستگاه
Future<Uint8List?> mirrorBytes(String ref) async {
  // ویدیو هیچ‌وقت کامل در حافظه خوانده نمی‌شود
  if (isMirrorVideo(ref)) return null;
  final hit = _byteCache[ref];
  if (hit != null) return hit;
  final b = await MediaBlob.readBytes(ref);
  if (b != null) _byteCache[ref] = b;
  return b;
}

/// قبل از تمرین همه‌ی عکس‌ها خوانده و آماده می‌شوند تا فلش بدونِ مکث بیاید
Future<void> prefetchMirrorImages(
    BuildContext context, List<String> goals) async {
  for (final goal in goals) {
    for (final v in (await loadMirrorImages(goal)).values) {
      if (!MediaBlob.isRef(v)) continue;
      final b = await mirrorBytes(v);
      if (b == null || !context.mounted) continue;
      await precacheImage(
          ResizeImage(MemoryImage(b), width: 900), context);
    }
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
  if (isMirrorVideo(value)) return MirrorVideo(value);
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

/// value = null یعنی حذف
Future<void> setMirrorImage(String goal, String slot, String? value) async {
  final all = await _readImages();
  final g = <String, dynamic>{
    if (all[goal] is Map) ...all[goal] as Map,
  };
  final old = g[slot];
  if (value == null) {
    g.remove(slot);
  } else {
    g[slot] = value;
  }
  all[goal] = g;
  final s = await AppPrefs.getInstance();
  await s.setString(_imagesKey, jsonEncode(all));
  if (old is String && old != value && MediaBlob.isRef(old)) {
    _byteCache.remove(old);
    await MediaBlob.delete(old);
  }
  mirrorImagesVersion.value++;
}

/// چند خانه با هم نوشته می‌شود؛ مقدارِ null یعنی خالی.
/// فایلی پاک می‌شود که دیگر در هیچ خانه‌ای نباشد (برای جابه‌جایی مهم است).
Future<void> _setMirrorImages(
    String goal, Map<String, String?> changes) async {
  final all = await _readImages();
  final g = <String, dynamic>{
    if (all[goal] is Map) ...all[goal] as Map,
  };
  final old = [for (final k in changes.keys) g[k]];
  for (final e in changes.entries) {
    if (e.value == null) {
      g.remove(e.key);
    } else {
      g[e.key] = e.value;
    }
  }
  all[goal] = g;
  final s = await AppPrefs.getInstance();
  await s.setString(_imagesKey, jsonEncode(all));
  for (final v in old) {
    if (v is String && MediaBlob.isRef(v) && !g.containsValue(v)) {
      _byteCache.remove(v);
      await MediaBlob.delete(v);
    }
  }
  mirrorImagesVersion.value++;
}

bool _isPng(Uint8List b) => b.length > 3 && b[0] == 0x89 && b[1] == 0x50;
bool _isGif(Uint8List b) => b.length > 3 && b[0] == 0x47 && b[1] == 0x49;

/// PNG و GIF دست‌نخورده می‌مانند تا شفافیت و انیمیشن‌شان از بین نرود
bool keepOriginalImage(Uint8List b) => _isPng(b) || _isGif(b);

/// عکسِ انتخاب‌شده را ذخیره می‌کند و مرجعش را برمی‌گرداند
Future<String> _saveFile(XFile f) async {
  var bytes = await f.readAsBytes();
  // وبِ متحرک هم نباید دوباره فشرده شود
  if (!keepOriginalImage(bytes) && !isWebp(bytes)) {
    bytes = await toWebp(await downscaleToJpeg(bytes, 1280, 80) ?? bytes);
  }
  final (ext, mime) = isWebp(bytes)
      ? ('webp', 'image/webp')
      : _isPng(bytes)
          ? ('png', 'image/png')
          : _isGif(bytes)
              ? ('gif', 'image/gif')
              : ('jpg', 'image/jpeg');
  final ref = await MediaBlob.saveBytes(bytes, name: 'mirror.$ext', mime: mime);
  _byteCache[ref] = bytes;
  return ref;
}

/// چند عکس از گالری؛ به ترتیبِ انتخاب در خانه‌های خالیِ همان طرف می‌نشینند
/// [replace]: عکسِ اول جای همین خانه می‌نشیند و بقیه زیرِ آن اضافه می‌شوند
Future<void> _pickMany(BuildContext context, String goal, String slot,
    {bool replace = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final changes = <String, String?>{};
  try {
    // بدونِ تغییرِ اندازه؛ کوچک‌سازی در _saveFile انجام می‌شود
    final files = await ImagePicker().pickMultiImage();
    if (files.isEmpty) return;
    final parts = slot.split('#');
    final base = parts.length > 1
        ? slot.substring(0, slot.lastIndexOf('#'))
        : slot;
    var n = parts.length > 1 ? int.tryParse(parts.last) ?? 0 : 0;
    final used = await loadMirrorImages(goal);
    if (replace) used.remove(slot);
    for (final f in files) {
      var key = n == 0 ? base : '$base#$n';
      while (used.containsKey(key)) {
        n++;
        key = '$base#$n';
      }
      changes[key] = await _saveFile(f);
      n++;
    }
  } catch (e) {
    debugPrint('mirror multi pick failed: $e');
    messenger.showSnackBar(
        const SnackBar(content: Text('بعضی عکس‌ها اضافه نشد')));
  }
  if (changes.isNotEmpty) await _setMirrorImages(goal, changes);
}

Future<void> _pick(BuildContext context, String goal, String slot,
    ImageSource source) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final f = await ImagePicker().pickImage(source: source);
    if (f == null) return;
    final ref = await _saveFile(f);
    await setMirrorImage(goal, slot, ref);
  } catch (e) {
    debugPrint('mirror pick failed: $e');
    messenger.showSnackBar(const SnackBar(content: Text('عکس اضافه نشد')));
  }
}

Future<void> _pickVideo(BuildContext context, String goal, String slot,
    ImageSource source) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final f = await ImagePicker().pickVideo(source: source);
    if (f == null) return;
    var ext = MediaKind.extOf(f.name);
    if (ext.isEmpty) ext = MediaKind.extOf(f.path);
    if (ext.isNotEmpty && !MediaKind.videoExts.contains(ext)) {
      messenger.showSnackBar(const SnackBar(
          content: Text('این نوع ویدیو پشتیبانی نمی‌شود')));
      return;
    }
    // فایل مستقیم در پوشه‌ی برنامه کپی می‌شود
    final ref =
        await MediaBlob.saveXFile(f, mime: MediaKind.mimeOfVideo(f.name));
    await setMirrorImage(goal, slot, ref);
  } catch (e) {
    debugPrint('mirror video pick failed: $e');
    messenger.showSnackBar(const SnackBar(content: Text('ویدیو اضافه نشد')));
  }
}

/// منوی عکسِ یک قاب: گالری، دوربین، کتابخانه، پرامپت، حذف.
/// بعد از برگشت، تصویرها را دوباره بخوان (اگر چیزی عوض نشده باشد هم بی‌ضرر است).
Future<void> editMirrorImage(
  BuildContext context, {
  required String goal,
  required String slot,
  required String dim,
  required String text,
  required bool act,
  bool withCaption = false,
}) async {
  final canCamera = kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  final has = (await loadMirrorImages(goal))[slot] != null;
  final oldCaption =
      withCaption ? (await _loadCaptions(goal))[slot] ?? '' : '';
  var caption = oldCaption;
  if (!context.mounted) return;
  final choice = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: withCaption,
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
            // تا کیبورد روی کادرِ متن نیفتد
            padding: EdgeInsets.only(
                bottom: withCaption ? MediaQuery.of(ctx).viewInsets.bottom : 0),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (withCaption)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: TextFormField(
                    initialValue: oldCaption,
                    maxLength: 60,
                    textInputAction: TextInputAction.done,
                    onChanged: (v) => caption = v,
                    onFieldSubmitted: (_) => Navigator.pop(ctx),
                    decoration: InputDecoration(
                      labelText: 'متنِ روی عکس',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'ذخیره‌ی متن',
                        icon: const Icon(Icons.check),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ),
                  ),
                ),
              item('gallery', Icons.photo_library_outlined, 'آپلود از گالری'),
              if (canCamera)
                item('camera', Icons.photo_camera_outlined, 'گرفتن با دوربین'),
              item('video', Icons.video_library_outlined, 'آپلود ویدیو از گالری'),
              if (canCamera)
                item('record', Icons.videocam_outlined, 'ضبطِ ویدیو با دوربین'),
              item('library', Icons.collections_outlined,
                  'انتخاب از کتابخانه‌ی آماده'),
              item('prompt', Icons.auto_awesome_outlined,
                  'ساخت تصویر با پرامپت'),
              if (has) item('delete', Icons.delete_outline, 'حذف تصویر / ویدیو'),
            ]),
          ),
        ),
      );
    },
  );
  // متن با هر شکلِ بسته شدنِ کادر ذخیره می‌شود؛ با حذفِ تصویر پاک می‌شود
  if (choice == 'delete') {
    await _setCaptions(goal, {slot: null});
  } else if (caption != oldCaption) {
    await _setCaptions(goal, {slot: caption});
    mirrorImagesVersion.value++;
  }
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case 'gallery':
      // همیشه چندتایی؛ در خانه‌ی پُر، عکسِ اول جایگزین می‌شود
      await _pickMany(context, goal, slot, replace: has);
    case 'camera':
      await _pick(context, goal, slot, ImageSource.camera);
    case 'video':
      await _pickVideo(context, goal, slot, ImageSource.gallery);
    case 'record':
      await _pickVideo(context, goal, slot, ImageSource.camera);
    case 'library':
      await _library(context, goal, slot, dim, act);
    case 'prompt':
      await _prompt(context, goal, slot, dim, text, act);
    case 'delete':
      await setMirrorImage(goal, slot, null);
  }
  unawaited(MirrorCloud.syncQuietly());
}

Future<void> _library(BuildContext context, String goal, String slot,
    String dim, bool act) async {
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
  if (id != null) await setMirrorImage(goal, slot, '$_scene$id');
}

Future<void> _prompt(BuildContext context, String goal, String slot,
    String dim, String text, bool act) async {
  final messenger = ScaffoldMessenger.of(context);
  final scenes = _promptScenes[dim];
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
  if (upload == true && context.mounted) {
    await _pick(context, goal, slot, ImageSource.gallery);
  }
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
    required this.hidden,
    required this.onDeleteRow,
    this.marked = const {},
  });

  final String goal;
  final List<String> dims, rowKeys, act, no;
  final bool showText;
  final Color actTint, noTint, line;
  final void Function(int) onEditRow;
  final Set<String> hidden; // کلیدِ سطرهای حذف‌شده
  final void Function(int) onDeleteRow;
  final Set<int> marked; // سطرهایی که نقطه عطفِ انجام‌شده دارند

  @override
  State<VisualRows> createState() => _VisualRowsState();
}

class _VisualRowsState extends State<VisualRows> {
  Map<String, String> _images = {};
  final _bytes = <String, Uint8List?>{};
  int _haptic = -1; // آخرین پله‌ای که لرزش داده شده
  bool _curtain = false; // دکمه‌ی بالا: false = کنار هم، true = پرده
  final _curtains = <String>{}; // قاب‌هایی که در حالتِ پرده‌اند
  final _closed = <String>{}; // در حالتِ پرده، با لمسِ طولانی کوچک شده‌اند
  final _split = <String, double>{}; // جای پرده‌ی هر قاب (سهمِ تصویرِ رکود)
  Map<String, String> _titles = {};
  Map<String, String> _captions = {};

  @override
  void initState() {
    super.initState();
    mirrorImagesVersion.addListener(_load);
    _load();
    _loadTitles();
    unawaited(MirrorCloud.syncQuietly());
  }

  Future<void> _loadTitles() async {
    final g = (await _readTitles())[widget.goal];
    if (!mounted || g is! Map) return;
    setState(() => _titles = {
          for (final e in g.entries) '${e.key}': '${e.value}',
        });
  }

  Future<void> _editTitle(int i) async {
    final key = widget.rowKeys[i];
    var text = _titles[key] ?? widget.dims[i];
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('ویرایشِ عنوان'),
          content: TextFormField(
            initialValue: text,
            autofocus: true,
            maxLength: 60,
            onChanged: (v) => text = v,
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, ''),
                child: const Text('عنوانِ پیش‌فرض')),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('انصراف')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, text.trim()),
                child: const Text('ذخیره')),
          ],
        ),
      ),
    );
    if (result == null) return;
    final all = await _readTitles();
    final g = <String, dynamic>{
      if (all[widget.goal] is Map) ...all[widget.goal] as Map,
    };
    if (result.isEmpty) {
      g.remove(key);
    } else {
      g[key] = result;
    }
    all[widget.goal] = g;
    final s = await AppPrefs.getInstance();
    await s.setString(_titlesKey, jsonEncode(all));
    if (!mounted) return;
    setState(() => _titles = {
          for (final e in g.entries) e.key: '${e.value}',
        });
  }

  @override
  void dispose() {
    mirrorImagesVersion.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final images = await loadMirrorImages(widget.goal);
    for (final v in images.values) {
      if (MediaBlob.isRef(v) && _bytes[v] == null) {
        _bytes[v] = await mirrorBytes(v);
      }
    }
    final captions = await _loadCaptions(widget.goal);
    if (mounted) {
      setState(() {
        _images = images;
        _captions = captions;
      });
    }
  }

  /// n = 0 قابِ اصلی؛ بقیه عکس‌های اضافه‌ی همان سطر
  String _slot(int i, bool act, [int n = 0]) =>
      '${widget.rowKeys[i]}|${act ? 'act' : 'no'}${n == 0 ? '' : '#$n'}';

  /// شماره‌ی قاب‌های اضافه‌ای که دستِ‌کم یک طرفشان عکس دارد
  List<int> _extras(int i) {
    final prefix = '${widget.rowKeys[i]}|';
    return {
      for (final k in _images.keys)
        if (k.startsWith(prefix) && k.contains('#'))
          int.tryParse(k.substring(k.lastIndexOf('#') + 1)) ?? 0,
    }.where((n) => n > 0).toList()
      ..sort();
  }

  /// عکسِ تازه در اولین جای خالیِ همان طرف
  Future<void> _add(int i, bool act) {
    var n = 0;
    while (_images.containsKey(_slot(i, act, n))) {
      n++;
    }
    return _menu(i, act, n);
  }

  /// افزودن بینِ دو عکس: قبل از قابِ [next] جا باز می‌کند
  Future<void> _insert(int i, int prev, int next) async {
    final act = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final a in const [true, false])
              ListTile(
                leading: Icon(Icons.add_photo_alternate_outlined,
                    color: a ? _move : _stay),
                title: Text(a ? 'عکس/فیلمِ اقدام' : 'عکس/فیلمِ رکود'),
                onTap: () => Navigator.pop(ctx, a),
              ),
          ]),
        ),
      ),
    );
    if (act == null || !mounted) return;
    if (next - prev <= 1) await _makeRoom(i, next);
    if (!mounted) return;
    await _menu(i, act, prev + 1);
  }

  /// قاب‌های [from] به بعد را عقب می‌برد (با متنشان)؛ فاصله‌ی ۲۰تایی تا
  /// انتخابِ چند عکس هم همان‌جا و به ترتیب بنشیند
  Future<void> _makeRoom(int i, int from) async {
    const gap = 20;
    final images = <String, String?>{};
    final texts = <String, String?>{};
    for (final n in _extras(i).reversed) {
      if (n < from) continue;
      for (final a in const [true, false]) {
        final old = _slot(i, a, n);
        final next = _slot(i, a, n + gap);
        if (_images.containsKey(old)) {
          images[next] = _images[old];
          images.putIfAbsent(old, () => null);
        }
        if (_captions.containsKey(old)) {
          texts[next] = _captions[old];
          texts.putIfAbsent(old, () => null);
        }
      }
    }
    _curtains.clear();
    _closed.clear();
    _split.clear();
    await _setCaptions(widget.goal, texts);
    await _setMirrorImages(widget.goal, images);
    await _load();
  }

  /// «+»ی کوچک بینِ دو عکس
  Widget _between(WebPalette pal, int i, int prev, int next) => Center(
        child: Tooltip(
          message: 'افزودن بینِ عکس‌ها',
          child: InkResponse(
            radius: 20,
            onTap: () => _insert(i, prev, next),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: widget.line),
                  color: pal.paper,
                ),
                child: Icon(Icons.add, size: 16, color: pal.textDim),
              ),
            ),
          ),
        ),
      );

  Future<void> _menu(int i, bool act, [int n = 0]) async {
    await editMirrorImage(context,
        goal: widget.goal,
        slot: _slot(i, act, n),
        dim: widget.dims[i],
        text: act ? widget.act[i] : widget.no[i],
        act: act,
        withCaption: true);
  }

  /// لمسِ عکس آن را تمام‌صفحه باز می‌کند؛ قابِ خالی مثلِ قبل منوی افزودن را
  Future<void> _tapPhoto(int i, bool act, int n) async {
    final slots = <(int, bool, int)>[];
    final photos = <ViewerPhoto>[];
    for (var r = 0; r < widget.dims.length; r++) {
      if (widget.hidden.contains(widget.rowKeys[r])) continue;
      for (final k in [0, ..._extras(r)]) {
        for (final a in const [true, false]) {
          final value = _images[_slot(r, a, k)];
          final picture = mirrorPicture(value, _bytes[value]);
          if (picture == null) continue;
          final scene = value!.startsWith(_scene);
          slots.add((r, a, k));
          photos.add(ViewerPhoto(
            bytes: scene ? null : _bytes[value],
            scene: scene ? picture : null,
            video: isMirrorVideo(value) ? value : null,
            caption: _captions[_slot(r, a, k)] ?? '',
          ));
        }
      }
    }
    final start = slots.indexOf((i, act, n));
    if (start < 0) return _menu(i, act, n);
    final edit = await Navigator.of(context, rootNavigator: true).push<int>(
      MaterialPageRoute(
        builder: (_) => PhotoViewer(photos: photos, initial: start),
      ),
    );
    if (edit == null || !mounted) return;
    final (r, a, k) = slots[edit];
    await _menu(r, a, k);
  }

  EdgeDraggingAutoScroller? _scroller;

  /// عکسِ کشیده‌شده جای مقصد می‌رود و بقیه‌ی همان طرف به ترتیب جابه‌جا می‌شوند
  Future<void> _reorder(int i, bool act, int from, int to) async {
    final filled = [
      for (final n in [0, ..._extras(i)])
        if (_images.containsKey(_slot(i, act, n))) n,
    ];
    final values = [for (final n in filled) _images[_slot(i, act, n)]!];
    final a = filled.indexOf(from);
    if (a < 0) return;
    final changes = <String, String?>{};
    final b = filled.indexOf(to);
    if (b < 0) {
      changes[_slot(i, act, from)] = null;
      changes[_slot(i, act, to)] = values[a];
    } else {
      values.insert(b, values.removeAt(a));
      for (var k = 0; k < filled.length; k++) {
        changes[_slot(i, act, filled[k])] = values[k];
      }
    }
    // متنِ هر عکس همراهِ خودش جابه‌جا می‌شود
    final texts = [for (final n in filled) _captions[_slot(i, act, n)]];
    final textChanges = <String, String?>{};
    if (b < 0) {
      textChanges[_slot(i, act, from)] = null;
      textChanges[_slot(i, act, to)] = texts[a];
    } else {
      texts.insert(b, texts.removeAt(a));
      for (var k = 0; k < filled.length; k++) {
        textChanges[_slot(i, act, filled[k])] = texts[k];
      }
    }
    HapticFeedback.mediumImpact();
    // نمایشِ فوری، بعد ذخیره
    setState(() {
      final next = {..._images};
      for (final e in changes.entries) {
        e.value == null ? next.remove(e.key) : next[e.key] = e.value!;
      }
      _images = next;
      final nextTexts = {..._captions};
      for (final e in textChanges.entries) {
        e.value == null
            ? nextTexts.remove(e.key)
            : nextTexts[e.key] = e.value!;
      }
      _captions = nextTexts;
    });
    await _setCaptions(widget.goal, textChanges);
    await _setMirrorImages(widget.goal, changes);
    unawaited(MirrorCloud.syncQuietly());
  }

  void _startDrag() {
    HapticFeedback.mediumImpact();
    _scroller = EdgeDraggingAutoScroller(Scrollable.of(context),
        velocityScalar: 30);
  }

  void _moveDrag(DragUpdateDetails d) => _scroller?.startAutoScrollIfNecessary(
      Rect.fromCenter(center: d.globalPosition, width: 40, height: 100));

  Widget _dragFeedback(Widget picture) => FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Opacity(
          opacity: 0.85,
          child: SizedBox(
            width: 150,
            height: 112,
            child: ClipRRect(
                borderRadius: BorderRadius.circular(10), child: picture),
          ),
        ),
      );

  /// نگه‌داشتنِ انگشت روی عکس و کشیدن روی عکسِ دیگرِ همان طرف
  Widget _draggable(int i, bool act, int n, Widget child) {
    final value = _images[_slot(i, act, n)];
    final picture = mirrorPicture(value, _bytes[value]);
    return DragTarget<(int, bool, int)>(
      onWillAcceptWithDetails: (d) =>
          d.data.$1 == i && d.data.$2 == act && d.data.$3 != n,
      onAcceptWithDetails: (d) => _reorder(i, act, d.data.$3, n),
      builder: (context, over, _) {
        final body = picture == null
            ? child
            : LongPressDraggable<(int, bool, int)>(
                data: (i, act, n),
                dragAnchorStrategy: pointerDragAnchorStrategy,
                onDragStarted: _startDrag,
                onDragUpdate: _moveDrag,
                onDragEnd: (_) => _scroller?.stopAutoScroll(),
                feedback: _dragFeedback(isMirrorVideo(value)
                    ? const ColoredBox(
                        color: Colors.black87,
                        child: Icon(Icons.videocam, color: Colors.white),
                      )
                    : picture),
                childWhenDragging: Opacity(opacity: 0.3, child: child),
                child: child,
              );
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
              border: over.isEmpty
                  ? null
                  : Border.all(color: act ? _move : _stay, width: 3)),
          child: body,
        );
      },
    );
  }

  /// فقط قابِ خالی آیکنِ دوربین دارد؛ عکس با لمس بزرگ می‌شود و همان‌جا ویرایش دارد
  Widget _editButton(int i, bool act, int n) =>
      _images[_slot(i, act, n)] != null
          ? const SizedBox.shrink()
          : MirrorEditButton(empty: true, onTap: () => _menu(i, act, n));

  static const _move = Color(0xFF178A7C);
  static const _stay = Color(0xFF8C5A43);

  /// یک طرف: عکس یا قابِ خالی با +
  Widget _side(int i, bool act, int n, {Alignment plus = Alignment.center}) {
    final value = _images[_slot(i, act, n)];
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

  /// نشانِ اقدام/رکود روی عکس
  Widget _bottomLine(bool act) => Align(
        alignment: act ? Alignment.centerRight : Alignment.centerLeft,
        child: _badge(act ? 'اقدام' : 'رکود', act ? _move : _stay),
      );

  /// متنی که کاربر برای عکس نوشته، زیرِ همان عکس (چپ = رکود، راست = اقدام)
  Widget _captionRow(WebPalette pal, int i, [int n = 0]) {
    final no = _captions[_slot(i, false, n)] ?? '';
    final act = _captions[_slot(i, true, n)] ?? '';
    if (no.isEmpty && act.isEmpty) return const SizedBox.shrink();
    return Row(
      textDirection: TextDirection.ltr,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final caption in [no, act])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(caption,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                      fontSize: 12, height: 1.6, color: pal.textMain)),
            ),
          ),
      ],
    );
  }

  Widget _round(WebPalette pal, Widget child, {double size = 34}) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pal.paper,
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
        ),
        child: child,
      );

  /// دو عکسِ چسبیده به هم با خطِ وسط و VS (راست = اقدام، چپ = رکود)
  Widget _versus(WebPalette pal, int i, [int n = 0]) {
    Widget tap(bool act) => Expanded(
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: _draggable(i, act, n, GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _tapPhoto(i, act, n),
              child: Stack(fit: StackFit.expand, children: [
                _side(i, act, n),
                const _Scrim(),
                Align(
                  alignment: act ? Alignment.topRight : Alignment.topLeft,
                  child: _editButton(i, act, n),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _bottomLine(act),
                ),
              ]),
            )),
          ),
        );
    return Row(
      textDirection: TextDirection.ltr,
      children: [
        tap(false),
        const SizedBox(width: 2),
        tap(true),
      ],
    );
  }

  void _moveCurtain(String key, double v) {
    // هر ۱۰٪ یک تیک؛ رسیدن به دو سر، ضربه‌ی محکم‌تر
    final step = (v * 10).floor();
    if (step != _haptic) {
      _haptic = step;
      if (v == 0 || v == 1) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
    setState(() {
      _closed.remove(key);
      _curtains.add(key);
      _split[key] = v;
    });
  }

  /// رها کردنِ پرده نزدیکِ لبه، آن را تا آخر می‌برد و همان‌جا نگه می‌دارد؛
  /// برگرداندنش به وسط، قاب را به حالتِ اولش برمی‌گرداند
  void _endCurtain(String key) {
    final v = _split[key];
    if (v == null) return;
    if ((v - 0.5).abs() <= 0.05) {
      HapticFeedback.mediumImpact();
      setState(() {
        _curtains.remove(key);
        _split.remove(key);
      });
    } else if (v <= 0.05 || v >= 0.95) {
      setState(() => _split[key] = v < 0.5 ? 0.0 : 1.0);
    }
  }

  /// قابِ عکس + دایره‌ی وسط؛ کشیدنِ VS پرده را فعال می‌کند
  Widget _frame(WebPalette pal, int i, [int n = 0]) {
    final key = '$i#$n';
    final open = _curtains.contains(key) ||
        (_curtain && !_closed.contains(key));
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final p = open ? _split[key] ?? 0.5 : 0.5;
      void drag(Offset global) {
        final at = (context.findRenderObject() as RenderBox)
            .globalToLocal(global);
        _moveCurtain(key, (at.dx / w).clamp(0.0, 1.0).toDouble());
      }

      return Stack(children: [
        open ? _curtainView(pal, i, n) : _versus(pal, i, n),
        // کلیدِ ثابت تا کشیدن هنگامِ عوض‌شدنِ حالت قطع نشود
        Positioned(
          key: const ValueKey('knob'),
          left: (w * p - 28).clamp(0.0, w - 56).toDouble(),
          top: 0,
          bottom: 0,
          width: 56,
          child: Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              // لمسِ طولانی: برگشت به مقایسه‌ی کوچکِ کنار هم
              onLongPress: open
                  ? () {
                      HapticFeedback.mediumImpact();
                      setState(() {
                        _closed.add(key);
                        _curtains.remove(key);
                        _split.remove(key);
                      });
                    }
                  : null,
              onHorizontalDragStart: (d) => drag(d.globalPosition),
              onHorizontalDragUpdate: (d) => drag(d.globalPosition),
              onHorizontalDragEnd: (_) => _endCurtain(key),
              onHorizontalDragCancel: () => _endCurtain(key),
              child: SizedBox(
                width: 56,
                height: 56,
                child: Center(
                  child: open
                      ? _round(
                          pal,
                          Icon(Icons.code, size: 20, color: pal.textMain),
                          size: 36)
                      : _round(
                          pal,
                          Text('VS',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: pal.textMain)),
                          size: 26),
                ),
              ),
            ),
          ),
        ),
      ]);
    });
  }

  /// پرده: دستگیره به چپ کشیده شود، آینده‌ی خوب بیشتر دیده می‌شود
  Widget _curtainView(WebPalette pal, int i, [int n = 0]) {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final p = _split['$i#$n'] ?? 0.5;
        void move(Offset at) =>
            _moveCurtain('$i#$n', (at.dx / w).clamp(0.0, 1.0).toDouble());
        final curtain = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) =>
              _tapPhoto(i, d.localPosition.dx >= w * p, n),
          onHorizontalDragStart: (_) => HapticFeedback.lightImpact(),
          onHorizontalDragUpdate: (d) => move(d.localPosition),
          onHorizontalDragEnd: (_) => _endCurtain('$i#$n'),
          onHorizontalDragCancel: () => _endCurtain('$i#$n'),
          child: Stack(fit: StackFit.expand, children: [
            _side(i, true, n, plus: const Alignment(0.5, 0)),
            ClipRect(
              clipper: _LeftPart(p),
              child: _side(i, false, n, plus: const Alignment(-0.5, 0)),
            ),
            const _Scrim(),
            if (p < 0.7)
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
          ]),
        );
        return Stack(fit: StackFit.expand, children: [
          curtain,
          Positioned(top: 0, right: 0, child: _editButton(i, true, n)),
          Positioned(top: 0, left: 0, child: _editButton(i, false, n)),
        ]);
      }),
    );
  }

  /// هر سطر یک کارتِ مستقل
  Widget _rowCard(WebPalette pal, int i) {
    final (emoji, _) = _labels[widget.dims[i]] ?? ('😟', 'ترس');
    Widget text(bool act) => Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onEditRow(i),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Text(act ? widget.act[i] : widget.no[i],
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                      fontSize: 12, height: 1.6, color: pal.textMain)),
            ),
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
              child: Row(
                textDirection: TextDirection.rtl,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(width: 40), // تا عنوان وسط بماند
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _editTitle(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                            '$emoji ${_titles[widget.rowKeys[i]] ?? widget.dims[i]}${widget.marked.contains(i) ? ' ✅' : ''}',
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.rtl,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: pal.textMain)),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: IconButton(
                      tooltip: 'حذفِ کادر',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close, size: 16, color: pal.textDim),
                      onPressed: () => widget.onDeleteRow(i),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _frame(pal, i),
          _captionRow(pal, i),
          if (widget.showText)
            Row(
              textDirection: TextDirection.ltr,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text(false), text(true)],
            ),
          for (final (k, n) in _extras(i).indexed)
            Column(
              key: ValueKey('extra-$i-$n'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _between(pal, i, k == 0 ? 0 : _extras(i)[k - 1], n),
                _frame(pal, i, n),
                _captionRow(pal, i, n),
              ],
            ),
          Row(
            textDirection: TextDirection.ltr,
            children: [
              for (final act in const [false, true])
                Expanded(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                        foregroundColor: act ? _move : _stay),
                    onPressed: () => _add(i, act),
                    icon: const Icon(Icons.add_photo_alternate_outlined,
                        size: 18),
                    label: Text(act ? 'عکس/فیلمِ اقدام' : 'عکس/فیلمِ رکود',
                        textDirection: TextDirection.rtl),
                  ),
                ),
            ],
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
                onSelectionChanged: (s) => setState(() {
                  _curtain = s.first;
                  _curtains.clear();
                  _closed.clear();
                  _split.clear();
                }),
              ),
            ),
          ),
          for (var i = 0; i < widget.dims.length; i++)
            if (!widget.hidden.contains(widget.rowKeys[i]))
              KeyedSubtree(
                  key: ValueKey(widget.rowKeys[i]), child: _rowCard(pal, i)),
        ],
      ),
    );
  }
}

/// دکمه‌ی کوچکِ دوربین/ویرایش روی هر تصویر
class MirrorEditButton extends StatelessWidget {
  const MirrorEditButton({super.key, required this.empty, required this.onTap});
  final bool empty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => !empty
      ? const SizedBox.shrink()
      : IconButton(
          tooltip: 'افزودنِ عکسِ خودت',
          onPressed: onTap,
          iconSize: 16,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
              backgroundColor: Colors.black54, foregroundColor: Colors.white),
          icon: const Icon(Icons.add_a_photo_outlined),
        );
}

/// سایه‌ی تیره‌ی ملایمِ پایینِ عکس تا نوشته روی عکسِ روشن هم خوانا باشد
class _Scrim extends StatelessWidget {
  const _Scrim();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.center,
              colors: [Color(0x99000000), Color(0x00000000)],
            ),
          ),
        ),
      );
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
