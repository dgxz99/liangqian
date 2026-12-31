import 'package:drift/drift.dart';

import '../../models/budget_models.dart';
import '../../models/enums.dart';
import '../../utils/app_clock.dart';
import '../../utils/id_generator.dart';
import '../../utils/input_limits.dart';
import '../database/app_database.dart';
import '../sync/sync_contracts.dart';

/// 月度预算仓储：支持 `DEFAULT` 默认每月沿用与 `YYYY-MM` 特定月覆盖。
class BudgetRepository {
  const BudgetRepository({
    required this.db,
    required this.idGenerator,
    required this.clock,
    required this.outboxWriter,
  });

  static const defaultScopeKey = 'DEFAULT';

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final SyncOutboxWriter outboxWriter;

  /// 响应式监听某账本在指定月份（`YYYY-MM`）的生效预算。
  ///
  /// 当月覆盖预算优先于默认预算；两者均未设置或均已软删除时返回 `null`。
  Stream<EffectiveBudget?> watchEffectiveBudget({
    required String accountBookId,
    required String monthKey,
  }) {
    final query = db.select(db.budgets)
      ..where(
        (t) =>
            t.accountBookId.equals(accountBookId) &
            t.deletedAt.isNull() &
            t.budgetScopeKey.isIn([defaultScopeKey, monthKey]),
      );

    return query.watch().map((rows) {
      BudgetRow? defaultRow;
      BudgetRow? overrideRow;
      for (final row in rows) {
        if (row.budgetScopeKey == monthKey) {
          overrideRow = row;
        } else if (row.budgetScopeKey == defaultScopeKey) {
          defaultRow = row;
        }
      }

      if (overrideRow != null) {
        return EffectiveBudget(
          monthKey: monthKey,
          amountCents: overrideRow.amountCents,
          isMonthOverride: true,
          defaultAmountCents: defaultRow?.amountCents,
          overrideAmountCents: overrideRow.amountCents,
        );
      }
      if (defaultRow != null) {
        return EffectiveBudget(
          monthKey: monthKey,
          amountCents: defaultRow.amountCents,
          isMonthOverride: false,
          defaultAmountCents: defaultRow.amountCents,
        );
      }
      return null;
    });
  }

  /// 按业务唯一键 `(account_book_id, budget_scope_key)` 执行 LWW Upsert。
  ///
  /// 若该作用域曾被软删除，重新设置时会复活记录（清空 `deleted_at`）并更新金额与时间戳。
  Future<void> upsertBudget({
    required String accountBookId,
    required String scopeKey,
    required int amountCents,
  }) async {
    if (amountCents <= 0 || amountCents > InputLimits.maxAmountCents) {
      throw ArgumentError('预算金额须大于 0 且不超过 ¥999,999,999.99');
    }

    final now = clock.nowUtcMs();
    late final String entityId;

    await db.transaction(() async {
      final existing =
          await (db.select(db.budgets)..where(
                (t) =>
                    t.accountBookId.equals(accountBookId) &
                    t.budgetScopeKey.equals(scopeKey),
              ))
              .getSingleOrNull();

      if (existing != null) {
        entityId = existing.id;
        await (db.update(
          db.budgets,
        )..where((t) => t.id.equals(existing.id))).write(
          BudgetsCompanion(
            amountCents: Value(amountCents),
            updatedAt: Value(now),
            deletedAt: const Value(null),
          ),
        );
      } else {
        entityId = idGenerator.nextId();
        await db
            .into(db.budgets)
            .insert(
              BudgetsCompanion.insert(
                id: entityId,
                accountBookId: accountBookId,
                budgetScopeKey: scopeKey,
                amountCents: amountCents,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      await outboxWriter.recordIfCloud(
        accountBookId: accountBookId,
        entityType: 'budget',
        entityId: entityId,
        opType: SyncOpType.upsert,
        payload: {
          'id': entityId,
          'budget_scope_key': scopeKey,
          'amount_cents': amountCents,
        },
      );
    });
  }

  /// 清除指定作用域的预算（写入软删除墓碑）。
  Future<void> clearBudget({
    required String accountBookId,
    required String scopeKey,
  }) async {
    await db.transaction(() async {
      final existing =
          await (db.select(db.budgets)..where(
                (t) =>
                    t.accountBookId.equals(accountBookId) &
                    t.budgetScopeKey.equals(scopeKey) &
                    t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (existing == null) return;

      final now = clock.nowUtcMs();
      await (db.update(
        db.budgets,
      )..where((t) => t.id.equals(existing.id))).write(
        BudgetsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );

      await outboxWriter.recordIfCloud(
        accountBookId: accountBookId,
        entityType: 'budget',
        entityId: existing.id,
        opType: SyncOpType.delete,
        payload: {
          'id': existing.id,
          'budget_scope_key': scopeKey,
          'deleted_at': now,
        },
      );
    });
  }
}
