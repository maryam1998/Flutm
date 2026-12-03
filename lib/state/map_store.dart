import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../map/map_ops.dart';
import '../map/spirits.dart';
import '../models/map_models.dart';
import '../services/persist_engine.dart';
import '../services/storage.dart';

class MapStore extends ChangeNotifier {
  MapStore(this._storage) {
    // موجِ شکرگزاری و هیولاهای ذهن به همین نقشه وصل می‌شوند
    MapSpirits.bind(() => state, changed, (m) => toast?.call(m));
  }
  final StorageService _storage;

  MapState state = MapState();
  Timer? _timer;
  bool loadedFromFile = false;

  /// زمان آخرین ذخیره‌ی موفق — برای نمایش نشانگر «ذخیره شد»
  final ValueNotifier<int> lastSaved = ValueNotifier<int>(0);

  /// پیام کوتاه برای کاربر (تب نقشه SnackBar نشون میده)
  void Function(String message)? toast;

  /// وقتی یک قدم «انجام شد» می‌خورد صدا زده می‌شود (تب نقشه پاداش نشان می‌دهد)
  void Function(MapHost host, ActionNode node)? onStepDone;

  Future<void> load() async {
    try {
      final raw = await _storage.read();
      if (raw != null) {
        // مرجع‌های صدا/GIF/عکسِ جداشده دوباره به data-URL برمی‌گردن
        state = MapState.fromJson(await BlobOffload.rehydrate(jsonDecode(raw)));
        loadedFromFile = true;
        // یک‌بار: ذخیره‌ی قدیمیِ سنگین (مدیا داخل JSON) به قالب سبک تبدیل می‌شه
        if (raw.length > 300000) _schedule(const Duration(seconds: 3));
      }
    } catch (_) {
      await _storage.keepCorruptCopy();
      state = MapState();
    }
  }

  /// قبل از بازیابی بکاپ: ذخیره‌ی منتظرِ نقشه‌ی فعلی لغو شود تا روی داده‌ی بازیابی‌شده ننشیند
  void cancelPendingSave() {
    _timer?.cancel();
    _dirty = false;
  }

  /// بعد از بازیابی بکاپ: نقشه دوباره از حافظه خوانده می‌شود (بدون بستن برنامه)
  Future<void> reloadFromStorage() async {
    cancelPendingSave();
    state = MapState();
    loadedFromFile = false;
    await load();
    notifyListeners();
  }

  /// ذخیره‌ی با تأخیر (بدون بازسازی UI). موقع درگ استفاده میشه چون painter خودش هر فریم دوباره می‌کشه
  void touch() => _schedule(const Duration(milliseconds: 900));

  void _schedule(Duration d) {
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(d, flush);
  }

  /// بعد از هر تغییر ساختاری صدا بزن: لینک خودکار حلقه‌ها، آپدیت UI و ذخیره
  /// (ذخیره‌ی ۲۵۰ میلی‌ثانیه بعد از آخرین تغییر؛ قبلاً ۹۰۰ بود و اگه کاربر
  /// فوراً رفرش می‌کرد، تغییر گم می‌شد)
  void changed() {
    for (final m in autoLinkRings(state)) {
      toast?.call(m);
    }
    notifyListeners();
    _schedule(const Duration(milliseconds: 250));
  }

  /// مثل [changed] ولی **همین الان** روی حافظه می‌نویسه — برای ایموجی/آیکون،
  /// دکمه‌ی «ذخیره»، افزودن و حذف؛ تا با رفرش یا بستن صفحه چیزی گم نشه.
  Future<void> changedNow() {
    for (final m in autoLinkRings(state)) {
      toast?.call(m);
    }
    notifyListeners();
    return flush();
  }

  bool _dirty = false;

  /// اگه تغییرِ ذخیره‌نشده‌ای مونده باشه همین الان می‌نویسه (موقع رفتن صفحه به پس‌زمینه / رفرش)
  Future<void> flushIfDirty() => _dirty ? flush() : Future<void>.value();

  /// ذخیره‌ی تک‌صف: چند درخواست پشت‌سرهم یکی می‌شن و همیشه آخرین وضعیت نوشته می‌شه
  late final CoalescedTask _saver = CoalescedTask(_writeNow);

  Future<void> flush() {
    _timer?.cancel();
    _dirty = false;
    return _saver.request();
  }

  Future<void> _writeNow() async {
    try {
      // مدیای سنگین بیرون JSON می‌ره؛ خودِ JSON کوچیک و سریع نوشته می‌شه
      final slim = await BlobOffload.offload(state.toJson());
      await _storage.write(jsonEncode(slim));
      lastSaved.value = DateTime.now().millisecondsSinceEpoch;
    } catch (e) {
      debugPrint('save failed: $e');
    }
  }

  Future<String> exportJson() async {
    await flush();
    return jsonEncode(state.toJson());
  }

  /// ورودی بکاپ. فرمت‌های قابل قبول:
  /// - خود JSON نقشه (کلید frequencyMapData در مرورگر)
  /// - رکورد IndexedDB به شکل {t, json}
  /// - آبجکتی که کلید frequencyMapData داره
  Future<void> importJson(String raw) async {
    dynamic d = jsonDecode(raw);
    for (var i = 0; i < 3; i++) {
      if (d is Map && d['frequencyMapData'] != null) {
        d = d['frequencyMapData'];
      } else if (d is Map && d['json'] is String && d['goals'] == null) {
        d = d['json'];
      }
      if (d is String) d = jsonDecode(d);
    }
    if (d is! Map || (d['goals'] is! List && d['me'] is! Map)) {
      throw const FormatException('فایل نقشه‌ی معتبر نیست');
    }
    state = MapState.fromJson(await BlobOffload.rehydrate(d));
    await flush();
    notifyListeners();
  }

