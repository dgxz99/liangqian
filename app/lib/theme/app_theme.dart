import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/enums.dart';

/// 分类语义色对（微透玻璃底色 + 高对比图标/文字前景色），自动随浅/深色模式切换。
@immutable
class SemanticColorPair {
  const SemanticColorPair({required this.background, required this.foreground});

  final Color background;
  final Color foreground;
}

/// 两钱 iOS Glassic / Liquid Glass 主题设计 Token 扩展。
///
/// 1:1 映射 `docs/DESIGN.md`（v5 定稿）中的 4 套强调色 × 浅/深色 = 8 套完整主题矩阵：
/// - 氛围微光渐变画布（Canvas Base + 3 处 Ambient Mesh Glows）
/// - 对角镜面玻璃卡（Specular Card Gradient + Specular Rim & Inner Highlight）
/// - 悬浮真毛玻璃壳层（Chrome Surface & Rim）
/// - 悬浮底栏液态透镜与中央 `+` 玻璃球渐变
/// - 8 组分类语义色板
@immutable
class LiangqianThemeTokens extends ThemeExtension<LiangqianThemeTokens> {
  const LiangqianThemeTokens({
    required this.brightness,
    required this.accentKey,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.canvasBase,
    required this.canvasGradientColors,
    required this.canvasGlowPrimary,
    required this.canvasGlowSecondary,
    required this.canvasGlowWarm,
    required this.cardSurface,
    required this.cardGradientColors,
    required this.cardBorder,
    required this.cardInnerHighlight,
    required this.cardShadowColor,
    required this.chromeSurface,
    required this.chromeGradientColors,
    required this.chromeBorder,
    required this.chromeInnerHighlight,
    required this.dockLensGradientColors,
    required this.dockLensTextColor,
    required this.orbGradientColors,
    required this.orbIconColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.divider,
    required this.expenseColor,
    required this.incomeColor,
    required this.warningColor,
    required this.dangerColor,
    required this.categoryColors,
  });

  final Brightness brightness;
  final AccentThemeKey accentKey;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;

  /// 画布底色与三段式对角微光画布渐变。
  final Color canvasBase;
  final List<Color> canvasGradientColors;
  final Color canvasGlowPrimary;
  final Color canvasGlowSecondary;
  final Color canvasGlowWarm;

  /// 镜面玻璃卡（无 BackdropFilter，供长列表与主内容卡稳跑 120Hz）。
  final Color cardSurface;
  final List<Color> cardGradientColors;
  final Color cardBorder;
  final Color cardInnerHighlight;
  final Color cardShadowColor;

  /// 真毛玻璃悬浮层（底栏、单层抽屉、浮岛 Toast、确认弹窗）。
  final Color chromeSurface;
  final List<Color> chromeGradientColors;
  final Color chromeBorder;
  final Color chromeInnerHighlight;

  /// 悬浮底栏液态透镜选中态与中央 `+` 玻璃球渐变。
  final List<Color> dockLensGradientColors;
  final Color dockLensTextColor;
  final List<Color> orbGradientColors;
  final Color orbIconColor;

  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color divider;
  final Color expenseColor;
  final Color incomeColor;
  final Color warningColor;
  final Color dangerColor;
  final Map<CategoryColorKey, SemanticColorPair> categoryColors;

  /// 是否处于深色模式。
  bool get isDark => brightness == Brightness.dark;

  /// 预算预警态（80%~100%）进度条暖橘渐变（柔和琥珀浅色主题偏向暖橘红，避免与主色撞色）。
  List<Color> get budgetWarningGradientColors => isDark
      ? const [Color(0xFFFBBF24), Color(0xFFFB923C)]
      : (accentKey == AccentThemeKey.amber
            ? const [Color(0xFFEA580C), Color(0xFFC2410C)]
            : const [Color(0xFFF59E0B), Color(0xFFEA580C)]);

