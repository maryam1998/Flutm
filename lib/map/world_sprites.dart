import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// تصویرهای نقاشی‌شده‌ی دنیا: کاکتوس، نخل، بلوط، درخت شکوفه، گل‌های وحشی،
/// تپه، سنگ، بوته‌ی خشک، لکه‌ی چمن و بافتِ شنِ زمین.
/// اگر فایلی لود نشود `has(key)` نادرست است و رسمِ برداریِ قبلی می‌ماند.
class WorldSprites {
  WorldSprites._();

  static const List<String> keys = [
    'cactus',
    'palm',
    'oak',
    'blossom_tree',
    'flowers',
    'branch',
    'hill',
    'rocks',
    'tumbleweed',
    'grass_patch',
    'olive_bush',
    'grass_blades',
    'patch_a',
    'patch_b',
    'leaf_bush',
    'dune_a',
    'dune_b',
    'dune_c',
    'dune_d',
    'dune_e',
    'thorn_dry',
    'pine',
    'tent',
    'cottage',
    'modern_building',
    'flower_daisy',
    'flower_poppy',
    'flower_violet',
    'grass_clump_a',
    'grass_clump_b',
    'bush_round',
  ];

  static const Set<String> _greenery = {
    'cactus', 'palm', 'oak', 'blossom_tree', 'flowers', 'olive_bush',
    'leaf_bush', 'grass_patch', 'grass_blades', 'patch_a', 'patch_b', 'pine',
    'grass_clump_a', 'grass_clump_b', 'bush_round',
  };

  static final Map<String, ui.Image> _imgs = {};
  static ui.Image? _sand;
  static Future<void>? _loading;
  static double greenLevel = 0; // پیشرفتِ کاربر (۰..۱) از grass_cover
  static bool dark = false; // قبل از هر فریم از world_painter ست می‌شود

  static void ensure() {
    _loading ??= _load();
  }

  static Future<ui.Image?> _img(String path) async {
    try {
      final d = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(
          d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _load() async {
    for (final k in keys) {
      final i = await _img('assets/world/$k.png');
      if (i != null) _imgs[k] = i;
    }
    _sand = await _img('assets/world/sand_ground.jpg');
  }

  static bool has(String k) => _imgs.containsKey(k);
  static bool get sandReady => _sand != null;

  static final ui.Paint _shadow = ui.Paint()
    ..shader = ui.Gradient.radial(ui.Offset.zero, 1.0, const [
      ui.Color(0x40503C28),
      ui.Color(0x1C503C28),
      ui.Color(0x00503C28),
    ], const [
      0.0,
      0.55,
      1.0
    ]);
  static final ui.Paint _p = ui.Paint()
    ..filterQuality = ui.FilterQuality.medium
    ..isAntiAlias = true;

  /// [base] = ریشه (وسطِ پایین)، [h] = ارتفاعِ دنیا. هیچ‌چیز رسم نمی‌شود اگر
  /// تصویر نباشد؛ خروجی true یعنی کشیده شد.
  static bool draw(ui.Canvas c, String key, ui.Offset base, double h,
      {bool flip = false,
      double alpha = 1.0,
      double lean = 0.0,
      double shadowW = 0.55,
      bool shadow = true}) {
    final img = _imgs[key];
    if (img == null || h < 0.8 || alpha <= 0.01) return false;
    final w = h * img.width / img.height;
    c.save();
    c.translate(base.dx, base.dy);
    // پای درخت‌ها، نخل و کاکتوس: چمنی که با پیشرفت بزرگ‌تر می‌شود
    final turf = _imgs['grass_patch'];
    if (turf != null &&
        greenLevel > 0 &&
        const {'palm', 'oak', 'blossom_tree', 'cactus'}.contains(key)) {
      final tw = w * (0.6 + 0.7 * greenLevel);
      final th = tw * turf.height / turf.width;
      _p.color = ui.Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0).toDouble());
      _p.colorFilter = dark
          ? const ui.ColorFilter.mode(ui.Color(0xFFE6E8E0), ui.BlendMode.modulate)
          : null;
      c.drawImageRect(
          turf,
          ui.Rect.fromLTWH(0, 0, turf.width.toDouble(), turf.height.toDouble()),
          ui.Rect.fromCenter(center: ui.Offset.zero, width: tw, height: th),
          _p);
    }
    if (shadow) {
      // سایه‌ی یکدست: نور از بالا-چپ → سایه به راست و کمی پایین کشیده می‌شود؛
      // طول و پهنایش با ارتفاع/پهنای همان المان متناسب است (بلندتر = سایه‌ی درازتر)
      final sa = alpha.clamp(0.0, 1.0).toDouble();
      final len = (h / w).clamp(0.5, 2.0).toDouble();
      final rx = math.max(1.0, (w * shadowW * 0.55 + h * 0.12 * len) * sa);
      final ry = math.max(0.8, w * shadowW * 0.2 * sa + h * 0.02);
      c.save();
      c.translate(h * 0.10 * len * sa, h * 0.015);
      c.scale(rx, ry);
      c.drawCircle(ui.Offset.zero, 1.0, _shadow);
      c.restore();
    }
    if (lean != 0) c.rotate(lean);
    if (flip) c.scale(-1.0, 1.0);
    final a = alpha.clamp(0.0, 1.0).toDouble();
    _p.color = ui.Color.fromRGBO(255, 255, 255, a);
    // گیاهان در حالتِ تیره هم سرسبز و روشن بمانند؛ بقیه مثلِ قبل
    _p.colorFilter = dark
        ? ui.ColorFilter.mode(
            _greenery.contains(key)
                ? const ui.Color(0xFFE6E8E0)
                : const ui.Color(0xFFB4AEA6),
            ui.BlendMode.modulate)
        : null;
    c.drawImageRect(
        img,
        ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        ui.Rect.fromLTWH(-w / 2, -h, w, h),
        _p);
    c.restore();
    return true;
  }

  static ui.Shader? _sandShader;
  static final ui.Paint _sandPaint = ui.Paint();

  /// بافتِ شنِ تکرارشونده روی کلِ ناحیه‌ی دید. تصویرِ sand_ground.jpg بی‌درز
  /// (seamless) ساخته شده؛ پس دیگر آینه‌ای نیست و تپه‌های کنارِ «من» روبه‌روی هم
  /// (قرینه) دیده نمی‌شوند.
  static void paintSand(ui.Canvas c, ui.Rect vv, {double opacity = 0.55}) {
    final s = _sand;
    if (s == null) return;
    _sandShader ??= ui.ImageShader(
        s,
        ui.TileMode.repeated,
        ui.TileMode.repeated,
        Float64List.fromList(
            [2.6, 0, 0, 0, 0, 2.6, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
        filterQuality: ui.FilterQuality.low);
    _sandPaint
      ..shader = _sandShader
      ..colorFilter = dark
          ? const ui.ColorFilter.mode(ui.Color(0xFF6E6A62), ui.BlendMode.modulate)
          : null;
    c.saveLayer(vv, ui.Paint()..color = ui.Color.fromRGBO(255, 255, 255, opacity));
    c.drawRect(vv, _sandPaint);
    c.restore();
  }
}
