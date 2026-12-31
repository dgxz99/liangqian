import 'package:drift/drift.dart';

import '../../models/analytics_models.dart';
import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../utils/format_utils.dart';
import '../database/app_database.dart';

/// 100% 客户端本地 SQLite 实时统计聚合与多条件全文检索仓储（任务 6.1）。
///
/// 全部聚合基于 Drift 响应式流实时计算，账单新增/编辑/删除或分类/支付方式调整后毫秒级自动刷新；
/// 历史统计保留已停用（`is_archived = 1`）分类，确保历史报表完整准确。
class AnalyticsSearchRepository {
  const AnalyticsSearchRepository({required this.db});

  final AppDatabase db;

  /// 响应式监听指定账本、周期（按月/按年）与收支方向的实时统计聚合。
  Stream<AnalyticsSummary> watchAnalytics({
    required String accountBookId,
    required AnalyticsPeriod period,
    required int year,
    required int month,
    required TransactionType type,
  }) {
    final range = period == AnalyticsPeriod.month
        ? DateTimeBoundary.monthRangeUtcMs(year, month)
        : DateTimeBoundary.yearRangeUtcMs(year);

    // 通过 Drift watchTrigger 监听 bills 与 categories 表变更，保证分类改名/换色也实时刷新
    final trigger = db.customSelect(
      '''
      SELECT
        b.amount_cents,
        b.occurred_at,
        b.category_id,
        c.name AS cat_name,
        c.icon_key AS cat_icon_key,
        c.color_key AS cat_color_key,
        c.is_archived AS cat_is_archived
      FROM bills b
      LEFT JOIN categories c ON c.id = b.category_id
      WHERE b.account_book_id = ?
        AND b.deleted_at IS NULL
        AND b.transaction_type = ?
        AND b.occurred_at >= ?
        AND b.occurred_at < ?
      ''',
      variables: [
        Variable.withString(accountBookId),
        Variable.withString(type.dbValue),
        Variable.withInt(range.startUtcMs),
        Variable.withInt(range.endUtcMs),
      ],
      readsFrom: {db.bills, db.categories},
    );

    return trigger.watch().map((rows) {
      final bucketCount = period == AnalyticsPeriod.month
          ? DateTimeBoundary.daysInMonth(year, month)
          : 12;
      final bucketTotals = List<int>.filled(bucketCount + 1, 0);
      final bucketCounts = List<int>.filled(bucketCount + 1, 0);

      final catAgg = <String, _CatBucket>{};
      var totalCents = 0;

      for (final row in rows) {
        final amountCents = row.read<int>('amount_cents');
        final occurredAtUtcMs = row.read<int>('occurred_at');
        final categoryId = row.readNullable<String>('category_id');
        final catName = row.readNullable<String>('cat_name');
        final catIconKey = row.readNullable<String>('cat_icon_key');
        final catColorKey = row.readNullable<String>('cat_color_key');
        final catArchived = row.readNullable<bool>('cat_is_archived') ?? false;

        totalCents += amountCents;

        // 按设备本地时区落入自然日或自然月分桶
        final local = DateTime.fromMillisecondsSinceEpoch(
          occurredAtUtcMs,
          isUtc: true,
        ).toLocal();
        final bucketIdx = period == AnalyticsPeriod.month
            ? local.day.clamp(1, bucketCount)
            : local.month.clamp(1, 12);
        bucketTotals[bucketIdx] += amountCents;
        bucketCounts[bucketIdx] += 1;

        final catKey = categoryId ?? '__uncategorized__';
        final existing = catAgg[catKey];
        if (existing == null) {
          catAgg[catKey] = _CatBucket(
            categoryId: categoryId,
            name: (catName == null || catName.isEmpty) ? '未分类' : catName,
            iconKey: catIconKey,
            colorKey: catColorKey,
            isArchived: catArchived,
            amountCents: amountCents,
            billCount: 1,
          );
        } else {
          existing.amountCents += amountCents;
          existing.billCount += 1;
        }
      }

      final trendBuckets = <TrendBucket>[
        for (var i = 1; i <= bucketCount; i++)
          TrendBucket(
            index: i,
            label: period == AnalyticsPeriod.month ? '$i' : '$i月',
            fullLabel: period == AnalyticsPeriod.month
                ? '$month月$i日'
                : '$year年$i月',
            amountCents: bucketTotals[i],
            billCount: bucketCounts[i],
          ),
      ];

      final sortedCats = catAgg.values.toList()
        ..sort((a, b) {
          final cmp = b.amountCents.compareTo(a.amountCents);
          if (cmp != 0) return cmp;
          return b.billCount.compareTo(a.billCount);
        });

      final categoryRanks = sortedCats
          .map(
            (c) => CategoryAnalyticsItem(
              categoryId: c.categoryId,
              categoryName: c.name,
              iconKey: c.iconKey,
              colorKey: c.colorKey,
              isArchived: c.isArchived,
              amountCents: c.amountCents,
              billCount: c.billCount,
              ratio: totalCents > 0 ? c.amountCents / totalCents : 0.0,
            ),
          )
          .toList();

      final averageCents = bucketCount > 0
          ? (totalCents / bucketCount).round()
          : 0;

      return AnalyticsSummary(
        period: period,
        year: year,
        month: month,
        type: type,
        totalCents: totalCents,
        averageCents: averageCents,
        billCount: rows.length,
        trendBuckets: trendBuckets,
        categoryRanks: categoryRanks,
      );
    });
  }

