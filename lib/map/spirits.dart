import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/map_models.dart';
import '../services/real_weather.dart';
import 'geometry.dart' as geo;
import 'hit_registry.dart';
import 'world_painter.dart' show WorldLayer;
import 'world_sprites.dart' show WorldSprites;
import 'proc_plants.dart';
import 'water_art.dart';

// ═══════════════════════════════════════════════════════════════════════════
//  موجِ شکرگزاری + زنده‌شدنِ زمین + هیولاهای دوست‌داشتنیِ ذهن
//
//  ۱) هر شکرگزاریِ تازه یک موج از «من» روی نقشه پخش می‌کند؛ وقتی موج به یک
//     درخت خشکیده یا چشمه‌ی خشک می‌رسد، آن درخت سبز می‌شود / آن چشمه می‌جوشد.
//     (فقط یک عدد در state.extra['gratLife'] ذخیره می‌شود؛ جایگاه‌ها ثابت‌اند.)
//  ۲) هر شاخه/زیرشاخه می‌تواند یک «مانعِ ذهنی» (هیولا) داشته باشد
//     (extra['monster']). با یکی از این سه کار، هیولا دوستِ کاربر می‌شود و
//     به شکل پروانه می‌رود: شکرگزاری، تمرینِ «شناخت خود»، تمام‌کردنِ تایمر.
// ═══════════════════════════════════════════════════════════════════════════

/// یک نوع هیولا
class MonsterKind {
  const MonsterKind(this.id, this.name, this.emoji, this.hint);
  final String id, name, emoji, hint;
}

const List<MonsterKind> kMonsters = [
  MonsterKind('lazy', 'تنبلی', '🦥', 'یک تنبلِ کوچولو که به پای آدم می‌چسبد'),
  MonsterKind('cloud', 'ابر سیاه', '🌧️', 'ابرِ کوچکِ غمگینی که بالای سرت می‌ماند'),
  MonsterKind('judge', 'ترس از قضاوت', '👀', 'پشمالوی چشم‌چشمی که نگران نگاه بقیه است'),
  MonsterKind('ocd', 'وسواس', '🌀', 'یک گلوله‌ی فرفری که مدام چک می‌کند'),
  MonsterKind('doubt', 'تردید', '❓', 'هیولای علامت‌سوالی که نمی‌داند برود یا نه'),
  MonsterKind('fail', 'ترس از شکست', '💔', 'یک گلوله‌ی ترک‌خورده که از اشتباه‌کردن می‌لرزد'),
];

MonsterKind? monsterKindOf(String? id) {
  if (id == null) return null;
  for (final k in kMonsters) {
    if (k.id == id) return k;
  }
  return null;
}

/// فهرستِ هیولاهای یک گره (هدف / نشانه / شاخه). چند هیولا هم‌زمان ممکن است.
/// داده‌ی قدیمی (extra['monster'] به‌صورت یک رشته) هم خوانده می‌شود.
List<String> monstersOf(Map<String, dynamic> extra) {
  final out = <String>[];
  final l = extra['monsters'];
  if (l is List) {
    for (final e in l) {
      if (e is String && e.isNotEmpty && !out.contains(e)) out.add(e);
    }
  }
  final old = extra['monster'];
  if (old is String && old.isNotEmpty && !out.contains(old)) out.add(old);
  return out;
}

/// ذخیره‌ی فهرستِ هیولاها (کلیدِ قدیمی پاک می‌شود)
void setMonsters(Map<String, dynamic> extra, List<String> list) {
  extra.remove('monster');
  if (list.isEmpty) {
    extra.remove('monsters');
    extra.remove('monsterAt');
  } else {
    extra['monsters'] = List<String>.from(list);
    extra['monsterAt'] = DateTime.now().millisecondsSinceEpoch;
  }
}

/// خداحافظی‌های در جریان (پروانه‌شدن)؛ شکلِ قدیمیِ تک‌هیولا هم پشتیبانی می‌شود
List<Map> _farewellsOf(Map<String, dynamic> extra) {
  final out = <Map>[];
  final l = extra['monsterFarewells'];
  if (l is List) {
    for (final e in l) {
      if (e is Map) out.add(e);
    }
  }
  final old = extra['monsterFarewell'];
  if (old is Map) out.add(old);
  return out;
}

/// وضعیتِ جلوه‌های طبیعت (همه‌ی مقدارها ۰ تا ۱ و پیوسته‌اند؛ دیگر فصل نداریم)
class _Season {
  const _Season(this.leaf, this.autumn, this.summer, this.bloom, this.snow,
      this.ground, this.flowers);
  final double leaf; // پرپشتیِ برگ
  final double autumn; // پیشرفتِ پاییز (رنگ)
  final double summer; // سبزِ تیره‌ی تابستان
  final double bloom; // شکوفه‌ی بهاری
  final double snow; // برفِ روی شاخه‌ها
  final double ground; // برگِ ریخته روی زمین
  final double flowers; // فصلِ گل (کاکتوس، بوته‌ی گل…)
}

class _Ripple {
  _Ripple(this.startMs, this.reach);
  final int startMs;
  final double reach;
}

class _Spot {
  _Spot(this.off, this.kind, this.size, this.spring, this.dist, this.key);
  final Offset off;
  final int kind;
  bool spring;
  final double size, dist, key;
  int rank = 0;
}

class MapSpirits {
  MapSpirits._();

  static MapState Function()? _state;
  static VoidCallback? _changed;
  static void Function(String)? _toast;

  /// حداقلِ ثانیه‌ی تایمر که «تمام‌شده» حساب شود
  static const int minTimerSeconds = 30;

  /// سرعتِ پخشِ موج (واحدِ دنیا در ثانیه)
  static const double _rippleSpeed = 240;

  static final List<_Ripple> _ripples = [];
  static final List<_Ripple> _aRipples = []; // موجِ طلاییِ کارهای انجام‌شده

  /// تعدادِ شکوفه‌های درختِ جاری (از «پیشرفت» می‌آید؛ قبلِ هر رسم تنظیم می‌شود)
  static int _bloomN = 0;

  /// جلوه‌های جاری (وابسته به هواشناسیِ واقعیِ کاربر)
  static _Season _ss = const _Season(1, 0, 0.4, 1, 0, 0, 1);

  /// حداکثر درختِ بزرگ در هر ناحیه (۶۴۰×۶۴۰)؛ بقیه کوچک‌اند (بوته، گل، کاکتوس…)
  static const int _maxBigPerRegion = 3;
  static final Map<int, int> _bigCount = {};

  static int _capBig(int kind, Offset off, int sd) {
    if (kind > 3) return kind; // فقط ۰=کاج ۱=چنار ۲=نخل ۳=شکوفه بزرگ‌اند
    final key = (off.dx / 640).floor() * 1000 + (off.dy / 640).floor();
    final c = _bigCount[key] ?? 0;
    if (c >= _maxBigPerRegion) {
      final h = _h(sd, 8);
      return h < 0.3 ? 4 : (h < 0.55 ? 5 : (h < 0.8 ? 6 : 7));
    }
    _bigCount[key] = c + 1;
    return kind;
  }

  /// از سازنده‌ی MapStore صدا زده می‌شود
  static void bind(MapState Function() state, VoidCallback changed,
      void Function(String) toast) {
    _state = state;
    _changed = changed;
    _toast = toast;
  }

  static int _nowMs() => DateTime.now().millisecondsSinceEpoch;

  // ───────────────────────── رویدادها ─────────────────────────

  /// شکرگزاریِ تازه ثبت شد
  static void onGratitude() {
    if (!_awaken()) return;
    _freeOne(by: 'gratitude');
    _bumpSeason();
    _changed?.call();
  }

  /// تمرینِ دیگر (بازی فراوانی، بازنویسی) یا ثبتِ هدفِ تازه: یک درخت/بوته‌ی
  /// خشکیده‌ی تصادفی در اطرافِ «من» سبز می‌شود
  static void onPractice() {
    if (!_awaken()) return;
    _bumpSeason();
    _changed?.call();
  }

  /// یک کار انجام شد (تیکِ روز، ثبتِ زمان/تایمر، یا «کاملاً تمام شد»): حتی اگر
  /// کار هنوز تمام نشده باشد، یک درخت/کاکتوس/بوته‌ی خشکیده‌ی نقشه (با موجِ
  /// طلایی) سبز و شکوفا می‌شود؛ دیگر لازم نیست منتظرِ تمام‌شدنِ کار بمانی.
  /// [key] برای جلوگیری از تکرار (مثلاً تیک زدن/برداشتنِ پشت‌سرهم) است.
  static void onAction({String? key}) {
    final get = _state;
    if (get == null) return;
    final s = get();
    if (key != null) {
      final seen = (s.extra['actLifeKeys'] is List)
          ? List<String>.from(
              (s.extra['actLifeKeys'] as List).map((e) => e.toString()))
          : <String>[];
      if (seen.contains(key)) return;
      seen.add(key);
      if (seen.length > 400) seen.removeRange(0, seen.length - 400);
      s.extra['actLifeKeys'] = seen;
    }
    final n = (s.extra['actLife'] as num?)?.toInt() ?? 0;
    final now = _nowMs();
    s.extra['actLife'] = n + 1;
    s.extra['actLifeAt'] = now;
    final me = Offset(s.me.x, s.me.y);
    _syncAnchors(s);
    final spots = _aSpots(me);
    final dist = spots.isEmpty ? 0.0 : _aRankDist[math.min(n, spots.length - 1)];
    _aRipples.add(_Ripple(now, dist + 170));
    if (_aRipples.length > 4) _aRipples.removeAt(0);
    _bumpSeason();
    _changed?.call();
  }

  /// فصل‌ها حذف شده‌اند؛ پیامِ تغییرِ فصل هم دیگر نمی‌آید.
  static void _bumpSeason() {}

  static bool _awaken() {
    final get = _state;
    if (get == null) return false;
    final s = get();
    final n = (s.extra['gratLife'] as num?)?.toInt() ?? 0;
    final now = _nowMs();
    s.extra['gratLife'] = n + 1;
    s.extra['gratLifeAt'] = now;
    final me = Offset(s.me.x, s.me.y);
    _syncAnchors(s);
    final spots = _spots(me);
    final dist = spots.isEmpty ? 0.0 : _rankDist[math.min(n, spots.length - 1)];
    _ripples.add(_Ripple(now, dist + 170));
    if (_ripples.length > 4) _ripples.removeAt(0);
    return true;
  }

  /// یک تمرینِ «شناخت خود» انجام شد
  static void onSelfKnowledge() {
    _freeOne(by: 'self');
    _bumpSeason();
    _changed?.call();
  }

  /// تایمرِ یک شاخه تمام شد
  static void onTimerDone(String actionId, int seconds) {
    if (seconds < minTimerSeconds) return;
    if (_freeOne(actionId: actionId, by: 'timer')) _changed?.call();
  }

  static bool _freeOne({String? actionId, required String by}) {
    final get = _state;
    if (get == null) return false;
    final s = get();
    Map<String, dynamic>? hit;
    Map<String, dynamic>? first;
    void check(String id, Map<String, dynamic> ex) {
      if (monstersOf(ex).isEmpty) return;
      first ??= ex;
      if (actionId != null && id == actionId) hit = ex;
    }

    void walk(List<ActionNode> l) {
      for (final a in l) {
        check(a.id, a.extra);
        walk(a.children);
      }
    }

    for (final g in s.goals) {
      check(g.id, g.extra);
      walk(g.actions);
    }
    for (final r in s.rings) {
      check(r.id, r.extra);
      walk(r.actions);
    }
    final ex = hit ?? first;
    if (ex == null) return false;
    final list = monstersOf(ex);
    final type = list.first;
    list.removeAt(0);
    setMonsters(ex, list);
    final fws = _farewellsOf(ex);
    fws.removeWhere((f) =>
        (_nowMs() - ((f['at'] as num?)?.toInt() ?? 0)) / 1000.0 >= 4.6);
    fws.add({'type': type, 'at': _nowMs(), 'by': by});
    ex.remove('monsterFarewell');
    ex['monsterFarewells'] = fws;
    s.extra['monstersFreed'] =
        ((s.extra['monstersFreed'] as num?)?.toInt() ?? 0) + 1;
    final name = monsterKindOf(type)?.name ?? 'هیولا';
    final how = by == 'gratitude'
        ? 'با شکرگزاری‌ات'
        : by == 'timer'
            ? 'با تایمرت'
            : 'با تمرینِ شناخت خود';
    _toast?.call('«$name» $how دوستت شد و به‌شکل پروانه رفت 🦋');
    return true;
  }

  // ───────────────────────── جایگاهِ درخت‌ها و چشمه‌ها ─────────────────────────

  // ───── استخرِ جایگاه‌ها: درخت و بوته‌ی خشکیده، اول کنارِ هدف‌ها و شاخه‌ها ─────
  // شبکه‌ی جابه‌جاشده (jittered grid) روی مختصاتِ دنیا = پراکنده و طبیعی. هر جایگاه
  // یک نوعِ ثابت دارد. ترتیبِ بیدارشدن: اول اطرافِ هدف‌ها، تنه‌ها و شاخه‌ها (با کمی
  // تصادف تا یکنواخت نباشد)، بعد کم‌کم بقیه‌ی بیابان.
  static const double _cell = 170, _inner = 190, _reach = 1500;
  static List<_Spot>? _pool;
  static List<double> _rankDist = const [];
  static double _poolX = double.nan, _poolY = double.nan;

