import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/analytics_models.dart';
import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import '../../widgets/year_month_picker_sheet.dart';
import 'category_drilldown_page.dart';

/// 本地实时统计页（1:1 对齐 `docs/DESIGN.md` 第 03/17 屏与任务 6.2）：
/// - 顶栏控制：`按月/按年` + 年月/年份快切胶囊 + `支出/收入` 切换；
/// - KPI 三格轻玻璃卡：总额、日均/月均、笔数；
/// - 圆角趋势柱状图：支持点击柱体高亮并水平居中锚定柱顶浮标显示精确金额；
/// - 分类语义色环形图 + 降序分类排行榜（点击任意分类下钻明细页，返回自动实时刷新）。
class AnalyticsPage extends ConsumerStatefulWidget {
  const AnalyticsPage({super.key, required this.onEditBill});

  /// 从下钻明细详情点击「编辑」时打开编辑态记一笔页的回调。
  final ValueChanged<BillDetailData> onEditBill;

  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  AnalyticsPeriod _period = AnalyticsPeriod.month;
  TransactionType _type = TransactionType.expense;
  int? _selectedBucketIndex;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final book = ref.watch(activeBookProvider);
    final monthKey = ref.watch(selectedMonthProvider);
    final parsedMonth = DateTimeBoundary.parseMonthKey(monthKey);

    final statsAsync = book == null
        ? AsyncValue<AnalyticsSummary>.data(
            AnalyticsSummary(
              period: _period,
              year: parsedMonth.year,
              month: parsedMonth.month,
              type: _type,
              totalCents: 0,
              averageCents: 0,
              billCount: 0,
              trendBuckets: const [],
              categoryRanks: const [],
            ),
          )
        : ref.watch(
            analyticsSummaryProvider((
              bookId: book.id,
              period: _period,
              year: parsedMonth.year,
              month: parsedMonth.month,
              type: _type,
            )),
          );

    final summary =
        statsAsync.valueOrNull ??
        AnalyticsSummary(
          period: _period,
          year: parsedMonth.year,
          month: parsedMonth.month,
          type: _type,
          totalCents: 0,
          averageCents: 0,
          billCount: 0,
          trendBuckets: const [],
          categoryRanks: const [],
        );

