import 'package:drift/drift.dart';

import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../utils/app_clock.dart';
import '../../utils/format_utils.dart';
import '../../utils/id_generator.dart';
import '../../utils/input_limits.dart';
import '../database/app_database.dart';
import '../sync/sync_contracts.dart';

/// 核心账单仓储（任务 5.2）：
/// - 负责账单增删改、软删除墓碑与 3 秒撤销恢复；
/// - 维护 `bill_attachments` 多图关联顺序与软删除；
/// - 提供按本地自然月实时聚合的按日分组流水流与高频最近商户快选查询。
class BillRepository {
  const BillRepository({
    required this.db,
    required this.idGenerator,
    required this.clock,
    required this.outboxWriter,
  });

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final SyncOutboxWriter outboxWriter;

  /// 响应式监听指定账本与自然月（`YYYY-MM`）的汇总指标与按日分组流水。
  ///
  /// 月边界按设备本地时区换算为 `[startUtcMs, endUtcMs)` 半开区间，精确命中索引且不跨零点错位。
  Stream<MonthlyLedgerSummary> watchMonthlyLedger({
    required String accountBookId,
    required String monthKey,
  }) {
    final parsed = DateTimeBoundary.parseMonthKey(monthKey);
    final range = DateTimeBoundary.monthRangeUtcMs(parsed.year, parsed.month);

    return db
        .customSelect(
          '''
          SELECT
            b.id AS bill_id,
            b.account_book_id,
            b.transaction_type,
            b.amount_cents,
            b.occurred_at,
            b.category_id,
            b.payment_method_id,
            b.merchant,
            b.remark,
            b.source,
            b.external_ref,
            b.dedup_hash,
            b.import_batch_id,
            b.created_by_user_id,
            b.updated_by_user_id,
            b.created_at,
            b.updated_at,
            b.deleted_at,
            (
              SELECT COUNT(1)
              FROM bill_attachments ba
              WHERE ba.bill_id = b.id AND ba.deleted_at IS NULL
            ) AS attachment_count
          FROM bills b
          WHERE b.account_book_id = ?
            AND b.deleted_at IS NULL
            AND b.occurred_at >= ?
            AND b.occurred_at < ?
          ORDER BY b.occurred_at DESC, b.created_at DESC
          ''',
          variables: [
            Variable.withString(accountBookId),
            Variable.withInt(range.startUtcMs),
            Variable.withInt(range.endUtcMs),
          ],
          readsFrom: {
            db.bills,
            db.categories,
            db.paymentMethods,
            db.billAttachments,
          },
        )
        .watch()
        .asyncMap((rows) async {
          // 批量加载本账本全部未软删除分类与支付方式（含已停用，确保历史账单完整展示）
          final categories = await (db.select(
            db.categories,
          )..where((t) => t.accountBookId.equals(accountBookId))).get();
          final paymentMethods = await (db.select(
            db.paymentMethods,
          )..where((t) => t.accountBookId.equals(accountBookId))).get();

          final catMap = {for (final c in categories) c.id: c};
          final payMap = {for (final p in paymentMethods) p.id: p};

          var totalExpense = 0;
          var totalIncome = 0;
          final grouped = <String, List<BillListItem>>{};

          for (final row in rows) {
            final bill = BillRow(
              id: row.read<String>('bill_id'),
              accountBookId: row.read<String>('account_book_id'),
              transactionType: row.read<String>('transaction_type'),
              amountCents: row.read<int>('amount_cents'),
              occurredAt: row.read<int>('occurred_at'),
              categoryId: row.readNullable<String>('category_id'),
              paymentMethodId: row.readNullable<String>('payment_method_id'),
              merchant: row.readNullable<String>('merchant'),
              remark: row.readNullable<String>('remark'),
              source: row.read<String>('source'),
              externalRef: row.readNullable<String>('external_ref'),
              dedupHash: row.readNullable<String>('dedup_hash'),
              importBatchId: row.readNullable<String>('import_batch_id'),
              createdByUserId: row.readNullable<String>('created_by_user_id'),
              updatedByUserId: row.readNullable<String>('updated_by_user_id'),
              createdAt: row.read<int>('created_at'),
              updatedAt: row.read<int>('updated_at'),
              deletedAt: row.readNullable<int>('deleted_at'),
            );

            final item = BillListItem(
              bill: bill,
              category: bill.categoryId == null
                  ? null
                  : catMap[bill.categoryId],
              paymentMethod: bill.paymentMethodId == null
                  ? null
                  : payMap[bill.paymentMethodId],
              attachmentCount: row.read<int>('attachment_count'),
            );

            if (item.type == TransactionType.expense) {
              totalExpense += bill.amountCents;
            } else {
              totalIncome += bill.amountCents;
            }

            final dayKey = DateTimeBoundary.localDateKeyFromUtcMs(
              bill.occurredAt,
            );
            grouped.putIfAbsent(dayKey, () => <BillListItem>[]).add(item);
          }

          // 按本地自然日降序组装每日分组与小计
          final sortedKeys = grouped.keys.toList()
            ..sort((a, b) => b.compareTo(a));
          final dayGroups = sortedKeys.map((dayKey) {
            final items = grouped[dayKey]!;
            var dayExp = 0;
            var dayInc = 0;
            for (final it in items) {
              if (it.type == TransactionType.expense) {
                dayExp += it.bill.amountCents;
              } else {
                dayInc += it.bill.amountCents;
              }
            }
            final firstLocal = items.first.occurredLocal;
            return BillDayGroup(
              dateKey: dayKey,
              localDate: DateTime(
                firstLocal.year,
                firstLocal.month,
                firstLocal.day,
              ),
              totalExpenseCents: dayExp,
              totalIncomeCents: dayInc,
              items: items,
            );
          }).toList();

          return MonthlyLedgerSummary(
            monthKey: monthKey,
            totalExpenseCents: totalExpense,
            totalIncomeCents: totalIncome,
            billCount: rows.length,
            dayGroups: dayGroups,
          );
        });
  }