  // لنگرها: «من»، مرکزِ هدف/حلقه‌ها و نقاطِ تنه‌ی هرکدام (+ شعاعِ ممنوعه دورِ هدف)
  static List<Offset> _anchors = const [];
  static List<Offset> _trunkPts = const [];
  static List<Offset> _hostPts = const [];
  static List<double> _hostR = const [];
  static int _anchorSig = -1;

  static void _syncAnchors(MapState s) {
    var sig = ((s.me.x * 10).round() * 31 + (s.me.y * 10).round()) & 0x3fffffff;
    for (final h in <MapHost>[...s.goals, ...s.rings]) {
      sig = (sig * 31 + (h.x * 10).round()) & 0x3fffffff;
      sig = (sig * 31 + (h.y * 10).round()) & 0x3fffffff;
    }
    if (sig == _anchorSig) return;
    _anchorSig = sig;
    final anchors = <Offset>[Offset(s.me.x, s.me.y)];
    final trunk = <Offset>[];
    final hp = <Offset>[];
    final hr = <double>[];
    for (final h in <MapHost>[...s.goals, ...s.rings]) {
      final c = Offset(h.x, h.y);
      anchors.add(c);
      hp.add(c);
      hr.add((h.radius <= 0 ? 30.0 : h.radius) + 150);
      final cp = geo.trunkControlPoints(h, s.me);
      for (var i = 0; i <= 24; i++) {
        final q = cp.at(i / 24);
        trunk.add(q);
        if (i % 4 == 0) anchors.add(q);
      }
    }
    _anchors = anchors;
    _trunkPts = trunk;
    _hostPts = hp;
    _hostR = hr;
    _pool = null;
    _aPool = null;
  }

