/// 新建账本三选一初始化模式（对齐 ADR-003）。
enum BookInitMode {
  /// 按内置场景模板（日常 / 家庭 / 旅行 / 宠物）预置分类与支付方式。
  sceneTemplate('场景模板'),

  /// 从已有账本克隆未归档的分类与支付方式（分配全新 UUIDv7）。
  copyExisting('复制已有账本'),

  /// 仅创建账本本身，不预置默认分类与支付方式。
  blank('空白账本');

  const BookInitMode(this.label);
  final String label;
}

/// 某账本在指定月份的生效预算解析结果。
///
/// 规则：`YYYY-MM` 当月覆盖预算优先于 `DEFAULT` 默认每月预算。
class EffectiveBudget {
  const EffectiveBudget({
    required this.monthKey,
    required this.amountCents,
    required this.isMonthOverride,
    this.defaultAmountCents,
    this.overrideAmountCents,
  });

  /// 目标月份键（`YYYY-MM`）。
  final String monthKey;

  /// 当前生效的预算金额（整数分）。
  final int amountCents;

  /// 是否由当月覆盖预算生效（`false` 表示沿用默认每月预算）。
  final bool isMonthOverride;

  /// 默认每月预算额度（若存在）。
  final int? defaultAmountCents;

  /// 当前月份覆盖预算额度（若存在）。
  final int? overrideAmountCents;
}