  /// 响应式监听统计排行榜点击某个分类后的下钻明细列表（按发生时间降序）。
  Stream<List<BillListItem>> watchCategoryDrilldown({
    required String accountBookId,
    required AnalyticsPeriod period,
    required int year,
    required int month,
    required TransactionType type,
    required String? categoryId,
  }) {
    final range = period == AnalyticsPeriod.month
        ? DateTimeBoundary.monthRangeUtcMs(year, month)
        : DateTimeBoundary.yearRangeUtcMs(year);

    final trigger = db.customSelect(
      '''
      SELECT 1
      FROM bills
      WHERE account_book_id = ?
        AND deleted_at IS NULL
        AND transaction_type = ?
        AND occurred_at >= ?
        AND occurred_at < ?
      LIMIT 1
      ''',
      variables: [
        Variable.withString(accountBookId),
        Variable.withString(type.dbValue),
        Variable.withInt(range.startUtcMs),
        Variable.withInt(range.endUtcMs),
      ],
      readsFrom: {
        db.bills,
        db.categories,
        db.paymentMethods,
        db.billAttachments,
      },
    );

    return trigger.watch().asyncMap((_) async {
      final query = db.select(db.bills)
        ..where((t) {
          final base =
              t.accountBookId.equals(accountBookId) &
              t.deletedAt.isNull() &
              t.transactionType.equals(type.dbValue) &
              t.occurredAt.isBiggerOrEqualValue(range.startUtcMs) &
              t.occurredAt.isSmallerThanValue(range.endUtcMs);
          if (categoryId == null) {
            return base & t.categoryId.isNull();
          }
          return base & t.categoryId.equals(categoryId);
        })
        ..orderBy([
          (t) => OrderingTerm.desc(t.occurredAt),
          (t) => OrderingTerm.desc(t.id),
        ]);
      final bills = await query.get();
      return _hydrateBillItems(accountBookId: accountBookId, bills: bills);
    });
  }

