import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/bill_models.dart';
import '../../models/budget_models.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import '../../widgets/year_month_picker_sheet.dart';
import '../config/budget_setting_sheet.dart';
import 'bill_detail_sheet.dart';

/// 明细首页（1:1 对齐 `docs/DESIGN.md` v6 第 01/15/18~20 屏与任务 5.3）：
/// - 顶部一体化月度汇总玻璃卡：内嵌 `< YYYY年M月 ⌄ >`、右上角预算徽章（80% 预警 / 超支警示）、
///   大号等宽本月支出、并排收入/结余与可点击预算进度条；
/// - 按本地自然日降序分组流水卡片（严格零 `BackdropFilter`）：
///   首行 `分类 · 商户` + 极轻 `图N` 角标；副行短支付方式 + 弹性单行省略备注防溢出；
/// - 左滑快捷删除 + 3 秒顶部浮岛式撤销 Toast；点击任意流水弹出半屏真毛玻璃详情抽屉。
class LedgerHomePage extends ConsumerStatefulWidget {
  const LedgerHomePage({super.key, required this.onEditBill});

  /// 从半屏详情抽屉点击「编辑」后打开编辑态「记一笔」页的回调。
  final ValueChanged<BillDetailData> onEditBill;

  @override
  ConsumerState<LedgerHomePage> createState() => _LedgerHomePageState();
}

class _LedgerHomePageState extends ConsumerState<LedgerHomePage> {
  String? _openSwipeBillId;

  void _closeAnySwipe() {
    if (_openSwipeBillId != null) {
      setState(() => _openSwipeBillId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final book = ref.watch(activeBookProvider);
    final monthKey = ref.watch(selectedMonthProvider);

    final budget = book == null
        ? null
        : ref
              .watch(
                effectiveBudgetProvider((bookId: book.id, monthKey: monthKey)),
              )
              .valueOrNull;

    final ledgerAsync = book == null
        ? AsyncValue<MonthlyLedgerSummary>.data(
            MonthlyLedgerSummary(
              monthKey: monthKey,
              totalExpenseCents: 0,
              totalIncomeCents: 0,
              billCount: 0,
              dayGroups: const [],
            ),
          )
        : ref.watch(
            monthlyLedgerProvider((bookId: book.id, monthKey: monthKey)),
          );

    final summary =
        ledgerAsync.valueOrNull ??
        MonthlyLedgerSummary(
          monthKey: monthKey,
          totalExpenseCents: 0,
          totalIncomeCents: 0,
          billCount: 0,
          dayGroups: const [],
        );

    return NotificationListener<ScrollStartNotification>(
      onNotification: (_) {
        _closeAnySwipe();
        return false;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _closeAnySwipe,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 114),
          children: [
            // 1. 一体化月度汇总玻璃卡
            _MonthlySummaryGlassCard(
              monthKey: monthKey,
              summary: summary,
              budget: budget,
              onPrevMonth: () {
                _closeAnySwipe();
                ref.read(selectedMonthProvider.notifier).shift(-1);
              },
              onNextMonth: () {
                _closeAnySwipe();
                ref.read(selectedMonthProvider.notifier).shift(1);
              },
              onTapMonthPicker: () async {
                _closeAnySwipe();
                final picked = await showYearMonthPickerSheet(
                  context: context,
                  initialMonthKey: monthKey,
                );
                if (picked != null) {
                  ref.read(selectedMonthProvider.notifier).setMonth(picked);
                }
              },
              onTapBudget: book == null
                  ? null
                  : () {
                      _closeAnySwipe();
                      showBudgetSettingSheet(
                        context: context,
                        bookId: book.id,
                        monthKey: monthKey,
                      );
                    },
            ),
            const SizedBox(height: 16),

            // 2. 按日分组流水列表或极简空态
            if (ledgerAsync.isLoading && ledgerAsync.valueOrNull == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (summary.dayGroups.isEmpty)
              FrostedSurfaceCard(
                borderRadius: 22,
                padding: const EdgeInsets.symmetric(
                  vertical: 42,
                  horizontal: 16,
                ),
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
              )
            else
              for (var g = 0; g < summary.dayGroups.length; g++) ...[
                if (g > 0) const SizedBox(height: 14),
                _DayBillGroupSection(
                  group: summary.dayGroups[g],
                  openSwipeBillId: _openSwipeBillId,
                  onSwipeOpenChanged: (billId) {
                    if (_openSwipeBillId != billId) {
                      setState(() => _openSwipeBillId = billId);
                    }
                  },
                  onTapItem: (item) {
                    if (_openSwipeBillId != null) {
                      _closeAnySwipe();
                      return;
                    }
                    showBillDetailSheet(
                      context: context,
                      billId: item.bill.id,
                      onEditBill: widget.onEditBill,
                    );
                  },
                  onDeleteItem: (item) async {
                    _closeAnySwipe();
                    final repo = ref.read(billRepositoryProvider);
                    await repo.softDeleteBill(item.bill.id);
                    if (!context.mounted) return;
                    showGlassToast(
                      context,
                      message: '已删除账单',
                      icon: FLucideIcons.trash2,
                      actionLabel: '撤销',
                      onAction: () => repo.restoreBill(item.bill.id),
                    );
                  },
                ),
              ],
          ],
        ),
      ),
    );
  }
}

/// 一体化月度汇总玻璃卡（内嵌 `< YYYY年M月 ⌄ >` 与 80%/超支预算进度条）。
class _MonthlySummaryGlassCard extends StatelessWidget {
  const _MonthlySummaryGlassCard({
    required this.monthKey,
    required this.summary,
    required this.budget,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onTapMonthPicker,
    required this.onTapBudget,
  });

