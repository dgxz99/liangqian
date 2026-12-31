import 'package:drift/drift.dart';

import '../../models/enums.dart';
import '../../utils/app_clock.dart';
import '../../utils/id_generator.dart';
import '../../utils/input_limits.dart';
import '../database/app_database.dart';
import '../sync/sync_contracts.dart';

/// 按账本隔离的轻量支付方式仓储（仅渠道标签，不含余额与转账）。
class PaymentMethodRepository {
  const PaymentMethodRepository({
    required this.db,
    required this.idGenerator,
    required this.clock,
    required this.outboxWriter,
  });

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final SyncOutboxWriter outboxWriter;

  /// 响应式监听指定账本的支付方式列表。
  Stream<List<PaymentMethodRow>> watchPaymentMethods({
    required String accountBookId,
    bool includeArchived = false,
  }) {
    final query = db.select(db.paymentMethods)
      ..where((t) {
        var predicate =
            t.accountBookId.equals(accountBookId) & t.deletedAt.isNull();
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

  /// 一次性查询指定账本的支付方式。
  Future<List<PaymentMethodRow>> getPaymentMethods({
    required String accountBookId,
    bool includeArchived = true,
  }) {
    final query = db.select(db.paymentMethods)
      ..where((t) {
        var predicate =
            t.accountBookId.equals(accountBookId) & t.deletedAt.isNull();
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

  /// 界面层防重检查：判断同账本下是否已存在同名有效支付方式。
  Future<bool> hasDuplicateName({
    required String accountBookId,
    required String name,
    String? excludeId,
  }) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.paymentMethodNameDbMax,
    );
    final rows = await getPaymentMethods(
      accountBookId: accountBookId,
      includeArchived: false,
    );
    return rows.any((p) => p.name.trim() == trimmed && p.id != excludeId);
  }

  /// 新增支付方式。
  Future<PaymentMethodRow> createPaymentMethod({
    required String accountBookId,
    required String name,
    required String iconKey,
  }) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.paymentMethodNameDbMax,
    );
    if (trimmed.isEmpty) {
      throw ArgumentError('支付方式名称不能为空');
    }

    final existing = await getPaymentMethods(
      accountBookId: accountBookId,
      includeArchived: true,
    );
    final nextSort = existing.isEmpty
        ? 0
        : existing.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final now = clock.nowUtcMs();
    final id = idGenerator.nextId();

    await db
        .into(db.paymentMethods)
        .insert(
          PaymentMethodsCompanion.insert(
            id: id,
            accountBookId: accountBookId,
            name: trimmed,
            iconKey: iconKey,
            sortOrder: Value(nextSort),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await outboxWriter.recordIfCloud(
      accountBookId: accountBookId,
      entityType: 'payment_method',
      entityId: id,
      opType: SyncOpType.upsert,
      payload: {
        'id': id,
        'name': trimmed,
        'icon_key': iconKey,
        'sort_order': nextSort,
      },
    );

    return (db.select(
      db.paymentMethods,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  /// 编辑支付方式名称与品牌色标键。
  Future<void> updatePaymentMethod({
    required String paymentMethodId,
    required String name,
    required String iconKey,
  }) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.paymentMethodNameDbMax,
    );
    if (trimmed.isEmpty) {
      throw ArgumentError('支付方式名称不能为空');
    }
    final existing = await (db.select(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).getSingleOrNull();
    if (existing == null) return;

    final now = clock.nowUtcMs();
    await (db.update(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).write(
      PaymentMethodsCompanion(
        name: Value(trimmed),
        iconKey: Value(iconKey),
        updatedAt: Value(now),
      ),
    );

    await outboxWriter.recordIfCloud(
      accountBookId: existing.accountBookId,
      entityType: 'payment_method',
      entityId: paymentMethodId,
      opType: SyncOpType.upsert,
      payload: {'id': paymentMethodId, 'name': trimmed, 'icon_key': iconKey},
    );
  }

  /// 停用或重新启用支付方式。
  Future<void> setArchived(String paymentMethodId, bool isArchived) async {
    final existing = await (db.select(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).getSingleOrNull();
    if (existing == null) return;

    final now = clock.nowUtcMs();
    await (db.update(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).write(
      PaymentMethodsCompanion(
        isArchived: Value(isArchived),
        updatedAt: Value(now),
      ),
    );

    await outboxWriter.recordIfCloud(
      accountBookId: existing.accountBookId,
      entityType: 'payment_method',
      entityId: paymentMethodId,
      opType: SyncOpType.upsert,
      payload: {'id': paymentMethodId, 'is_archived': isArchived},
    );
  }

  /// 统计当前仍有未删除历史账单引用该支付方式的数量。
  Future<int> countBillsUsingPaymentMethod(String paymentMethodId) async {
    final countExp = db.bills.id.count();
    final query = db.selectOnly(db.bills)
      ..addColumns([countExp])
      ..where(
        db.bills.paymentMethodId.equals(paymentMethodId) &
            db.bills.deletedAt.isNull(),
      );
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// 前台统一「删除」语义：无关联账单时软删除；有关联历史账单时自动归档隐藏以保护历史明细。
  ///
  /// 返回 `true` 表示走了归档保护，`false` 表示已直接软删除。
  Future<bool> deleteOrArchivePaymentMethod(String paymentMethodId) async {
    final billCount = await countBillsUsingPaymentMethod(paymentMethodId);
    if (billCount > 0) {
      await setArchived(paymentMethodId, true);
      return true;
    }
    await softDeletePaymentMethod(paymentMethodId);
    return false;
  }

  /// 软删除支付方式。
  Future<void> softDeletePaymentMethod(String paymentMethodId) async {
    final existing = await (db.select(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).getSingleOrNull();
    if (existing == null) return;

    final now = clock.nowUtcMs();
    await (db.update(
      db.paymentMethods,
    )..where((t) => t.id.equals(paymentMethodId))).write(
      PaymentMethodsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );

    await outboxWriter.recordIfCloud(
      accountBookId: existing.accountBookId,
      entityType: 'payment_method',
      entityId: paymentMethodId,
      opType: SyncOpType.delete,
      payload: {'id': paymentMethodId, 'deleted_at': now},
    );
  }

  /// 批量调整支付方式排序（云账本同步入队）。
  Future<void> reorderPaymentMethods(List<String> orderedIds) async {
    if (orderedIds.isEmpty) return;
    final now = clock.nowUtcMs();
    await db.transaction(() async {
      final rows = await (db.select(
        db.paymentMethods,
      )..where((t) => t.id.isIn(orderedIds))).get();
      final byId = {for (final r in rows) r.id: r};

      for (var i = 0; i < orderedIds.length; i++) {
        final id = orderedIds[i];
        await (db.update(
          db.paymentMethods,
        )..where((t) => t.id.equals(id))).write(
          PaymentMethodsCompanion(sortOrder: Value(i), updatedAt: Value(now)),
        );
        final row = byId[id];
        if (row != null) {
          await outboxWriter.recordIfCloud(
            accountBookId: row.accountBookId,
            entityType: 'payment_method',
            entityId: id,
            opType: SyncOpType.upsert,
            payload: {'id': id, 'sort_order': i},
          );
        }
      }
    });
  }
}
