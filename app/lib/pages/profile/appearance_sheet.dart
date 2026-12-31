import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/frosted_widgets.dart';

/// 弹出「外观与主题」真毛玻璃底部抽屉（对齐 `docs/DESIGN.md` v6 第 07 屏）。
///
/// 极简克制：仅包含「外观模式（跟随系统 / 浅色 / 深色）」与「主题强调色」单行四列，
/// 切换时整屏与抽屉实时变色预览，不附加冗余预算条。
Future<void> showAppearanceSheet(BuildContext context) {
  return showFrostedBottomSheet<void>(
    context: context,
    builder: (_) => const _AppearanceSheetBody(),
  );
}

class _AppearanceSheetBody extends ConsumerWidget {
  const _AppearanceSheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final themePref = ref.watch(themeModeProvider);
    final accentKey = ref.watch(accentThemeProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '外观与主题',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(
                  FLucideIcons.x,
                  size: 18,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 1. 外观模式分段切换
          Text(
            '外观模式',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          FrostedSegmentedTabs<AppThemePreference>(
            items: AppThemePreference.values,
            selected: themePref,
            labelBuilder: (m) => switch (m) {
              AppThemePreference.system => '跟随系统',
              AppThemePreference.light => '浅色',
              AppThemePreference.dark => '深色',
            },
            onSelected: (mode) =>
                ref.read(themeModeProvider.notifier).setMode(mode),
          ),
          const SizedBox(height: 18),
          // 2. 4 套主题强调色单行四列
          Text(
            '主题强调色',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < AccentThemeKey.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _AccentTile(
                    accent: AccentThemeKey.values[i],
                    selected: AccentThemeKey.values[i] == accentKey,
                    brightness: tokens.brightness,
                    onTap: () => ref
                        .read(accentThemeProvider.notifier)
                        .setAccent(AccentThemeKey.values[i]),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AccentTile extends StatelessWidget {
  const _AccentTile({
    required this.accent,
    required this.selected,
    required this.brightness,
    required this.onTap,
  });

  final AccentThemeKey accent;
  final bool selected;
  final Brightness brightness;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final swatch = LiangqianThemeTokens.resolve(
      brightness: brightness,
      accentKey: accent,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: selected
              ? swatch.accentSoft
              : (tokens.isDark
                    ? const Color(0x3D232A38)
                    : const Color(0x7AFFFFFF)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? swatch.accent : tokens.cardBorder,
            width: selected ? 1.5 : 0.8,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: swatch.orbGradientColors,
                ),
              ),
              alignment: Alignment.center,
              child: selected
                  ? Icon(
                      FLucideIcons.check,
                      size: 13.5,
                      color: swatch.orbIconColor,
                    )
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              accent.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? swatch.accent : tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