  /// 响应式监听单个账本在指定月份的支出总额与笔数（供账本管理卡片实时展示）。
  Stream<BookMonthStat> watchBookMonthStat({
    required String accountBookId,
    required String monthKey,
  }) {
    final parsed = DateTimeBoundary.parseMonthKey(monthKey);
    final range = DateTimeBoundary.monthRangeUtcMs(parsed.year, parsed.month);
    return db
        .customSelect(
          '''
          SELECT
            COALESCE(SUM(CASE WHEN transaction_type = 'expense' THEN amount_cents ELSE 0 END), 0) AS expense_cents,
            COUNT(1) AS bill_count
          FROM bills
          WHERE account_book_id = ?
            AND deleted_at IS NULL
            AND occurred_at >= ?
            AND occurred_at < ?
          ''',
          variables: [
            Variable.withString(accountBookId),
            Variable.withInt(range.startUtcMs),
            Variable.withInt(range.endUtcMs),
          ],
          readsFrom: {db.bills},
        )
        .watchSingle()
        .map(
          (row) => BookMonthStat(
            expenseCents: row.read<int>('expense_cents'),
            billCount: row.read<int>('bill_count'),
          ),
        );
  }

  /// 响应式监听单笔账单的详情与完整图片画廊附件列表（联动分类/支付方式/附件变更）。
  Stream<BillDetailData?> watchBillDetail(String billId) {
    final trigger = db.customSelect(
      'SELECT id FROM bills WHERE id = ? AND deleted_at IS NULL LIMIT 1',
      variables: [Variable.withString(billId)],
      readsFrom: {
        db.bills,
        db.categories,
        db.paymentMethods,
        db.billAttachments,
        db.mediaAssets,
      },
    );
    return trigger.watch().asyncMap((rows) async {
      if (rows.isEmpty) return null;
      return getBillDetail(billId);
    });
  }

