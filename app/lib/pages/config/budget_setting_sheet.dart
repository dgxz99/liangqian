import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/budget_repository.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../utils/input_limits.dart';
import '../../widgets/frosted_widgets.dart';

/// 弹出单层真毛玻璃月度预算设置抽屉（每月默认 / 仅限本月 + 金额输入 + 清除）。
Future<void> showBudgetSettingSheet({
  required BuildContext context,
  required String bookId,
  required String monthKey,
}) {
  return showFrostedBottomSheet<void>(
    context: context,
    builder: (_) => _BudgetSettingSheetBody(bookId: bookId, monthKey: monthKey),
  );
}

class _BudgetSettingSheetBody extends ConsumerStatefulWidget {
  const _BudgetSettingSheetBody({required this.bookId, required this.monthKey});

  final String bookId;
  final String monthKey;

  @override
  ConsumerState<_BudgetSettingSheetBody> createState() =>
      _BudgetSettingSheetBodyState();
}

class _BudgetSettingSheetBodyState
    extends ConsumerState<_BudgetSettingSheetBody> {
  final _amountCtrl = TextEditingController();
  bool _applyDefault = true;
  bool _initialized = false;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final budget = ref
        .watch(
          effectiveBudgetProvider((
            bookId: widget.bookId,
            monthKey: widget.monthKey,
          )),
        )
        .valueOrNull;

    if (!_initialized && budget != null) {
      _initialized = true;
      _applyDefault = !budget.isMonthOverride;
      _amountCtrl.text = MoneyFormatter.formatCents(
        budget.amountCents,
        withSymbol: false,
      ).replaceAll(',', '');
    }

    final monthTitle = DateTimeBoundary.formatMonthKeyCn(widget.monthKey);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                '月度预算',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              TabularText(
                monthTitle,
                style: TextStyle(fontSize: 13, color: tokens.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FrostedSegmentedTabs<bool>(
            items: const [true, false],
            selected: _applyDefault,
            labelBuilder: (isDefault) => isDefault ? '每月默认' : '仅限本月',
            onSelected: (val) => setState(() => _applyDefault = val),
          ),
          const SizedBox(height: 14),
          FTextField(
            control: .managed(controller: _amountCtrl),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [InputLimits.decimalAmountFormatter()],
            hint: '输入预算金额（元）',
            error: _errorText == null ? null : Text(_errorText!),
          ),
          const SizedBox(height: 18),
          FButton(
            onPress: _submitting
                ? null
                : () async {
                    final cents = MoneyFormatter.parseYuanToCents(
                      _amountCtrl.text,
                    );
                    if (cents == null || cents <= 0) {
                      setState(() => _errorText = '请输入大于 0 且不超过 9.99 亿的金额');
                      return;
                    }
                    if (cents > InputLimits.maxAmountCents) {
                      setState(() => _errorText = '预算金额不能超过 ¥999,999,999.99');
                      return;
                    }
                    setState(() => _submitting = true);
                    try {
                      final scopeKey = _applyDefault
                          ? BudgetRepository.defaultScopeKey
                          : widget.monthKey;
                      await ref
                          .read(budgetRepositoryProvider)
                          .upsertBudget(
                            accountBookId: widget.bookId,
                            scopeKey: scopeKey,
                            amountCents: cents,
                          );
                      if (context.mounted) {
                        showGlassToast(context, message: '预算已更新');
                        Navigator.of(context).pop();
                      }
                    } finally {
                      if (mounted) setState(() => _submitting = false);
                    }
                  },
            child: const Text('保存预算'),
          ),
          if (budget != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (budget.overrideAmountCents != null)
                  Expanded(
                    child: FButton(
                      variant: .ghost,
                      size: .sm,
                      onPress: () async {
                        await ref
                            .read(budgetRepositoryProvider)
                            .clearBudget(
                              accountBookId: widget.bookId,
                              scopeKey: widget.monthKey,
                            );
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      child: const Text('清除本月覆盖'),
                    ),
                  ),
                if (budget.defaultAmountCents != null)
                  Expanded(
                    child: FButton(
                      variant: .ghost,
                      size: .sm,
                      onPress: () async {
                        await ref
                            .read(budgetRepositoryProvider)
                            .clearBudget(
                              accountBookId: widget.bookId,
                              scopeKey: BudgetRepository.defaultScopeKey,
                            );
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      child: const Text('清除默认预算'),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