  /// کاندیدهای یک استخر: (جایگاه نسبت به «من»، seed، کلیدِ ترتیبِ بیدارشدن)
  static List<(Offset, int, double)> _candidates(
      Offset me, int mx, int my, int add, double keep, double shift) {
    final out = <(Offset, int, double)>[];
    if (_anchors.isEmpty) return out;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final a in _anchors) {
      minX = math.min(minX, a.dx);
      maxX = math.max(maxX, a.dx);
      minY = math.min(minY, a.dy);
      maxY = math.max(maxY, a.dy);
    }
    final cy = _cell * 0.82;
    final ix0 = ((minX - _reach) / _cell).floor() - 1;
    final ix1 = ((maxX + _reach) / _cell).ceil() + 1;
    final iy0 = ((minY - _reach) / cy).floor() - 1;
    final iy1 = ((maxY + _reach) / cy).ceil() + 1;
    final total = (ix1 - ix0 + 1) * (iy1 - iy0 + 1);
    final stride = total > 60000 ? math.sqrt(total / 60000).ceil() : 1;
    for (var iy = iy0; iy <= iy1; iy += stride) {
      for (var ix = ix0; ix <= ix1; ix += stride) {
        final sd = ix * mx + iy * my + add;
        if (_h(sd, 1) > keep) continue;
        final w = Offset(
            (ix + 0.5 + (_h(sd, 2) - 0.5) * 0.9) * _cell + shift,
            (iy + 0.5 + (_h(sd, 3) - 0.5) * 0.9) * cy + shift * 0.8);
        var nd = double.infinity;
        for (final a in _anchors) {
          final d = (a - w).distance;
          if (d < nd) nd = d;
        }
        if (nd > _reach) continue;
        if ((w - me).distance < _inner) continue;
        // روی جاده‌ی تنه و دورِ خودِ هدف درخت نمی‌روید
        var bad = false;
        for (var i = 0; i < _hostPts.length; i++) {
          if ((_hostPts[i] - w).distance < _hostR[i]) {
            bad = true;
            break;
          }
        }
        if (bad) continue;
        for (final q in _trunkPts) {
          if ((q - w).distance < 46) {
            bad = true;
            break;
          }
        }
        if (bad) continue;
        out.add((w - me, sd, nd / 650.0 + _h(sd, 7) * 0.55));
      }
    }
    return out;
  }

  static List<_Spot> _spots(Offset me) {
    final c = _pool;
    if (c != null && _poolX == me.dx && _poolY == me.dy) return c;
    _bigCount.clear();
    final out = <_Spot>[];
    for (final cd in _candidates(me, 131, 7919, 0, 0.66, 0.0)) {
      final off = cd.$1, sd = cd.$2;
      final r = _h(sd, 4);
      var kind = r < 0.20
          ? 0 // کاج/سرو
          : r < 0.42
              ? 1 // چنار/بلوط
              : r < 0.56
                  ? 2 // نخل
                  : r < 0.76
                      ? 3 // بادام/شکوفه
                      : r < 0.88
                          ? 4 // کاکتوس
                          : 5; // بوته‌ی خار
      kind = _capBig(kind, off, sd);
      out.add(_Spot(off, kind, 0.85 + _h(sd, 6) * 0.45, false, off.distance, cd.$3));
    }
    final byKey = List<_Spot>.of(out)..sort((a, b) => a.key.compareTo(b.key));
    _rankDist = [for (final sp in byKey) sp.dist];
    for (var i = 0; i < byKey.length; i++) {
      final sp = byKey[i];
      sp.rank = i;
      // چشمه‌ی خشک: چندتا از همان اولین جایگاه‌هایِ کنارِ هدف‌ها، بقیه پراکنده
      sp.spring = (i < 40 && i % 8 == 2) || (i >= 40 && _h(i * 17 + 5, 5) < 0.06);
    }
    out.sort((a, b) => a.off.dy.compareTo(b.off.dy)); // رسم از بالا به پایین
    _pool = out;
    _poolX = me.dx;
    _poolY = me.dy;
    return out;
  }

  // ───── استخرِ جایگاه‌های «کارهای انجام‌شده»: عناصرِ متفاوت (درخت، کاکتوس،
  // بوته‌ی خار و بوته‌ی گل/غنچه)؛ جایگاه‌ها از استخرِ شکرگزاری جدا هستند ─────
  static List<_Spot>? _aPool;
  static List<double> _aRankDist = const [];
  static double _aPoolX = double.nan, _aPoolY = double.nan;

  static List<_Spot> _aSpots(Offset me) {
    final c = _aPool;
    if (c != null && _aPoolX == me.dx && _aPoolY == me.dy) return c;
    final grat = _spots(me);
    final out = <_Spot>[];
    for (final cd in _candidates(me, 173, 6151, 977, 0.64, _cell * 0.37)) {
      final off = cd.$1, sd = cd.$2;
      // با درخت‌های استخرِ شکرگزاری روی هم نیفتد
      var clash = false;
      for (final o in grat) {
        if ((o.off - off).distance < 70) {
          clash = true;
          break;
        }
      }
      if (clash) continue;
      final r = _h(sd, 4);
      // آمیزه‌ی تصادفی: درخت، شکوفه، کاج، نخل، کاکتوس، خار، بوته‌ی گل، بوته
      var kind = r < 0.20
          ? 1 // چنار/بلوط
          : r < 0.32
              ? 3 // درختِ شکوفه
              : r < 0.40
                  ? 0 // کاج/سرو
                  : r < 0.46
                      ? 2 // نخل
                      : r < 0.62
                          ? 4 // کاکتوس (گل می‌دهد)
                          : r < 0.74
                              ? 5 // بوته‌ی خار
                              : r < 0.88
                                  ? 6 // بوته‌ی گل: غنچه ← گل
                                  : 7; // بوته‌ی سبز
      kind = _capBig(kind, off, sd);
      out.add(_Spot(off, kind, 0.85 + _h(sd, 6) * 0.45, false, off.distance, cd.$3));
    }
    final byKey = List<_Spot>.of(out)..sort((a, b) => a.key.compareTo(b.key));
    _aRankDist = [for (final sp in byKey) sp.dist];
    for (var i = 0; i < byKey.length; i++) {
      byKey[i].rank = i;
    }
    out.sort((a, b) => a.off.dy.compareTo(b.off.dy));
    _aPool = out;
    _aPoolX = me.dx;
    _aPoolY = me.dy;
    return out;
  }

  static double _h(int i, int k) {
    final v = math.sin(i * 12.9898 + k * 78.233) * 43758.5453;
    return v - v.floorToDouble();
  }

  static double _smooth(double x) {
    final c = x.clamp(0.0, 1.0).toDouble();
    return c * c * (3 - 2 * c);
  }

  // ───────────────────────── رسم: موج و زمینِ زنده ─────────────────────────

  /// زیرِ جاده‌ها و گره‌ها (بعد از زمین) صدا زده می‌شود. مختصاتِ «دنیا».
  static void paintLife(
      Canvas canvas, MapState s, Rect view, double zoom, double t, bool dark) {
    final life = (s.extra['gratLife'] as num?)?.toInt() ?? 0;
    final lifeAt = (s.extra['gratLifeAt'] as num?)?.toInt() ?? 0;
    final now = _nowMs();
    // دنیای کوانتومی: هوای واقعیِ کاربر (برف/باران) نرم و آهسته روی زمین می‌نشیند
    _weatherStep(t);
    _ss = _Season(1, 0, 0.4, 1, _gSnow, 0, 1);
    final me = Offset(s.me.x, s.me.y);
    _syncAnchors(s);
    final meR = s.me.radius;
    final z = zoom <= 0 ? 1.0 : zoom;

    _ripples.removeWhere((r) => (now - r.startMs) / 1000.0 * _rippleSpeed > r.reach + 80);
    _aRipples.removeWhere(
        (r) => (now - r.startMs) / 1000.0 * _rippleSpeed > r.reach + 80);

    // سایه‌ی ریز هم نباشد وقتی خیلی زوم‌اوت است
    final tiny = z < 0.07;
    _paintWeatherGround(canvas, view, z, t, dark);
    _paintGrass(canvas, view, z, t, dark,
        life + ((s.extra['actLife'] as num?)?.toInt() ?? 0));
    if (!tiny) {
      final cull = view.inflate(90);
      // بیابان خالی شروع می‌شود: فقط چند درختِ خشکِ منتظر (کم‌کم بیشتر) + سبزها
      final dryN = 4 + math.min(life, 18) ~/ 3;
      // رودها اول کشیده می‌شوند تا درخت‌ها و برکه‌ها رویشان بنشینند.
      // هر برکه‌ی زنده با شکرگزاری‌های بعدی بزرگ می‌شود و بعد رود می‌شود.
      WaterArt.ensure();
      final wide = view.inflate(750);
      for (final sp in _spots(me)) {
        if (!sp.spring || sp.rank >= life) continue;
        final p = me + sp.off;
        if (!wide.contains(p)) continue;
        final age = life - sp.rank - 1;
        WaterArt.riverFrom(
            canvas,
            p,
            _pondW(sp.size, age),
            me,
            sp.rank,
            math.min(650.0, math.max(0, age - 4) * 26.0),
            _smooth((age - 12) / 16),
            t,
            dark,
            detail: z > 0.2);
      }
      for (final sp in _spots(me)) {
        if (sp.rank >= life + dryN) continue;
        final p = me + sp.off;
        if (!cull.contains(p)) continue;
        if (WorldLayer.townRoadNear(p, 36)) continue; // روی آسفالت درخت نمی‌روید
        final alive = sp.rank < life;
        var g = 0.0;
        if (alive) {
          if (sp.rank == life - 1 && lifeAt > 0) {
            final wake = lifeAt + ((sp.dist / _rippleSpeed) * 1000).round();
            g = _smooth((now - wake) / 2400.0);
          } else {
            g = 1.0;
          }
        }
        // وقتی موجی از رویش رد می‌شود یک ضربانِ کوچک
        var pulse = 1.0;
        if (alive && g >= 1.0) {
          for (final r in _ripples) {
            final rr = (now - r.startMs) / 1000.0 * _rippleSpeed;
            final d = (rr - sp.dist).abs();
            if (d < 70) pulse += 0.10 * (1 - d / 70);
          }
        }
        final sz = sp.size * pulse;
        _bloomN = math.max(0, ((life - sp.rank - 1) * _h(sp.rank, 111) * 0.8).floor());
        if (sp.spring) {
          final age = math.max(0, life - sp.rank - 1);
          if (g <= 0 ||
              !WaterArt.livePond(canvas, p, _pondW(sp.size, age) * (0.4 + 0.6 * g),
                  g * 1.5, t, sp.rank, dark)) {
            _spring(canvas, p, sz, g, t, dark, sp.rank);
          }
        } else {
          _drawSpot(canvas, p, sz, g, t, dark, sp, alive);
        }
      }

      // کارهای انجام‌شده: درخت/کاکتوس/بوته‌ی خشکیده‌ی دیگر که با هر کار سبز می‌شود
      final aLife = (s.extra['actLife'] as num?)?.toInt() ?? 0;
      final aLifeAt = (s.extra['actLifeAt'] as num?)?.toInt() ?? 0;
      final aDry = 3 + math.min(aLife, 15) ~/ 3;
      for (final sp in _aSpots(me)) {
        if (sp.rank >= aLife + aDry) continue;
        final p = me + sp.off;
        if (!cull.contains(p)) continue;
        final alive = sp.rank < aLife;
        var g = 0.0;
        if (alive) {
          if (sp.rank == aLife - 1 && aLifeAt > 0) {
            final wake = aLifeAt + ((sp.dist / _rippleSpeed) * 1000).round();
            g = _smooth((now - wake) / 2400.0);
          } else {
            g = 1.0;
          }
        }
        var pulse = 1.0;
        if (alive && g >= 1.0) {
          for (final r in _aRipples) {
            final rr = (now - r.startMs) / 1000.0 * _rippleSpeed;
            final d = (rr - sp.dist).abs();
            if (d < 70) pulse += 0.10 * (1 - d / 70);
          }
        }
        final sz = sp.size * pulse;
        _bloomN = math.max(0, ((aLife - sp.rank - 1) * _h(sp.rank + 400, 111) * 0.8).floor());
        _drawSpot(canvas, p, sz, g, t, dark, sp, alive);
      }
    }

    // موجِ طلاییِ کارهای انجام‌شده
    {
      final k2 = (1.0 / z).clamp(0.8, 5.0).toDouble();
      final gold = dark ? const Color(0xFFFFD98A) : const Color(0xFFD99A1E);
      for (final r in _aRipples) {
        final age = (now - r.startMs) / 1000.0;
        final rad = age * _rippleSpeed;
        final f = (1 - rad / (r.reach + 80)).clamp(0.0, 1.0).toDouble();
        if (f <= 0) continue;
        canvas.drawCircle(
            me,
            rad,
            Paint()
              ..style = PaintingStyle.fill
              ..color = gold.withValues(alpha: 0.06 * f));
        for (var j = 0; j < 2; j++) {
          final rj = rad - j * 44.0;
          if (rj <= meR) continue;
          canvas.drawCircle(
              me,
              rj,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = (3.0 - j * 1.0) * k2
                ..color = gold.withValues(alpha: (0.46 - j * 0.16) * f));
        }
      }
    }

    // خودِ موج‌ها
    final k = (1.0 / z).clamp(0.8, 5.0).toDouble();
    final base = dark ? const Color(0xFFA8F0C0) : const Color(0xFF3FA66B);
    for (final r in _ripples) {
      final age = (now - r.startMs) / 1000.0;
      final rad = age * _rippleSpeed;
      final f = (1 - rad / (r.reach + 80)).clamp(0.0, 1.0).toDouble();
      if (f <= 0) continue;
      canvas.drawCircle(
          me,
          rad,
          Paint()
            ..style = PaintingStyle.fill
            ..color = base.withValues(alpha: 0.07 * f));
      for (var j = 0; j < 3; j++) {
        final rj = rad - j * 38.0;
        if (rj <= meR) continue;
        canvas.drawCircle(
            me,
            rj,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = (3.4 - j * 1.0) * k
              ..color = base.withValues(alpha: (0.50 - j * 0.14) * f));
      }
    }
  }

  // ───────────────────────── درخت ─────────────────────────

  // ───────────────────────── انواعِ درخت و بوته ─────────────────────────
  // کاج/سرو · چنار/بلوط · نخل · بادام/شکوفه · کاکتوس · بوته‌ی خار
  // هر جایگاه نوعِ ثابتِ خودش را دارد؛ g=۰ خشکیده، g=۱ سرسبز/شکوفا.

  /// یک جایگاه را می‌کشد: برگِ ریخته‌ی پایِ درخت (پاییز/زمستان) + خارِ خشکِ
  /// غلتان (باد گاهی بوته‌ی خشک را با خودش می‌برد) + خودِ گیاه
  static void _drawSpot(Canvas canvas, Offset p, double sz, double g, double t,
      bool dark, _Spot sp, bool alive) {
    if ((sp.kind == 1 || sp.kind == 3) && alive && g >= 1.0) {
      final q = _quantum(sp.rank, t);
      final k = math.max(q.$2, q.$1 * 0.5);
      if (k > 0.04) _fallen(canvas, p, sz, t, sp.rank, k);
    }
    if (sp.kind == 5 && g <= 0.0) {
      _dryThorn(canvas, p, sz, t, dark, sp.rank);
      return;
    }
    _plant(canvas, p, sz, g, t, dark, sp.rank, sp.kind);
  }

  /// گیاه‌ها با همان نقاشی‌های داده‌شده: g=۰ بوته‌ی خشک، بعد کم‌کم خودِ گیاه
  /// جای آن را می‌گیرد و بزرگ می‌شود.
  static void _plant(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed, int kind) {
    final (key, height) = switch (kind) {
      0 => ('oak', 62.0),
      1 => ('oak', 56.0),
      2 => ('palm', 64.0),
      3 => ('blossom_tree', 56.0),
      4 => ('cactus', 42.0),
      6 => ('grass_patch', 20.0),
      7 => (seed.isEven ? 'leaf_bush' : 'olive_bush', 26.0),
      _ => ('olive_bush', 22.0),
    };
    WorldSprites.dark = dark;
    final h = height * s * (0.82 + 0.36 * _h(seed, 71));
    if (g < 1.0) {
      WorldSprites.draw(
          canvas, 'thorn_dry', p, math.min(h * 0.7, 24 * s),
          alpha: 1 - g, shadowW: 0.4);
    }
    if (g <= 0) return;
    if (g < 1.0) {
      canvas.drawCircle(
          p + Offset(0, -h * 0.4),
          h * 0.5,
          Paint()
            ..color = const Color(0xFFFFE9A0)
                .withValues(alpha: 0.28 * math.sin(g * math.pi)));
    }
    final sway = math.sin(t * 1.1 + seed) * (kind == 4 ? 0.0 : 0.018);
    if (ProcPlants.picks(seed, kind)) {
      // گاهی درخت/کاج/نخل/کاکتوسِ طراحی‌شده با کد به‌جای اسپرایتِ آماده
      ProcPlants.draw(canvas, kind, p, h * (0.45 + 0.55 * g), t, dark, seed,
          flip: seed.isOdd, alpha: g * 1.4, sway: sway);
    } else {
      WorldSprites.draw(canvas, key, p, h * (0.45 + 0.55 * g),
          flip: seed.isOdd, alpha: g * 1.4, lean: sway, shadowW: 0.45);
    }
    // برگ‌ریزانِ درخت‌ها
    if ((kind == 1 || kind == 3) && g >= 1.0) {
      final q = _quantum(seed, t);
      final amount = math.max(q.$1, q.$2);
      if (amount > 0.05) {
        canvas.save();
        canvas.translate(p.dx, p.dy);
        _leafFall(canvas, s, t, seed, amount, q.$1);
        canvas.restore();
      }
    }
    // شکوفه‌های تازه با هر شکرگزاری/کارِ بعدی (روی تاج)
    if ((kind == 1 || kind == 7) && g > 0.8 && _bloomN > 0) {
      for (var k = 0; k < math.min(_bloomN, 10); k++) {
        canvas.drawCircle(
            p +
                Offset((_h(seed * 9 + k, 61) - 0.5) * h * 0.55,
                    -h * (0.45 + 0.4 * _h(seed * 9 + k, 62))),
            1.5 * s,
            Paint()
              ..color = k.isEven
                  ? const Color(0xFFFF8FB3)
                  : const Color(0xFFFFE08A));
      }
    }
  }

  static void _shadow(Canvas canvas, double w, double u, bool dark) {
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w * u, height: 10 * u),
        Paint()..color = const Color(0xFF000000).withValues(alpha: dark ? 0.22 : 0.13));
  }

  static Color _dryWood(bool dark) =>
      dark ? const Color(0xFF8E7C62) : const Color(0xFF8A7757);

  /// کاج/سرو: بلند و مخروطی
  static void _pine(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed) {
    final u = s;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    _shadow(canvas, 32, u, dark);
    final trunkC = Color.lerp(
        _dryWood(dark), dark ? const Color(0xFF7A5C3E) : const Color(0xFF5E4026), g)!;
    final sway = math.sin(t * 1.0 + seed) * 1.2 * u * (0.3 + 0.7 * g);
    canvas.drawRect(Rect.fromLTRB(-2.6 * u, -26 * u, 2.6 * u, 0),
        Paint()..color = trunkC);
    if (g < 1.0) {
      // خشکیده: ساقه‌ی لخت با چند شاخه‌ی کوتاه
      final bp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.8 * u
        ..color = trunkC.withValues(alpha: 1 - g);
      canvas.drawLine(Offset(0, -26 * u), Offset(sway * 0.4, -66 * u), bp);
      for (var i = 0; i < 4; i++) {
        final y = (-34 - i * 8) * u;
        final dx = (i.isEven ? -1 : 1) * (11 - i * 1.6) * u;
        canvas.drawLine(Offset(0, y), Offset(dx, y - 8 * u), bp);
      }
    }
    if (g > 0) {
      final cypress = seed % 2 == 0; // سرو باریک‌تر
      final w0 = (cypress ? 15.0 : 24.0);
      for (var j = 0; j < 4; j++) {
        final gi = _smooth(g * 1.6 - j * 0.15);
        if (gi <= 0) continue;
        final yb = (-18 - j * 12) * u;
        final yt = yb - 26 * u * gi;
        final w = (w0 - j * (cypress ? 2.0 : 4.5)) * u * gi;
        final path = Path()
          ..moveTo(sway * (j / 4), yt)
          ..lineTo(w + sway * 0.4, yb)
          ..lineTo(-w + sway * 0.4, yb)
          ..close();
        final c = Color.lerp(const Color(0xFF1F6B3F), const Color(0xFF2F8A4E), j / 3.0)!;
        canvas.drawPath(path, Paint()..color = c.withValues(alpha: 0.97));
        canvas.drawPath(
            Path()
              ..moveTo(sway * (j / 4), yt)
              ..lineTo(w * 0.35 + sway * 0.4, yb)
              ..lineTo(-w * 0.1 + sway * 0.4, yb)
              ..close(),
            Paint()..color = const Color(0xFF6FBF73).withValues(alpha: 0.35));
        if (_ss.snow > 0.02) {
          canvas.drawPath(
              Path()
                ..moveTo(sway * (j / 4), yt)
                ..lineTo(w * 0.55 + sway * 0.4, yt + (yb - yt) * 0.5)
                ..lineTo(-w * 0.55 + sway * 0.4, yt + (yb - yt) * 0.5)
                ..close(),
              Paint()..color = Colors.white.withValues(alpha: 0.85 * _ss.snow));
        }
      }
      if (g < 1.0) {
        final glow = math.sin(g * math.pi);
        canvas.drawCircle(Offset(sway, -48 * u), 34 * u * (0.6 + g * 0.6),
            Paint()..color = const Color(0xFFFFE9A0).withValues(alpha: 0.30 * glow));
      }
    }
    canvas.restore();
  }

  /// نخل: واحه
  static void _palm(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed) {
    final u = s;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    _shadow(canvas, 30, u, dark);
    final trunkC = Color.lerp(
        _dryWood(dark), dark ? const Color(0xFF9A7A52) : const Color(0xFF8B6A3E), g)!;
    final lean = ((seed % 5) - 2) * 2.2 * u;
    final sway = math.sin(t * 1.2 + seed) * 2.0 * u * (0.3 + 0.7 * g);
    final top = Offset(lean + sway * 0.6, -50 * u);
    canvas.drawPath(
        Path()
          ..moveTo(-3.4 * u, 0)
          ..quadraticBezierTo(lean * 0.2, -26 * u, top.dx - 1.8 * u, top.dy)
          ..lineTo(top.dx + 1.8 * u, top.dy)
          ..quadraticBezierTo(lean * 0.2 + 3 * u, -26 * u, 3.4 * u, 0)
          ..close(),
        Paint()..color = trunkC);
    // حلقه‌های تنه
    final rp = Paint()
      ..strokeWidth = 0.9 * u
      ..color = const Color(0xFF000000).withValues(alpha: 0.18);
    for (var i = 1; i < 6; i++) {
      final y = -i * 8 * u;
      final x = lean * (i / 6.0) * 0.6;
      canvas.drawLine(Offset(x - 3 * u, y), Offset(x + 3 * u, y + 1.4 * u), rp);
    }
    final dryF = Color.lerp(const Color(0xFFA08A55), const Color(0xFF2E8B4A), g)!;
    final fp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (3.2 - 1.0 * (1 - g)) * u
      ..color = dryF;
    const n = 7;
    for (var i = 0; i < n; i++) {
      final a = -math.pi + (i + 0.5) / n * math.pi; // نیم‌دایره‌ی بالا
      final len = (26 - 6 * (1 - g)) * u;
      // خشک: افتاده به پایین؛ سبز: افراشته
      final droop = (1 - g) * 14 * u + 6 * u;
      final wob = math.sin(t * 1.5 + i + seed) * 1.6 * u * (0.3 + 0.7 * g);
      final end = top + Offset(math.cos(a) * len, math.sin(a) * len * 0.55 + droop + wob);
      final ctl = top + Offset(math.cos(a) * len * 0.55, math.sin(a) * len * 0.9 - 6 * u * g);
      canvas.drawPath(
          Path()
            ..moveTo(top.dx, top.dy)
            ..quadraticBezierTo(ctl.dx, ctl.dy, end.dx, end.dy),
          fp);
    }
    if (g > 0.5) {
      final cp = Paint()..color = const Color(0xFF6B4A2B).withValues(alpha: g);
      canvas.drawCircle(top + Offset(-2.6 * u, 3 * u), 2.6 * u, cp);
      canvas.drawCircle(top + Offset(2.6 * u, 3.4 * u), 2.6 * u, cp);
    }
    canvas.restore();
  }

  // ───────────────────────── دنیای کوانتومی + هواشناسی ─────────────────────────
  // فصل نداریم. دنیا به هوای واقعیِ کاربر وصل است (برف ← زمینِ سفید، باران ← زمینِ
  // خیس) و خودش هم گاهی پیش‌بینی‌ناپذیر «فرو می‌ریزد»: برگی زرد می‌شود، برگِ سبزی
  // می‌ریزد، لکه‌ی برف یا گودالی پدید می‌آید و ناپدید می‌شود.

  /// نمکِ هر اجرا؛ تا الگوها هر بار فرق کنند
  static final int _salt = DateTime.now().millisecondsSinceEpoch % 9973;

  static double _lastT = -1;
  static double _wRain = 0, _wSnow = 0; // هوای همین لحظه (نرم‌شده)
  static double _gSnow = 0, _gWet = 0; // برفِ نشسته و خیسیِ زمین

  static void _weatherStep(double t) {
    final w = RealWeather.now.value;
    final tr = w?.rain ?? 0.0, ts = w?.snow ?? 0.0;
    if (_lastT < 0) {
      _wRain = tr;
      _wSnow = ts;
      _gSnow = ts > 0.05 ? ts : 0.0;
      _gWet = tr > 0.05 ? tr : 0.0;
      _lastT = t;
      return;
    }
    final dt = (t - _lastT).clamp(0.0, 0.1).toDouble();
    _lastT = t;
    final k = math.min(1.0, dt * 0.4);
    _wRain += (tr - _wRain) * k;
    _wSnow += (ts - _wSnow) * k;
    if (_wSnow > 0.05) {
      _gSnow = math.min(1.0, _gSnow + _wSnow * dt * 0.04);
    } else {
      _gSnow = math.max(0.0, _gSnow - dt * (_wRain > 0.05 ? 0.01 : 0.004));
    }
    if (_wRain > 0.05) {
      _gWet = math.min(1.0, _gWet + _wRain * dt * 0.08);
    } else {
      _gWet = math.max(0.0, _gWet - dt * 0.006);
    }
  }

  /// حالتِ کوانتومیِ یک درخت در این لحظه: (زردشدنِ برگ، ریزشِ برگِ سبز) هر دو ۰..۱.
  /// هر درخت دوره‌های تصادفیِ خودش را دارد؛ در هر دوره «قرعه» می‌خورد که اتفاقی
  /// بیفتد یا نه (و کدام) و اتفاق نرم می‌آید و نرم می‌رود.
  static (double, double) _quantum(int seed, double t) {
    final per = 55.0 + _h(seed, 71) * 80.0;
    final x = t + _h(seed, 72) * per + _salt * 0.37;
    final ep = (x / per).floor();
    final f = x / per - ep;
    final r = _h(ep * 131 + seed * 7 + _salt, 73);
    final e = _smooth(math.sin(math.pi * f));
    // درخت‌ها همیشه سرسبزند؛ فقط گاهی چند برگِ سبز می‌ریزد
    if (r < 0.28) return (0.0, e * 0.7);
    return (0.0, 0.0);
  }

  /// لایه‌ی روی زمین: برفِ نشسته (لکه‌های سفید) و خیسی (تیره‌شدن، گودال، حلقه‌ی باران).
  /// هر لکه در دوره‌های تصادفی پدید می‌آید/محو می‌شود.
  static void _paintWeatherGround(
      Canvas canvas, Rect view, double z, double t, bool dark) {
    // زمینِ خیس/گودالِ باران حذف شد (شلوغ و زشت بود)؛ فقط برف می‌نشیند
    final sn = _gSnow;
    if (sn < 0.02) return;
    if (sn > 0.02) {
      canvas.drawRect(
          view,
          Paint()
            ..color = (dark ? const Color(0xFFDDE6F5) : const Color(0xFFFFFFFF))
                .withValues(alpha: 0.26 * sn));
    }
    if (z < 0.12) return;
    const cell = 110.0;
    final x0 = (view.left / cell).floor(), x1 = (view.right / cell).floor();
    final y0 = (view.top / cell).floor(), y1 = (view.bottom / cell).floor();
    if ((x1 - x0 + 1) * (y1 - y0 + 1) > 500) return;
    final pa = Paint();
    for (var cx = x0; cx <= x1; cx++) {
      for (var cy = y0; cy <= y1; cy++) {
        final key = cx * 7919 + cy * 104729;
        final p = Offset((cx + _h(key, 81)) * cell, (cy + _h(key, 82)) * cell);
        if (!view.inflate(40).contains(p)) continue;
        if (WorldLayer.townRoadNear(p, 50)) continue;
        final per = 25.0 + _h(key, 83) * 45.0;
        final x = t + _h(key, 84) * per + _salt * 0.13;
        final ep = (x / per).floor();
        final sm = _smooth(x / per - ep);
        double roll(int k) {
          final a = _h(key + ep * 31 + _salt, k);
          final b = _h(key + (ep + 1) * 31 + _salt, k);
          return a + (b - a) * sm;
        }

        final w = 46 + 64 * _h(key, 86);
        if (sn > 0.02) {
          final a = _smooth((sn * 1.15 - roll(85)) / 0.3);
          if (a > 0.02) {
            final c = dark ? const Color(0xFFEAF0FB) : const Color(0xFFFFFFFF);
            canvas.drawOval(Rect.fromCenter(center: p, width: w * 1.5, height: w * 0.62),
                pa..color = c.withValues(alpha: 0.30 * a));
            canvas.drawOval(Rect.fromCenter(center: p, width: w, height: w * 0.42),
                pa..color = c.withValues(alpha: 0.85 * a));
          }
        }
      }
    }
  }

  /// چمن و بوته‌ی کوچکِ واقعی که با هر پیشرفت در سراسرِ نقشه (نه فقط دورِ هدف‌ها)
  /// کم‌کم بیشتر می‌شوند. ترکیبِ سه نوع، همه کم‌تراکم و ناهمگون (نه فرشِ یکدست):
  ///  ۱) تکه‌های پرپشتِ چمن (patch_a / patch_b / grass_patch ← تصویرهای خودِ نرم‌افزار)
  ///  ۲) دسته‌های تیغه‌ی چمن (grass_blades)
  ///  ۳) علفِ سه‌شاخه‌ی ریز (فقط گاهی، بینِ بقیه)
  /// سبزه‌ها در خوشه‌های طبیعی می‌آیند: یک «نویز» تعیین می‌کند کجاها پرپشت‌تر باشد.
  static void _paintGrass(
      Canvas canvas, Rect view, double z, double t, bool dark, int prog) {
    if (prog <= 0 || z < 0.15) return;
    final cov = math.min(1.0, prog / 80.0) * 0.42;
    const cell = 118.0;
    final x0 = (view.left / cell).floor() - 1, x1 = (view.right / cell).floor() + 1;
    final y0 = (view.top / cell).floor() - 1, y1 = (view.bottom / cell).floor() + 1;
    if ((x1 - x0 + 1) * (y1 - y0 + 1) > 900) return;
    final hasPatch = WorldSprites.has('patch_a') ||
        WorldSprites.has('patch_b') ||
        WorldSprites.has('grass_patch');
    final hasBlades = WorldSprites.has('grass_blades');
    const patchKeys = ['patch_a', 'patch_b', 'grass_patch', 'patch_a', 'patch_b'];
    for (var cx = x0; cx <= x1; cx++) {
      for (var cy = y0; cy <= y1; cy++) {
        final key = cx * 9173 + cy * 6007 + 31;
        // نویزِ نرمِ ناحیه‌ای: جاهایی پرپشت، جاهایی تقریباً خالی (طبیعی‌تر از یکنواخت)
        final zone = 0.5 +
            0.5 * math.sin(cx * 0.83 + math.sin(cy * 0.61) * 1.7) *
                math.cos(cy * 0.77 + math.sin(cx * 0.53) * 1.3);
        final r = _h(key, 101);
        final k = _smooth((cov * (0.35 + 1.3 * zone) - r) / 0.12);
        if (k <= 0.02) continue;
        final p = Offset((cx + 0.1 + _h(key, 102) * 0.8) * cell,
            (cy + 0.1 + _h(key, 103) * 0.8) * cell);
        final ty = _h(key, 106);
        final flip = _h(key, 109) > 0.5;
        final sway = math.sin(t * 1.1 + key * 0.01) * 0.035;
        if (ty < 0.30 && hasPatch) {
          // تکه‌ی پرپشتِ چمن
          var kk = patchKeys[(_h(key, 110) * patchKeys.length).floor() %
              patchKeys.length];
          if (!WorldSprites.has(kk)) {
            kk = WorldSprites.has('patch_a')
                ? 'patch_a'
                : (WorldSprites.has('patch_b') ? 'patch_b' : 'grass_patch');
          }
          final h = (15 + _h(key, 104) * 9) * k;
          WorldSprites.draw(canvas, kk, p, h,
              flip: flip, lean: sway * 0.5, alpha: k, shadowW: 0.45);
          // گاهی یک دسته تیغه‌ی کوچک کنارش تا لبه‌ها یکدست نباشد
          if (hasBlades && _h(key, 111) < 0.55) {
            final sd = _h(key, 112) < 0.5 ? -1.0 : 1.0;
            WorldSprites.draw(
                canvas, 'grass_blades', p + Offset(sd * h * 0.95, h * 0.12),
                (7 + _h(key, 113) * 4) * k,
                flip: !flip, lean: sway, alpha: k, shadowW: 0.3);
          }
        } else if (ty < 0.78 && hasBlades) {
          // دسته‌ی تیغه‌ی چمن (۱ تا ۳ تا، نامنظم)
          final n = 1 + (_h(key, 114) * 3).floor() % 3;
          for (var i = 0; i < n; i++) {
            final dx = (_h(key, 115 + i) - 0.5) * 15;
            final dy = (_h(key, 118 + i) - 0.5) * 5;
            WorldSprites.draw(canvas, 'grass_blades', p + Offset(dx, dy),
                (8 + _h(key, 121 + i) * 6) * k,
                flip: _h(key, 124 + i) > 0.5,
                lean: sway,
                alpha: k,
                shadowW: 0.3);
          }
        } else {
          // دسته‌ی ریزِ تکی
          WorldSprites.draw(canvas, 'grass_blades', p,
              (6 + _h(key, 104) * 4) * k,
              flip: flip, lean: sway, alpha: k, shadowW: 0.3);
        }
      }
    }
  }

  /// برگ‌های در حالِ افتادن از تاجِ درخت (مختصاتِ محلیِ درخت)
  static void _leafFall(
      Canvas canvas, double u, double t, int seed, double amount, double aut) {
    final n = (1 + 5 * amount).round();
    final pa = Paint();
    for (var i = 0; i < n; i++) {
      final k = seed * 29 + i;
      final per = 5.0 + _h(k, 91) * 5.0;
      final f = ((t + _h(k, 92) * per + _salt * 0.11) % per) / per;
      final x0 = (_h(k, 93) - 0.5) * 36 * u;
      final x = x0 + math.sin(f * 9 + _h(k, 94) * 6) * 9 * u + f * 10 * u;
      final y = (-62 + f * 62) * u;
      final col = Color.lerp(
          const Color(0xFF4FA862), const Color(0xFF9BD36A), _h(k, 95))!;
      final fade = f > 0.85 ? (1 - f) / 0.15 : 1.0;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(f * 8 + _h(k, 96) * 6);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 4.0 * u, height: 2.2 * u),
          pa..color = col.withValues(alpha: 0.9 * fade));
      canvas.restore();
    }
  }

  static Color _autumnColor(double k) {
    const stops = [
      Color(0xFF3E9B5A),
      Color(0xFF9BBF3F),
      Color(0xFFF2C230),
      Color(0xFFE8801E),
      Color(0xFFB0561F),
      Color(0xFF7A4A25),
    ];
    final x = k.clamp(0.0, 1.0).toDouble() * (stops.length - 1);
    final i = x.floor().clamp(0, stops.length - 2).toInt();
    return Color.lerp(stops[i], stops[i + 1], x - i)!;
  }

  /// رنگِ تیره و روشنِ برگِ یک خوشه در فصلِ جاری
  static (Color, Color) _leafColors(double hh, [double aut = 0]) {
    final S = _ss;
    var dk = Color.lerp(const Color(0xFF3FA05A), const Color(0xFF1F6B3A), S.summer)!;
    var lt = Color.lerp(const Color(0xFF9BE070), const Color(0xFF4FA862), S.summer)!;
    if (aut > 0) {
      final ak = (aut * 1.1 + (hh - 0.5) * 0.35).clamp(0.0, 1.0).toDouble();
      final tAut = _smooth(aut / 0.2);
      final ac = _autumnColor(ak);
      dk = Color.lerp(dk, Color.lerp(ac, Colors.black, 0.18)!, tAut)!;
      lt = Color.lerp(lt, Color.lerp(ac, Colors.white, 0.18)!, tAut)!;
    }
    return (dk, lt);
  }

  /// نسیم: بیشترِ وقت آرام، گاهی وزشِ کوتاه (۰ تا ۱)
  static double _gust(double t, double x) {
    final u = t - x * 0.003;
    final v = math.sin(u * 0.21) + 0.7 * math.sin(u * 0.53 + 1.3);
    return _smooth((v - 0.7) / 1.0);
  }

  /// برگ‌های ریخته‌ی پایِ درخت؛ با وزشِ باد جابه‌جا و چرخانده می‌شوند
  static void _fallen(
      Canvas canvas, Offset p, double u, double t, int seed, double k0) {
    final n = (3 + 9 * k0).round();
    final pa = Paint();
    for (var i = 0; i < n; i++) {
      final k = seed * 17 + i;
      final a = _h(k, 41) * math.pi * 2;
      final rad = (10 + _h(k, 42) * 38) * u;
      final ph = _h(k, 43) * 6.28;
      final gust = _gust(t, p.dx + i * 9);
      final push = gust * (14 + 22 * _h(k, 44)) * u;
      final hop = gust * math.sin(t * 6 + ph).abs() * 5 * u;
      final pos = p +
          Offset(math.cos(a) * rad * 1.1 + push,
              math.sin(a) * rad * 0.32 + push * 0.12 - hop);
      final rot = a + gust * math.sin(t * 4 + ph) * 1.2;
      final col = Color.lerp(
          const Color(0xFF3E9B5A), const Color(0xFF8FCB63), _h(k, 45))!;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(rot);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 4.2 * u, height: 2.2 * u),
          pa..color = col.withValues(alpha: 0.9));
      canvas.restore();
    }
  }

  /// بوته‌ی خارِ خشک: هر از گاهی (تصادفی) باد آن را می‌کَند و می‌غلتاند و می‌برد؛
  /// کمی بعد دوباره از خاک می‌روید
  static void _dryThorn(
      Canvas canvas, Offset p, double s, double t, bool dark, int seed) {
    final per = 60.0 + _h(seed, 51) * 60.0;
    final ph = (t + _h(seed, 52) * per) % per;
    const roll = 11.0;
    if (ph < roll) {
      final e = ph;
      final dx = e * e * 0.9 + e * 18;
      final pos = p +
          Offset(dx * s * 0.9,
              -math.sin(e * 3.3).abs() * 9 * s + e * 1.2 * s);
      final fade = e > roll - 2 ? ((roll - e) / 2).clamp(0.0, 1.0).toDouble() : 1.0;
      if (fade < 1.0) {
        canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, fade));
      } else {
        canvas.save();
      }
      canvas.translate(pos.dx, pos.dy - 6 * s);
      canvas.rotate(e * 3.2);
      canvas.translate(0, 6 * s);
      _thorn(canvas, Offset.zero, s, 0.0, t, dark, seed);
      canvas.restore();
      return;
    }
    if (ph < roll + 6) return; // رفته؛ جایش خالی است
    if (ph < roll + 9) {
      final k = _smooth((ph - roll - 6) / 3);
      _thorn(canvas, p, s * (0.25 + 0.75 * k), 0.0, t, dark, seed);
      return;
    }
    final pre = per - ph;
    if (pre < 2.0) {
      // باد دارد جمع می‌شود: بوته می‌لرزد
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(math.sin(t * 18) * 0.1 * (1 - pre / 2));
      _thorn(canvas, Offset.zero, s, 0.0, t, dark, seed);
      canvas.restore();
      return;
    }
    _thorn(canvas, p, s, 0.0, t, dark, seed);
  }

  /// درختِ پهن‌برگ (چنار/بلوط و درختِ شکوفه): رشد، فصل و شکوفه‌ی تدریجی
  static void _broadleaf(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed, bool almond) {
    final S = _ss;
    final qs = _quantum(seed, t);
    final leafK = 1 - 0.7 * qs.$2;
    final u = s * (almond ? 0.98 : 1.0);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    _shadow(canvas, almond ? 36 : 38, u, dark);
    final liveTrunk = almond
        ? (dark ? const Color(0xFF7D5E40) : const Color(0xFF5F4128))
        : (dark ? const Color(0xFF8A6A48) : const Color(0xFF6B4A2B));
    final trunkC = Color.lerp(_dryWood(dark), liveTrunk, g)!;
    final sway = math.sin(t * 1.1 + seed) * 1.6 * u * (0.3 + 0.7 * g);
    canvas.drawPath(
        Path()
          ..moveTo(-4.6 * u, 0)
          ..quadraticBezierTo(-2.5 * u, -20 * u, -2.2 * u + sway * 0.3, -40 * u)
          ..lineTo(2.2 * u + sway * 0.3, -40 * u)
          ..quadraticBezierTo(2.5 * u, -20 * u, 4.6 * u, 0)
          ..close(),
        Paint()..color = trunkC);
    final br = almond
        ? const <List<double>>[
            [0, -22, -16, -42], [0, -26, 15, -46], [0, -30, -3, -54],
            [-16, -42, -25, -48], [15, -46, 23, -54], [-3, -54, -9, -70],
            [15, -46, 12, -64], [-25, -48, -31, -56],
          ]
        : const <List<double>>[
            [0, -26, -17, -45], [0, -32, 16, -51], [0, -39, -5, -62],
            [-17, -45, -26, -52], [16, -51, 24, -60], [-5, -62, -10, -72],
            [16, -51, 12, -66], [24, -60, 30, -64],
          ];
    final bp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = trunkC;
    final snowP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.9 * S.snow);
    for (var i = 0; i < br.length; i++) {
      final b = br[i];
      final w = (i < 3 ? 3.0 : (i < 5 ? 1.9 : 1.2)) * u;
      final dx = i < 3 ? sway * 0.5 : sway;
      bp.strokeWidth = w;
      final a0 = Offset(b[0] * u, b[1] * u);
      final a1 = Offset(b[2] * u + dx, b[3] * u);
      canvas.drawLine(a0, a1, bp);
      if (g > 0.3 && S.snow > 0.02) {
        snowP.strokeWidth = w * 0.55;
        canvas.drawLine(a0 + Offset(0, -0.9 * u), a1 + Offset(0, -0.9 * u), snowP);
      }
    }
    // خوشه‌های برگ: [x, y, شعاع]
    final cl = almond
        ? const <List<double>>[
            [-16, -42, 10], [15, -46, 11], [-3, -54, 12], [-25, -48, 8],
            [23, -54, 8.5], [-6, -44, 9], [7, -52, 9], [-14, -58, 8],
            [10, -64, 8], [0, -70, 7],
          ]
        : const <List<double>>[
            [-17, -45, 11], [16, -51, 12], [-5, -62, 13], [-26, -52, 8],
            [24, -60, 8.5], [-4, -48, 12], [6, -57, 9], [-12, -58, 9],
            [12, -66, 8],
          ];
    final n = cl.length;
    for (var i = 0; i < n; i++) {
      final q = cl[i];
      final gi = _smooth(g * 1.5 - i * 0.12);
      if (gi <= 0) continue;
      // پاییز/زمستان: خوشه‌های آخر زودتر می‌ریزند
      final lv = ((leafK * 1.25 - i / n * 0.6) / 0.35).clamp(0.0, 1.0).toDouble();
      if (lv <= 0) continue;
      final hh = _h(seed * 7 + i, 5);
      final cs = _leafColors(hh, qs.$1);
      final c = Offset(q[0] * u + sway, q[1] * u);
      final r = q[2] * u * gi * (0.55 + 0.45 * lv) * (1 + 0.08 * S.summer);
      canvas.drawCircle(c + Offset(1.2 * u, 1.8 * u), r,
          Paint()..color = cs.$1.withValues(alpha: 0.95 * lv));
      canvas.drawCircle(c + Offset(-1.0 * u, -1.0 * u), r * 0.82,
          Paint()..color = cs.$2.withValues(alpha: 0.95 * lv));
      canvas.drawCircle(c + Offset(-0.35 * r, -0.4 * r), r * 0.34,
          Paint()..color = Colors.white.withValues(alpha: 0.12 * lv));
    }
    // برگ‌های در حالِ افتادن (زردشدن/ریزشِ ناگهانیِ کوانتومی)
    if (g >= 1.0) {
      final fa = math.max(qs.$2, qs.$1 * 0.6);
      if (fa > 0.05) _leafFall(canvas, u, t, seed, fa, qs.$1);
    }
    // شکوفه‌ی تدریجی: با هر پیشرفت یک شکوفه‌ی کوچک
    if (S.bloom > 0.01 && g > 0.6 && _bloomN > 0) {
      final cnt = math.min(_bloomN, 14);
      final shown = (cnt * S.bloom).ceil();
      for (var k = 0; k < shown; k++) {
        final cq = cl[(k * 3 + seed) % n];
        final a = _h(seed * 13 + k, 31) * math.pi * 2;
        final rr = _h(seed * 13 + k, 32) * cq[2] * 0.9 * u;
        final c = Offset(cq[0] * u + sway + math.cos(a) * rr,
            cq[1] * u + math.sin(a) * rr * 0.8);
        final petal = k.isEven ? const Color(0xFFF7B6CF) : const Color(0xFFFFF1F5);
        for (var j = 0; j < 5; j++) {
          final pa = j * math.pi * 2 / 5 + k;
          canvas.drawCircle(c + Offset(math.cos(pa), math.sin(pa)) * 1.5 * u,
              1.3 * u, Paint()..color = petal.withValues(alpha: 0.97));
        }
        canvas.drawCircle(c, 0.9 * u, Paint()..color = const Color(0xFFFFD54F));
      }
    }
    // درخششِ لحظه‌ی بیدارشدن
    if (g > 0 && g < 1.0) {
      final glow = math.sin(g * math.pi);
      canvas.drawCircle(Offset(sway, -50 * u), 34 * u * (0.6 + g * 0.6),
          Paint()..color = const Color(0xFFFFE9A0).withValues(alpha: 0.30 * glow));
    }
    canvas.restore();
  }

  /// بوته‌ی سبز: خشک = شاخه‌های قهوه‌ای، زنده = برگ (با رنگِ فصل) و گلِ ریز
  static void _shrub(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed) {
    final S = _ss;
    final qs = _quantum(seed + 5003, t);
    final u = s;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    _shadow(canvas, 28, u, dark);
    final twig = Color.lerp(_dryWood(dark), const Color(0xFF6B5030), g)!;
    final tp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.3 * u
      ..color = twig;
    final sway = math.sin(t * 1.3 + seed) * 1.0 * u * (0.3 + 0.7 * g);
    for (var i = 0; i < 7; i++) {
      final a = -math.pi * (0.12 + 0.76 * i / 6);
      final len = (10 + _h(seed * 3 + i, 9) * 6) * u;
      final tip = Offset(math.cos(a) * len + sway, math.sin(a) * len * 0.95);
      canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(tip.dx * 0.3, tip.dy * 0.9, tip.dx, tip.dy),
          tp);
    }
    const cl = <List<double>>[
      [-9, -9, 6.5], [0, -14, 7.5], [9, -9, 6.5], [-4, -6, 6], [5, -5, 6],
    ];
    final lv = ((1 - 0.5 * qs.$2) * 1.3).clamp(0.0, 1.0).toDouble();
    if (g > 0 && lv > 0) {
      for (var i = 0; i < cl.length; i++) {
        final q = cl[i];
        final gi = _smooth(g * 1.5 - i * 0.12);
        if (gi <= 0) continue;
        final cs = _leafColors(_h(seed * 5 + i, 6), qs.$1);
        final c = Offset(q[0] * u + sway, q[1] * u);
        final r = q[2] * u * gi * (0.6 + 0.4 * lv);
        canvas.drawCircle(c + Offset(0.8 * u, 1.2 * u), r,
            Paint()..color = cs.$1.withValues(alpha: 0.95 * lv));
        canvas.drawCircle(c + Offset(-0.7 * u, -0.7 * u), r * 0.8,
            Paint()..color = cs.$2.withValues(alpha: 0.95 * lv));
      }
      if (g > 0.8 && S.flowers > 0.3) {
        final cnt = math.min(math.max(_bloomN, 2), 8);
        for (var k = 0; k < cnt; k++) {
          final q = cl[k % cl.length];
          final c = Offset(
              q[0] * u + sway + (_h(seed * 9 + k, 61) - 0.5) * 8 * u,
              q[1] * u + (_h(seed * 9 + k, 62) - 0.5) * 6 * u);
          canvas.drawCircle(
              c,
              1.4 * u * S.flowers,
              Paint()
                ..color = k.isEven
                    ? const Color(0xFFFF8FB3)
                    : const Color(0xFFFFE08A));
        }
      }
    }
    canvas.restore();
  }

  /// بوته‌ی گل: خشک = ساقه‌های لخت، میانه = غنچه، کامل = گل‌های باز
  static void _flowers(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed) {
    final u = s;
    final gw = g; // برای درخششِ بیدارشدن
    g = g * (0.3 + 0.7 * _ss.flowers); // پاییز/زمستان: گل‌ها کم‌کم خشک می‌شوند
    canvas.save();
    canvas.translate(p.dx, p.dy);
    _shadow(canvas, 26, u, dark);
    final dry = dark ? const Color(0xFF8E7C58) : const Color(0xFF8D7A4F);
    final live = dark ? const Color(0xFF5FAF6A) : const Color(0xFF4F9D54);
    final stemC = Color.lerp(dry, live, g)!;
    final sp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (1.3 + 0.5 * g) * u
      ..color = stemC;
    const cols = [
      Color(0xFFFF7FAE),
      Color(0xFFFFD54F),
      Color(0xFFB69CFF),
      Color(0xFFFF9A6B),
      Color(0xFFFFFFFF),
    ];
    const n = 5;
    final bud = _smooth((g - 0.35) / 0.3);
    final open = _smooth((g - 0.65) / 0.35);
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + (i - 2) * 0.34;
      final len = (13 + _h(seed * 5 + i, 3) * 9) * u * (0.55 + 0.45 * g);
      final sway = math.sin(t * 1.4 + i + seed) * 1.4 * u * (0.3 + 0.7 * g);
      final droop = (1 - g) * 4 * u;
      final tip = Offset(
          math.cos(a) * len + sway + (i - 2) * droop * 0.5, math.sin(a) * len + droop);
      canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(tip.dx * 0.2, tip.dy * 0.6, tip.dx, tip.dy),
          sp);
      if (g > 0.2) {
        final lf = _smooth((g - 0.2) / 0.3);
        canvas.drawCircle(Offset(tip.dx * 0.45, tip.dy * 0.5), 2.3 * u * lf,
            Paint()..color = const Color(0xFF6DBE6F).withValues(alpha: 0.95));
      }
      final c = cols[(seed + i) % cols.length];
      if (bud > 0 && open < 1) {
        final b = bud * (1 - open);
        canvas.drawOval(
            Rect.fromCenter(
                center: tip + Offset(0, -2.0 * u * b),
                width: 3.2 * u * b,
                height: 5.4 * u * b),
            Paint()..color = c);
        canvas.drawCircle(tip, 1.5 * u * b,
            Paint()..color = const Color(0xFF4F9D54));
      }
      if (open > 0) {
        for (var k = 0; k < 5; k++) {
          final pa = k * math.pi * 2 / 5 + i;
          canvas.drawCircle(
              tip + Offset(math.cos(pa) * 2.6 * u * open, math.sin(pa) * 2.6 * u * open - u),
              1.9 * u * open,
              Paint()..color = c.withValues(alpha: 0.96));
        }
        canvas.drawCircle(tip + Offset(0, -u), 1.4 * u * open,
            Paint()..color = const Color(0xFFFFE08A));
      }
    }
    if (gw < 1.0 && gw > 0) {
      final glow = math.sin(gw * math.pi);
      canvas.drawCircle(Offset(0, -14 * u), 22 * u * (0.6 + g * 0.6),
          Paint()..color = const Color(0xFFFFE9A0).withValues(alpha: 0.28 * glow));
    }
    canvas.restore();
  }

  /// کاکتوس (برای زیبایی بیابان)
  static void _cactus(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed) {
    final u = s * 0.9;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    _shadow(canvas, 26, u, dark);
    final dry = dark ? const Color(0xFF9C8F66) : const Color(0xFFA89A6A);
    final live = dark ? const Color(0xFF4E9B63) : const Color(0xFF4F9D5D);
    final c = Color.lerp(dry, live, g)!;
    final fp = Paint()..color = c;
    final hi = Paint()..color = Colors.white.withValues(alpha: 0.12 + 0.1 * g);
    final h = (30 + 8 * g) * u; // خشک کمی چروکیده
    final body = RRect.fromRectAndRadius(
        Rect.fromLTRB(-5 * u, -h, 5 * u, 0), Radius.circular(5 * u));
    canvas.drawRRect(body, fp);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTRB(-3 * u, -h + 3 * u, -1 * u, -3 * u), Radius.circular(1 * u)),
        hi);
    final armUp = (10 + 8 * g) * u;
    for (final side in const [-1.0, 1.0]) {
      final y = -h * (side < 0 ? 0.42 : 0.58);
      // بازو: افقی بعد عمودی (خشک: کمی آویزان)
      final ex = side * 12 * u;
      final arm = Path()
        ..moveTo(side * 4 * u, y)
        ..lineTo(ex, y + (1 - g) * 3 * u);
      canvas.drawPath(
          arm,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 5 * u
            ..color = c);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTRB(ex - 2.5 * u, y + (1 - g) * 3 * u - armUp, ex + 2.5 * u,
                  y + (1 - g) * 3 * u),
              Radius.circular(2.5 * u)),
          fp);
    }
    // خارها
    final sp = Paint()
      ..strokeWidth = 0.7 * u
      ..color = Colors.white.withValues(alpha: 0.6);
    for (var i = 0; i < 5; i++) {
      final y = -h * (0.15 + 0.17 * i);
      final dx = (i.isEven ? -1 : 1) * 5 * u;
      canvas.drawLine(Offset(dx, y), Offset(dx * 1.5, y - 1.5 * u), sp);
    }
    // گلِ صورتیِ سرِ کاکتوس
    if (g > 0.75 && _ss.flowers > 0.05) {
      final f = _smooth((g - 0.75) / 0.25) * _ss.flowers;
      canvas.drawCircle(Offset(0, -h - 1.5 * u), 3.4 * u * f,
          Paint()..color = const Color(0xFFFF7FAE).withValues(alpha: 0.95));
      canvas.drawCircle(Offset(0, -h - 1.5 * u), 1.4 * u * f,
          Paint()..color = const Color(0xFFFFE08A));
    }
    canvas.restore();
  }

  /// بوته‌ی خار کوچک: خشک = گره‌ی قهوه‌ای، زنده = سبز با گلِ ریز
  static void _thorn(Canvas canvas, Offset p, double s, double g, double t,
      bool dark, int seed) {
    if (g <= 0 && WorldSprites.has('thorn_dry')) {
      WorldSprites.dark = dark;
      WorldSprites.draw(canvas, 'thorn_dry', p, 20 * s, shadowW: 0.4);
      return;
    }
    final u = s;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    _shadow(canvas, 22, u, dark);
    final dry = dark ? const Color(0xFF8E7C58) : const Color(0xFF8D7A4F);
    final live = dark ? const Color(0xFF5FAF6A) : const Color(0xFF4F9D54);
    final c = Color.lerp(dry, live, g)!;
    final lp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (1.4 + 0.5 * g) * u
      ..color = c;
    final sway = math.sin(t * 1.3 + seed) * 1.0 * u * (0.3 + 0.7 * g);
    const n = 9;
    for (var i = 0; i < n; i++) {
      final a = -math.pi * (0.1 + 0.8 * i / (n - 1));
      final len = (9 + _h(seed * 3 + i, 9) * 6 + 5 * g) * u;
      final tip = Offset(math.cos(a) * len + sway, math.sin(a) * len * 0.9);
      canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(tip.dx * 0.3, tip.dy * 0.9, tip.dx, tip.dy),
          lp);
      if (g > 0.3) {
        final gi = _smooth((g - 0.3) / 0.7);
        canvas.drawCircle(tip, 1.9 * u * gi,
            Paint()..color = const Color(0xFF6DBE6F).withValues(alpha: 0.95));
      }
    }
    if (g > 0.7 && _ss.flowers > 0.05) {
      final f = _smooth((g - 0.7) / 0.3) * _ss.flowers;
      final fc = seed % 2 == 0 ? const Color(0xFFFFD54F) : const Color(0xFFFF8FB3);
      for (var i = 0; i < 3; i++) {
        canvas.drawCircle(
            Offset((i - 1) * 4.5 * u + sway, -(9 + (i % 2) * 4) * u),
            1.7 * u * f,
            Paint()..color = fc);
      }
    }
    canvas.restore();
  }

  // ───────────────────────── چشمه ─────────────────────────

  static double _pondW(double size, int age) =>
      size * (80 + 80 * _smooth(age / 10));

  static void _spring(
      Canvas canvas, Offset p, double s, double g, double t, bool dark, int seed) {
    final u = s;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    // خاکِ ترک‌خورده
    final mud = dark ? const Color(0xFF8D7A55) : const Color(0xFFB59A6A);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 58 * u, height: 22 * u),
        Paint()..color = mud.withValues(alpha: 0.55 * (1 - g * 0.5)));
    if (g < 1.0) {
      final cp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2 * u
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF5E4A2C).withValues(alpha: 0.55 * (1 - g));
      const cr = <List<double>>[
        [-20, -2, -8, 1], [-8, 1, -4, 6], [4, -3, 14, 0],
        [14, 0, 21, 5], [-4, 5, 4, 7], [10, -6, 17, -9],
      ];
      for (final c in cr) {
        canvas.drawLine(Offset(c[0] * u, c[1] * u), Offset(c[2] * u, c[3] * u), cp);
      }
    }
    // آب
    if (g > 0.0) {
      final rx = 22 * u * g, ry = 8.5 * u * g;
      final water = dark ? const Color(0xFF4A9AD0) : const Color(0xFF58B7E8);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
          Paint()..color = water.withValues(alpha: 0.88));
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(-rx * 0.25, -ry * 0.25),
              width: rx * 1.2,
              height: ry * 0.9),
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.22));
      // حلقه‌های آرامِ روی آب
      for (var k = 0; k < 2; k++) {
        final ph = (t * 0.55 + k * 0.5 + seed * 0.13) % 1.0;
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset.zero, width: rx * 2 * ph, height: ry * 2 * ph),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.1 * u
              ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.55 * (1 - ph) * g));
      }
      // جوششِ آب: چند قطره‌ی بالا‌پایین
      final dp = Paint()..color = water.withValues(alpha: 0.85 * g);
      for (var k = 0; k < 4; k++) {
        final ph = (t * 0.9 + k * 0.27 + _h(seed, 9 + k)) % 1.0;
        final x = (k - 1.5) * 4.0 * u + math.sin(k * 2.1 + seed) * 2 * u;
        final y = -math.sin(ph * math.pi) * (10 + k * 3) * u * g;
        canvas.drawCircle(Offset(x, y - 3 * u), (1.3 + 0.3 * (k % 2)) * u, dp);
      }
    }
    // علف دورِ چشمه: خشک → سبز
    final tufts = <List<double>>[
      [-27, 1], [-20, 8], [-6, 11], [9, 10], [22, 7], [28, 0], [-24, -6], [24, -6],
    ];
    for (var i = 0; i < tufts.length; i++) {
      final q = tufts[i];
      final col = Color.lerp(const Color(0xFFB6A06A), const Color(0xFF5DB664), g)!;
      final tp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.5 * u
        ..color = col.withValues(alpha: 0.85);
      final len = (4 + 4 * g + (i % 3)) * u;
      final sw = math.sin(t * 1.4 + i + seed) * 1.2 * u;
      final b = Offset(q[0] * u, q[1] * u);
      canvas.drawLine(b, b + Offset(sw - 1.8 * u, -len), tp);
      canvas.drawLine(b, b + Offset(sw + 1.8 * u, -len * 0.85), tp);
    }
    canvas.restore();
  }

  // ───────────────────────── رسم: هیولاها ─────────────────────────

  /// بعد از جاده‌ها و قبل از «من» صدا زده می‌شود. [twigs] = hits.twigs
  /// (مسیرِ خودِ هر شاخه از نوک به‌سمتِ پدر؛ فقط شاخه‌های دیده‌شده در این فریم).
  static void paintMonsters(Canvas canvas, MapState s,
      Map<String, TwigGeom> twigs, double t, bool dark, double zoom) {
    final z = zoom <= 0 ? 1.0 : zoom;
    final boost = (15.0 / (17.0 * z)).clamp(1.0, 3.2).toDouble();
    final now = _nowMs();

    // فهرستِ (نوع، سنِ خداحافظی) برای یک گره: هیولاهای فعال + پروانه‌شونده‌ها
    List<(String, double)> items(Map<String, dynamic> ex) {
      final out = <(String, double)>[];
      for (final m in monstersOf(ex)) {
        out.add((m, -1.0));
      }
      for (final fw in _farewellsOf(ex)) {
        final at = (fw['at'] as num?)?.toInt() ?? 0;
        final ty = fw['type'];
        final age = (now - at) / 1000.0;
        if (ty is String && age >= 0 && age < 4.6) out.add((ty, age));
      }
      return out;
    }

    int seedOf(String id) {
      var seed = 0;
      for (final ch in id.codeUnits) {
        seed = (seed * 31 + ch) & 0xFFFF;
      }
      return seed;
    }

    void one(ActionNode a) {
      final list = items(a.extra);
      if (list.isEmpty) return;
      final geo = twigs[a.id];
      if (geo == null || geo.pts.length < 2) return;
      final r = 17.0 * boost;
      final seed = seedOf(a.id);
      // فاصله‌ی کافی تا روی هم نیفتند: گام = ۲.۵ برابرِ شعاع، در طولِ جاده
      var len = 0.0;
      for (var k = 1; k < geo.pts.length; k++) {
        len += (geo.pts[k] - geo.pts[k - 1]).distance;
      }
      final n = list.length;
      final step = len <= 0 ? 0.0 : (r * 2.5) / len;
      for (var i = 0; i < n; i++) {
        final f = (0.5 + (i - (n - 1) / 2) * step).clamp(0.04, 0.96).toDouble();
        final hp = _along(geo.pts, f);
        final dir = hp.$2;
        final side = i.isEven ? 1.0 : -1.0;
        final c = hp.$1 + Offset(-math.sin(dir), math.cos(dir)) * (r * 0.55 * side);
        _monster(canvas, list[i].$1, c, r, t, seed + i * 17, dark, list[i].$2);
      }
    }

    // هدف و نشانه: هیولاها دورِ خودِ گره، کمی پایین‌تر از آیکون
    void around(String id, Map<String, dynamic> ex, Offset c, double rad) {
      final list = items(ex);
      if (list.isEmpty) return;
      final r = 17.0 * boost;
      final seed = seedOf(id);
      // ردیفِ افقی زیرِ آیکون، با فاصله‌ی کافی؛ اگر زیاد بود در چند ردیف
      final gap = r * 2.5;
      final perRow = math.max(1, math.min(list.length, 4));
      for (var i = 0; i < list.length; i++) {
        final row = i ~/ perRow;
        final inRow = math.min(perRow, list.length - row * perRow);
        final col = i - row * perRow;
        final p = Offset(c.dx + (col - (inRow - 1) / 2) * gap,
            c.dy + rad + r * 1.3 + row * gap);
        _monster(canvas, list[i].$1, p, r, t, seed + i * 17, dark, list[i].$2);
      }
    }

    void walk(List<ActionNode> l) {
      for (final a in l) {
        one(a);
        walk(a.children);
      }
    }

    for (final g in s.goals) {
      if (g.extra['hidden'] == true) continue;
      around(g.id, g.extra, Offset(g.x, g.y),
          g.radius * math.max(1.0, g.iconScale));
      walk(g.actions);
    }
    for (final r in s.rings) {
      around(r.id, r.extra, Offset(r.x, r.y),
          r.radius * math.max(1.0, r.iconScale));
      walk(r.actions);
    }
  }

  /// نقطه و جهتِ روی چندخطی در کسرِ [f] از طول
  static (Offset, double) _along(List<Offset> pts, double f) {
    var len = 0.0;
    for (var i = 1; i < pts.length; i++) {
      len += (pts[i] - pts[i - 1]).distance;
    }
    var d = len * f.clamp(0.0, 1.0);
    for (var i = 1; i < pts.length; i++) {
      final seg = (pts[i] - pts[i - 1]).distance;
      if (d <= seg || i == pts.length - 1) {
        final k = seg == 0 ? 0.0 : (d / seg).clamp(0.0, 1.0).toDouble();
        final v = pts[i] - pts[i - 1];
        return (Offset.lerp(pts[i - 1], pts[i], k)!, math.atan2(v.dy, v.dx));
      }
      d -= seg;
    }
    return (pts.first, 0.0);
  }

  static const Color _ink = Color(0xFF2A2A3C);

  static Color _bodyColor(String type, bool dark) {
    switch (type) {
      case 'lazy':
        return dark ? const Color(0xFFB7A68E) : const Color(0xFFA8977F);
      case 'cloud':
        return dark ? const Color(0xFF8A91AE) : const Color(0xFF6E7694);
      case 'judge':
        return dark ? const Color(0xFFA996E0) : const Color(0xFF9B87D6);
      case 'ocd':
        return dark ? const Color(0xFF74C4BA) : const Color(0xFF62B3AA);
      case 'fail':
        return dark ? const Color(0xFFE8A08C) : const Color(0xFFDF8F7A);
      default:
        return dark ? const Color(0xFF8FB0D8) : const Color(0xFF7FA0C9);
    }
  }

  static void _monster(Canvas canvas, String type, Offset c, double r, double t,
      int seed, bool dark, double age) {
    final ph = seed * 0.37;
    final farewell = age >= 0;
    final body = _bodyColor(type, dark);

    // ضریب‌های مرحله‌ی خداحافظی
    final bodyA = farewell ? 1 - _smooth((age - 1.7) / 0.5) : 1.0;
    final flyA = farewell
        ? _smooth((age - 1.8) / 0.5) * (1 - _smooth((age - 3.8) / 0.8))
        : 0.0;
    final happy = farewell && age < 2.2;

    var bob = math.sin(t * 2.1 + ph) * r * 0.07;
    if (farewell && age < 2.0) {
      bob -= math.sin(age * 7).abs() * r * 0.35 * (1 - age / 2.0);
    }
    var jx = 0.0;
    if (type == 'ocd' && !farewell && ((t * 0.7 + ph) % 1.0) < 0.15) {
      jx = math.sin(t * 40) * r * 0.05;
    }
    if (type == 'fail' && !farewell) jx = math.sin(t * 22 + ph) * r * 0.035;
    final center = c + Offset(jx, bob);

    if (bodyA > 0.02) {
      // سایه‌ی زیرِ هیولا
      canvas.drawOval(
          Rect.fromCenter(
              center: c + Offset(0, r * 0.95),
              width: r * 1.7,
              height: r * 0.4),
          Paint()
            ..color =
                const Color(0xFF000000).withValues(alpha: 0.14 * bodyA));
      canvas.save();
      // کوچک‌شدن هنگامِ تبدیل به پروانه
      canvas.translate(center.dx, center.dy);
      final sc = 0.55 + 0.45 * bodyA;
      canvas.scale(sc, sc);
      _drawBody(canvas, type, r, t, ph, body, bodyA, happy, dark);
      canvas.restore();
    }

    if (farewell) {
      // دل‌ها
      if (age < 2.2) {
        final hp = Paint()
          ..color = const Color(0xFFFF7A9C).withValues(alpha: 0.85);
        for (var k = 0; k < 3; k++) {
          final q = ((age * 0.8 + k * 0.33) % 1.0);
          final hx = center.dx + (k - 1) * r * 0.7 + math.sin(q * 6 + k) * r * 0.15;
          final hy = center.dy - r * 1.2 - q * r * 1.6;
          _heart(canvas, Offset(hx, hy), r * 0.22 * (1 - q * 0.4), hp,
              (1 - q).clamp(0.0, 1.0).toDouble());
        }
      }
      // پروانه
      if (flyA > 0.02) {
        final fa = (age - 2.0).clamp(0.0, 3.0).toDouble();
        final px = center.dx + math.sin(fa * 2.2) * r * 0.9;
        final py = center.dy - r * 0.4 - fa * r * 2.0;
        _butterfly(canvas, Offset(px, py), r * 0.7, body, t, flyA);
      }
    }
  }

  static void _heart(Canvas canvas, Offset c, double s, Paint p, double a) {
    if (a <= 0.02) return;
    final path = Path()
      ..moveTo(c.dx, c.dy + s * 1.1)
      ..cubicTo(c.dx - s * 2.2, c.dy - s * 0.2, c.dx - s * 0.9, c.dy - s * 1.7,
          c.dx, c.dy - s * 0.5)
      ..cubicTo(c.dx + s * 0.9, c.dy - s * 1.7, c.dx + s * 2.2, c.dy - s * 0.2,
          c.dx, c.dy + s * 1.1)
      ..close();
    canvas.drawPath(path, Paint()..color = p.color.withValues(alpha: 0.85 * a));
  }

  static void _butterfly(
      Canvas canvas, Offset c, double s, Color body, double t, double a) {
    final flap = (math.sin(t * 16)).abs() * 0.8 + 0.2;
    final wing = Color.lerp(body, const Color(0xFFFFFFFF), 0.35)!;
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(side * flap, 1.0);
      canvas.drawOval(Rect.fromLTWH(0, -s * 0.9, s * 0.95, s * 0.95),
          Paint()..color = wing.withValues(alpha: 0.9 * a));
      canvas.drawOval(Rect.fromLTWH(0, -s * 0.05, s * 0.7, s * 0.75),
          Paint()..color = body.withValues(alpha: 0.85 * a));
      canvas.restore();
    }
    canvas.drawLine(
        c + Offset(0, -s * 0.7),
        c + Offset(0, s * 0.5),
        Paint()
          ..strokeWidth = s * 0.14
          ..strokeCap = StrokeCap.round
          ..color = _ink.withValues(alpha: 0.8 * a));
  }

  // ───────────────────────── بدنِ هر هیولا ─────────────────────────

  static void _drawBody(Canvas canvas, String type, double r, double t,
      double ph, Color body, double a, bool happy, bool dark) {
    final edge = Color.lerp(body, const Color(0xFF000000), 0.28)!;
    final lite = Color.lerp(body, const Color(0xFFFFFFFF), 0.38)!;
    final fill = Paint()..color = body.withValues(alpha: a);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = edge.withValues(alpha: 0.85 * a);

    switch (type) {
      case 'lazy':
        {
          // دست‌هایی که آویزان‌اند
          final arm = Path()
            ..moveTo(-r * 0.85, -r * 0.1)
            ..quadraticBezierTo(-r * 1.25, r * 0.35, -r * 0.95, r * 0.8);
          final arm2 = Path()
            ..moveTo(r * 0.85, -r * 0.1)
            ..quadraticBezierTo(r * 1.25, r * 0.35, r * 0.95, r * 0.8);
          final ap = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.34
            ..strokeCap = StrokeCap.round
            ..color = body.withValues(alpha: a);
          canvas.drawPath(arm, ap);
          canvas.drawPath(arm2, ap);
          final o = Rect.fromCenter(
              center: Offset.zero, width: r * 2.0, height: r * 1.8);
          canvas.drawOval(o, fill);
          canvas.drawOval(o, line);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(0, r * 0.28), width: r * 1.2, height: r * 0.95),
              Paint()..color = lite.withValues(alpha: 0.7 * a));
          // صورتِ خواب‌آلود
          _eyes(canvas, r, a, happy ? 'happy' : 'sleepy', 0.42, 0.26, 0, 0);
          _blush(canvas, r, a, happy ? 0.5 : 0.28);
          if (!happy) {
            // zzz
            final zp = Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = r * 0.08
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFF6A6F8A).withValues(alpha: 0.9 * a);
            for (var k = 0; k < 2; k++) {
              final q = ((t * 0.45 + k * 0.5 + ph) % 1.0);
              final zs = r * (0.16 + 0.09 * k);
              final zc = Offset(r * 0.9 + q * r * 0.5, -r * 0.9 - q * r * 0.9);
              final al = (1 - q).clamp(0.0, 1.0).toDouble();
              zp.color = const Color(0xFF6A6F8A).withValues(alpha: 0.9 * a * al);
              canvas.drawPath(
                  Path()
                    ..moveTo(zc.dx - zs, zc.dy - zs)
                    ..lineTo(zc.dx + zs, zc.dy - zs)
                    ..lineTo(zc.dx - zs, zc.dy + zs)
                    ..lineTo(zc.dx + zs, zc.dy + zs),
                  zp);
            }
          }
        }
        break;
      case 'cloud':
        {
          final puffs = <List<double>>[
            [-0.75, 0.12, 0.62],
            [0.75, 0.12, 0.62],
            [-0.3, -0.38, 0.72],
            [0.38, -0.3, 0.66],
            [0.0, 0.2, 0.8],
          ];
          for (final q in puffs) {
            canvas.drawCircle(Offset(q[0] * r, q[1] * r), q[2] * r, fill);
          }
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(-r * 0.15, -r * 0.35),
                  width: r * 1.1,
                  height: r * 0.6),
              Paint()..color = lite.withValues(alpha: 0.45 * a));
          _eyes(canvas, r, a, happy ? 'happy' : 'sad', 0.38, 0.22, 0, 0.12);
          _blush(canvas, r, a, 0.3);
          if (!happy) {
            // باران
            final rp = Paint()
              ..strokeWidth = r * 0.07
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFF8DB4E8).withValues(alpha: 0.85 * a);
            for (var k = 0; k < 3; k++) {
              final q = ((t * 0.9 + k * 0.33 + ph) % 1.0);
              final x = (k - 1) * r * 0.55;
              final y = r * 0.85 + q * r * 0.9;
              rp.color = const Color(0xFF8DB4E8)
                  .withValues(alpha: 0.85 * a * (1 - q).clamp(0.0, 1.0));
              canvas.drawLine(Offset(x, y), Offset(x - r * 0.05, y + r * 0.22), rp);
            }
          }
        }
        break;
      case 'judge':
        {
          // پشمالو
          for (var k = 0; k < 14; k++) {
            final ang = k / 14 * math.pi * 2;
            final wob = math.sin(t * 3 + k + ph) * 0.05;
            final r0 = r * 0.9, r1 = r * (1.18 + wob);
            canvas.drawLine(Offset(math.cos(ang) * r0, math.sin(ang) * r0),
                Offset(math.cos(ang) * r1, math.sin(ang) * r1),
                Paint()
                  ..strokeWidth = r * 0.16
                  ..strokeCap = StrokeCap.round
                  ..color = body.withValues(alpha: a));
          }
          canvas.drawCircle(Offset.zero, r, fill);
          canvas.drawCircle(Offset.zero, r, line);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(-r * 0.25, -r * 0.45),
                  width: r * 0.9,
                  height: r * 0.5),
              Paint()..color = lite.withValues(alpha: 0.45 * a));
          // سه چشم که دور و بر را نگاه می‌کنند
          final lx = math.sin(t * 0.9 + ph) * 0.35;
          final ly = math.cos(t * 0.7 + ph) * 0.2;
          if (happy) {
            _eyes(canvas, r, a, 'happy', 0.42, 0.26, 0, 0);
          } else {
            final spots = <List<double>>[
              [0.0, -0.32, 0.30],
              [-0.5, -0.02, 0.22],
              [0.5, -0.02, 0.22],
            ];
            for (final q in spots) {
              final ec = Offset(q[0] * r, q[1] * r);
              final er = q[2] * r;
              canvas.drawCircle(
                  ec, er, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: a));
              canvas.drawCircle(
                  ec + Offset(lx * er * 0.6, ly * er * 0.6),
                  er * 0.5,
                  Paint()..color = _ink.withValues(alpha: a));
            }
            // دهانِ نگران
            final mp = Path()
              ..moveTo(-r * 0.25, r * 0.5)
              ..quadraticBezierTo(-r * 0.12, r * 0.4, 0, r * 0.5)
              ..quadraticBezierTo(r * 0.12, r * 0.6, r * 0.25, r * 0.5);
            canvas.drawPath(
                mp,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = r * 0.07
                  ..strokeCap = StrokeCap.round
                  ..color = _ink.withValues(alpha: 0.8 * a));
          }
          _blush(canvas, r, a, 0.28);
        }
        break;
      case 'ocd':
        {
          // دوتا فرِ بالای سر
          final tuft = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.12
            ..strokeCap = StrokeCap.round
            ..color = edge.withValues(alpha: 0.9 * a);
          canvas.drawPath(
              Path()
                ..moveTo(-r * 0.15, -r * 0.9)
                ..quadraticBezierTo(-r * 0.5, -r * 1.35, -r * 0.1, -r * 1.35),
              tuft);
          canvas.drawPath(
              Path()
                ..moveTo(r * 0.2, -r * 0.92)
                ..quadraticBezierTo(r * 0.6, -r * 1.3, r * 0.3, -r * 1.4),
              tuft);
          canvas.drawCircle(Offset.zero, r, fill);
          canvas.drawCircle(Offset.zero, r, line);
          // فنرِ روی شکم
          final sp = Path();
          const turns = 2.2;
          for (var i = 0; i <= 40; i++) {
            final f = i / 40;
            final ang = f * turns * math.pi * 2 + t * 1.2;
            final rr = r * 0.42 * f;
            final pt = Offset(math.cos(ang) * rr, r * 0.38 + math.sin(ang) * rr * 0.8);
            if (i == 0) {
              sp.moveTo(pt.dx, pt.dy);
            } else {
              sp.lineTo(pt.dx, pt.dy);
            }
          }
          canvas.drawPath(
              sp,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = r * 0.07
                ..strokeCap = StrokeCap.round
                ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.75 * a));
          _eyes(canvas, r, a, happy ? 'happy' : 'wide', 0.4, 0.27, 0, -0.18);
          _blush(canvas, r, a, 0.26);
        }
        break;
      case 'fail':
        {
          // گلوله‌ی ترک‌خورده‌ی لرزان
          final o = Rect.fromCenter(
              center: Offset.zero, width: r * 1.95, height: r * 1.85);
          canvas.drawOval(o, fill);
          canvas.drawOval(o, line);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(-r * 0.3, -r * 0.45),
                  width: r * 0.8,
                  height: r * 0.45),
              Paint()..color = lite.withValues(alpha: 0.45 * a));
          if (!happy) {
            // ترکِ زیگزاگ از بالا
            canvas.drawPath(
                Path()
                  ..moveTo(r * 0.12, -r * 0.92)
                  ..lineTo(-r * 0.05, -r * 0.62)
                  ..lineTo(r * 0.16, -r * 0.45)
                  ..lineTo(-r * 0.02, -r * 0.22),
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = r * 0.08
                  ..strokeCap = StrokeCap.round
                  ..strokeJoin = StrokeJoin.round
                  ..color = _ink.withValues(alpha: 0.75 * a));
          }
          _eyes(canvas, r, a, happy ? 'happy' : 'wide', 0.4, 0.2, 0, 0.1);
          if (!happy) {
            // دهانِ لرزان
            final mp = Path()..moveTo(-r * 0.28, r * 0.55);
            for (var i = 1; i <= 4; i++) {
              mp.lineTo(-r * 0.28 + i * r * 0.14, r * (i.isOdd ? 0.46 : 0.58));
            }
            canvas.drawPath(
                mp,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = r * 0.07
                  ..strokeCap = StrokeCap.round
                  ..strokeJoin = StrokeJoin.round
                  ..color = _ink.withValues(alpha: 0.8 * a));
            // قطره‌ی عرق
            final q = ((t * 0.6 + ph) % 1.0);
            final dc = Offset(r * 0.78, -r * 0.5 + q * r * 0.7);
            canvas.drawPath(
                Path()
                  ..moveTo(dc.dx, dc.dy - r * 0.2)
                  ..quadraticBezierTo(
                      dc.dx + r * 0.16, dc.dy + r * 0.02, dc.dx, dc.dy + r * 0.14)
                  ..quadraticBezierTo(
                      dc.dx - r * 0.16, dc.dy + r * 0.02, dc.dx, dc.dy - r * 0.2),
                Paint()
                  ..color = const Color(0xFF8DB4E8)
                      .withValues(alpha: 0.85 * a * (1 - q).clamp(0.0, 1.0)));
          }
          _blush(canvas, r, a, 0.3);
        }
        break;
      default:
        {
          final o = Rect.fromCenter(
              center: Offset.zero, width: r * 2.0, height: r * 1.85);
          canvas.drawOval(o, fill);
          canvas.drawOval(o, line);
          canvas.drawOval(
              Rect.fromCenter(
                  center: Offset(-r * 0.25, -r * 0.4),
                  width: r * 0.95,
                  height: r * 0.5),
              Paint()..color = lite.withValues(alpha: 0.45 * a));
          _eyes(canvas, r, a, happy ? 'happy' : 'wide', 0.4, 0.26,
              happy ? 0 : -0.35, -0.3);
          if (!happy) {
            // ابروی بالارفته
            canvas.drawLine(
                Offset(r * 0.18, -r * 0.62),
                Offset(r * 0.62, -r * 0.8),
                Paint()
                  ..strokeWidth = r * 0.08
                  ..strokeCap = StrokeCap.round
                  ..color = _ink.withValues(alpha: 0.8 * a));
          }
          _blush(canvas, r, a, 0.26);
          // علامت‌سوالِ شناور
          final qy = -r * 1.35 + math.sin(t * 2.0 + ph) * r * 0.1;
          final qp = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.14
            ..strokeCap = StrokeCap.round
            ..color = edge.withValues(alpha: 0.9 * a);
          if (!happy) {
            final q = Path()
              ..moveTo(-r * 0.22, qy - r * 0.12)
              ..cubicTo(-r * 0.22, qy - r * 0.55, r * 0.3, qy - r * 0.55,
                  r * 0.3, qy - r * 0.2)
              ..cubicTo(r * 0.3, qy + r * 0.05, 0, qy + r * 0.05, 0, qy + r * 0.3);
            canvas.drawPath(q, qp);
            canvas.drawCircle(Offset(0, qy + r * 0.55), r * 0.08,
                Paint()..color = edge.withValues(alpha: 0.9 * a));
          }
        }
        break;
    }
  }

  /// صورتِ هیولا. mode: sleepy | happy | sad | wide
  static void _eyes(Canvas canvas, double r, double a, String mode,
      double spacing, double size, double pupilDX, double dy) {
    final ey = r * (dy - 0.05);
    final er = r * size;
    for (final side in const [-1.0, 1.0]) {
      final ec = Offset(side * r * spacing, ey);
      switch (mode) {
        case 'happy':
          canvas.drawArc(
              Rect.fromCircle(center: ec + Offset(0, er * 0.3), radius: er * 0.8),
              math.pi,
              math.pi,
              false,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = r * 0.09
                ..strokeCap = StrokeCap.round
                ..color = _ink.withValues(alpha: a));
          break;
        case 'sleepy':
          canvas.drawArc(Rect.fromCircle(center: ec, radius: er), 0, math.pi, true,
              Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: a));
          canvas.drawCircle(ec + Offset(0, er * 0.35), er * 0.38,
              Paint()..color = _ink.withValues(alpha: a));
          canvas.drawLine(
              ec + Offset(-er, 0),
              ec + Offset(er, 0),
              Paint()
                ..strokeWidth = r * 0.08
                ..strokeCap = StrokeCap.round
                ..color = _ink.withValues(alpha: a));
          break;
        default:
          canvas.drawCircle(
              ec, er, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: a));
          canvas.drawCircle(
              ec + Offset(pupilDX * er, er * (mode == 'sad' ? 0.25 : 0.0)),
              er * 0.52,
              Paint()..color = _ink.withValues(alpha: a));
          canvas.drawCircle(ec + Offset(-er * 0.18, -er * 0.22), er * 0.16,
              Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: a));
          if (mode == 'sad') {
            // ابروهای غمگین
            canvas.drawLine(
                ec + Offset(-side * er * 1.0, -er * 1.15),
                ec + Offset(side * er * 0.5, -er * 1.6),
                Paint()
                  ..strokeWidth = r * 0.07
                  ..strokeCap = StrokeCap.round
                  ..color = _ink.withValues(alpha: 0.8 * a));
          }
      }
    }
    if (mode == 'happy') {
      canvas.drawArc(
          Rect.fromCenter(
              center: Offset(0, r * (dy + 0.38)), width: r * 0.5, height: r * 0.34),
          0,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.08
            ..strokeCap = StrokeCap.round
            ..color = _ink.withValues(alpha: a));
    } else if (mode == 'sad') {
      canvas.drawArc(
          Rect.fromCenter(
              center: Offset(0, r * (dy + 0.52)), width: r * 0.4, height: r * 0.28),
          math.pi,
          math.pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.07
            ..strokeCap = StrokeCap.round
            ..color = _ink.withValues(alpha: 0.85 * a));
    } else if (mode == 'wide' || mode == 'sleepy') {
      canvas.drawCircle(Offset(0, r * (dy + 0.5)), r * (mode == 'wide' ? 0.07 : 0.05),
          Paint()..color = _ink.withValues(alpha: 0.8 * a));
    }
  }

  static void _blush(Canvas canvas, double r, double a, double k) {
    final p = Paint()..color = const Color(0xFFFF8FA8).withValues(alpha: k * a);
    canvas.drawOval(
        Rect.fromCenter(center: Offset(-r * 0.62, r * 0.25), width: r * 0.3, height: r * 0.18),
        p);
    canvas.drawOval(
        Rect.fromCenter(center: Offset(r * 0.62, r * 0.25), width: r * 0.3, height: r * 0.18),
        p);
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  انتخابِ «مانعِ ذهنی» در ویرایشِ شاخه/زیرشاخه
// ═══════════════════════════════════════════════════════════════════════════

class MonsterPicker extends StatelessWidget {
  const MonsterPicker({
    super.key,
    required this.extra,
    required this.onEdit,
    required this.ink,
    required this.muted,
    required this.accent,
    this.what = 'شاخه',
  });

  final Map<String, dynamic> extra;

  /// تغییر را داخلِ setState + ذخیره اجرا می‌کند
  final void Function(VoidCallback fn) onEdit;
  final Color ink, muted, accent;

  /// «شاخه» | «هدف» | «نشانه» (فقط برای متنِ راهنما)
  final String what;

  @override
  Widget build(BuildContext context) {
    final cur = monstersOf(extra);
    Widget chip(String label, bool sel, VoidCallback tap) {
      return FilterChip(
        label: Text(label, style: TextStyle(fontSize: 12.5, color: ink)),
        selected: sel,
        showCheckmark: true,
        selectedColor: accent.withValues(alpha: 0.18),
        backgroundColor: Colors.white,
        side: BorderSide(color: sel ? accent : muted.withValues(alpha: 0.3)),
        onSelected: (_) => tap(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'هر چند مانعِ ذهنی که خواستی روی مسیرِ این $what بگذار. با جنگ از بین '
          'نمی‌روند؛ هر شکرگزاری، تمرینِ «شناخت خود» یا تمام‌شدنِ یک تایمر '
          'یکی‌شان را دوست می‌کند و به‌شکل پروانه می‌رود 🦋',
          style: TextStyle(fontSize: 11, color: muted, height: 1.7),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip('بدون مانع', cur.isEmpty, () {
              onEdit(() => setMonsters(extra, const []));
            }),
            for (final m in kMonsters)
              chip('${m.emoji} ${m.name}', cur.contains(m.id), () {
                onEdit(() {
                  final l = monstersOf(extra);
                  if (l.contains(m.id)) {
                    l.remove(m.id);
                  } else {
                    l.add(m.id);
                  }
                  setMonsters(extra, l);
                });
              }),
          ],
        ),
        for (final m in kMonsters)
          if (cur.contains(m.id))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${m.emoji} ${m.hint}',
                  style: TextStyle(fontSize: 11, color: muted, height: 1.6)),
            ),
      ],
    );
  }
}