  /// 一次性查询单笔账单完整详情（含分类、支付方式与排序图片附件）。
  Future<BillDetailData?> getBillDetail(String billId) async {
    final bill =
        await (db.select(db.bills)
              ..where((t) => t.id.equals(billId) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (bill == null) return null;

    final category = bill.categoryId == null
        ? null
        : await (db.select(
            db.categories,
          )..where((t) => t.id.equals(bill.categoryId!))).getSingleOrNull();
    final payment = bill.paymentMethodId == null
        ? null
        : await (db.select(db.paymentMethods)
                ..where((t) => t.id.equals(bill.paymentMethodId!)))
              .getSingleOrNull();

    final attachments = await _getBillAttachments(billId);
    return BillDetailData(
      item: BillListItem(
        bill: bill,
        category: category,
        paymentMethod: payment,
        attachmentCount: attachments.length,
      ),
      attachments: attachments,
    );
  }

  /// 查询账本下最近高频使用的非空商户列表（供记一笔展开态「最近商户」快选胶囊使用）。
  Future<List<String>> getRecentMerchants({
    required String accountBookId,
    int limit = 8,
  }) async {
    final rows = await db
        .customSelect(
          '''
          SELECT TRIM(merchant) AS merchant_name,
                 COUNT(1) AS freq,
                 MAX(occurred_at) AS latest_at
          FROM bills
          WHERE account_book_id = ?
            AND deleted_at IS NULL
            AND merchant IS NOT NULL
            AND TRIM(merchant) != ''
          GROUP BY TRIM(merchant)
          ORDER BY latest_at DESC, freq DESC
          LIMIT ?
          ''',
          variables: [
            Variable.withString(accountBookId),
            Variable.withInt(limit),
          ],
          readsFrom: {db.bills},
        )
        .get();
    return rows.map((r) => r.read<String>('merchant_name')).toList();
  }

  /// 新增一笔账单并原子关联图片附件列表。
  Future<BillRow> createBill({
    required String accountBookId,
    required TransactionType transactionType,
    required int amountCents,
    required int occurredAtUtcMs,
    String? categoryId,
    String? paymentMethodId,
    String? merchant,
    String? remark,
    BillSource source = BillSource.manual,
    List<String> attachmentAssetIds = const [],
  }) async {
    if (amountCents <= 0 || amountCents > InputLimits.maxAmountCents) {
      throw ArgumentError('账单金额须大于 0 分且不超过 ¥999,999,999.99');
    }

    final sanitizedMerchant = InputLimits.sanitizeNullableSingleLine(
      merchant,
      maxLength: InputLimits.billMerchantDbMax,
    );
    final sanitizedRemark = InputLimits.sanitizeNullableMultiline(
      remark,
      maxLength: InputLimits.billRemarkDbMax,
    );
    final now = clock.nowUtcMs();
    final billId = idGenerator.nextId();

    await db.transaction(() async {
      await db
          .into(db.bills)
          .insert(
            BillsCompanion.insert(
              id: billId,
              accountBookId: accountBookId,
              transactionType: transactionType.dbValue,
              amountCents: amountCents,
              occurredAt: occurredAtUtcMs,
              categoryId: Value(categoryId),
              paymentMethodId: Value(paymentMethodId),
              merchant: Value(sanitizedMerchant),
              remark: Value(sanitizedRemark),
              source: Value(source.dbValue),
              createdAt: now,
              updatedAt: now,
            ),
          );

      for (var i = 0; i < attachmentAssetIds.length; i++) {
        final attId = idGenerator.nextId();
        final assetId = attachmentAssetIds[i];
        await db
            .into(db.billAttachments)
            .insert(
              BillAttachmentsCompanion.insert(
                id: attId,
                accountBookId: accountBookId,
                billId: billId,
                assetId: assetId,
                sortOrder: Value(i),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await outboxWriter.recordIfCloud(
          accountBookId: accountBookId,
          entityType: 'bill_attachment',
          entityId: attId,
          opType: SyncOpType.upsert,
          dependsOnAssetId: assetId,
          payload: {
            'id': attId,
            'bill_id': billId,
            'asset_id': assetId,
            'sort_order': i,
          },
        );
      }

      await outboxWriter.recordIfCloud(
        accountBookId: accountBookId,
        entityType: 'bill',
        entityId: billId,
        opType: SyncOpType.upsert,
        payload: {
          'id': billId,
          'transaction_type': transactionType.dbValue,
          'amount_cents': amountCents,
          'occurred_at': occurredAtUtcMs,
          'category_id': categoryId,
          'payment_method_id': paymentMethodId,
          'merchant': sanitizedMerchant,
          'remark': sanitizedRemark,
        },
      );
    });

    return (db.select(db.bills)..where((t) => t.id.equals(billId))).getSingle();
  }

  /// 更新已有账单字段并同步多图附件增删顺序（删除图片仅写软删除墓碑）。
  Future<void> updateBill({
    required String billId,
    required String accountBookId,
    required TransactionType transactionType,
    required int amountCents,
    required int occurredAtUtcMs,
    String? categoryId,
    String? paymentMethodId,
    String? merchant,
    String? remark,
    List<String>? attachmentAssetIds,
  }) async {
    if (amountCents <= 0 || amountCents > InputLimits.maxAmountCents) {
      throw ArgumentError('账单金额须大于 0 分且不超过 ¥999,999,999.99');
    }

    final existing = await (db.select(
      db.bills,
    )..where((t) => t.id.equals(billId))).getSingleOrNull();
    if (existing == null) return;

    final sanitizedMerchant = InputLimits.sanitizeNullableSingleLine(
      merchant,
      maxLength: InputLimits.billMerchantDbMax,
    );
    final sanitizedRemark = InputLimits.sanitizeNullableMultiline(
      remark,
      maxLength: InputLimits.billRemarkDbMax,
    );
    final now = clock.nowUtcMs();

    await db.transaction(() async {
      await (db.update(db.bills)..where((t) => t.id.equals(billId))).write(
        BillsCompanion(
          accountBookId: Value(accountBookId),
          transactionType: Value(transactionType.dbValue),
          amountCents: Value(amountCents),
          occurredAt: Value(occurredAtUtcMs),
          categoryId: Value(categoryId),
          paymentMethodId: Value(paymentMethodId),
          merchant: Value(sanitizedMerchant),
          remark: Value(sanitizedRemark),
          updatedAt: Value(now),
        ),
      );

      // 若调用方传入了附件列表，则比对差异：移除项写软删除墓碑，新增项插入并维护顺序
      if (attachmentAssetIds != null) {
        final currentRows = await (db.select(
          db.billAttachments,
        )..where((t) => t.billId.equals(billId) & t.deletedAt.isNull())).get();

        final desiredSet = attachmentAssetIds.toSet();
        final activeByAsset = {for (final r in currentRows) r.assetId: r};

        for (final row in currentRows) {
          if (!desiredSet.contains(row.assetId)) {
            await (db.update(
              db.billAttachments,
            )..where((t) => t.id.equals(row.id))).write(
              BillAttachmentsCompanion(
                deletedAt: Value(now),
                updatedAt: Value(now),
              ),
            );
            await outboxWriter.recordIfCloud(
              accountBookId: accountBookId,
              entityType: 'bill_attachment',
              entityId: row.id,
              opType: SyncOpType.delete,
              payload: {'id': row.id, 'deleted_at': now},
            );
          }
        }

        for (var i = 0; i < attachmentAssetIds.length; i++) {
          final assetId = attachmentAssetIds[i];
          final existingAtt = activeByAsset[assetId];
          if (existingAtt != null) {
            if (existingAtt.sortOrder != i ||
                existingAtt.accountBookId != accountBookId) {
              await (db.update(
                db.billAttachments,
              )..where((t) => t.id.equals(existingAtt.id))).write(
                BillAttachmentsCompanion(
                  accountBookId: Value(accountBookId),
                  sortOrder: Value(i),
                  updatedAt: Value(now),
                ),
              );
              await outboxWriter.recordIfCloud(
                accountBookId: accountBookId,
                entityType: 'bill_attachment',
                entityId: existingAtt.id,
                opType: SyncOpType.upsert,
                dependsOnAssetId: assetId,
                payload: {
                  'id': existingAtt.id,
                  'bill_id': billId,
                  'asset_id': assetId,
                  'sort_order': i,
                },
              );
            }
          } else {
            final attId = idGenerator.nextId();
            await db
                .into(db.billAttachments)
                .insert(
                  BillAttachmentsCompanion.insert(
                    id: attId,
                    accountBookId: accountBookId,
                    billId: billId,
                    assetId: assetId,
                    sortOrder: Value(i),
                    createdAt: now,
                    updatedAt: now,
                  ),
                );
            await outboxWriter.recordIfCloud(
              accountBookId: accountBookId,
              entityType: 'bill_attachment',
              entityId: attId,
              opType: SyncOpType.upsert,
              dependsOnAssetId: assetId,
              payload: {
                'id': attId,
                'bill_id': billId,
                'asset_id': assetId,
                'sort_order': i,
              },
            );
          }
        }
      }

      await outboxWriter.recordIfCloud(
        accountBookId: accountBookId,
        entityType: 'bill',
        entityId: billId,
        opType: SyncOpType.upsert,
        payload: {
          'id': billId,
          'transaction_type': transactionType.dbValue,
          'amount_cents': amountCents,
          'occurred_at': occurredAtUtcMs,
          'category_id': categoryId,
          'payment_method_id': paymentMethodId,
          'merchant': sanitizedMerchant,
          'remark': sanitizedRemark,
        },
      );
    });
  }

  /// 软删除账单（保留 `bill_attachments` 关联，确保 3 秒内「撤销」可一键原样恢复）。
  Future<void> softDeleteBill(String billId) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.bills,
      )..where((t) => t.id.equals(billId))).getSingleOrNull();
      if (existing == null || existing.deletedAt != null) return;

      final now = clock.nowUtcMs();
      await (db.update(db.bills)..where((t) => t.id.equals(billId))).write(
        BillsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );

      await outboxWriter.recordIfCloud(
        accountBookId: existing.accountBookId,
        entityType: 'bill',
        entityId: billId,
        opType: SyncOpType.delete,
        payload: {'id': billId, 'deleted_at': now},
      );
    });
  }

  /// 撤销删除：清空 `deleted_at` 墓碑并刷新 `updated_at`，流水与汇总即刻原位还原。
  Future<void> restoreBill(String billId) async {
    await db.transaction(() async {
      final existing = await (db.select(
        db.bills,
      )..where((t) => t.id.equals(billId))).getSingleOrNull();
      if (existing == null || existing.deletedAt == null) return;

      final now = clock.nowUtcMs();
      await (db.update(db.bills)..where((t) => t.id.equals(billId))).write(
        BillsCompanion(deletedAt: const Value(null), updatedAt: Value(now)),
      );

      await outboxWriter.recordIfCloud(
        accountBookId: existing.accountBookId,
        entityType: 'bill',
        entityId: billId,
        opType: SyncOpType.upsert,
        payload: {'id': billId, 'deleted_at': null},
      );
    });
  }

  /// 读取单笔账单的有效图片附件及对应 `media_assets` 元数据。
  Future<List<BillAttachmentItem>> _getBillAttachments(String billId) async {
    final attRows =
        await (db.select(db.billAttachments)
              ..where((t) => t.billId.equals(billId) & t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.asc(t.sortOrder),
                (t) => OrderingTerm.asc(t.createdAt),
              ]))
            .get();
    if (attRows.isEmpty) return const [];

    final assetIds = attRows.map((a) => a.assetId).toList();
    final assetRows = await (db.select(
      db.mediaAssets,
    )..where((t) => t.id.isIn(assetIds) & t.deletedAt.isNull())).get();
    final assetMap = {for (final a in assetRows) a.id: a};

    return [
      for (final att in attRows)
        if (assetMap.containsKey(att.assetId))
          BillAttachmentItem(attachment: att, asset: assetMap[att.assetId]!),
    ];
  }
}
