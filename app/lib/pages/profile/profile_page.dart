import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/frosted_widgets.dart';
import '../books/books_page.dart';
import '../config/category_manage_page.dart';
import '../config/payment_method_manage_page.dart';
import '../import_bills/import_bills_page.dart';
import 'appearance_sheet.dart';
import 'profile_edit_page.dart';

/// 「我的」个人中心页（对齐 `docs/DESIGN.md` 第 04 屏）。
///
/// 布局极简无废话副标题与多余卡片：
/// - 顶部资料卡（点击进独立个人资料编辑页）
/// - 第一组 4 行：账本管理 / 分类管理 / 支付方式 / 导入/导出
/// - 第二组 2 行：外观与主题（弹出真毛玻璃抽屉）/ 关于两钱
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key, this.onOpenImport});

  /// 第三方账单导入入口回调（第 4 批接入完整导入向导）。
  final VoidCallback? onOpenImport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final profile = ref.watch(userProfileProvider);
    final themePref = ref.watch(themeModeProvider);
    final accentKey = ref.watch(accentThemeProvider);
    final activeBook = ref.watch(activeBookProvider);

    final modeLabel = switch (themePref) {
      AppThemePreference.system => '跟随系统',
      AppThemePreference.light => '浅色',
      AppThemePreference.dark => '深色',
    };

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const GlassPageHeader(title: '我的'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 36),
                  children: [
                    // 1. 极简顶部资料卡（进入 13 个人资料编辑页）
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 15,
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ProfileEditPage(),
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: tokens.accentSoft,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              profile.avatarInitial,
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                color: tokens.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        profile.nickname,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (profile.gender !=
                                        UserGender.unspecified) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.accentSoft,
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          profile.gender.label,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: tokens.accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (profile.bio.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    profile.bio,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          Icon(
                            FLucideIcons.chevronRight,
                            size: 18,
                            color: tokens.textTertiary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. 第一组：账本管理 / 分类管理 / 支付方式 / 导入/导出
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      child: Column(
                        children: [
                          GlassTileRow(
                            leading: _RowIconBadge(icon: FLucideIcons.bookOpen),
                            title: '账本与共享',
                            trailingText: activeBook?.name,
                            showDivider: true,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const BooksPage(),
                                ),
                              );
                            },
                          ),
                          GlassTileRow(
                            leading: _RowIconBadge(
                              icon: FLucideIcons.layoutGrid,
                            ),
                            title: '分类管理',
                            showDivider: true,
                            onTap: activeBook == null
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => CategoryManagePage(
                                          bookId: activeBook.id,
                                        ),
                                      ),
                                    );
                                  },
                          ),
                          GlassTileRow(
                            leading: _RowIconBadge(
                              icon: FLucideIcons.creditCard,
                            ),
                            title: '支付方式',
                            showDivider: true,
                            onTap: activeBook == null
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => PaymentMethodManagePage(
                                          bookId: activeBook.id,
                                        ),
                                      ),
                                    );
                                  },
                          ),
                          GlassTileRow(
                            leading: _RowIconBadge(icon: FLucideIcons.fileUp),
                            title: '导入/导出',
                            onTap: () {
                              if (onOpenImport != null) {
                                onOpenImport!();
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const ImportBillsPage(),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. 第二组：外观与主题（弹出 07 真毛玻璃抽屉）/ 关于两钱
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      child: Column(
                        children: [
                          GlassTileRow(
                            leading: _RowIconBadge(icon: FLucideIcons.palette),
                            title: '外观与主题',
                            trailingText: '$modeLabel · ${accentKey.label}',
                            showDivider: true,
                            onTap: () => showAppearanceSheet(context),
                          ),
                          GlassTileRow(
                            leading: _RowIconBadge(icon: FLucideIcons.info),
                            title: '关于两钱',
                            trailingText: 'v1.0.0',
                            onTap: () => _showAboutSheet(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 弹出极简「关于两钱」品牌玻璃抽屉（始终保持海盐青瓷 + 暖金原色 Logo）。
  Future<void> _showAboutSheet(BuildContext context) {
    return showFrostedBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final tokens = ctx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandLogoView(size: 64),
              const SizedBox(height: 12),
              Text(
                '两钱烟火，三餐四季。',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TabularText(
                'v1.0.0',
                style: TextStyle(fontSize: 12, color: tokens.textTertiary),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RowIconBadge extends StatelessWidget {
  const _RowIconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: tokens.accentSoft,
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 16, color: tokens.accent),
    );
  }
}