  /// 响应式监听当前账本的多条件全文实时搜索（匹配备注、商户、分类名、支付方式名）与实时汇总。
  Stream<SearchResultSummary> watchSearch({
    required String accountBookId,
    required SearchFilter filter,
  }) {
    final trigger = db.customSelect(
      '''
      SELECT b.id
      FROM bills b
      WHERE b.account_book_id = ?
        AND b.deleted_at IS NULL
      ORDER BY b.occurred_at DESC, b.id DESC
      ''',
      variables: [Variable.withString(accountBookId)],
      readsFrom: {
        db.bills,
        db.categories,
        db.paymentMethods,
        db.billAttachments,
      },
    );

    return trigger.watch().asyncMap((_) async {
      final query = db.select(db.bills)
        ..where((t) {
          var expr =
              t.accountBookId.equals(accountBookId) & t.deletedAt.isNull();
          if (filter.type != null) {
            expr = expr & t.transactionType.equals(filter.type!.dbValue);
          }
          if (filter.paymentMethodId != null) {
            expr = expr & t.paymentMethodId.equals(filter.paymentMethodId!);
          }
          return expr;
        })
        ..orderBy([
          (t) => OrderingTerm.desc(t.occurredAt),
          (t) => OrderingTerm.desc(t.id),
        ]);

      final bills = await query.get();
      final hydrated = await _hydrateBillItems(
        accountBookId: accountBookId,
        bills: bills,
      );

      final kw = filter.keyword.trim().toLowerCase();
      final matched = kw.isEmpty
          ? hydrated
          : hydrated.where((item) {
              final remark = (item.bill.remark ?? '').toLowerCase();
              final merchant = (item.bill.merchant ?? '').toLowerCase();
              final catName = (item.category?.name ?? '').toLowerCase();
              final pmName = (item.paymentMethod?.name ?? '').toLowerCase();
              return remark.contains(kw) ||
                  merchant.contains(kw) ||
                  catName.contains(kw) ||
                  pmName.contains(kw);
            }).toList();

      var totalExpense = 0;
      var totalIncome = 0;
      for (final item in matched) {
        if (item.type == TransactionType.income) {
          totalIncome += item.bill.amountCents;
        } else {
          totalExpense += item.bill.amountCents;
        }
      }

      return SearchResultSummary(
        items: matched,
        totalExpenseCents: totalExpense,
        totalIncomeCents: totalIncome,
      );
    });
  }

  /// 批量装配分类、支付方式与有效附件张数，避免列表逐行 N+1 查询。
  Future<List<BillListItem>> _hydrateBillItems({
    required String accountBookId,
    required List<BillRow> bills,
  }) async {
    if (bills.isEmpty) return const [];

    final categories = await (db.select(
      db.categories,
    )..where((t) => t.accountBookId.equals(accountBookId))).get();
    final catMap = {for (final c in categories) c.id: c};

    final methods = await (db.select(
      db.paymentMethods,
    )..where((t) => t.accountBookId.equals(accountBookId))).get();
    final pmMap = {for (final p in methods) p.id: p};

    // 直接按账本在 SQLite 侧 GROUP BY 聚合附件数，规避 `IN (...)` 变量超限（>999 笔账单崩溃）
    final attachCountRows = await db
        .customSelect(
          '''
          SELECT bill_id, COUNT(1) AS cnt
          FROM bill_attachments
          WHERE account_book_id = ?
            AND deleted_at IS NULL
          GROUP BY bill_id
          ''',
          variables: [Variable.withString(accountBookId)],
        )
        .get();
    final attachCounts = <String, int>{
      for (final row in attachCountRows)
        row.read<String>('bill_id'): row.read<int>('cnt'),
    };

    return bills
        .map(
          (b) => BillListItem(
            bill: b,
            category: b.categoryId != null ? catMap[b.categoryId] : null,
            paymentMethod: b.paymentMethodId != null
                ? pmMap[b.paymentMethodId]
                : null,
            attachmentCount: attachCounts[b.id] ?? 0,
          ),
        )
        .toList();
  }
}

class _CatBucket {
  _CatBucket({
    required this.categoryId,
    required this.name,
    required this.iconKey,
    required this.colorKey,
    required this.isArchived,
    required this.amountCents,
    required this.billCount,
  });

  final String? categoryId;
  final String name;
  final String? iconKey;
  final String? colorKey;
  final bool isArchived;
  int amountCents;
  int billCount;
}
