import 'package:drift/drift.dart';

import '../../models/enums.dart';
import '../../models/import_models.dart';
import '../../utils/app_clock.dart';
import '../../utils/id_generator.dart';
import '../../utils/input_limits.dart';
import '../database/app_database.dart';
import '../sync/sync_contracts.dart';

/// 第三方账单两阶段本地导入与整批撤销仓储（任务 7.2）：
/// - 阶段一 [buildPreview]：自动按精确名 + 常见别名表匹配目标账本分类与支付方式，并预检 `dedup_hash` 重复数；
/// - 阶段二 [commitImport]：单一 Drift 事务内原子创建用户勾选的新分类/新支付方式、按 `dedup_hash` 去重写入 `bills` 与 `import_batches`；
/// - 整批撤销 [rollbackBatch]：单一事务原子软删除该批次所有 `bills` 并写入 `import_batches.rolled_back_at`。
class ImportRepository {
  const ImportRepository({
    required this.db,
    required this.idGenerator,
    required this.clock,
    required this.outboxWriter,
  });

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final SyncOutboxWriter outboxWriter;

  /// 常见第三方分类别名 -> 两钱默认分类名映射表。
  static const Map<String, String> _categoryAliases = {
    '餐饮美食': '餐饮',
    '美食': '餐饮',
    '三餐': '餐饮',
    '外卖': '餐饮',
    '午饭': '餐饮',
    '晚饭': '餐饮',
    '早饭': '餐饮',
    '零食': '餐饮',
    '咖啡': '饮品',
    '奶茶': '饮品',
    '饮料': '饮品',
    '酒水饮料': '饮品',
    '交通出行': '交通',
    '出行': '交通',
    '打车': '交通',
    '地铁': '交通',
    '公交': '交通',
    '加油': '交通',
    '日用百货': '日用',
    '生活日用': '日用',
    '生活用品': '日用',
    '超市购物': '购物',
    '网购': '购物',
    '淘宝': '购物',
    '服饰美容': '购物',
    '蔬菜': '买菜',
    '水果': '买菜',
    '生鲜': '买菜',
    '买菜生鲜': '买菜',
    '房租': '住房',
    '水电煤': '住房',
    '物业': '住房',
    '居家': '住房',
    '休闲娱乐': '娱乐',
    '电影': '娱乐',
    '游戏': '娱乐',
    '医疗健康': '医疗',
    '看病': '医疗',
    '买药': '医疗',
    '话费': '通讯',
    '宽带': '通讯',
    '充值缴费': '通讯',
    '电子产品': '数码',
    '红包': '人情',
    '礼金': '人情',
    '宠物用品': '宠物',
    '教育培训': '学习',
    '书籍': '学习',
    '薪资': '工资',
    '发工资': '工资',
    '绩效': '奖金',
    '年终奖': '奖金',
    '副业': '兼职',
    '基金': '理财',
    '利息': '理财',
    '退货': '退款',
  };

  /// 常见第三方支付渠道别名 -> 两钱默认支付方式简称。
  static const Map<String, String> _paymentAliases = {
    '微信支付': '微信',
    '微信零钱': '微信',
    '零钱': '微信',
    '零钱通': '微信',
    '支付宝余额': '支付宝',
    '花呗': '支付宝',
    '余额宝': '支付宝',
    '储蓄卡': '银行卡',
    '借记卡': '银行卡',
    '银联': '银行卡',
    '现金支付': '现金',
  };

