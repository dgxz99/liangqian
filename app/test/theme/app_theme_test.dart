import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/theme/app_theme.dart';
import 'package:liangqian/theme/icon_catalog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('LiangqianThemeTokens 8 套液态玻璃主题矩阵与语义色板', () {
    test('4 套强调色 × 浅/深色 = 8 套完整主题矩阵色值与 DESIGN.md 1:1 对齐', () {
      for (final accent in AccentThemeKey.values) {
        final light = LiangqianThemeTokens.resolve(
          brightness: Brightness.light,
          accentKey: accent,
        );
        final dark = LiangqianThemeTokens.resolve(
          brightness: Brightness.dark,
          accentKey: accent,
        );

        expect(light.isDark, isFalse);
        expect(dark.isDark, isTrue);
        expect(light.canvasGradientColors.length, 3);
        expect(dark.canvasGradientColors.length, 3);
        expect(light.cardGradientColors.length, 3);
        expect(dark.cardGradientColors.length, 3);
        expect(light.orbGradientColors.length, 3);
        expect(dark.orbGradientColors.length, 3);
        expect(light.categoryColors.length, CategoryColorKey.values.length);
        expect(dark.categoryColors.length, CategoryColorKey.values.length);
      }

      // 海盐青瓷默认强调色与画布
      final tealLight = LiangqianThemeTokens.resolve(
        brightness: Brightness.light,
        accentKey: AccentThemeKey.teal,
      );
      final tealDark = LiangqianThemeTokens.resolve(
        brightness: Brightness.dark,
        accentKey: AccentThemeKey.teal,
      );
      expect(tealLight.accent, const Color(0xFF0D9488));
      expect(tealLight.canvasBase, const Color(0xFFDDF0EC));
      expect(tealDark.accent, const Color(0xFF2DD4BF));
      expect(tealDark.canvasBase, const Color(0xFF0C0E14));

      // 极简炭黑深色模式中央 + 图标使用暗色确保对比度
      final charcoalDark = LiangqianThemeTokens.resolve(
        brightness: Brightness.dark,
        accentKey: AccentThemeKey.charcoal,
      );
      expect(charcoalDark.accent, const Color(0xFFE5E7EB));
      expect(charcoalDark.orbIconColor, const Color(0xFF111827));

      // v9 珊瑚玫红超支态与柔和琥珀防撞色预警态校验
      final amberLight = LiangqianThemeTokens.resolve(
        brightness: Brightness.light,
        accentKey: AccentThemeKey.amber,
      );
      expect(tealLight.budgetOverrunGradientColors, const [
        Color(0xFFFB7185),
        Color(0xFFE11D48),
      ]);
      expect(tealLight.budgetOverrunText, const Color(0xFFBE123C));
      expect(tealDark.budgetOverrunText, const Color(0xFFFDA4AF));
      expect(
        amberLight.budgetWarningGradientColors.first,
        const Color(0xFFEA580C),
      );
    });

    test('8 组分类语义色板在浅深色下均合法且未知色键安全回退岩灰', () {
      for (final brightness in Brightness.values) {
        final tokens = LiangqianThemeTokens.resolve(
          brightness: brightness,
          accentKey: AccentThemeKey.teal,
        );
        for (final key in CategoryColorKey.values) {
          final pair = tokens.colorForCategory(key.key);
          expect(pair.background, isNot(equals(pair.foreground)));
        }
        expect(
          tokens.colorForCategory('unknown_key').foreground,
          tokens.colorForCategory(CategoryColorKey.slate.key).foreground,
        );
      }
    });

    test('IconCatalog 解耦注册表支持纯键与携色键解析及缺失 SVG 安全回退', () {
      final plain = IconCatalog.parsePaymentIconKey('wechat');
      expect(plain.iconKey, 'wechat');
      expect(plain.colorKey, isNull);
      expect(plain.encode(), 'wechat');

      final colored = IconCatalog.parsePaymentIconKey('credit|violet');
      expect(colored.iconKey, 'credit');
      expect(colored.colorKey, CategoryColorKey.violet);
      expect(colored.encode(), 'credit|violet');

      // 未放入外部 SVG 文件前返回 null，触发优雅内置矢量图标回退
      expect(IconCatalog.externalCategorySvgPath('food'), isNull);
      expect(IconCatalog.externalPaymentSvgPath('wechat'), isNull);
      expect(IconCatalog.paymentIcons.length, 15);
    });
  });
}
