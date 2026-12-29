import 'package:flutter/material.dart';

/// رنگ‌های پاستلی: ۰ = کار اصلی، ۱ = وقفه، ۲ = اسکرول — و خاکستری برای مجموع‌ها
const _bg = [Color(0xFFE8F5F1), Color(0xFFFFF8E1), Color(0xFFF3E8FF)];
const _bar = [Color(0xFF0F766E), Color(0xFFD97706), Color(0xFF7E22CE)];
const _text = [Color(0xFF0F766E), Color(0xFF92400E), Color(0xFF6B21A8)];
const _textDark = [Color(0xFF5EEAD4), Color(0xFFFBBF24), Color(0xFFD8B4FE)];

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

Color kindBg(BuildContext c, int k) =>
    _dark(c) ? _bar[k].withValues(alpha: 0.18) : _bg[k];
Color kindText(BuildContext c, int k) => _dark(c) ? _textDark[k] : _text[k];
Color totalBg(BuildContext c) =>
    _dark(c) ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
Color totalBorder(BuildContext c) =>
    _dark(c) ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
Color totalText(BuildContext c) =>
    _dark(c) ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B);

/// کارتِ رنگی با نوارِ کناریِ همان دسته
class KindCard extends StatelessWidget {
  const KindCard({super.key, required this.kind, required this.child});
  final int kind;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 6, 8),
          decoration: BoxDecoration(
            color: kindBg(context, kind),
            border: BorderDirectional(
                start: BorderSide(color: _bar[kind], width: 6)),
          ),
          child: child,
        ),
      );
}