  /// 响应式监听指定账本的历史导入批次（按创建时间降序）。
  Stream<List<ImportBatchRow>> watchImportBatches(String accountBookId) {
    return (db.select(db.importBatches)
          ..where((t) => t.accountBookId.equals(accountBookId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// 响应式监听全部账本的历史导入批次（附带账本名称，供第 29 屏「导入记录」独立二级页按月分组展示）。
  Stream<List<({ImportBatchRow batch, String bookName})>>
  watchAllImportBatches() {
    final trigger = db.customSelect(
      'SELECT id FROM import_batches ORDER BY created_at DESC',
      readsFrom: {db.importBatches, db.accountBooks},
    );
    return trigger.watch().asyncMap((_) async {
      final batches = await (db.select(
        db.importBatches,
      )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();
      if (batches.isEmpty) return const [];
      final books = await db.select(db.accountBooks).get();
      final bookMap = {for (final b in books) b.id: b.name};
      return batches
          .map((b) => (batch: b, bookName: bookMap[b.accountBookId] ?? '已删账本'))
          .toList();
    });
  }

  /// 阶段一：为解析出的记录生成交互式映射预览草稿（只读，不修改数据库）。
  Future<ImportPreviewDraft> buildPreview({
    required String accountBookId,
    required BillSource source,
    required String fileName,
    required List<ParsedBillRecord> records,
    int skippedParseRows = 0,
  }) async {
    final activeCategories =
        await (db.select(db.categories)
              ..where(
                (t) =>
                    t.accountBookId.equals(accountBookId) &
                    t.deletedAt.isNull() &
                    t.isArchived.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();

    final activePayments =
        await (db.select(db.paymentMethods)
              ..where(
                (t) =>
                    t.accountBookId.equals(accountBookId) &
                    t.deletedAt.isNull() &
                    t.isArchived.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();

    // 查询当前账本已有有效账单的 dedup_hash 集合，预估重复跳过条数
    final existingHashRows =
        await (db.selectOnly(db.bills)
              ..addColumns([db.bills.dedupHash])
              ..where(
                db.bills.accountBookId.equals(accountBookId) &
                    db.bills.deletedAt.isNull() &
                    db.bills.dedupHash.isNotNull(),
              ))
            .get();
    final existingHashes = <String>{
      for (final row in existingHashRows)
        if (row.read(db.bills.dedupHash) != null) row.read(db.bills.dedupHash)!,
    };

    var duplicateCount = 0;
    final seenInFile = <String>{};
    final catCounts =
        <String, ({String rawName, TransactionType type, int count})>{};
    final pmCounts = <String, int>{};

    for (final rec in records) {
      final hash = rec.computeDedupHash(accountBookId);
      if (existingHashes.contains(hash) || !seenInFile.add(hash)) {
        duplicateCount++;
      }

      if (rec.rawCategoryName.isNotEmpty) {
        final key = '${rec.transactionType.dbValue}::${rec.rawCategoryName}';
        final prev = catCounts[key];
        catCounts[key] = (
          rawName: rec.rawCategoryName,
          type: rec.transactionType,
          count: (prev?.count ?? 0) + 1,
        );
      }

      if (rec.rawPaymentMethodName.isNotEmpty) {
        pmCounts[rec.rawPaymentMethodName] =
            (pmCounts[rec.rawPaymentMethodName] ?? 0) + 1;
      }
    }

    // 生成分类映射项
    final categoryMappings = <CategoryMappingEntry>[];
    for (final entry in catCounts.values) {
      final matched = _matchCategory(
        rawName: entry.rawName,
        type: entry.type,
        candidates: activeCategories,
      );
      categoryMappings.add(
        CategoryMappingEntry(
          rawName: entry.rawName,
          type: entry.type,
          recordCount: entry.count,
          autoMatched: matched != null,
          target: matched != null
              ? MappingTarget.existing(matched.id)
              : MappingTarget.createNew(entry.rawName),
        ),
      );
    }
    // 未匹配的优先排前面方便用户一眼检视
    categoryMappings.sort((a, b) {
      if (a.autoMatched != b.autoMatched) return a.autoMatched ? 1 : -1;
      return b.recordCount.compareTo(a.recordCount);
    });

    // 生成支付方式映射项
    final paymentMappings = <PaymentMethodMappingEntry>[];
    for (final kv in pmCounts.entries) {
      final matched = _matchPayment(
        rawName: kv.key,
        candidates: activePayments,
      );
      paymentMappings.add(
        PaymentMethodMappingEntry(
          rawName: kv.key,
          recordCount: kv.value,
          autoMatched: matched != null,
          target: matched != null
              ? MappingTarget.existing(matched.id)
              : MappingTarget.createNew(kv.key),
        ),
      );
    }
    paymentMappings.sort((a, b) {
      if (a.autoMatched != b.autoMatched) return a.autoMatched ? 1 : -1;
      return b.recordCount.compareTo(a.recordCount);
    });

    return ImportPreviewDraft(
      accountBookId: accountBookId,
      source: source,
      fileName: fileName,
      records: records,
      skippedParseRows: skippedParseRows,
      duplicateCount: duplicateCount,
      categoryMappings: categoryMappings,
      paymentMethodMappings: paymentMappings,
    );
  }

  /// 阶段二：在单一事务中原子创建勾选的新分类/支付方式、按 `dedup_hash` 去重写入 `bills` 与 `import_batches`。
  ///
  /// [defaultPaymentMethodId] 用于当导出文件不含支付方式列（如小米钱包 6 列 `.xlsx`）时，
  /// 按用户意愿批量指定默认支付方式，未选则留空（`null`）。
  Future<ImportCommitResult> commitImport({
    required ImportPreviewDraft draft,
    required List<CategoryMappingEntry> categoryMappings,
    required List<PaymentMethodMappingEntry> paymentMethodMappings,
    String? defaultPaymentMethodId,
  }) {
    return db.transaction(() async {
      final now = clock.nowUtcMs();
      final bookId = draft.accountBookId;
      final batchId = idGenerator.nextId();

      // 1. 解析并原子创建用户勾选一键新建的分类
      final resolvedCategoryIds = <String, String?>{};
      var createdCategoriesCount = 0;

      // 获取当前最大排序值，并建立已有/本批同名复用索引避免超长或重复插入
      final existingCats = await (db.select(
        db.categories,
      )..where((t) => t.accountBookId.equals(bookId))).get();
      var nextCatSort = existingCats.length;
      final createdCatIdByKey = <String, String>{
        for (final c in existingCats)
          if (c.deletedAt == null && !c.isArchived)
            '${c.transactionType}::${c.name.trim()}': c.id,
      };

      for (final mapping in categoryMappings) {
        if (mapping.target.existingId != null) {
          resolvedCategoryIds[mapping.compositeKey] = mapping.target.existingId;
        } else if (mapping.target.createNew) {
          final name = _truncateName(mapping.target.newName ?? mapping.rawName);
          if (name.isEmpty) continue;
          final dedupKey = '${mapping.type.dbValue}::$name';
          final reusedId = createdCatIdByKey[dedupKey];
          if (reusedId != null) {
            resolvedCategoryIds[mapping.compositeKey] = reusedId;
            continue;
          }
          final newCatId = idGenerator.nextId();
          final defaultColor = mapping.type == TransactionType.income
              ? CategoryColorKey.teal.key
              : CategoryColorKey.slate.key;
          final defaultIcon = mapping.type == TransactionType.income
              ? 'wallet'
              : 'tag';

          await db
              .into(db.categories)
              .insert(
                CategoriesCompanion.insert(
                  id: newCatId,
                  accountBookId: bookId,
                  transactionType: mapping.type.dbValue,
                  name: name,
                  iconKey: defaultIcon,
                  colorKey: Value(defaultColor),
                  sortOrder: Value(nextCatSort++),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          await outboxWriter.recordIfCloud(
            accountBookId: bookId,
            entityType: 'category',
            entityId: newCatId,
            opType: SyncOpType.upsert,
            payload: {
              'id': newCatId,
              'name': name,
              'transaction_type': mapping.type.dbValue,
              'icon_key': defaultIcon,
              'color_key': defaultColor,
            },
          );
          createdCatIdByKey[dedupKey] = newCatId;
          resolvedCategoryIds[mapping.compositeKey] = newCatId;
          createdCategoriesCount++;
        }
      }

      // 2. 解析并原子创建用户勾选一键新建的支付方式
      final resolvedPaymentIds = <String, String?>{};
      var createdPaymentsCount = 0;
      final existingPms = await (db.select(
        db.paymentMethods,
      )..where((t) => t.accountBookId.equals(bookId))).get();
      var nextPmSort = existingPms.length;
      final createdPmIdByName = <String, String>{
        for (final p in existingPms)
          if (p.deletedAt == null && !p.isArchived) p.name.trim(): p.id,
      };

      for (final mapping in paymentMethodMappings) {
        if (mapping.target.existingId != null) {
          resolvedPaymentIds[mapping.rawName] = mapping.target.existingId;
        } else if (mapping.target.createNew) {
          final name = _truncateName(mapping.target.newName ?? mapping.rawName);
          if (name.isEmpty) continue;
          final reusedId = createdPmIdByName[name];
          if (reusedId != null) {
            resolvedPaymentIds[mapping.rawName] = reusedId;
            continue;
          }
          final newPmId = idGenerator.nextId();
          await db
              .into(db.paymentMethods)
              .insert(
                PaymentMethodsCompanion.insert(
                  id: newPmId,
                  accountBookId: bookId,
                  name: name,
                  iconKey: 'credit',
                  sortOrder: Value(nextPmSort++),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
          await outboxWriter.recordIfCloud(
            accountBookId: bookId,
            entityType: 'payment_method',
            entityId: newPmId,
            opType: SyncOpType.upsert,
            payload: {'id': newPmId, 'name': name, 'icon_key': 'credit'},
          );
          createdPmIdByName[name] = newPmId;
          resolvedPaymentIds[mapping.rawName] = newPmId;
          createdPaymentsCount++;
        }
      }

      // 3. 事务内校验 `dedup_hash` 去重并写入新账单
      final existingHashRows =
          await (db.selectOnly(db.bills)
                ..addColumns([db.bills.dedupHash])
                ..where(
                  db.bills.accountBookId.equals(bookId) &
                      db.bills.deletedAt.isNull() &
                      db.bills.dedupHash.isNotNull(),
                ))
              .get();
      final knownHashes = <String>{
        for (final row in existingHashRows)
          if (row.read(db.bills.dedupHash) != null)
            row.read(db.bills.dedupHash)!,
      };

      var importedCount = 0;
      var skippedCount = draft.skippedParseRows;

      // 先插入 `import_batches` 占位（便于云同步时外键顺序先于账单），统计完后回写准确计数
      final safeFileName = InputLimits.sanitizeSingleLine(
        draft.fileName,
        maxLength: InputLimits.importFileNameDbMax,
      );
      await db
          .into(db.importBatches)
          .insert(
            ImportBatchesCompanion.insert(
              id: batchId,
              accountBookId: bookId,
              source: draft.source.dbValue,
              fileName: safeFileName.isEmpty ? 'unnamed' : safeFileName,
              importedCount: const Value(0),
              skippedCount: Value(skippedCount),
              createdAt: now,
              updatedAt: now,
            ),
          );

      for (final rec in draft.records) {
        if (rec.amountCents <= 0 ||
            rec.amountCents > InputLimits.maxAmountCents) {
          skippedCount++;
          continue;
        }
        final dedupHash = rec.computeDedupHash(bookId);
        if (!knownHashes.add(dedupHash)) {
          skippedCount++;
          continue;
        }

        final billId = idGenerator.nextId();
        final catKey = '${rec.transactionType.dbValue}::${rec.rawCategoryName}';
        final categoryId = resolvedCategoryIds[catKey];
        final paymentMethodId = rec.rawPaymentMethodName.isEmpty
            ? defaultPaymentMethodId
            : resolvedPaymentIds[rec.rawPaymentMethodName];
        final sanitizedMerchant = InputLimits.sanitizeNullableSingleLine(
          rec.merchant,
          maxLength: InputLimits.billMerchantDbMax,
        );
        final sanitizedRemark = InputLimits.sanitizeNullableMultiline(
          rec.remark,
          maxLength: InputLimits.billRemarkDbMax,
        );
        final sanitizedExternalRef = InputLimits.sanitizeNullableSingleLine(
          rec.externalRef,
          maxLength: InputLimits.billExternalRefDbMax,
        );

        await db
            .into(db.bills)
            .insert(
              BillsCompanion.insert(
                id: billId,
                accountBookId: bookId,
                transactionType: rec.transactionType.dbValue,
                amountCents: rec.amountCents,
                occurredAt: rec.occurredAtUtcMs,
                categoryId: Value(categoryId),
                paymentMethodId: Value(paymentMethodId),
                merchant: Value(sanitizedMerchant),
                remark: Value(sanitizedRemark),
                source: Value(rec.source.dbValue),
                externalRef: Value(sanitizedExternalRef),
                dedupHash: Value(dedupHash),
                importBatchId: Value(batchId),
                createdAt: now,
                updatedAt: now,
              ),
            );

        await outboxWriter.recordIfCloud(
          accountBookId: bookId,
          entityType: 'bill',
          entityId: billId,
          opType: SyncOpType.upsert,
          payload: {
            'id': billId,
            'transaction_type': rec.transactionType.dbValue,
            'amount_cents': rec.amountCents,
            'occurred_at': rec.occurredAtUtcMs,
            'category_id': categoryId,
            'payment_method_id': paymentMethodId,
            'merchant': sanitizedMerchant,
            'remark': sanitizedRemark,
            'source': rec.source.dbValue,
            'external_ref': sanitizedExternalRef,
            'dedup_hash': dedupHash,
            'import_batch_id': batchId,
          },
        );
        importedCount++;
      }

      // 4. 更新 `import_batches` 准确计数并同步写入 `sync_outbox`
      await (db.update(
        db.importBatches,
      )..where((t) => t.id.equals(batchId))).write(
        ImportBatchesCompanion(
          importedCount: Value(importedCount),
          skippedCount: Value(skippedCount),
          updatedAt: Value(now),
        ),
      );
      await outboxWriter.recordIfCloud(
        accountBookId: bookId,
        entityType: 'import_batch',
        entityId: batchId,
        opType: SyncOpType.upsert,
        payload: {
          'id': batchId,
          'source': draft.source.dbValue,
          'file_name': safeFileName.isEmpty ? 'unnamed' : safeFileName,
          'imported_count': importedCount,
          'skipped_count': skippedCount,
        },
      );

      return ImportCommitResult(
        batchId: batchId,
        importedCount: importedCount,
        skippedCount: skippedCount,
        createdCategoriesCount: createdCategoriesCount,
        createdPaymentMethodsCount: createdPaymentsCount,
      );
    });
  }

  /// 一键整批撤销导入批次：单一事务内原子软删除关联账单并写入 `rolled_back_at`。
  Future<int> rollbackBatch(String batchId) {
    return db.transaction(() async {
      final batch = await (db.select(
        db.importBatches,
      )..where((t) => t.id.equals(batchId))).getSingleOrNull();
      if (batch == null || batch.rolledBackAt != null) return 0;

      final now = clock.nowUtcMs();
      final affected =
          await (db.update(db.bills)..where(
                (t) =>
                    t.accountBookId.equals(batch.accountBookId) &
                    t.importBatchId.equals(batchId) &
                    t.deletedAt.isNull(),
              ))
              .write(
                BillsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
              );

      await (db.update(
        db.importBatches,
      )..where((t) => t.id.equals(batchId))).write(
        ImportBatchesCompanion(rolledBackAt: Value(now), updatedAt: Value(now)),
      );

      await outboxWriter.recordIfCloud(
        accountBookId: batch.accountBookId,
        entityType: 'import_batch',
        entityId: batchId,
        opType: SyncOpType.importBatchRollback,
        payload: {'batch_id': batchId, 'rolled_back_at': now},
      );

      return affected;
    });
  }

  CategoryRow? _matchCategory({
    required String rawName,
    required TransactionType type,
    required List<CategoryRow> candidates,
  }) {
    final normalized = rawName.trim().toLowerCase();
    final typed = candidates.where((c) => c.transactionType == type.dbValue);

    // 1. 精确名称匹配
    for (final c in typed) {
      if (c.name.trim().toLowerCase() == normalized) return c;
    }

    // 2. 别名表匹配
    final aliasTarget = _categoryAliases[rawName.trim()];
    if (aliasTarget != null) {
      for (final c in typed) {
        if (c.name.trim() == aliasTarget) return c;
      }
    }

    // 3. 包含匹配（如 `餐饮美食` 包含 `餐饮`）
    for (final c in typed) {
      final cname = c.name.trim().toLowerCase();
      if (cname.length >= 2 && normalized.contains(cname)) return c;
    }
    return null;
  }

  PaymentMethodRow? _matchPayment({
    required String rawName,
    required List<PaymentMethodRow> candidates,
  }) {
    final normalized = rawName.trim().toLowerCase();

    // 1. 精确名称匹配
    for (final p in candidates) {
      if (p.name.trim().toLowerCase() == normalized) return p;
    }

    // 2. 别名表匹配
    final aliasTarget = _paymentAliases[rawName.trim()];
    if (aliasTarget != null) {
      for (final p in candidates) {
        if (p.name.trim() == aliasTarget) return p;
      }
    }

    // 3. 包含匹配（如 `微信零钱` -> `微信`）
    for (final p in candidates) {
      final pname = p.name.trim().toLowerCase();
      if (pname.length >= 2 && normalized.contains(pname)) return p;
    }
    return null;
  }

  /// 安全清洗并截断分类/支付方式名称至数据库列上限（64 字符），防止超长名称或控制字符触发整批回滚。
  static String _truncateName(String raw) {
    return InputLimits.sanitizeSingleLine(
      raw,
      maxLength: InputLimits.categoryNameDbMax,
    );
  }
}