    final activeBucketIndex =
        (_selectedBucketIndex != null &&
            summary.trendBuckets.any((b) => b.index == _selectedBucketIndex))
        ? _selectedBucketIndex
        : summary.peakBucketIndex;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 114),
      children: [
        // 1. 顶部控制栏：按月/按年 + 周期胶囊 + 支出/收入
        _AnalyticsControlBar(
          period: _period,
          type: _type,
          year: parsedMonth.year,
          month: parsedMonth.month,
          onSelectPeriod: (next) {
            if (next == _period) return;
            setState(() {
              _period = next;
              _selectedBucketIndex = null;
            });
          },
          onSelectType: (next) {
            if (next == _type) return;
            setState(() {
              _type = next;
              _selectedBucketIndex = null;
            });
          },
          onPrevPeriod: () {
            setState(() => _selectedBucketIndex = null);
            ref
                .read(selectedMonthProvider.notifier)
                .shift(_period == AnalyticsPeriod.month ? -1 : -12);
          },
          onNextPeriod: () {
            setState(() => _selectedBucketIndex = null);
            ref
                .read(selectedMonthProvider.notifier)
                .shift(_period == AnalyticsPeriod.month ? 1 : 12);
          },
          onTapPeriodPicker: () async {
            final picked = await showYearMonthPickerSheet(
              context: context,
              initialMonthKey: monthKey,
            );
            if (picked != null) {
              setState(() => _selectedBucketIndex = null);
              ref.read(selectedMonthProvider.notifier).setMonth(picked);
            }
          },
        ),
        const SizedBox(height: 14),

        // 2. KPI 三格轻玻璃卡
        _KpiThreeGrid(summary: summary),
        const SizedBox(height: 14),

        if (statsAsync.isLoading && statsAsync.valueOrNull == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (summary.billCount == 0)
          FrostedSurfaceCard(
            borderRadius: 22,
            padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 16),
            child: Column(
              children: [
                const BrandLogoView(size: 48, useMarkOnly: true),
                const SizedBox(height: 12),
                Text(
                  '当期暂无${_type.label}记录',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else ...[
          // 3. 趋势柱状图（可点击切换高亮与柱顶居中浮标）
          _TrendBarChartCard(
            summary: summary,
            selectedIndex: activeBucketIndex,
            onSelectBucket: (idx) => setState(() => _selectedBucketIndex = idx),
          ),
          const SizedBox(height: 14),

          // 4. 分类语义色环形图与降序排行榜（点击分类下钻明细）
          _CategoryDonutAndLeaderboardCard(
            summary: summary,
            onTapCategory: (catItem) {
              if (book == null) return;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CategoryDrilldownPage(
                    bookId: book.id,
                    period: _period,
                    year: parsedMonth.year,
                    month: parsedMonth.month,
                    type: _type,
                    categoryId: catItem.categoryId,
                    categoryName: catItem.categoryName,
                    iconKey: catItem.iconKey,
                    colorKey: catItem.colorKey,
                    onEditBill: widget.onEditBill,
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// 统计页顶部控制栏（360dp 窄屏零溢出）。
class _AnalyticsControlBar extends StatelessWidget {
  const _AnalyticsControlBar({
    required this.period,
    required this.type,
    required this.year,
    required this.month,
    required this.onSelectPeriod,
    required this.onSelectType,
    required this.onPrevPeriod,
    required this.onNextPeriod,
    required this.onTapPeriodPicker,
  });

  final AnalyticsPeriod period;
  final TransactionType type;
  final int year;
  final int month;
  final ValueChanged<AnalyticsPeriod> onSelectPeriod;
  final ValueChanged<TransactionType> onSelectType;
  final VoidCallback onPrevPeriod;
  final VoidCallback onNextPeriod;
  final VoidCallback onTapPeriodPicker;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final periodLabel = period == AnalyticsPeriod.month
        ? '$year年$month月'
        : '$year年';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _CompactGlassSegment<AnalyticsPeriod>(
          items: AnalyticsPeriod.values,
          selected: period,
          labelBuilder: (p) => p.label,
          onSelected: onSelectPeriod,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: FrostedSurfaceCard(
              borderRadius: 999,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onPrevPeriod,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        FLucideIcons.chevronLeft,
                        size: 14,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTapPeriodPicker,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TabularText(
                            periodLabel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            FLucideIcons.chevronDown,
                            size: 12,
                            color: tokens.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onNextPeriod,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        FLucideIcons.chevronRight,
                        size: 14,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        _CompactGlassSegment<TransactionType>(
          items: TransactionType.values,
          selected: type,
          labelBuilder: (t) => t.label,
          onSelected: onSelectType,
        ),
      ],
    );
  }
}

class _CompactGlassSegment<T> extends StatelessWidget {
  const _CompactGlassSegment({
    required this.items,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
  });

  final List<T> items;
  final T selected;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.isDark
            ? const Color(0x521E2533)
            : const Color(0x88FFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.cardBorder, width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items)
            GestureDetector(
              onTap: () => onSelected(item),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  color: item == selected
                      ? (tokens.isDark
                            ? tokens.accentSoft
                            : const Color(0xEBFFFFFF))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: item == selected && !tokens.isDark
                      ? [
                          BoxShadow(
                            color: tokens.cardShadowColor.withValues(
                              alpha: 0.12,
                            ),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  labelBuilder(item),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: item == selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: item == selected
                        ? (tokens.isDark ? tokens.accent : tokens.textPrimary)
                        : tokens.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// KPI 三格轻玻璃卡（总支出/收入、日均/月均、笔数）。
class _KpiThreeGrid extends StatelessWidget {
  const _KpiThreeGrid({required this.summary});

  final AnalyticsSummary summary;

  @override
  Widget build(BuildContext context) {
    final totalTitle = summary.type == TransactionType.income ? '总收入' : '总支出';
    final avgTitle = summary.period == AnalyticsPeriod.month ? '日均' : '月均';

    return Row(
      children: [
        Expanded(
          child: _KpiTile(
            label: totalTitle,
            value: MoneyFormatter.formatCents(
              summary.totalCents,
              withSymbol: true,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiTile(
            label: avgTitle,
            value: MoneyFormatter.formatCents(
              summary.averageCents,
              withSymbol: true,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _KpiTile(label: '笔数', value: '${summary.billCount} 笔'),
        ),
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return FrostedSurfaceCard(
      borderRadius: 18,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: TabularText(
              value,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 柔和圆角趋势柱状图（按月为可横向平滑浏览每日柱体，按年为 12 根月度柱体；
/// 打开或切换周期时自动将高亮峰值柱体滚动居中至可视区域，点击任意柱体高亮并居中浮标展示精确金额）。
class _TrendBarChartCard extends StatefulWidget {
  const _TrendBarChartCard({
    required this.summary,
    required this.selectedIndex,
    required this.onSelectBucket,
  });

  final AnalyticsSummary summary;
  final int? selectedIndex;
  final ValueChanged<int> onSelectBucket;

  @override
  State<_TrendBarChartCard> createState() => _TrendBarChartCardState();
}

class _TrendBarChartCardState extends State<_TrendBarChartCard> {
  static const double _daySlotWidth = 30.0;
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _scheduleScrollToSelected(animate: false);
  }

  @override
  void didUpdateWidget(covariant _TrendBarChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final periodChanged =
        oldWidget.summary.period != widget.summary.period ||
        oldWidget.summary.year != widget.summary.year ||
        oldWidget.summary.month != widget.summary.month ||
        oldWidget.summary.type != widget.summary.type;
    if (periodChanged || oldWidget.selectedIndex != widget.selectedIndex) {
      _scheduleScrollToSelected(animate: !periodChanged);
    }
  }

  void _scheduleScrollToSelected({required bool animate}) {
    if (widget.summary.period != AnalyticsPeriod.month) return;
    final targetIdx = widget.selectedIndex;
    if (targetIdx == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      final viewport = _scrollCtrl.position.viewportDimension;
      final maxExtent = _scrollCtrl.position.maxScrollExtent;
      final rawOffset =
          (targetIdx - 1) * _daySlotWidth - viewport / 2 + _daySlotWidth / 2;
      final clamped = rawOffset.clamp(0.0, maxExtent);
      if (animate) {
        _scrollCtrl.animateTo(
          clamped,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scrollCtrl.jumpTo(clamped);
      }
    });
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final buckets = widget.summary.trendBuckets;
    var maxCents = 0;
    for (final b in buckets) {
      if (b.amountCents > maxCents) maxCents = b.amountCents;
    }

    final selectedBucket = widget.selectedIndex == null
        ? null
        : buckets.where((b) => b.index == widget.selectedIndex).firstOrNull;

    final chartTitle = widget.summary.period == AnalyticsPeriod.month
        ? '每日趋势'
        : '月度趋势';

    return FrostedSurfaceCard(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                chartTitle,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const Spacer(),
              if (selectedBucket != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: tokens.accent.withValues(alpha: 0.24),
                      width: 0.8,
                    ),
                  ),
                  child: TabularText(
                    '${selectedBucket.fullLabel}  ${MoneyFormatter.formatCents(selectedBucket.amountCents, withSymbol: true)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.accent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 156,
            child: widget.summary.period == AnalyticsPeriod.year
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final b in buckets)
                        Expanded(
                          child: _TrendBarColumn(
                            bucket: b,
                            maxCents: maxCents,
                            selected: b.index == widget.selectedIndex,
                            onTap: () => widget.onSelectBucket(b.index),
                          ),
                        ),
                    ],
                  )
                : SingleChildScrollView(
                    controller: _scrollCtrl,
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final b in buckets)
                            SizedBox(
                              width: _daySlotWidth,
                              child: _TrendBarColumn(
                                bucket: b,
                                maxCents: maxCents,
                                selected: b.index == widget.selectedIndex,
                                onTap: () => widget.onSelectBucket(b.index),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TrendBarColumn extends StatelessWidget {
  const _TrendBarColumn({
    required this.bucket,
    required this.maxCents,
    required this.selected,
    required this.onTap,
  });

  final TrendBucket bucket;
  final int maxCents;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    const maxBarHeight = 96.0;
    final double barHeight = maxCents > 0 && bucket.amountCents > 0
        ? (bucket.amountCents / maxCents * maxBarHeight).clamp(
            8.0,
            maxBarHeight,
          )
        : 4.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // 选中柱体正上方居中浮标
          SizedBox(
            height: 28,
            child: selected
                ? Align(
                    alignment: Alignment.bottomCenter,
                    child: OverflowBox(
                      maxWidth: 110,
                      minWidth: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: tokens.orbGradientColors,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: tokens.accent.withValues(alpha: 0.28),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: TabularText(
                          MoneyFormatter.formatCents(
                            bucket.amountCents,
                            withSymbol: true,
                          ),
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: tokens.orbIconColor,
                          ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 5),
          // 柱体
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 14,
            height: barHeight,
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: tokens.orbGradientColors,
                    )
                  : null,
              color: selected
                  ? null
                  : (bucket.amountCents > 0
                        ? tokens.accent.withValues(
                            alpha: tokens.isDark ? 0.34 : 0.26,
                          )
                        : tokens.divider),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(6),
                bottom: Radius.circular(3),
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: tokens.accent.withValues(alpha: 0.32),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
          ),
          const SizedBox(height: 6),
          // X 轴标签
          TabularText(
            bucket.label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? tokens.accent : tokens.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 分类语义色环形图 + 降序排行榜（对齐 Stitch 第 03 屏，支持点击扇区高亮交互）。
class _CategoryDonutAndLeaderboardCard extends StatefulWidget {
  const _CategoryDonutAndLeaderboardCard({
    required this.summary,
    required this.onTapCategory,
  });

  final AnalyticsSummary summary;
  final ValueChanged<CategoryAnalyticsItem> onTapCategory;

  @override
  State<_CategoryDonutAndLeaderboardCard> createState() =>
      _CategoryDonutAndLeaderboardCardState();
}

class _CategoryDonutAndLeaderboardCardState
    extends State<_CategoryDonutAndLeaderboardCard> {
  static const double _donutSize = 188.0;
  static const double _strokeWidth = 22.0;

  int? _selectedSliceIndex;

  @override
  void didUpdateWidget(covariant _CategoryDonutAndLeaderboardCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.summary.period != widget.summary.period ||
        oldWidget.summary.year != widget.summary.year ||
        oldWidget.summary.month != widget.summary.month ||
        oldWidget.summary.type != widget.summary.type ||
        oldWidget.summary.categoryRanks.length !=
            widget.summary.categoryRanks.length) {
      _selectedSliceIndex = null;
    }
  }

  void _handleDonutTap(TapUpDetails details) {
    final ranks = widget.summary.categoryRanks;
    if (ranks.isEmpty) return;

    const center = Offset(_donutSize / 2, _donutSize / 2);
    final delta = details.localPosition - center;
    final dist = delta.distance;
    const outerRadius = _donutSize / 2;
    const innerRadius = outerRadius - _strokeWidth - 10;

    // 点击圆环中心空白区：重置为总计视图
    if (dist < innerRadius) {
      if (_selectedSliceIndex != null) {
        setState(() => _selectedSliceIndex = null);
      }
      return;
    }
    if (dist > outerRadius + 8) return;

    // 从 12 点钟方向（-π/2）顺时针换算至 [0, 2π)
    var angle = math.atan2(delta.dy, delta.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;
    final ratioPoint = angle / (math.pi * 2);

    var acc = 0.0;
    for (var i = 0; i < ranks.length; i++) {
      final r = ranks[i].ratio;
      if (r <= 0) continue;
      if (ratioPoint >= acc && ratioPoint <= acc + r + 0.0001) {
        setState(() {
          _selectedSliceIndex = _selectedSliceIndex == i ? null : i;
        });
        return;
      }
      acc += r;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final summary = widget.summary;
    final ranks = summary.categoryRanks;
    final selectedIndex =
        (_selectedSliceIndex != null && _selectedSliceIndex! < ranks.length)
        ? _selectedSliceIndex
        : null;
    final selectedItem = selectedIndex != null ? ranks[selectedIndex] : null;
    final selectedColor = selectedItem != null
        ? tokens.colorForCategory(selectedItem.colorKey).foreground
        : tokens.textPrimary;

    final slices = [
      for (final item in ranks)
        _DonutSlice(
          ratio: item.ratio,
          color: tokens.colorForCategory(item.colorKey).foreground,
        ),
    ];

    return FrostedSurfaceCard(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${summary.type.label}分类排行',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const Spacer(),
              TabularText(
                '${ranks.length} 个分类',
                style: TextStyle(fontSize: 12, color: tokens.textTertiary),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 可交互语义色分类环形图（点击扇区高亮该分类并在圆心显示名称/占比/金额，点击圆心恢复总额）
          Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: _handleDonutTap,
              child: SizedBox(
                width: _donutSize,
                height: _donutSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(_donutSize, _donutSize),
                      painter: _CategoryDonutPainter(
                        slices: slices,
                        selectedIndex: selectedIndex,
                        trackColor: tokens.divider,
                        strokeWidth: _strokeWidth,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        child: selectedItem == null
                            ? Column(
                                key: const ValueKey('donut_total'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    summary.type == TransactionType.income
                                        ? '总收入'
                                        : '总支出',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: tokens.textTertiary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: TabularText(
                                      MoneyFormatter.formatCents(
                                        summary.totalCents,
                                        withSymbol: true,
                                      ),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                key: ValueKey(
                                  'donut_${selectedItem.categoryId ?? selectedItem.categoryName}',
                                ),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    selectedItem.categoryName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: TabularText(
                                      MoneyFormatter.formatCents(
                                        selectedItem.amountCents,
                                        withSymbol: true,
                                      ),
                                      style: TextStyle(
                                        fontSize: 17.5,
                                        fontWeight: FontWeight.w700,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selectedColor.withValues(
                                        alpha: tokens.isDark ? 0.22 : 0.14,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: TabularText(
                                      '${(selectedItem.ratio * 100).toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: selectedColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // 降序排行榜（可点击下钻查看该分类明细，环形图选中时联动高亮对应行）
          for (var i = 0; i < ranks.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _CategoryRankRow(
              item: ranks[i],
              highlighted: selectedIndex == i,
              onTap: () => widget.onTapCategory(ranks[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryRankRow extends StatelessWidget {
  const _CategoryRankRow({
    required this.item,
    required this.onTap,
    this.highlighted = false,
  });

  final CategoryAnalyticsItem item;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final pair = tokens.colorForCategory(item.colorKey);
    final pctText = '${(item.ratio * 100).toStringAsFixed(1)}%';

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        decoration: BoxDecoration(
          color: highlighted
              ? pair.foreground.withValues(alpha: tokens.isDark ? 0.16 : 0.09)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted
                ? pair.foreground.withValues(alpha: 0.35)
                : Colors.transparent,
            width: 0.9,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                CategoryIconWidget(
                  iconKey: item.iconKey,
                  colorKey: item.colorKey,
                  size: 32,
                  iconSize: 16,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.categoryName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      if (item.isArchived) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.divider,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            '已停用',
                            style: TextStyle(
                              fontSize: 10,
                              color: tokens.textTertiary,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      TabularText(
                        pctText,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                TabularText(
                  MoneyFormatter.formatCents(
                    item.amountCents,
                    withSymbol: true,
                  ),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  FLucideIcons.chevronRight,
                  size: 14,
                  color: tokens.textTertiary,
                ),
              ],
            ),
            const SizedBox(height: 7),
            Container(
              height: 6,
              decoration: BoxDecoration(
                color: tokens.isDark
                    ? const Color(0x26FFFFFF)
                    : const Color(0x99FFFFFF),
                borderRadius: BorderRadius.circular(999),
              ),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: item.ratio.clamp(0.02, 1.0),
                heightFactor: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: pair.foreground,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutSlice {
  const _DonutSlice({required this.ratio, required this.color});

  final double ratio;
  final Color color;
}

class _CategoryDonutPainter extends CustomPainter {
  const _CategoryDonutPainter({
    required this.slices,
    required this.selectedIndex,
    required this.trackColor,
    required this.strokeWidth,
  });

  final List<_DonutSlice> slices;
  final int? selectedIndex;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // 预留 6px 外扩空间用于选中扇区高亮放大，避免裁切
    final baseRadius =
        (math.min(size.width, size.height) - strokeWidth - 10) / 2;
    final rect = Rect.fromCircle(center: center, radius: baseRadius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    if (slices.isEmpty) return;

    const fullCircle = math.pi * 2;
    final gapAngle = slices.length > 1 ? 0.045 : 0.0;
    var startAngle = -math.pi / 2;

    for (var i = 0; i < slices.length; i++) {
      final slice = slices[i];
      if (slice.ratio <= 0) continue;
      final rawSweep = slice.ratio * fullCircle;
      final sweep = math.max(0.02, rawSweep - gapAngle);
      final isSelected = selectedIndex == i;
      final hasSelection = selectedIndex != null;
      final effectiveStroke = isSelected ? strokeWidth + 5.0 : strokeWidth;
      final drawRect = isSelected
          ? Rect.fromCircle(center: center, radius: baseRadius + 2.5)
          : rect;

      if (isSelected) {
        final glowPaint = Paint()
          ..color = slice.color.withValues(alpha: 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = effectiveStroke + 6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
        canvas.drawArc(drawRect, startAngle, sweep, false, glowPaint);
      }

      final paint = Paint()
        ..color = hasSelection && !isSelected
            ? slice.color.withValues(alpha: 0.45)
            : slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = effectiveStroke
        ..strokeCap = slices.length > 1 ? StrokeCap.butt : StrokeCap.round;
      canvas.drawArc(drawRect, startAngle, sweep, false, paint);
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryDonutPainter oldDelegate) =>
      oldDelegate.slices != slices ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.trackColor != trackColor;
}