  // ---------- افزودن ----------

  Goal addGoal({required String name, String icon = '🎯', required String color}) {
    final spot = pickGoalSpot(state);
    final g = Goal(
      name: name,
      icon: icon.trim(),
      color: color,
      x: spot.dx,
      y: spot.dy,
      createdAt: DateTime.now().millisecondsSinceEpoch,
      // انیمیشنِ پاها روی هدفِ تازه به‌صورت پیش‌فرض «متحرک» است
      extra: <String, dynamic>{},
    );
    state.goals.add(g);
    MapSpirits.onPractice(); // ثبتِ هدف هم یک درخت را سبز می‌کند
    changedNow();
    return g;
  }

  Ring addRing() {
    final r = newRingNearMe(state);
    state.ringsCollapsed = false;
    state.rings.add(r);
    changedNow();
    toast?.call('نشانه اضافه شد — روی مسیر یک هدف ببرش تا خودکار زیرمجموعه‌اش شود');
    return r;
  }

  ActionNode addBranch(MapHost host) {
    final a = newAction(radius: 12);
    host.actions.add(a);
    host.collapsed = false;
    host.lastActivity = DateTime.now().millisecondsSinceEpoch;
    changed();
    return a;
  }

  ActionNode addSubBranch(MapHost host, ActionNode parent) {
    final c = newAction(radius: 10);
    parent.children.add(c);
    host.collapsed = false;
    changed();
    return c;
  }

  // ---------- حذف ----------

  void deleteGoal(String id) {
    // هدفِ وصل‌شده به یک تب: حذفش یعنی اتصال قطع شود (تیک تنظیمات برداشته شود)
    for (final g in state.goals) {
      if (g.id == id && g.extra['linkedTab'] is String) {
        state.extra['link_${g.extra['linkedTab']}'] = false;
      }
    }
    for (final r in state.rings) {
      if (r.goalId == id) r.goalId = '';
    }
    state.goals.removeWhere((g) => g.id == id);
    changedNow();
  }

  void deleteRing(String id) {
    state.rings.removeWhere((r) => r.id == id);
    changedNow();
  }

  void deleteAction(String hostId, String actionId) {
    final h = state.findHost(hostId);
    if (h is! MapHost) return;
    final f = findActionNode(h.actions, actionId);
    if (f == null) return;
    f.list.remove(f.node);
    changed();
  }

  // ---------- جمع / باز ----------

  void toggleGoalCollapse(String id) {
    final h = state.findHost(id);
    if (h is! MapHost) return;
    h.collapsed = !h.collapsed;
    changed();
  }

  /// باز/بسته کردنِ دستیِ زیرشاخه‌های یک شاخه (هر شاخه‌ای که زیرشاخه دارد)
  /// folded = کاربر جمع کرده ، foldOpen = جمعِ خودکار (همه تمام) را کاربر باز کرده
  void toggleActionFold(String actionId) {
    ActionNode? target;
    void walk(List<ActionNode> list) {
      for (final n in list) {
        if (target != null) return;
        if (n.id == actionId) {
          target = n;
          return;
        }
        walk(n.children);
      }
    }

    for (final g in state.goals) {
      walk(g.actions);
    }
    for (final r in state.rings) {
      walk(r.actions);
    }
    final n = target;
    if (n == null) return;
    bool sub(ActionNode k) => nodeFinished(k) && k.children.every(sub);
    final allFin = n.children.isNotEmpty && n.children.every(sub);
    final folded = n.extra['folded'] == true ||
        (allFin && n.extra['foldOpen'] != true);
    if (folded) {
      n.extra.remove('folded');
      if (allFin) n.extra['foldOpen'] = true;
    } else {
      n.extra['folded'] = true;
      n.extra.remove('foldOpen');
    }
    changed();
  }

  /// پنهان/نمایش کامل یک هدف (خط «من ← هدف»، خودِ هدف، شاخه‌ها و انیمیشن‌ها)
  void toggleGoalHidden(String id) {
    final h = state.findHost(id);
    if (h is! Goal) return;
    if (h.extra['hidden'] == true) {
      h.extra.remove('hidden');
    } else {
      h.extra['hidden'] = true;
    }
    changed();
  }

  /// true اگه حداقل یک مسیر بازه (دکمه‌ی «جمع همه»)، false یعنی دکمه «باز همه» باشه
  bool get anyOpen {
    final goals = state.goals.where((g) => goalBranchCount(state, g) > 0);
    final orphans = state.rings.where((r) => ringIsOrphan(state, r) && r.actions.isNotEmpty);
    return goals.any((g) => !g.collapsed) || orphans.any((r) => !r.collapsed);
  }

  bool get hasCollapsible =>
      state.goals.any((g) => goalBranchCount(state, g) > 0) ||
      state.rings.any((r) => ringIsOrphan(state, r) && r.actions.isNotEmpty);

  void collapseAll(bool collapse) {
    for (final g in state.goals) {
      if (goalBranchCount(state, g) > 0) g.collapsed = collapse;
    }
    for (final r in state.rings) {
      if (ringIsOrphan(state, r) && r.actions.isNotEmpty) r.collapsed = collapse;
    }
    state.ringsCollapsed = false;
    changed();
  }
}
