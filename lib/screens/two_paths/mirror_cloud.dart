import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/app_prefs.dart';
import '../../services/media_blob.dart';
import '../../services/supabase_config.dart';
import '../../services/webp.dart';
import 'comparison_table.dart';
import 'mirror_video.dart';
import 'peers_service.dart';
import 'two_paths_data.dart';
import 'visual_board.dart';

/// پشتیبانِ ابریِ عکس‌ها (اختیاری، فقط حسابِ Google).
/// اصلِ عکس‌ها همیشه روی دستگاه است و همان «کش محلی» است؛ برنامه هیچ‌وقت
/// هنگامِ نمایش منتظرِ شبکه نمی‌ماند.
const _bucket = 'two_paths_visuals';
const _table = 'two_paths_visuals';
const _enabledKey = 'two_paths_cloud_uid'; // رضایت برای هر حساب جدا
const _baseKey = 'two_paths_cloud_v1'; // آخرین وضعیتِ هماهنگ‌شده

/// هدف و ترسِ دست‌نویس به‌صورتِ متن به سرور نمی‌رود
String _hash(String s) {
  var a = 7, b = 11;
  for (final c in utf8.encode(s)) {
    a = (a * 131 + c) % 2147483647;
    b = (b * 137 + c) % 2147483629;
  }
  return '${a.toRadixString(36)}-${b.toRadixString(36)}';
}

class MirrorCloud {
  static SupabaseClient? get _client {
    if (!supabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// فقط کاربرِ واردشده‌ی غیرمهمان
  static String? get uid => PeersService.uid;

  static Future<bool> enabled() async {
    final p = await AppPrefs.getInstance();
    return uid != null && p.getString(_enabledKey) == uid;
  }

  static Future<void> setEnabled(bool on) async {
    final p = await AppPrefs.getInstance();
    if (on) {
      await p.setString(_enabledKey, uid ?? '');
      unawaited(syncQuietly());
    } else {
      await p.remove(_enabledKey);
    }
  }

  static Future<void>? _running;
  static bool _again = false;

  /// خطا (نبودِ اینترنت و…) مزاحمِ کاربر نمی‌شود؛ دفعه‌ی بعد دوباره تلاش می‌شود
  static Future<void> syncQuietly() {
    final r = _running;
    if (r != null) {
      _again = true;
      return r;
    }
    return _running = () async {
      try {
        do {
          _again = false;
          await _sync();
        } while (_again);
      } catch (e) {
        debugPrint('MirrorCloud sync failed: $e');
      } finally {
        _running = null;
      }
    }();
  }

  static Future<void> _sync() async {
    final c = _client;
    final user = uid;
    if (c == null || user == null || !await enabled()) return;
    final profile = await TwoPathsProfile.load();
    if (profile == null) return;

    final rows = await c.from(_table).select().eq('user_id', user);
    final cloud = <String, Map<String, dynamic>>{
      for (final r in rows) '${r['goal_key']}|${r['dim_key']}': r,
    };
    final prefs = await AppPrefs.getInstance();
    var base = <String, dynamic>{};
    try {
      final saved = jsonDecode(prefs.getString(_baseKey) ?? '{}') as Map;
      if (saved['uid'] == user) {
        base = Map<String, dynamic>.from(saved['items'] as Map);
      }
    } catch (_) {}

    for (final goal in profile.goals) {
      final sides = await loadSides(profile, goal);
      final keys = mirrorRowKeys(profile, goal, sides);
      final local = await loadMirrorImages(goal);
      final gh = _hash(goal);
      // عکس‌های اضافه (#1، #2، …): تا بیشترین شماره‌ی محلی یا ابری
      var count = cloud.keys.where((k) => k.startsWith('$gh|')).length;
      for (final k in local.keys) {
        final n = int.tryParse(k.substring(k.lastIndexOf('#') + 1)) ?? 0;
        if (n > count) count = n;
      }
      final frames = [
        for (final key in keys)
          for (var n = 0; n <= count; n++) (key, n == 0 ? '' : '#$n'),
      ];
      for (final (key, suffix) in frames) {
        // قابِ اصلی همان کلیدِ قبلی را دارد
        final dh = _hash('$key$suffix');
        for (final side in const ['act', 'no']) {
          final slot = '$key|$side$suffix';
          final column = side == 'act' ? 'act_url' : 'stay_url';
          final id = '$gh|$dh|$side';
          final l = local[slot];
          // ویدیو فقط روی همین دستگاه می‌ماند
          if (isMirrorVideo(l)) continue;
          final remote = cloud['$gh|$dh']?[column] as String?;
          final last = base[id] as Map?;
          final bool push;
          if (last == null) {
            if (l == null && remote == null) continue;
            push = l != null;
          } else if (l != last['l']) {
            push = true; // تغییرِ محلی (حتی حذف) مقدم است
          } else if (remote != last['c']) {
            push = false;
          } else {
            continue;
          }

          try {
            String? synced = l, stored = remote;
            if (push) {
              stored = await _upload(c, user, '${gh}_${dh}_$side', l);
              if (l != null && stored == null) continue; // فایلِ محلی خوانده نشد
              await c.from(_table).upsert({
                'user_id': user,
                'goal_key': gh,
                'dim_key': dh,
                column: stored,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              }, onConflict: 'user_id,goal_key,dim_key');
              if (remote != null &&
                  remote != stored &&
                  !remote.startsWith('scene:')) {
                await c.storage.from(_bucket).remove([remote]);
              }
            } else {
              synced = await _download(c, remote);
              await setMirrorImage(goal, slot, synced);
            }
            base[id] = {'l': synced, 'c': stored};
            await prefs.setString(
                _baseKey, jsonEncode({'uid': user, 'items': base}));
          } catch (e) {
            debugPrint('MirrorCloud $id failed: $e');
          }
        }
      }
    }
  }

  /// مقدارِ محلی ← مقدارِ ستونِ ابری (مسیرِ فایل یا scene:…)
  static Future<String?> _upload(
      SupabaseClient c, String user, String name, String? local) async {
    if (local == null || !MediaBlob.isRef(local)) return local;
    final raw = await mirrorBytes(local);
    if (raw == null) return null;
    final bytes = keepOriginalImage(raw) ? raw : await toWebp(raw);
    final (ext, mime) = isWebp(bytes)
        ? ('webp', 'image/webp')
        : (bytes.length > 1 && bytes[0] == 0x89
            ? ('png', 'image/png')
            : bytes.length > 1 && bytes[0] == 0x47
                ? ('gif', 'image/gif')
                : ('jpg', 'image/jpeg'));
    final path =
        '$user/${name}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await c.storage.from(_bucket).uploadBinary(path, bytes,
        fileOptions: FileOptions(contentType: mime, upsert: true));
    return path;
  }

  static Future<String?> _download(SupabaseClient c, String? remote) async {
    if (remote == null || remote.startsWith('scene:')) return remote;
    final bytes = await c.storage.from(_bucket).download(remote);
    final ext = remote.split('.').last;
    return MediaBlob.saveBytes(bytes,
        name: 'mirror.$ext', mime: 'image/${ext == 'jpg' ? 'jpeg' : ext}');
  }

  /// پاک کردنِ همه‌ی نسخه‌های ابریِ این حساب (عکس‌های روی دستگاه می‌مانند)
  static Future<void> deleteCloud() async {
    final c = _client;
    final user = uid;
    if (c == null || user == null) return;
    await _running;
    while (true) {
      final files = await c.storage.from(_bucket).list(path: user);
      if (files.isEmpty) break;
      final removed = await c.storage
          .from(_bucket)
          .remove([for (final f in files) '$user/${f.name}']);
      if (removed.isEmpty) throw Exception('delete failed');
    }
    await c.from(_table).delete().eq('user_id', user);
    final prefs = await AppPrefs.getInstance();
    await prefs.remove(_baseKey);
  }
}

/// کلیدِ «پشتیبانِ ابری» داخلِ کارتِ تنظیمات
class MirrorCloudSwitch extends StatefulWidget {
  const MirrorCloudSwitch({super.key});