  final String monthKey;
  final MonthlyLedgerSummary summary;
  final EffectiveBudget? budget;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onTapMonthPicker;
  final VoidCallback? onTapBudget;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;

    // 计算预算状态：正常(<80%) / 预警(80%~100%) / 超支(>100%)（对齐 DESIGN.md 第 2.4 节与第 24 屏）
    final budgetCents = budget?.amountCents;
    final double ratio = (budgetCents != null && budgetCents > 0)
        ? summary.totalExpenseCents / budgetCents
        : 0.0;
    final isOverBudget =
        budgetCents != null && summary.totalExpenseCents > budgetCents;
    final isWarning = !isOverBudget && ratio >= 0.80;
    final pct = (ratio * 100).round();

    final Color badgeTextColor = isOverBudget
        ? tokens.budgetOverrunText
        : (isWarning ? tokens.budgetWarningText : tokens.accent);
    final Color badgeBg = isOverBudget
        ? tokens.budgetOverrunBadgeBg
        : (isWarning ? tokens.budgetWarningBadgeBg : tokens.accentSoft);
    final Color badgeBorder = isOverBudget
        ? tokens.budgetOverrunBadgeBorder
        : (isWarning
              ? tokens.budgetWarningBadgeBorder
              : tokens.accent.withValues(alpha: 0.24));
    final List<Color> barGradient = isOverBudget
        ? tokens.budgetOverrunGradientColors
        : (isWarning
              ? tokens.budgetWarningGradientColors
              : [tokens.orbGradientColors.first, tokens.accent]);

    final String badgeLabel;
    if (budgetCents == null) {
      badgeLabel = '月度预算';
    } else if (isOverBudget) {
      badgeLabel = pct > 999 ? '已超支 999%+' : '已超支 $pct%';
    } else {
      badgeLabel = '预算已用 $pct%';
    }

    return FrostedSurfaceCard(
      borderRadius: 24,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部行：左内嵌年月切换微胶囊 + 右预算状态胶囊（窄屏与 999%+ 超支防溢出保护）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.isDark
                          ? const Color(0x3D262E3D)
                          : const Color(0x99FFFFFF),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: tokens.cardBorder, width: 0.8),
                    ),
                    child: EmbeddedMonthSwitcher(
                      label: DateTimeBoundary.formatMonthKeyCn(monthKey),
                      onPrev: onPrevMonth,
                      onNext: onNextMonth,
                      onTapPicker: onTapMonthPicker,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: onTapBudget,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: badgeBorder, width: 0.9),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TabularText(
                            badgeLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: badgeTextColor,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            FLucideIcons.chevronRight,
                            size: 13,
                            color: badgeTextColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                  MoneyFormatter.formatCents(
                    summary.totalExpenseCents,
                    withSymbol: true,
                  ),
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.75,
                    height: 1.15,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _SummarySubMetric(
                      label: '收入',
                      value: MoneyFormatter.formatCents(
                        summary.totalIncomeCents,
                        withSymbol: true,
                      ),
                      valueColor: tokens.incomeColor,
                    ),
                    const SizedBox(width: 24),
                    _SummarySubMetric(
                      label: '结余',
                      value: MoneyFormatter.formatCents(
                        summary.netBalanceCents,
                        withSymbol: true,
                      ),
                      valueColor: tokens.textPrimary,
                    ),
                  ],
                ),
                if (budget != null && budgetCents != null) ...[
                  const SizedBox(height: 14),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onTapBudget,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TabularText(
                              '${budget!.isMonthOverride ? '本月预算' : '默认月预算'} ${MoneyFormatter.formatCents(budgetCents, withSymbol: true)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                              ),
                            ),
                            TabularText(
                              isOverBudget
                                  ? '超支 ${MoneyFormatter.formatCents(summary.totalExpenseCents - budgetCents, withSymbol: true)}'
                                  : '剩余 ${MoneyFormatter.formatCents(budgetCents - summary.totalExpenseCents, withSymbol: true)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: isOverBudget
                                    ? tokens.budgetOverrunText
                                    : tokens.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Container(
                          height: 7,
                          decoration: BoxDecoration(
                            color: isOverBudget
                                ? tokens.budgetOverrunTrack
                                : tokens.divider,
                            borderRadius: BorderRadius.circular(999),
                            border: tokens.isDark
                                ? null
                                : Border.all(
                                    color: Colors.white.withValues(alpha: 0.65),
                                    width: 0.7,
                                  ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: ratio.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: barGradient),
                                borderRadius: BorderRadius.circular(999),
                                boxShadow: isOverBudget
                                    ? [
                                        BoxShadow(
                                          color: tokens.dangerColor.withValues(
                                            alpha: 0.22,
                                          ),
                                          blurRadius: 10,
                                        ),
                                      ]
                                    : null,
                              ),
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
        ],
      ),
    );
  }
}

