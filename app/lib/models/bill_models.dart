import '../data/database/app_database.dart';
import 'enums.dart';

/// 明细列表与搜索结果使用的单笔账单视图模型（联表携带分类、支付方式与图片张数）。
class BillListItem {
  const BillListItem({
    required this.bill,
    this.category,
    this.paymentMethod,
    this.attachmentCount = 0,
  });

  final BillRow bill;
  final CategoryRow? category;
  final PaymentMethodRow? paymentMethod;
  final int attachmentCount;

  TransactionType get type => TransactionType.fromDb(bill.transactionType);

  /// 本地时区发生时刻。
  DateTime get occurredLocal =>
      DateTime.fromMillisecondsSinceEpoch(bill.occurredAt, isUtc: true)
          .toLocal();

  /// 主标题：若含商户则为 `分类 · 商户`，否则为 `分类名`。
  String get displayTitle {
    final catName = category?.name ?? '未分类';
    final merchant = bill.merchant?.trim() ?? '';
    return merchant.isEmpty ? catName : '$catName · $merchant';
  }
}

/// 明细首页按本地自然日分组的账单集合与当日收支小计。
class BillDayGroup {
  const BillDayGroup({
    required this.dateKey,
    required this.localDate,
    required this.totalExpenseCents,
    required this.totalIncomeCents,
    required this.items,
  });

  /// 本地日期键 `YYYY-MM-DD`。
  final String dateKey;
  final DateTime localDate;
  final int totalExpenseCents;
  final int totalIncomeCents;
  final List<BillListItem> items;
}

/// 单个账本指定月份的实时汇总与按日分组流水快照。
class MonthlyLedgerSummary {
  const MonthlyLedgerSummary({
    required this.monthKey,
    required this.totalExpenseCents,
    required this.totalIncomeCents,
    required this.billCount,
    required this.dayGroups,
  });

  final String monthKey;
  final int totalExpenseCents;
  final int totalIncomeCents;
  final int billCount;
  final List<BillDayGroup> dayGroups;

  /// 月结余 = 总收入 - 总支出（整数分，可为负）。
  int get netBalanceCents => totalIncomeCents - totalExpenseCents;
}

/// 单张账单图片附件关联与媒体元数据。
class BillAttachmentItem {
  const BillAttachmentItem({
    required this.attachment,
    required this.asset,
  });

  final BillAttachmentRow attachment;
  final MediaAssetRow asset;
}

/// 账单半屏详情抽屉完整数据（含联表主体与排序后的图片画廊）。
class BillDetailData {
  const BillDetailData({
    required this.item,
    required this.attachments,
  });

  final BillListItem item;
  final List<BillAttachmentItem> attachments;
}

/// 账本管理页卡片展示的当月支出与笔数轻量快照。
class BookMonthStat {
  const BookMonthStat({
    required this.expenseCents,
    required this.billCount,
  });

  final int expenseCents;
  final int billCount;
}
