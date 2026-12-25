import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../theme/web_palette.dart';
import 'peers_service.dart';
import 'two_paths_data.dart';

/// مرحله‌ی ۵: مقایسه با هم‌رده‌ها (بی‌نام و فقط آمارِ کلی).
class PeersCard extends StatefulWidget {
  const PeersCard({super.key});
  @override
  State<PeersCard> createState() => _PeersCardState();
}

class _PeersCardState extends State<PeersCard> {
  bool _busy = true;
  bool _joined = false;
  String? _error;
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run([Future<void> Function()? before]) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (before != null) await before();
      _joined = await PeersService.joined();
      _stats = _joined ? await PeersService.stats() : null;
    } catch (e) {
      _stats = null;
      _error = 'آمارِ هم‌رده‌ها الان در دسترس نیست.';
      debugPrint('peers: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  List<Widget> _content(TextStyle body, TextStyle dim) {
    if (PeersService.uid == null) {
      return [
        Text('برای دیدنِ هم‌رده‌ها با حساب Google وارد شو.', style: body),
        TextButton(
            onPressed: AuthService.instance.signInWithGoogle,
            child: const Text('ورود با Google')),
      ];
    }
    if (_busy) return [const Center(child: CircularProgressIndicator())];
    final s = _stats;
    final n = (s?['n'] as num? ?? 0).toInt();
    return [
      if (_error != null) ...[
        Text(_error!, style: body),
        TextButton(onPressed: _run, child: const Text('تلاشِ دوباره')),
      ],
      if (!_joined) ...[
        Text(
            'اگر موافق باشی، هدف، تاریخِ شروع، دقیقه‌ی روزانه و روزهای انجام‌شده‌ات ثبت می‌شود. دیگران فقط آمارِ کلی و بی‌نام می‌بینند.',
            style: body),
        const SizedBox(height: 8),
        FilledButton(
            onPressed: () => _run(PeersService.join),
            child: const Text('موافقم، مقایسه‌ام کن')),
      ] else ...[
        if (s != null && s['today_pct'] == null)
          Text('هنوز داده‌ی کافی نیست (حداقل ۵ هم‌رده لازم است).',
              style: body),
        if (s != null && s['today_pct'] != null) ...[
          Text(
              'امروز ${faNum((s['today_pct'] as num).toInt())}٪ از ${faNum(n)} هم‌رده‌ات تمرین کردند.',
              style: body),
          Text(
              'رتبه‌ی تو در ۷ روزِ اخیر: ${faNum((s['rank'] as num).toInt())} از ${faNum(n + 1)}',
              style: body),
          if (s['rank_after'] != null && s['rank_after'] != s['rank'])
            Text(
                'با کارِ امروز به رتبه‌ی ${faNum((s['rank_after'] as num).toInt())} می‌رسی.',
                style: body),
        ],
        TextButton(
            onPressed: () => _run(PeersService.leave),
            child: Text('خروج از مقایسه و پاک‌کردنِ آمارم', style: dim)),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final pal = WebPalette.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: pal.panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.panelBorder, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('هم‌رده‌ها',
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: pal.textMain)),
          const SizedBox(height: 6),
          // با ورود/خروج دوباره ساخته می‌شود
          ListenableBuilder(
            listenable: AuthService.instance,
            builder: (_, __) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _content(TextStyle(height: 1.7, color: pal.textMain),
                  TextStyle(fontSize: 12, color: pal.textDim)),
            ),
          ),
        ],
      ),
    );
  }
}
