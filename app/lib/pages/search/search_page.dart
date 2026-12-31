import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../models/analytics_models.dart';
import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../utils/input_limits.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import '../entry/quick_entry_page.dart';
import '../ledger/bill_detail_sheet.dart';

/// 本地多条件实时搜索页（任务 6.3）：
/// 离线全账本实时匹配备注、商户、分类名与支付方式名，支持收支与支付方式筛选胶囊，
/// 顶部实时汇总命中笔数、总支出与总收入，点击任意结果打开半屏详情抽屉。
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _keywordCtrl = TextEditingController();
  SearchFilter _filter = const SearchFilter();
  Timer? _debounceTimer;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _keywordCtrl.dispose();
    super.dispose();
  }

  void _onKeywordChanged(String val) {
    _debounceTimer?.cancel();
    // 清空关键词立即生效；输入时 220ms 防抖避免每个按键频繁重建查询流
    if (val.isEmpty) {
      setState(() => _filter = _filter.copyWith(keyword: ''));
      return;
    }
    setState(() {});
    _debounceTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() => _filter = _filter.copyWith(keyword: val));
    });
  }

  void _openEdit(BillDetailData detail) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => QuickEntryPage(editingBill: detail),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final activeBook = ref.watch(activeBookProvider);
    final bookId = activeBook?.id ?? '';

    final paymentMethods = bookId.isEmpty
        ? const <PaymentMethodRow>[]
        : (ref
                  .watch(
                    bookPaymentMethodsProvider((
                      bookId: bookId,
                      includeArchived: true,
                    )),
                  )
                  .valueOrNull ??
              const <PaymentMethodRow>[]);

    final searchAsync = bookId.isEmpty
        ? const AsyncValue<SearchResultSummary>.data(
            SearchResultSummary(
              items: [],
              totalExpenseCents: 0,
              totalIncomeCents: 0,
            ),
          )
        : ref.watch(billSearchProvider((bookId: bookId, filter: _filter)));

    final result =
        searchAsync.valueOrNull ??
        const SearchResultSummary(
          items: [],
          totalExpenseCents: 0,
          totalIncomeCents: 0,
        );

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              // 1. 顶部搜索输入框
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Row(
                  children: [
                    GlassCircleActionButton(
                      tooltip: '返回',
                      icon: FLucideIcons.chevronLeft,
                      iconSize: 19,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FrostedSurfaceCard(
                        borderRadius: 999,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              FLucideIcons.search,
                              size: 16,
                              color: tokens.textTertiary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _keywordCtrl,
                                inputFormatters:
                                    InputLimits.singleLineFormatters(
                                      InputLimits.searchKeywordUiMax,
                                    ),
                                onChanged: _onKeywordChanged,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  color: tokens.textPrimary,
                                ),
                                decoration: InputDecoration(
                                  hintText: '搜索备注、商户、分类或支付方式',
                                  hintStyle: TextStyle(
                                    fontSize: 13.5,
                                    color: tokens.textTertiary,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                            if (_keywordCtrl.text.isNotEmpty)
                              GestureDetector(
                                onTap: () {
                                  _debounceTimer?.cancel();
                                  _keywordCtrl.clear();
                                  setState(
                                    () =>
                                        _filter = _filter.copyWith(keyword: ''),
                                  );
                                },
                                child: Icon(
                                  FLucideIcons.x,
                                  size: 16,
                                  color: tokens.textTertiary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 2. 收支方向 + 支付方式筛选胶囊行
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    FrostedChoicePill(
                      label: '全部',
                      selected: _filter.type == null,
                      onTap: () => setState(
                        () => _filter = _filter.copyWith(clearType: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FrostedChoicePill(
                      label: '支出',
                      selected: _filter.type == TransactionType.expense,
                      onTap: () => setState(
                        () => _filter = _filter.copyWith(
                          type: TransactionType.expense,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FrostedChoicePill(
                      label: '收入',
                      selected: _filter.type == TransactionType.income,
                      onTap: () => setState(
                        () => _filter = _filter.copyWith(
                          type: TransactionType.income,
                        ),
                      ),
                    ),
                    if (paymentMethods.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Center(
                          child: Container(
                            width: 1,
                            height: 16,
                            color: tokens.divider,
                          ),
                        ),
                      ),
                      for (final pm in paymentMethods) ...[
                        FrostedChoicePill(
                          label: pm.name,
                          selected: _filter.paymentMethodId == pm.id,
                          leading: PaymentIconWidget(
                            iconKey: pm.iconKey,
                            size: 14,
                            filledBadge: false,
                          ),
                          onTap: () {
                            setState(() {
                              if (_filter.paymentMethodId == pm.id) {
                                _filter = _filter.copyWith(
                                  clearPaymentMethod: true,
                                );
                              } else {
                                _filter = _filter.copyWith(
                                  paymentMethodId: pm.id,
                                );
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. 顶部命中笔数与收支总额实时汇总卡
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FrostedSurfaceCard(
                  borderRadius: 18,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      TabularText(
                        '命中 ${result.hitCount} 笔',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      TabularText(
                        '支 ${MoneyFormatter.formatCents(result.totalExpenseCents, withSymbol: true)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      TabularText(
                        '收 ${MoneyFormatter.formatCents(result.totalIncomeCents, withSymbol: true)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: tokens.incomeColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 4. 搜索结果列表（严格零 BackdropFilter）
              Expanded(
                child: searchAsync.isLoading && searchAsync.valueOrNull == null
                    ? const Center(child: CircularProgressIndicator())
                    : result.items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                FLucideIcons.search,
                                size: 34,
                                color: tokens.textTertiary,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '没有匹配的账单记录',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                        itemCount: result.items.length,
                        itemBuilder: (ctx, index) {
                          final item = result.items[index];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _SearchResultCard(
                              item: item,
                              onTap: () => showBillDetailSheet(
                                context: context,
                                billId: item.bill.id,
                                onEditBill: _openEdit,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchResultCard extends StatelessWidget {
  const _SearchResultCard({required this.item, required this.onTap});

  final BillListItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final bill = item.bill;
    final isIncome = item.type == TransactionType.income;
    final local = item.occurredLocal;
    final timeStr =
        '${local.year}/${local.month.toString().padLeft(2, '0')}/${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final pmName = item.paymentMethod?.name ?? '';
    final remark = bill.remark?.trim() ?? '';

    return FrostedSurfaceCard(
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          CategoryIconWidget(
            iconKey: item.category?.iconKey,
            colorKey: item.category?.colorKey,
            size: 40,
            iconSize: 20,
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
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: isIncome ? tokens.incomeColor : tokens.expenseColor,
                ),
              ),
              const SizedBox(height: 2),
              TabularText(
                timeStr,
                style: TextStyle(fontSize: 11, color: tokens.textTertiary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
