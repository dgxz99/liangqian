import 'package:drift/drift.dart';

import '../../models/enums.dart';
import '../../utils/app_clock.dart';
import '../../utils/id_generator.dart';
import '../../utils/input_limits.dart';
import '../database/app_database.dart';
import '../sync/sync_contracts.dart';

/// 按账本隔离的单层扁平分类仓储。
class CategoryRepository {
  const CategoryRepository({
    required this.db,
    required this.idGenerator,
    required this.clock,
    required this.outboxWriter,
  });

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final SyncOutboxWriter outboxWriter;

  /// 响应式监听指定账本的分类列表。
  ///
  /// - [type]：按支出/收入筛选；为 `null` 时返回全部收支方向。
  /// - [includeArchived]：`false` 用于记一笔分类网格（隐藏已停用）；`true` 用于管理页与历史展示。
  Stream<List<CategoryRow>> watchCategories({
    required String accountBookId,
    TransactionType? type,
    bool includeArchived = false,
  }) {
    final query = db.select(db.categories)
      ..where((t) {
        var predicate =
            t.accountBookId.equals(accountBookId) & t.deletedAt.isNull();
        if (type != null) {
          predicate = predicate & t.transactionType.equals(type.dbValue);
        }
        if (!includeArchived) {
          predicate = predicate & t.isArchived.equals(false);
        }
        return predicate;
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.isArchived),
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
    return query.watch();
  }

  /// 一次性查询指定账本的分类（包含已停用项，供历史账单/统计/导入映射查找）。
  Future<List<CategoryRow>> getCategories({
    required String accountBookId,
    TransactionType? type,
    bool includeArchived = true,
  }) {
    final query = db.select(db.categories)
      ..where((t) {
        var predicate =
            t.accountBookId.equals(accountBookId) & t.deletedAt.isNull();
        if (type != null) {
          predicate = predicate & t.transactionType.equals(type.dbValue);
        }
        if (!includeArchived) {
          predicate = predicate & t.isArchived.equals(false);
        }
        return predicate;
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.createdAt),
      ]);
    return query.get();
  }