  /// 预算预警态徽章底色 / 边框 / 文字色。
  Color get budgetWarningBadgeBg =>
      isDark ? const Color(0x29EA580C) : const Color(0x1AEA580C);
  Color get budgetWarningBadgeBorder =>
      isDark ? const Color(0x47FB923C) : const Color(0x38EA580C);
  Color get budgetWarningText =>
      isDark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);

  /// 预算超支态（>100%）珊瑚玫红渐变（对齐 `docs/DESIGN.md` 第 2.4 节与第 24 屏）。
  List<Color> get budgetOverrunGradientColors => isDark
      ? const [Color(0xFFFDA4AF), Color(0xFFFB7185)]
      : const [Color(0xFFFB7185), Color(0xFFE11D48)];

  /// 预算超支态轨道 / 徽章底色 / 边框 / 文字色。
  Color get budgetOverrunTrack =>
      isDark ? const Color(0x29FB7185) : const Color(0x1AE11D48);
  Color get budgetOverrunBadgeBg =>
      isDark ? const Color(0x29FB7185) : const Color(0x1AE11D48);
  Color get budgetOverrunBadgeBorder =>
      isDark ? const Color(0x47FB7185) : const Color(0x33E11D48);
  Color get budgetOverrunText =>
      isDark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C);

  /// 柔和淡玫红轻玻璃删除按钮配色（对齐第 24 屏 `btn-delete-rose`）。
  Color get deleteSoftBg =>
      isDark ? const Color(0x24FB7185) : const Color(0x17E11D48);
  Color get deleteSoftBorder =>
      isDark ? const Color(0x42FB7185) : const Color(0x2EE11D48);
  Color get deleteSoftText =>
      isDark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C);

  /// 根据 `color_key` 获取当前明暗模式下的分类语义配色，未命中回退至岩灰 `slate`。
  SemanticColorPair colorForCategory(String? colorKey) {
    final key = CategoryColorKey.fromKey(colorKey);
    return categoryColors[key] ?? categoryColors[CategoryColorKey.slate]!;
  }

  /// 按明暗模式与强调色精确解析 `docs/DESIGN.md` 8 套主题矩阵。
  factory LiangqianThemeTokens.resolve({
    required Brightness brightness,
    required AccentThemeKey accentKey,
  }) {
    final isDark = brightness == Brightness.dark;

    // 1. 构建 8 组分类语义色板（深色模式采用 14%~16% 对应色微透玻璃底）
    final categoryColors = isDark
        ? const <CategoryColorKey, SemanticColorPair>{
            CategoryColorKey.orange: SemanticColorPair(
              background: Color(0x28FB923C),
              foreground: Color(0xFFFB923C),
            ),
            CategoryColorKey.blue: SemanticColorPair(
              background: Color(0x2860A5FA),
              foreground: Color(0xFF60A5FA),
            ),
            CategoryColorKey.rose: SemanticColorPair(
              background: Color(0x28F472B6),
              foreground: Color(0xFFF472B6),
            ),
            CategoryColorKey.emerald: SemanticColorPair(
              background: Color(0x2834D399),
              foreground: Color(0xFF34D399),
            ),
            CategoryColorKey.violet: SemanticColorPair(
              background: Color(0x28A78BFA),
              foreground: Color(0xFFA78BFA),
            ),
            CategoryColorKey.amber: SemanticColorPair(
              background: Color(0x28FBBF24),
              foreground: Color(0xFFFBBF24),
            ),
            CategoryColorKey.teal: SemanticColorPair(
              background: Color(0x282DD4BF),
              foreground: Color(0xFF2DD4BF),
            ),
            CategoryColorKey.slate: SemanticColorPair(
              background: Color(0x2694A3B8),
              foreground: Color(0xFF94A3B8),
            ),
          }
        : const <CategoryColorKey, SemanticColorPair>{
            CategoryColorKey.orange: SemanticColorPair(
              background: Color(0x24EA580C),
              foreground: Color(0xFFEA580C),
            ),
            CategoryColorKey.blue: SemanticColorPair(
              background: Color(0x222563EB),
              foreground: Color(0xFF2563EB),
            ),
            CategoryColorKey.rose: SemanticColorPair(
              background: Color(0x22E11D48),
              foreground: Color(0xFFE11D48),
            ),
            CategoryColorKey.emerald: SemanticColorPair(
              background: Color(0x22059669),
              foreground: Color(0xFF059669),
            ),
            CategoryColorKey.violet: SemanticColorPair(
              background: Color(0x227C3AED),
              foreground: Color(0xFF7C3AED),
            ),
            CategoryColorKey.amber: SemanticColorPair(
              background: Color(0x24D97706),
              foreground: Color(0xFFD97706),
            ),
            CategoryColorKey.teal: SemanticColorPair(
              background: Color(0x220D9488),
              foreground: Color(0xFF0D9488),
            ),
            CategoryColorKey.slate: SemanticColorPair(
              background: Color(0x22475569),
              foreground: Color(0xFF475569),
            ),
          };

    // 2. 按 8 套矩阵（4 强调色 × Light / Dark）精确映射画布、微光、玻璃卡与透镜色值
    final palette = _resolveMatrixPalette(accentKey: accentKey, isDark: isDark);

    return LiangqianThemeTokens(
      brightness: brightness,
      accentKey: accentKey,
      accent: palette.accent,
      accentSoft: palette.accentSoft,
      onAccent: palette.onAccent,
      canvasBase: palette.canvasGradientColors.first,
      canvasGradientColors: palette.canvasGradientColors,
      canvasGlowPrimary: palette.glowPrimary,
      canvasGlowSecondary: palette.glowSecondary,
      canvasGlowWarm: palette.glowWarm,
      cardSurface: palette.cardGradientColors.first,
      cardGradientColors: palette.cardGradientColors,
      cardBorder: palette.cardBorder,
      cardInnerHighlight: palette.cardInnerHighlight,
      cardShadowColor: palette.cardShadowColor,
      chromeSurface: palette.chromeGradientColors.first,
      chromeGradientColors: palette.chromeGradientColors,
      chromeBorder: palette.chromeBorder,
      chromeInnerHighlight: palette.chromeInnerHighlight,
      dockLensGradientColors: palette.dockLensGradientColors,
      dockLensTextColor: palette.dockLensTextColor,
      orbGradientColors: palette.orbGradientColors,
      orbIconColor: palette.orbIconColor,
      textPrimary: isDark ? const Color(0xFFF3F7F6) : const Color(0xFF171D1C),
      textSecondary: isDark ? const Color(0xFF94A3B8) : const Color(0xFF3D4947),
      textTertiary: isDark ? const Color(0xFF64748B) : const Color(0xFF6D7A77),
      divider: isDark ? const Color(0x1AFFFFFF) : const Color(0x14171D1C),
      expenseColor: isDark ? const Color(0xFFF3F7F6) : const Color(0xFF171D1C),
      incomeColor: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
      warningColor: isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C),
      dangerColor: isDark ? const Color(0xFFFB7185) : const Color(0xFFE11D48),
      categoryColors: categoryColors,
    );
  }

  static _GlassicMatrixPalette _resolveMatrixPalette({
    required AccentThemeKey accentKey,
    required bool isDark,
  }) {
    switch ((accentKey, isDark)) {
      // 1. 海盐青瓷 · Light（默认）
      case (AccentThemeKey.teal, false):
        return const _GlassicMatrixPalette(
          accent: Color(0xFF0D9488),
          accentSoft: Color(0x220D9488),
          onAccent: Color(0xFFFFFFFF),
          canvasGradientColors: [
            Color(0xFFDDF0EC),
            Color(0xFFEAF5F7),
            Color(0xFFE4F0F5),
          ],
          glowPrimary: Color(0x475EEAD4), // rgba(94,234,212,0.28)
          glowSecondary: Color(0x3393C5FD), // rgba(147,197,253,0.20)
          glowWarm: Color(0x33FDE68A), // rgba(253,230,138,0.20)
          cardGradientColors: [
            Color(0xD1FFFFFF), // 0.82
            Color(0x75FFFFFF), // 0.46
            Color(0xB3FFFFFF), // 0.70
          ],
          cardBorder: Color(0xC2FFFFFF), // 0.76
          cardInnerHighlight: Color(0xF5FFFFFF), // 0.96
          cardShadowColor: Color(0x1C0D9488),
          chromeGradientColors: [Color(0xDDF4FAF9), Color(0xCBEAF4F5)],
          chromeBorder: Color(0xD9FFFFFF),
          chromeInnerHighlight: Color(0xFAFFFFFF),
          dockLensGradientColors: [Color(0xE0FFFFFF), Color(0xB3D4F5EF)],
          dockLensTextColor: Color(0xFF00685F),
          orbGradientColors: [
            Color(0xFF2DD4BF),
            Color(0xFF0D9488),
            Color(0xFF00685F),
          ],
          orbIconColor: Color(0xFFFFFFFF),
        );

      // 2. 海盐青瓷 · Dark
      case (AccentThemeKey.teal, true):
        return const _GlassicMatrixPalette(
          accent: Color(0xFF2DD4BF),
          accentSoft: Color(0x262DD4BF),
          onAccent: Color(0xFF042F2E),
          canvasGradientColors: [
            Color(0xFF0C0E14),
            Color(0xFF0F141D),
            Color(0xFF111820),
          ],
          glowPrimary: Color(0x242DD4BF), // 0.14
          glowSecondary: Color(0x1460A5FA), // 0.08
          glowWarm: Color(0x12FBBF24), // 0.07
          cardGradientColors: [
            Color(0xB8222A36), // rgba(34,42,54,0.72)
            Color(0x94141922), // rgba(20,25,34,0.58)
            Color(0xA81C242E), // rgba(28,36,46,0.66)
          ],
          cardBorder: Color(0x1AFFFFFF), // 0.10
          cardInnerHighlight: Color(0x2EFFFFFF), // 0.18
          cardShadowColor: Color(0x47000000),
          chromeGradientColors: [Color(0xDE161D28), Color(0xCC111722)],
          chromeBorder: Color(0x24FFFFFF),
          chromeInnerHighlight: Color(0x38FFFFFF),
          dockLensGradientColors: [Color(0x382DD4BF), Color(0x1F14B8A6)],
          dockLensTextColor: Color(0xFF2DD4BF),
          orbGradientColors: [
            Color(0xFF2DD4BF),
            Color(0xFF14B8A6),
            Color(0xFF0D9488),
          ],
          orbIconColor: Color(0xFF042F2E),
        );

      // 3. 清爽蓝 · Light
      case (AccentThemeKey.blue, false):
        return const _GlassicMatrixPalette(
          accent: Color(0xFF2563EB),
          accentSoft: Color(0x222563EB),
          onAccent: Color(0xFFFFFFFF),
          canvasGradientColors: [
            Color(0xFFE2ECFA),
            Color(0xFFEDF4FC),
            Color(0xFFE8EFFA),
          ],
          glowPrimary: Color(0x3D60A5FA), // 0.24
          glowSecondary: Color(0x24818CF8), // 0.14
          glowWarm: Color(0x3393C5FD), // 0.20
          cardGradientColors: [
            Color(0xD6FFFFFF), // 0.84
            Color(0x7AFFFFFF), // 0.48
            Color(0xB8FFFFFF), // 0.72
          ],
          cardBorder: Color(0xC7FFFFFF), // 0.78
          cardInnerHighlight: Color(0xF5FFFFFF), // 0.96
          cardShadowColor: Color(0x1F2563EB), // 0.12
          chromeGradientColors: [Color(0xE0F4F8FE), Color(0xCCEDF3FC)],
          chromeBorder: Color(0xDBFFFFFF),
          chromeInnerHighlight: Color(0xFAFFFFFF),
          dockLensGradientColors: [Color(0xE6FFFFFF), Color(0xBDDBEAFE)],
          dockLensTextColor: Color(0xFF2563EB),
          orbGradientColors: [
            Color(0xFF60A5FA),
            Color(0xFF3B82F6),
            Color(0xFF1D4ED8),
          ],
          orbIconColor: Color(0xFFFFFFFF),
        );

      // 4. 清爽蓝 · Dark
      case (AccentThemeKey.blue, true):
        return const _GlassicMatrixPalette(
          accent: Color(0xFF4F83FF),
          accentSoft: Color(0x294F83FF),
          onAccent: Color(0xFFFFFFFF),
          canvasGradientColors: [
            Color(0xFF0C0E14),
            Color(0xFF0F1420),
            Color(0xFF111827),
          ],
          glowPrimary: Color(0x264F83FF), // 0.15
          glowSecondary: Color(0x17818CF8), // 0.09
          glowWarm: Color(0x1238BDF8), // 0.07
          cardGradientColors: [
            Color(0xB8202838), // rgba(32,40,56,0.72)
            Color(0x94131824), // rgba(19,24,36,0.58)
            Color(0xA81A2230), // rgba(26,34,48,0.66)
          ],
          cardBorder: Color(0x1AFFFFFF),
          cardInnerHighlight: Color(0x2EFFFFFF),
          cardShadowColor: Color(0x4A000000),
          chromeGradientColors: [Color(0xDE161D2E), Color(0xCC111725)],
          chromeBorder: Color(0x24FFFFFF),
          chromeInnerHighlight: Color(0x38FFFFFF),
          dockLensGradientColors: [Color(0x384F83FF), Color(0x1F2563EB)],
          dockLensTextColor: Color(0xFF60A5FA),
          orbGradientColors: [
            Color(0xFF60A5FA),
            Color(0xFF4F83FF),
            Color(0xFF2563EB),
          ],
          orbIconColor: Color(0xFFFFFFFF),
        );

      // 5. 柔和琥珀 · Light
      case (AccentThemeKey.amber, false):
        return const _GlassicMatrixPalette(
          accent: Color(0xFFC7882B),
          accentSoft: Color(0x24C7882B),
          onAccent: Color(0xFFFFFFFF),
          canvasGradientColors: [
            Color(0xFFF6EFE2),
            Color(0xFFFBF7EF),
            Color(0xFFF4ECE0),
          ],
          glowPrimary: Color(0x2EF59E0B), // 0.18
          glowSecondary: Color(0x3DFDE68A), // 0.24
          glowWarm: Color(0x29FBBF24), // 0.16
          cardGradientColors: [
            Color(0xD6FFFFFF),
            Color(0x7AFFFFFF),
            Color(0xB8FFFFFF),
          ],
          cardBorder: Color(0xCCFFFFFF), // 0.80
          cardInnerHighlight: Color(0xF5FFFFFF),
          cardShadowColor: Color(0x21C7882B), // 0.13
          chromeGradientColors: [Color(0xE0FCF9F3), Color(0xCCF7F0E4)],
          chromeBorder: Color(0xE0FFFFFF),
          chromeInnerHighlight: Color(0xFAFFFFFF),
          dockLensGradientColors: [Color(0xEBFFFFFF), Color(0xC2FEF3C7)],
          dockLensTextColor: Color(0xFFA86D1C),
          orbGradientColors: [
            Color(0xFFE5B054),
            Color(0xFFD99B38),
            Color(0xFFA86D1C),
          ],
          orbIconColor: Color(0xFFFFFFFF),
        );

      // 6. 柔和琥珀 · Dark
      case (AccentThemeKey.amber, true):
        return const _GlassicMatrixPalette(
          accent: Color(0xFFE2A84B),
          accentSoft: Color(0x29E2A84B),
          onAccent: Color(0xFF1A1308),
          canvasGradientColors: [
            Color(0xFF0E0D0B),
            Color(0xFF15130F),
            Color(0xFF181510),
          ],
          glowPrimary: Color(0x24E2A84B), // 0.14
          glowSecondary: Color(0x17D97706), // 0.09
          glowWarm: Color(0x0FFDE68A), // 0.06
          cardGradientColors: [
            Color(0xB82C261E), // rgba(44,38,30,0.72)
            Color(0x941A1712), // rgba(26,23,18,0.58)
            Color(0xA8241F18), // rgba(36,31,24,0.66)
          ],
          cardBorder: Color(0x1AFFFFFF),
          cardInnerHighlight: Color(0x2EFFF8EB),
          cardShadowColor: Color(0x4D000000),
          chromeGradientColors: [Color(0xDE211D16), Color(0xCC19150F)],
          chromeBorder: Color(0x24FFF8EB),
          chromeInnerHighlight: Color(0x36FFF8EB),
          dockLensGradientColors: [Color(0x38E2A84B), Color(0x1FC7882B)],
          dockLensTextColor: Color(0xFFE2A84B),
          orbGradientColors: [
            Color(0xFFF3C16E),
            Color(0xFFE2A84B),
            Color(0xFFB8761D),
          ],
          orbIconColor: Color(0xFF1A1308),
        );

      // 7. 极简炭黑 · Light
      case (AccentThemeKey.charcoal, false):
        return const _GlassicMatrixPalette(
          accent: Color(0xFF1F2937),
          accentSoft: Color(0x1A1F2937),
          onAccent: Color(0xFFFFFFFF),
          canvasGradientColors: [
            Color(0xFFE9EDF2),
            Color(0xFFF3F5F8),
            Color(0xFFECEFF4),
          ],
          glowPrimary: Color(0x2E94A3B8), // 0.18
          glowSecondary: Color(0x8CFFFFFF), // 0.55
          glowWarm: Color(0x33CBD5E1), // 0.20
          cardGradientColors: [
            Color(0xDBFFFFFF), // 0.86
            Color(0x80FFFFFF), // 0.50
            Color(0xBDFFFFFF), // 0.74
          ],
          cardBorder: Color(0xD1FFFFFF), // 0.82
          cardInnerHighlight: Color(0xFAFFFFFF), // 0.98
          cardShadowColor: Color(0x1A0F172A), // 0.10
          chromeGradientColors: [Color(0xE3F7F9FB), Color(0xD1EEF1F6)],
          chromeBorder: Color(0xE3FFFFFF),
          chromeInnerHighlight: Color(0xFCFFFFFF),
          dockLensGradientColors: [Color(0xF0FFFFFF), Color(0xC2E2E8F0)],
          dockLensTextColor: Color(0xFF111827),
          orbGradientColors: [
            Color(0xFF4B5563),
            Color(0xFF26303D),
            Color(0xFF111827),
          ],
          orbIconColor: Color(0xFFFFFFFF),
        );

      // 8. 极简炭黑 · Dark
      case (AccentThemeKey.charcoal, true):
        return const _GlassicMatrixPalette(
          accent: Color(0xFFE5E7EB),
          accentSoft: Color(0x24E5E7EB),
          onAccent: Color(0xFF111827),
          canvasGradientColors: [
            Color(0xFF0B0C0F),
            Color(0xFF111318),
            Color(0xFF14171D),
          ],
          glowPrimary: Color(0x17E2E8F0), // 0.09
          glowSecondary: Color(0x1494A3B8), // 0.08
          glowWarm: Color(0x0AFFFFFF), // 0.04
          cardGradientColors: [
            Color(0xB824272E), // rgba(36,39,46,0.72)
            Color(0x9915171C), // rgba(21,23,28,0.60)
            Color(0xAD1D2026), // rgba(29,32,38,0.68)
          ],
          cardBorder: Color(0x1CFFFFFF), // 0.11
          cardInnerHighlight: Color(0x2EFFFFFF), // 0.18
          cardShadowColor: Color(0x52000000),
          chromeGradientColors: [Color(0xDE1B1E25), Color(0xCC13161C)],
          chromeBorder: Color(0x26FFFFFF),
          chromeInnerHighlight: Color(0x38FFFFFF),
          dockLensGradientColors: [Color(0x29E5E7EB), Color(0x1A94A3B8)],
          dockLensTextColor: Color(0xFFF3F4F6),
          orbGradientColors: [
            Color(0xFFE5E7EB),
            Color(0xFFCBD5E1),
            Color(0xFF94A3B8),
          ],
          orbIconColor: Color(0xFF111827), // 暗色 + 图标确保高对比
        );
    }
  }

  @override
  LiangqianThemeTokens copyWith({
    Brightness? brightness,
    AccentThemeKey? accentKey,
    Color? accent,
    Color? accentSoft,
    Color? onAccent,
    Color? canvasBase,
    List<Color>? canvasGradientColors,
    Color? canvasGlowPrimary,
    Color? canvasGlowSecondary,
    Color? canvasGlowWarm,
    Color? cardSurface,
    List<Color>? cardGradientColors,
    Color? cardBorder,
    Color? cardInnerHighlight,
    Color? cardShadowColor,
    Color? chromeSurface,
    List<Color>? chromeGradientColors,
    Color? chromeBorder,
    Color? chromeInnerHighlight,
    List<Color>? dockLensGradientColors,
    Color? dockLensTextColor,
    List<Color>? orbGradientColors,
    Color? orbIconColor,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? divider,
    Color? expenseColor,
    Color? incomeColor,
    Color? warningColor,
    Color? dangerColor,
    Map<CategoryColorKey, SemanticColorPair>? categoryColors,
  }) {
    return LiangqianThemeTokens(
      brightness: brightness ?? this.brightness,
      accentKey: accentKey ?? this.accentKey,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      canvasBase: canvasBase ?? this.canvasBase,
      canvasGradientColors: canvasGradientColors ?? this.canvasGradientColors,
      canvasGlowPrimary: canvasGlowPrimary ?? this.canvasGlowPrimary,
      canvasGlowSecondary: canvasGlowSecondary ?? this.canvasGlowSecondary,
      canvasGlowWarm: canvasGlowWarm ?? this.canvasGlowWarm,
      cardSurface: cardSurface ?? this.cardSurface,
      cardGradientColors: cardGradientColors ?? this.cardGradientColors,
      cardBorder: cardBorder ?? this.cardBorder,
      cardInnerHighlight: cardInnerHighlight ?? this.cardInnerHighlight,
      cardShadowColor: cardShadowColor ?? this.cardShadowColor,
      chromeSurface: chromeSurface ?? this.chromeSurface,
      chromeGradientColors: chromeGradientColors ?? this.chromeGradientColors,
      chromeBorder: chromeBorder ?? this.chromeBorder,
      chromeInnerHighlight: chromeInnerHighlight ?? this.chromeInnerHighlight,
      dockLensGradientColors:
          dockLensGradientColors ?? this.dockLensGradientColors,
      dockLensTextColor: dockLensTextColor ?? this.dockLensTextColor,
      orbGradientColors: orbGradientColors ?? this.orbGradientColors,
      orbIconColor: orbIconColor ?? this.orbIconColor,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      divider: divider ?? this.divider,
      expenseColor: expenseColor ?? this.expenseColor,
      incomeColor: incomeColor ?? this.incomeColor,
      warningColor: warningColor ?? this.warningColor,
      dangerColor: dangerColor ?? this.dangerColor,
      categoryColors: categoryColors ?? this.categoryColors,
    );
  }

  @override
  LiangqianThemeTokens lerp(
    covariant ThemeExtension<LiangqianThemeTokens>? other,
    double t,
  ) {
    if (other is! LiangqianThemeTokens) return this;
    return LiangqianThemeTokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      accentKey: t < 0.5 ? accentKey : other.accentKey,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      canvasBase: Color.lerp(canvasBase, other.canvasBase, t)!,
      canvasGradientColors: _lerpColorList(
        canvasGradientColors,
        other.canvasGradientColors,
        t,
      ),
      canvasGlowPrimary: Color.lerp(
        canvasGlowPrimary,
        other.canvasGlowPrimary,
        t,
      )!,
      canvasGlowSecondary: Color.lerp(
        canvasGlowSecondary,
        other.canvasGlowSecondary,
        t,
      )!,
      canvasGlowWarm: Color.lerp(canvasGlowWarm, other.canvasGlowWarm, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      cardGradientColors: _lerpColorList(
        cardGradientColors,
        other.cardGradientColors,
        t,
      ),
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      cardInnerHighlight: Color.lerp(
        cardInnerHighlight,
        other.cardInnerHighlight,
        t,
      )!,
      cardShadowColor: Color.lerp(cardShadowColor, other.cardShadowColor, t)!,
      chromeSurface: Color.lerp(chromeSurface, other.chromeSurface, t)!,
      chromeGradientColors: _lerpColorList(
        chromeGradientColors,
        other.chromeGradientColors,
        t,
      ),
      chromeBorder: Color.lerp(chromeBorder, other.chromeBorder, t)!,
      chromeInnerHighlight: Color.lerp(
        chromeInnerHighlight,
        other.chromeInnerHighlight,
        t,
      )!,
      dockLensGradientColors: _lerpColorList(
        dockLensGradientColors,
        other.dockLensGradientColors,
        t,
      ),
      dockLensTextColor: Color.lerp(
        dockLensTextColor,
        other.dockLensTextColor,
        t,
      )!,
      orbGradientColors: _lerpColorList(
        orbGradientColors,
        other.orbGradientColors,
        t,
      ),
      orbIconColor: Color.lerp(orbIconColor, other.orbIconColor, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      expenseColor: Color.lerp(expenseColor, other.expenseColor, t)!,
      incomeColor: Color.lerp(incomeColor, other.incomeColor, t)!,
      warningColor: Color.lerp(warningColor, other.warningColor, t)!,
      dangerColor: Color.lerp(dangerColor, other.dangerColor, t)!,
      categoryColors: t < 0.5 ? categoryColors : other.categoryColors,
    );
  }

  static List<Color> _lerpColorList(List<Color> a, List<Color> b, double t) {
    final len = a.length < b.length ? a.length : b.length;
    return [for (var i = 0; i < len; i++) Color.lerp(a[i], b[i], t)!];
  }
}