  @override
  State<MirrorCloudSwitch> createState() => _MirrorCloudSwitchState();
}

class _MirrorCloudSwitchState extends State<MirrorCloudSwitch> {
  bool _on = false;
  bool _busy = false;
  String? _note;

  @override
  void initState() {
    super.initState();
    MirrorCloud.enabled().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  Future<void> _change(bool on) async {
    var delete = false;
    if (!on) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('خاموش کردنِ پشتیبانِ ابری'),
          content: const Text(
              'عکس‌ها روی این دستگاه می‌مانند. نسخه‌ی ابری هم پاک شود؟'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('بماند')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('پاک شود')),
          ],
        ),
      );
      if (choice == null) return;
      delete = choice;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await MirrorCloud.setEnabled(on);
      if (delete) await MirrorCloud.deleteCloud();
      _on = on;
    } catch (e) {
      debugPrint('MirrorCloud switch failed: $e');
      _on = false;
      _note = 'پاک کردنِ نسخه‌ی ابری انجام نشد. دوباره روشن و خاموش کن.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = MirrorCloud.uid != null;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('پشتیبانِ ابریِ عکس‌های آینه',
          style: TextStyle(color: Color(0xFF000000), fontSize: 14)),
      subtitle: Text(
          _note ??
              (signedIn
                  ? 'عکس‌ها در فضای خصوصیِ حسابِ خودت ذخیره می‌شوند'
                  : 'برای این کار باید با Google وارد شده باشی'),
          style: const TextStyle(color: Color(0xFF5B5F77), fontSize: 12)),
      value: _on && signedIn,
      onChanged: signedIn && !_busy ? _change : null,
    );
  }
}