class _SummarySubMetric extends StatelessWidget {
  const _SummarySubMetric({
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

/// 按本地自然日分组的流水区块（日标题 + 当日小计 + 镜面玻璃分组卡片）。
class _DayBillGroupSection extends StatelessWidget {
  const _DayBillGroupSection({
    required this.group,
    required this.openSwipeBillId,
    required this.onSwipeOpenChanged,
    required this.onTapItem,
    required this.onDeleteItem,
  });

  final BillDayGroup group;
  final String? openSwipeBillId;
  final ValueChanged<String?> onSwipeOpenChanged;
  final ValueChanged<BillListItem> onTapItem;
  final ValueChanged<BillListItem> onDeleteItem;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final dayLabel = DateTimeBoundary.formatDayHeaderCn(group.dateKey);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
          child: Row(
            children: [
              TabularText(
                dayLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.textSecondary,
                ),
              ),
              const Spacer(),
              if (group.totalExpenseCents > 0)
                TabularText(
                  '支 ${MoneyFormatter.formatCents(group.totalExpenseCents, withSymbol: true)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: tokens.textTertiary,
                  ),
                ),
              if (group.totalExpenseCents > 0 && group.totalIncomeCents > 0)
                const SizedBox(width: 10),
              if (group.totalIncomeCents > 0)
                TabularText(
                  '收 ${MoneyFormatter.formatCents(group.totalIncomeCents, withSymbol: true)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.incomeColor,
                  ),
                ),
            ],
          ),
        ),
        FrostedSurfaceCard(
          borderRadius: 22,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Column(
              children: [
                for (var i = 0; i < group.items.length; i++) ...[
                  _SwipeableBillTile(
                    key: ValueKey('bill_${group.items[i].bill.id}'),
                    item: group.items[i],
                    isRevealed: openSwipeBillId == group.items[i].bill.id,
                    onRevealChanged: (opened) {
                      if (opened) {
                        onSwipeOpenChanged(group.items[i].bill.id);
                      } else if (openSwipeBillId == group.items[i].bill.id) {
                        onSwipeOpenChanged(null);
                      }
                    },
                    onTap: () => onTapItem(group.items[i]),
                    onDeletePressed: () => onDeleteItem(group.items[i]),
                  ),
                  if (i < group.items.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 66,
                      endIndent: 16,
                      color: tokens.divider,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 单笔账单流水行（对齐 Stitch 第 26 屏：左滑展开并停留露出右侧珊瑚玫红删除按钮，点击按钮后才删除）。
///
/// 严格按左滑实时位移裁切右侧操作区，静置时零像素露出、拖动全程不透出到金额文字下方。
class _SwipeableBillTile extends StatefulWidget {
  const _SwipeableBillTile({
    super.key,
    required this.item,
    required this.isRevealed,
    required this.onRevealChanged,
    required this.onTap,
    required this.onDeletePressed,
  });

  final BillListItem item;
  final bool isRevealed;
  final ValueChanged<bool> onRevealChanged;
  final VoidCallback onTap;
  final VoidCallback onDeletePressed;

  @override
  State<_SwipeableBillTile> createState() => _SwipeableBillTileState();
}

class _SwipeableBillTileState extends State<_SwipeableBillTile>
    with SingleTickerProviderStateMixin {
  static const double _revealExtent = 80.0;

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 210),
      value: widget.isRevealed ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant _SwipeableBillTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isRevealed != oldWidget.isRevealed) {
      if (widget.isRevealed) {
        _controller.animateTo(1.0, curve: Curves.easeOutCubic);
      } else {
        _controller.animateTo(0.0, curve: Curves.easeOutCubic);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    // 左滑（dx < 0）增加展开比例，右滑（dx > 0）收起
    final next = (_controller.value - details.delta.dx / _revealExtent).clamp(
      0.0,
      1.0,
    );
    _controller.value = next;
  }

  void _handleDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    final shouldOpen =
        velocity < -220 || (velocity <= 220 && _controller.value >= 0.42);
    if (shouldOpen) {
      _controller.animateTo(1.0, curve: Curves.easeOutCubic);
      widget.onRevealChanged(true);
    } else {
      _controller.animateTo(0.0, curve: Curves.easeOutCubic);
      widget.onRevealChanged(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final item = widget.item;
    final bill = item.bill;
    final isIncome = item.type == TransactionType.income;
    final remark = bill.remark?.trim() ?? '';
    final paymentName = item.paymentMethod?.name ?? '';
    final timeStr = DateTimeBoundary.localTimeLabelFromUtcMs(bill.occurredAt);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: _handleDragUpdate,
      onHorizontalDragEnd: _handleDragEnd,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final offset = _controller.value * _revealExtent;
          return Stack(
            children: [
              // 仅在左滑位移 > 0 时按精确位移宽度裁切渲染右侧 72px 珊瑚玫红液态玻璃删除按钮
              if (offset > 0.5)
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: ClipRect(
                      child: SizedBox(
                        width: offset,
                        height: double.infinity,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(0, 6, 6, 6),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onDeletePressed,
                              child: Container(
                                width: 72,
                                height: double.infinity,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: tokens.budgetOverrunGradientColors,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withValues(
                                      alpha: tokens.isDark ? 0.24 : 0.45,
                                    ),
                                    width: 0.9,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: tokens.dangerColor.withValues(
                                        alpha: 0.28,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      FLucideIcons.trash2,
                                      size: 17,
                                      color: Colors.white,
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      '删除',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // 前景流水行随左滑平滑左移
              Transform.translate(offset: Offset(-offset, 0), child: child),
            ],
          );
        },
        child: InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                // 分类语义色图标块
                CategoryIconWidget(
                  iconKey: item.category?.iconKey,
                  colorKey: item.category?.colorKey,
                  size: 40,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),

                // 中部两行文本（首行主标题+图N角标，副行支付方式+备注单行弹性省略）
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                          if (item.attachmentCount > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.accentSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: TabularText(
                                '图${item.attachmentCount}',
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
                      const SizedBox(height: 3),
                      _BillSubtitleLine(
                        paymentMethodIconKey: item.paymentMethod?.iconKey,
                        paymentName: paymentName,
                        remark: remark,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),

                // 右侧金额与时间列（严格不收缩，绝不被左侧文本挤压）
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    TabularText(
                      '${isIncome ? '+' : '-'}${MoneyFormatter.formatCents(bill.amountCents, withSymbol: true)}',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: isIncome
                            ? tokens.incomeColor
                            : tokens.expenseColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TabularText(
                      timeStr,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: tokens.textTertiary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 流水副行单行弹性防溢出组件（对齐 `docs/DESIGN.md` 第 4.1 节）：
/// - 有备注时：支付方式限宽 `88px` 单行省略 + `·` + 备注占满剩余空间单行省略；
/// - 无备注时：支付方式放开限宽占满剩余空间，长卡名完整展示且行高一致。
class _BillSubtitleLine extends StatelessWidget {
  const _BillSubtitleLine({
    required this.paymentMethodIconKey,
    required this.paymentName,
    required this.remark,
  });

  final String? paymentMethodIconKey;
  final String paymentName;
  final String remark;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final hasPayment = paymentName.isNotEmpty;
    final hasRemark = remark.isNotEmpty;

    if (!hasPayment && !hasRemark) {
      return const SizedBox(height: 16);
    }

    if (hasPayment && !hasRemark) {
      return Row(
        children: [
          PaymentIconWidget(
            iconKey: paymentMethodIconKey,
            size: 13.5,
            filledBadge: false,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              paymentName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: tokens.textSecondary),
            ),
          ),
        ],
      );
    }

    if (!hasPayment && hasRemark) {
      return Text(
        remark,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: tokens.textSecondary),
      );
    }

    // 同时存在支付方式与备注：支付方式限宽 88px，备注弹性占满余量
    return Row(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 88),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PaymentIconWidget(
                iconKey: paymentMethodIconKey,
                size: 13.5,
                filledBadge: false,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  paymentName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Text(
            '·',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: tokens.textTertiary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            remark,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
        ),
      ],
    );
  }
}