class _GlassicMatrixPalette {
  const _GlassicMatrixPalette({
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.canvasGradientColors,
    required this.glowPrimary,
    required this.glowSecondary,
    required this.glowWarm,
    required this.cardGradientColors,
    required this.cardBorder,
    required this.cardInnerHighlight,
    required this.cardShadowColor,
    required this.chromeGradientColors,
    required this.chromeBorder,
    required this.chromeInnerHighlight,
    required this.dockLensGradientColors,
    required this.dockLensTextColor,
    required this.orbGradientColors,
    required this.orbIconColor,
  });

  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final List<Color> canvasGradientColors;
  final Color glowPrimary;
  final Color glowSecondary;
  final Color glowWarm;
  final List<Color> cardGradientColors;
  final Color cardBorder;
  final Color cardInnerHighlight;
  final Color cardShadowColor;
  final List<Color> chromeGradientColors;
  final Color chromeBorder;
  final Color chromeInnerHighlight;
  final List<Color> dockLensGradientColors;
  final Color dockLensTextColor;
  final List<Color> orbGradientColors;
  final Color orbIconColor;
}

/// 便捷扩展：在任意 Widget 中通过 `context.lqTokens` 读取两钱液态玻璃主题 Token。
extension LiangqianThemeContextX on BuildContext {
  LiangqianThemeTokens get lqTokens =>
      Theme.of(this).extension<LiangqianThemeTokens>() ??
      LiangqianThemeTokens.resolve(
        brightness: Theme.of(this).brightness,
        accentKey: AccentThemeKey.teal,
      );
}

