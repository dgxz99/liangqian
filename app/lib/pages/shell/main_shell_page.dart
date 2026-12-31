import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/budget_models.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import '../../widgets/year_month_picker_sheet.dart';
import '../books/book_switcher_sheet.dart';
import '../config/budget_setting_sheet.dart';
import '../profile/profile_page.dart';

/// 两钱主导航壳（对齐 `docs/DESIGN.md` 第 01/15/18~20 屏）：
/// - 顶栏：左侧账本胶囊（品牌双钱微标 + 账本名 + 下拉箭头），右侧搜索圆钮与头像圆钮；日常零同步状态噪点。
/// - 底栏：对称 3 项悬浮液态玻璃胶囊（明细 | 中央 `+` 玻璃球 | 统计），选中项以液态透镜高亮。
class MainShellPage extends ConsumerStatefulWidget {
  const MainShellPage({
    super.key,
    this.ledgerTabBuilder,
    this.analyticsTabBuilder,
    this.onOpenEntry,
    this.onOpenSearch,
  });

  final WidgetBuilder? ledgerTabBuilder;
  final WidgetBuilder? analyticsTabBuilder;
  final VoidCallback? onOpenEntry;
  final VoidCallback? onOpenSearch;

  @override
  ConsumerState<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends ConsumerState<MainShellPage> {
  int _activeTab = 0;

  void _handleQuickEntry() {
    if (widget.onOpenEntry != null) {
      widget.onOpenEntry!();
      return;
    }
    showGlassToast(
      context,
      message: '记一笔页将在第 3 批接入',
      icon: FLucideIcons.sparkles,
    );
  }

  void _handleOpenSearch() {
    if (widget.onOpenSearch != null) {
      widget.onOpenSearch!();
      return;
    }
    showGlassToast(
      context,
      message: '本地搜索页将在第 4 批接入',
      icon: FLucideIcons.search,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final activeBook = ref.watch(activeBookProvider);
    final profile = ref.watch(userProfileProvider);

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _TopChromeBar(
                    bookName: activeBook?.name ?? '日常账本',
                    bookCoverAssetId: activeBook?.coverAssetId,
                    bookSortOrder: activeBook?.sortOrder ?? 0,
                    avatarInitial: profile.avatarInitial,
                    onTapBook: () => showBookSwitcherSheet(context),
                    onTapSearch: _handleOpenSearch,
                    onTapAvatar: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ProfilePage(),
                        ),
                      );
                    },
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _activeTab,
                      children: [
                        widget.ledgerTabBuilder?.call(context) ??
                            const _LedgerOverviewPlaceholder(),
                        widget.analyticsTabBuilder?.call(context) ??
                            const _AnalyticsOverviewPlaceholder(),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // 底部对称 3 项悬浮液态玻璃胶囊（全屏唯一常驻 BackdropFilter）
            Positioned(
              left: 24,
              right: 24,
              bottom: 16 + MediaQuery.paddingOf(context).bottom,
              child: _FloatingLiquidBottomPill(
                activeTab: _activeTab,
                tokens: tokens,
                onSelectTab: (index) => setState(() => _activeTab = index),
                onTapAdd: _handleQuickEntry,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 顶栏：左侧品牌双钱账本胶囊 + 右侧搜索与个人头像圆钮。
class _TopChromeBar extends StatelessWidget {
  const _TopChromeBar({
    required this.bookName,
    required this.bookCoverAssetId,
    required this.bookSortOrder,
    required this.avatarInitial,
    required this.onTapBook,
    required this.onTapSearch,
    required this.onTapAvatar,
  });

  final String bookName;
  final String? bookCoverAssetId;
  final int bookSortOrder;
  final String avatarInitial;
  final VoidCallback onTapBook;
  final VoidCallback onTapSearch;
  final VoidCallback onTapAvatar;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Row(
        children: [
          // 左侧账本胶囊：优先展示自定义封面图或封面色+图标，默认账本保留双钱微标
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FrostedSurfaceCard(
                borderRadius: 999,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                onTap: onTapBook,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BookCoverWidget(
                      coverAssetId: bookCoverAssetId,
                      sortOrder: bookSortOrder,
                      size: 20,
                      preferBrandMarkWhenDefault: true,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        bookName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      FLucideIcons.chevronDown,
                      size: 14,
                      color: tokens.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // 右侧搜索玻璃圆钮
          FrostedSurfaceCard(
            borderRadius: 999,
            padding: const EdgeInsets.all(9.5),
            onTap: onTapSearch,
            child: Icon(
              FLucideIcons.search,
              size: 18,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(width: 8),
          // 右侧个人头像玻璃圆钮
          Semantics(
            label: '我的',
            button: true,
            child: FrostedSurfaceCard(
              borderRadius: 999,
              onTap: onTapAvatar,
              child: Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  avatarInitial,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: tokens.accent,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 底部对称 3 项悬浮液态透镜导航栏（`明细 | + | 统计`）。
class _FloatingLiquidBottomPill extends StatelessWidget {
  const _FloatingLiquidBottomPill({
    required this.activeTab,
    required this.tokens,
    required this.onSelectTab,
    required this.onTapAdd,
  });

  final int activeTab;
  final LiangqianThemeTokens tokens;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onTapAdd;

  @override
  Widget build(BuildContext context) {
    return FrostedChromeContainer(
      borderRadius: BorderRadius.circular(999),
      blurSigma: 24,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: _LiquidNavTab(
              icon: FLucideIcons.receiptText,
              label: '明细',
              selected: activeTab == 0,
              onTap: () => onSelectTab(0),
            ),
          ),
          const SizedBox(width: 10),
          // 中央 3 段渐变液态玻璃球 `+`（8 套主题独立球体渐变与高对比图标色）
          Semantics(
            label: '记一笔',
            button: true,
            child: GestureDetector(
              onTap: onTapAdd,
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: tokens.orbGradientColors,
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(
                      alpha: tokens.isDark ? 0.22 : 0.65,
                    ),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.accent.withValues(
                        alpha: tokens.isDark ? 0.34 : 0.38,
                      ),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  FLucideIcons.plus,
                  size: 25,
                  color: tokens.orbIconColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _LiquidNavTab(
              icon: FLucideIcons.pieChart,
              label: '统计',
              selected: activeTab == 1,
              onTap: () => onSelectTab(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiquidNavTab extends StatelessWidget {
  const _LiquidNavTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final fg = selected ? tokens.dockLensTextColor : tokens.textTertiary;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: tokens.dockLensGradientColors,
                )
              : null,
          border: selected
              ? Border.all(
                  color: tokens.isDark
                      ? tokens.accent.withValues(alpha: 0.25)
                      : Colors.white.withValues(alpha: 0.85),
                  width: 0.8,
                )
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: fg),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 明细首页骨架（对齐 `docs/DESIGN.md` 第 4.1 节一体化月度汇总玻璃卡；第 3 批接入真实流水列表）。
class _LedgerOverviewPlaceholder extends ConsumerWidget {
  const _LedgerOverviewPlaceholder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final book = ref.watch(activeBookProvider);
    final monthKey = ref.watch(selectedMonthProvider);
    final budgetAsync = book == null
        ? const AsyncValue<EffectiveBudget?>.data(null)
        : ref.watch(
            effectiveBudgetProvider((bookId: book.id, monthKey: monthKey)),
          );
    final budget = budgetAsync.valueOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 114),
      children: [
        // 一体化月度汇总玻璃卡：内嵌 < YYYY年M月 ⌄ > 与右上角预算徽章同基线对齐
        FrostedSurfaceCard(
          borderRadius: 24,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  EmbeddedMonthSwitcher(
                    label: DateTimeBoundary.formatMonthKeyCn(monthKey),
                    onPrev: () =>
                        ref.read(selectedMonthProvider.notifier).shift(-1),
                    onNext: () =>
                        ref.read(selectedMonthProvider.notifier).shift(1),
                    onTapPicker: () async {
                      final picked = await showYearMonthPickerSheet(
                        context: context,
                        initialMonthKey: monthKey,
                      );
                      if (picked != null) {
                        ref
                            .read(selectedMonthProvider.notifier)
                            .setMonth(picked);
                      }
                    },
                  ),
                  const Spacer(),
                  // 右上角可点击预算徽章（未设预算时引导设置，已设时展示已用百分比）
                  GestureDetector(
                    onTap: book == null
                        ? null
                        : () => showBudgetSettingSheet(
                            context: context,
                            bookId: book.id,
                            monthKey: monthKey,
                          ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: tokens.accent.withValues(alpha: 0.22),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TabularText(
                            budget == null ? '月度预算' : '预算已用 0%',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: tokens.accent,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            FLucideIcons.chevronRight,
                            size: 13,
                            color: tokens.accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '本月支出',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              TabularText(
                MoneyFormatter.formatCents(0, withSymbol: true),
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.75,
                  height: 1.15,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              // 并排收入与结余
              Row(
                children: [
                  _MiniStatCell(
                    label: '收入',
                    value: MoneyFormatter.formatCents(0, withSymbol: true),
                    valueColor: tokens.incomeColor,
                  ),
                  const SizedBox(width: 24),
                  _MiniStatCell(
                    label: '结余',
                    value: MoneyFormatter.formatCents(0, withSymbol: true),
                    valueColor: tokens.textPrimary,
                  ),
                ],
              ),
              if (budget != null) ...[
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: book == null
                      ? null
                      : () => showBudgetSettingSheet(
                          context: context,
                          bookId: book.id,
                          monthKey: monthKey,
                        ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TabularText(
                            '${budget.isMonthOverride ? '本月预算' : '默认月预算'} ${MoneyFormatter.formatCents(budget.amountCents, withSymbol: true)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.textSecondary,
                            ),
                          ),
                          TabularText(
                            '剩余 ${MoneyFormatter.formatCents(budget.amountCents, withSymbol: true)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: 0,
                          minHeight: 6,
                          backgroundColor: tokens.divider,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            tokens.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        FrostedSurfaceCard(
          borderRadius: 22,
          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
          child: Column(
            children: [
              const BrandLogoView(size: 50, useMarkOnly: true),
              const SizedBox(height: 12),
              Text(
                '本月暂无账单',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniStatCell extends StatelessWidget {
  const _MiniStatCell({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12.5, color: tokens.textTertiary),
        ),
        const SizedBox(width: 6),
        TabularText(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}

class _AnalyticsOverviewPlaceholder extends StatelessWidget {
  const _AnalyticsOverviewPlaceholder();

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 114),
      children: [
        FrostedSurfaceCard(
          borderRadius: 24,
          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  FLucideIcons.pieChart,
                  size: 28,
                  color: tokens.accent,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '本地统计',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