  /// 界面层防重检查：判断同账本同收支方向下是否已有同名有效分类。
  Future<bool> hasDuplicateName({
    required String accountBookId,
    required TransactionType type,
    required String name,
    String? excludeId,
  }) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.categoryNameDbMax,
    );
    final rows = await getCategories(
      accountBookId: accountBookId,
      type: type,
      includeArchived: false,
    );
    return rows.any((c) => c.name.trim() == trimmed && c.id != excludeId);
  }

  /// 新增单层分类并分配全新 UUIDv7 主键。
  Future<CategoryRow> createCategory({
    required String accountBookId,
    required TransactionType transactionType,
    required String name,
    required String iconKey,
    required CategoryColorKey colorKey,
  }) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.categoryNameDbMax,
    );
    if (trimmed.isEmpty) {
      throw ArgumentError('分类名称不能为空');
    }

    final existing = await getCategories(
      accountBookId: accountBookId,
      type: transactionType,
      includeArchived: true,
    );
    final nextSort = existing.isEmpty
        ? 0
        : existing.map((c) => c.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final now = clock.nowUtcMs();
    final id = idGenerator.nextId();

    await db
        .into(db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: id,
            accountBookId: accountBookId,
            transactionType: transactionType.dbValue,
            name: trimmed,
            iconKey: iconKey,
            colorKey: Value(colorKey.key),
            sortOrder: Value(nextSort),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await outboxWriter.recordIfCloud(
      accountBookId: accountBookId,
      entityType: 'category',
      entityId: id,
      opType: SyncOpType.upsert,
      payload: {
        'id': id,
        'transaction_type': transactionType.dbValue,
        'name': trimmed,
        'icon_key': iconKey,
        'color_key': colorKey.key,
        'sort_order': nextSort,
      },
    );

    return (db.select(
      db.categories,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  /// 编辑分类名称、图标与语义色板。
  Future<void> updateCategory({
    required String categoryId,
    required String name,
    required String iconKey,
    required CategoryColorKey colorKey,
  }) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.categoryNameDbMax,
    );
    if (trimmed.isEmpty) {
      throw ArgumentError('分类名称不能为空');
    }
    final existing = await (db.select(
      db.categories,
    )..where((t) => t.id.equals(categoryId))).getSingleOrNull();
    if (existing == null) return;

    final now = clock.nowUtcMs();
    await (db.update(
      db.categories,
    )..where((t) => t.id.equals(categoryId))).write(
      CategoriesCompanion(
        name: Value(trimmed),
        iconKey: Value(iconKey),
        colorKey: Value(colorKey.key),
        updatedAt: Value(now),
      ),
    );

    await outboxWriter.recordIfCloud(
      accountBookId: existing.accountBookId,
      entityType: 'category',
      entityId: categoryId,
      opType: SyncOpType.upsert,
      payload: {
        'id': categoryId,
        'name': trimmed,
        'icon_key': iconKey,
        'color_key': colorKey.key,
      },
    );
  }

  /// 停用或重新启用分类（停用后新记账隐藏，历史账单与统计照常显示）。
  Future<void> setArchived(String categoryId, bool isArchived) async {
    final existing = await (db.select(
      db.categories,
    )..where((t) => t.id.equals(categoryId))).getSingleOrNull();
    if (existing == null) return;

    final now = clock.nowUtcMs();
    await (db.update(
      db.categories,
    )..where((t) => t.id.equals(categoryId))).write(
      CategoriesCompanion(isArchived: Value(isArchived), updatedAt: Value(now)),
    );

    await outboxWriter.recordIfCloud(
      accountBookId: existing.accountBookId,
      entityType: 'category',
      entityId: categoryId,
      opType: SyncOpType.upsert,
      payload: {'id': categoryId, 'is_archived': isArchived},
    );
  }

  /// 统计当前仍有未删除历史账单引用该分类的数量。
  Future<int> countBillsUsingCategory(String categoryId) async {
    final countExp = db.bills.id.count();
    final query = db.selectOnly(db.bills)
      ..addColumns([countExp])
      ..where(
        db.bills.categoryId.equals(categoryId) & db.bills.deletedAt.isNull(),
      );
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// 前台统一「删除」语义：无关联账单时软删除；有关联历史账单时自动归档隐藏以保护历史明细与统计。
  ///
  /// 返回 `true` 表示走了归档保护，`false` 表示已直接软删除。
  Future<bool> deleteOrArchiveCategory(String categoryId) async {
    final billCount = await countBillsUsingCategory(categoryId);
    if (billCount > 0) {
      await setArchived(categoryId, true);
      return true;
    }
    await softDeleteCategory(categoryId);
    return false;
  }

  /// 软删除分类（写入 `deleted_at` 墓碑，不破坏历史账单外键引用）。
  Future<void> softDeleteCategory(String categoryId) async {
    final existing = await (db.select(
      db.categories,
    )..where((t) => t.id.equals(categoryId))).getSingleOrNull();
    if (existing == null) return;

    final now = clock.nowUtcMs();
    await (db.update(
      db.categories,
    )..where((t) => t.id.equals(categoryId))).write(
      CategoriesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );

    await outboxWriter.recordIfCloud(
      accountBookId: existing.accountBookId,
      entityType: 'category',
      entityId: categoryId,
      opType: SyncOpType.delete,
      payload: {'id': categoryId, 'deleted_at': now},
    );
  }

  /// 按新的 ID 顺序批量更新分类 `sort_order`（云账本同步入队）。
  Future<void> reorderCategories(List<String> orderedIds) async {
    if (orderedIds.isEmpty) return;
    final now = clock.nowUtcMs();
    await db.transaction(() async {
      final rows = await (db.select(
        db.categories,
      )..where((t) => t.id.isIn(orderedIds))).get();
      final byId = {for (final r in rows) r.id: r};

      for (var i = 0; i < orderedIds.length; i++) {
        final id = orderedIds[i];
        await (db.update(db.categories)..where((t) => t.id.equals(id))).write(
          CategoriesCompanion(sortOrder: Value(i), updatedAt: Value(now)),
        );
        final row = byId[id];
        if (row != null) {
          await outboxWriter.recordIfCloud(
            accountBookId: row.accountBookId,
            entityType: 'category',
            entityId: id,
            opType: SyncOpType.upsert,
            payload: {'id': id, 'sort_order': i},
          );
        }
      }
    });
  }
}