/// 两钱 Material + Forui 协同主题工厂。
abstract final class AppThemeBuilder {
  /// 构建贴合 iOS Glassic 液态玻璃体系的 [FThemeData]（移动端 `touch: true`）。
  static FThemeData buildForui({
    required Brightness brightness,
    required AccentThemeKey accentKey,
  }) {
    final tokens = LiangqianThemeTokens.resolve(
      brightness: brightness,
      accentKey: accentKey,
    );
    final baseColors = tokens.isDark
        ? FColors.neutralDark
        : FColors.neutralLight;

    final colors = baseColors.copyWith(
      brightness: brightness,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: tokens.isDark
            ? Brightness.light
            : Brightness.dark,
        statusBarBrightness: tokens.isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: tokens.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      background: tokens.cardSurface,
      foreground: tokens.textPrimary,
      primary: tokens.accent,
      primaryForeground: tokens.onAccent,
      secondary: tokens.isDark
          ? const Color(0x99232B3A)
          : const Color(0xA6FFFFFF),
      secondaryForeground: tokens.textPrimary,
      muted: tokens.isDark
          ? const Color(0x881C2230)
          : const Color(0x88EAF1F4),
      mutedForeground: tokens.textSecondary,
      destructive: tokens.dangerColor,
      destructiveForeground: Colors.white,
      error: tokens.dangerColor,
      errorForeground: Colors.white,
      border: tokens.divider,
    );

    return FThemeData(colors: colors, touch: true);
  }

  /// 基于 [FThemeData] 生成协调的 Material [ThemeData] 并挂载 [LiangqianThemeTokens]。
  static ThemeData build({
    required Brightness brightness,
    required AccentThemeKey accentKey,
  }) {
    final tokens = LiangqianThemeTokens.resolve(
      brightness: brightness,
      accentKey: accentKey,
    );
    final fTheme = buildForui(brightness: brightness, accentKey: accentKey);

    return fTheme.toApproximateMaterialTheme().copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      dividerColor: tokens.divider,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: tokens.textPrimary,
        centerTitle: true,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: tokens.isDark
              ? Brightness.light
              : Brightness.dark,
          statusBarBrightness: tokens.isDark
              ? Brightness.dark
              : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: tokens.isDark
              ? Brightness.light
              : Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          color: tokens.textPrimary,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      extensions: [tokens],
    );
  }

  /// 将本地偏好转换为 Flutter [ThemeMode]。
  static ThemeMode toThemeMode(AppThemePreference pref) => switch (pref) {
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
    AppThemePreference.system => ThemeMode.system,
  };
}
