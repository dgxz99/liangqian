import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/analytics_models.dart';
import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import '../ledger/bill_detail_sheet.dart';

/// 统计排行榜分类下钻明细页（任务 6.2）：
/// 展示当前账本、周期与收支方向下属于目标分类的全部账单，支持点击进半屏详情编辑或删除并自动联动统计刷新。
class CategoryDrilldownPage extends ConsumerWidget {
  const CategoryDrilldownPage({
    super.key,
    required this.bookId,
    required this.period,
    required this.year,
    required this.month,
    required this.type,
    required this.categoryId,
    required this.categoryName,
    required this.iconKey,
    required this.colorKey,
    required this.onEditBill,
  });

  final String bookId;
  final AnalyticsPeriod period;
  final int year;
  final int month;
  final TransactionType type;
  final String? categoryId;
  final String categoryName;
  final String? iconKey;
  final String? colorKey;
  final ValueChanged<BillDetailData> onEditBill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final periodLabel = period == AnalyticsPeriod.month
        ? '$year年$month月'
        : '$year年全年';

    final billsAsync = ref.watch(
      categoryDrilldownProvider((
        bookId: bookId,
        period: period,
        year: year,
        month: month,
        type: type,
        categoryId: categoryId,
      )),
    );

    final items = billsAsync.valueOrNull ?? const <BillListItem>[];
    var totalCents = 0;
    for (final item in items) {
      totalCents += item.bill.amountCents;
    }

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GlassPageHeader(title: categoryName),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
                  children: [
                    // 顶部汇总玻璃卡
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          CategoryIconWidget(
                            iconKey: iconKey,
                            colorKey: colorKey,
                            size: 44,
                            iconSize: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$periodLabel · ${type.label}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                TabularText(
                                  '共 ${items.length} 笔',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TabularText(
                            MoneyFormatter.formatCents(
                              totalCents,
                              withSymbol: true,
                            ),
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: type == TransactionType.income
                                  ? tokens.incomeColor
                                  : tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    if (billsAsync.isLoading && billsAsync.valueOrNull == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (items.isEmpty)
                      FrostedSurfaceCard(
                        borderRadius: 22,
                        padding: const EdgeInsets.symmetric(
                          vertical: 40,
                          horizontal: 16,
                        ),
                        child: Center(
                          child: Text(
                            '该分类下暂无记录',
                            style: TextStyle(
                              fontSize: 14,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                      )
                    else
                      FrostedSurfaceCard(
                        borderRadius: 22,
                        child: Column(
                          children: [
                            for (var i = 0; i < items.length; i++) ...[
                              _DrilldownBillRow(
                                item: items[i],
                                onTap: () => showBillDetailSheet(
                                  context: context,
                                  billId: items[i].bill.id,
                                  onEditBill: onEditBill,
                                ),
                              ),
                              if (i < items.length - 1)
                                Divider(
                                  height: 1,
                                  thickness: 0.6,
                                  indent: 64,
                                  endIndent: 16,
                                  color: tokens.divider,
                                ),
                            ],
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
}

class _DrilldownBillRow extends StatelessWidget {
  const _DrilldownBillRow({required this.item, required this.onTap});

  final BillListItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final bill = item.bill;
    final isIncome = item.type == TransactionType.income;
    final local = item.occurredLocal;
    final dateLabel =
        '${local.month}/${local.day} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final pmName = item.paymentMethod?.name ?? '';
    final remark = bill.remark?.trim() ?? '';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CategoryIconWidget(
              iconKey: item.category?.iconKey,
              colorKey: item.category?.colorKey,
              size: 38,
              iconSize: 19,
            ),
            const SizedBox(width: 12),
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
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      if (item.attachmentCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accentSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: TabularText(
                            '图${item.attachmentCount}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: tokens.accent,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (pmName.isNotEmpty) pmName,
                      if (remark.isNotEmpty) remark,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TabularText(
                  '${isIncome ? '+' : '-'}${MoneyFormatter.formatCents(bill.amountCents, withSymbol: true)}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isIncome ? tokens.incomeColor : tokens.expenseColor,
                  ),
                ),
                const SizedBox(height: 2),
                TabularText(
                  dateLabel,
                  style: TextStyle(fontSize: 11, color: tokens.textTertiary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
