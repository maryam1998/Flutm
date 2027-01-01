import 'package:flutter/material.dart';

import 'goal_colors.dart';

/// رنگ‌های پاستلی: ۰ = کار اصلی، ۱ = وقفه، ۲ = اسکرول — و خاکستری برای مجموع‌ها
const _bg = [Color(0xFFE9F7F7), Color(0xFFFFF7E6), Color(0xFFF7F0FF)];
const _border = [Color(0xFFC1DFDD), Color(0xFFF0DFB4), Color(0xFFDDCDF5)];
const _button = [Color(0xFFA1E3D9), Color(0xFFFBDF9C), Color(0xFFDCC8FA)];
const _bar = [Color(0xFF0F766E), Color(0xFFD97706), Color(0xFF7E22CE)];
const _text = [Color(0xFF0F766E), Color(0xFF92400E), Color(0xFF6B21A8)];
const _textDark = [Color(0xFF5EEAD4), Color(0xFFFBBF24), Color(0xFFD8B4FE)];

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

Color kindBg(BuildContext c, int k) =>
    _dark(c) ? _bar[k].withValues(alpha: 0.18) : _bg[k];
Color kindBorder(BuildContext c, int k) =>
    _dark(c) ? _bar[k].withValues(alpha: 0.5) : _border[k];
Color kindButton(BuildContext c, int k) =>
    _dark(c) ? _bar[k].withValues(alpha: 0.4) : _button[k];
Color kindText(BuildContext c, int k) => _dark(c) ? _textDark[k] : _text[k];
Color totalBg(BuildContext c) =>
    _dark(c) ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
Color totalBorder(BuildContext c) =>
    _dark(c) ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
Color totalText(BuildContext c) =>
    _dark(c) ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B);

/// کارتِ ملایمِ همان دسته با کادرِ نازک
class KindCard extends StatelessWidget {
  const KindCard(
      {super.key, required this.kind, required this.child, required this.id});
  final String id;
  final int kind;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 6, 8),
        decoration: BoxDecoration(
          color: kindBg(context, kind),
          gradient: GoalColors.gradient(id, 0.18),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: GoalColors.of(id)?[0].withValues(alpha: 0.5) ??
                  kindBorder(context, kind)),
        ),
        child: child,
      );
}
