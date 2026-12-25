import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/app_prefs.dart';
import '../../services/auth_service.dart';
import '../../services/supabase_config.dart';
import 'two_paths_data.dart';

/// آمارِ هم‌رده‌ها؛ فقط با حساب Google و رضایتِ خودِ کاربر.
class PeersService {
  static const _key = 'two_paths_peers_uid'; // رضایت برای هر حساب جدا

  static SupabaseClient? get _c {
    if (!supabaseConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  static String? get uid {
    final u = AuthService.instance.user;
    return (u == null || u.isAnonymous) ? null : u.id;
  }

  static Future<bool> joined() async {
    final p = await AppPrefs.getInstance();
    return uid != null && p.getString(_key) == uid;
  }

  static Future<void> join() async {
    final p = await AppPrefs.getInstance();
    await p.setString(_key, uid ?? '');
  }

  static Future<void> leave() async {
    await _c!.rpc('two_paths_leave'); // اگر خطا داد، رضایت سرِ جایش می‌ماند
    final p = await AppPrefs.getInstance();
    await p.remove(_key);
  }

  static Future<void> sync() async {
    final c = _c;
    final profile = await TwoPathsProfile.load();
    if (c == null || profile == null || !await joined()) return;
    final log = await TwoPathsLog.load();
    final now = DateTime.now();
    final days = [
      for (var i = 0; i < 7; i++)
        TwoPathsLog.dayKey(DateTime(now.year, now.month, now.day - i))
    ].where(log.containsKey).toList();
    await c.rpc('two_paths_sync', params: {
      // هدفِ دست‌نویس به سرور نمی‌رود
      'p_goal': kGoalOptions.contains(profile.goal) ? profile.goal : 'سایر',
      'p_started': TwoPathsLog.dayKey(
          DateTime.fromMillisecondsSinceEpoch(profile.createdAt)),
      'p_minutes': profile.minutes,
      'p_days': days,
    });
  }

  /// بعد از ثبتِ امروز؛ نبودِ اینترنت نباید مزاحمِ کاربر شود
  static Future<void> syncQuietly() async {
    try {
      await sync();
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> stats() async {
    await sync();
    final r = await _c!
        .rpc('two_paths_stats', params: {'p_today': TwoPathsLog.dayKey()});
    return Map<String, dynamic>.from(r as Map);
  }
}
