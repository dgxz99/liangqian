import 'bill_models.dart';
import 'enums.dart';

/// 本地统计周期维度：按月（每日柱体）/ 按年（1~12 月柱体）。
enum AnalyticsPeriod {
  month('按月'),
  year('按年');

  const AnalyticsPeriod(this.label);
  final String label;
}

/// 趋势柱状图单个分桶数据（按月时为某日，按年时为某月）。
class TrendBucket {
  const TrendBucket({
    required this.index,
    required this.label,
    required this.fullLabel,
    required this.amountCents,
    required this.billCount,
  });

  /// 1..daysInMonth（按月）或 1..12（按年）。
  final int index;

  /// X 轴短标签（如 `1`、`15` 或 `1月`、`12月`）。
  final String label;

  /// 柱顶浮标完整日期标签（如 `12月28日` 或 `2026年12月`）。
  final String fullLabel;
  final int amountCents;
  final int billCount;
}

/// 分类统计环形图与排行榜单项（保留已停用分类在历史统计中的完整展示）。
class CategoryAnalyticsItem {
  const CategoryAnalyticsItem({
    required this.categoryId,
    required this.categoryName,
    required this.iconKey,
    required this.colorKey,
    required this.isArchived,
    required this.amountCents,
    required this.billCount,
    required this.ratio,
  });

  final String? categoryId;
  final String categoryName;
  final String? iconKey;
  final String? colorKey;
  final bool isArchived;
  final int amountCents;
  final int billCount;

  /// 占当期总额比例 `0.0 ~ 1.0`。
  final double ratio;
}

/// 本地实时统计完整快照（KPI 三格 + 趋势分桶 + 降序分类排行）。
class AnalyticsSummary {
  const AnalyticsSummary({
    required this.period,
    required this.year,
    required this.month,
    required this.type,
    required this.totalCents,
    required this.averageCents,
    required this.billCount,
    required this.trendBuckets,
    required this.categoryRanks,
  });

  final AnalyticsPeriod period;
  final int year;
  final int month;
  final TransactionType type;
  final int totalCents;

  /// 按月时为日均整数分（按该月总天数均值）；按年时为月均整数分（按 12 个月均值）。
  final int averageCents;
  final int billCount;
  final List<TrendBucket> trendBuckets;
  final List<CategoryAnalyticsItem> categoryRanks;

  /// 默认高亮展示的柱体索引（优先取当期最高金额分桶，全部为 0 时取最后一项或 `null`）。
  int? get peakBucketIndex {
    TrendBucket? best;
    for (final bucket in trendBuckets) {
      if (bucket.amountCents <= 0) continue;
      if (best == null || bucket.amountCents > best.amountCents) {
        best = bucket;
      }
    }
    return best?.index;
  }
}

/// 本地多条件实时搜索过滤条件。
class SearchFilter {
  const SearchFilter({
    this.keyword = '',
    this.type,
    this.paymentMethodId,
  });

  final String keyword;

  /// 为 `null` 时表示不限收支方向（全部）。
  final TransactionType? type;

  /// 为 `null` 时表示不限支付方式（全部）。
  final String? paymentMethodId;

  SearchFilter copyWith({
    String? keyword,
    TransactionType? type,
    bool clearType = false,
    String? paymentMethodId,
    bool clearPaymentMethod = false,
  }) => SearchFilter(
    keyword: keyword ?? this.keyword,
    type: clearType ? null : (type ?? this.type),
    paymentMethodId: clearPaymentMethod
        ? null
        : (paymentMethodId ?? this.paymentMethodId),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SearchFilter &&
          keyword == other.keyword &&
          type == other.type &&
          paymentMethodId == other.paymentMethodId;

  @override
  int get hashCode => Object.hash(keyword, type, paymentMethodId);
}

/// 本地搜索实时结果与顶部收支汇总。
class SearchResultSummary {
  const SearchResultSummary({
    required this.items,
    required this.totalExpenseCents,
    required this.totalIncomeCents,
  });

  final List<BillListItem> items;
  final int totalExpenseCents;
  final int totalIncomeCents;

  int get hitCount => items.length;
}
