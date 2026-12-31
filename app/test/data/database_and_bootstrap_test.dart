import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/data/sync/sync_contracts.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/services/local_bootstrap_service.dart';
import 'package:liangqian/services/preferences_service.dart';
import 'package:liangqian/utils/app_clock.dart';
import 'package:liangqian/utils/id_generator.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 测试用可控时钟，支持固定与推进时间。
class _FakeClock implements AppClock {
  _FakeClock(this._nowMs);
  int _nowMs;

  @override
  DateTime nowUtc() => DateTime.fromMillisecondsSinceEpoch(_nowMs, isUtc: true);

  @override
  int nowUtcMs() => _nowMs;

  void advanceMs(int delta) => _nowMs += delta;
}

void main() {
  late AppDatabase db;
  late PreferencesService prefs;
  late UuidV7Generator idGen;
  late _FakeClock clock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    prefs = PreferencesService(sp);
    db = AppDatabase.inMemory();
    idGen = UuidV7Generator();
    clock = _FakeClock(
      DateTime.utc(2026, 12, 29, 10, 0).millisecondsSinceEpoch,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('完整创建 11 张客户端表并满足核心数据约束', () async {
    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    final tableNames = rows.map((r) => r.read<String>('name')).toSet();

    expect(
      tableNames,
      containsAll({
        'account_books',
        'categories',
        'payment_methods',
        'bills',
        'budgets',
        'import_batches',
        'media_assets',
        'bill_attachments',
        'sync_outbox',
        'sync_cursors',
        'local_book_members',
      }),
    );

    final now = clock.nowUtcMs();
    final bookA = idGen.nextId();
    final bookB = idGen.nextId();

    // 数据库层不设名称硬唯一约束，允许离线创建同名账本
    await db
        .into(db.accountBooks)
        .insert(
          AccountBooksCompanion.insert(
            id: bookA,
            name: '日常账本',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.accountBooks)
        .insert(
          AccountBooksCompanion.insert(
            id: bookB,
            name: '日常账本',
            createdAt: now,
            updatedAt: now,
          ),
        );
    expect((await db.select(db.accountBooks).get()).length, 2);

    // 金额为 0 或负数时必须被 CHECK 约束拒绝
    await expectLater(
      db
          .into(db.bills)
          .insert(
            BillsCompanion.insert(
              id: idGen.nextId(),
              accountBookId: bookA,
              transactionType: TransactionType.expense.dbValue,
              amountCents: 0,
              occurredAt: now,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(anything),
    );

    // 预算表强制按 (account_book_id, budget_scope_key) 唯一
    await db
        .into(db.budgets)
        .insert(
          BudgetsCompanion.insert(
            id: idGen.nextId(),
            accountBookId: bookA,
            budgetScopeKey: 'DEFAULT',
            amountCents: 400000,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await expectLater(
      db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: idGen.nextId(),
              accountBookId: bookA,
              budgetScopeKey: 'DEFAULT',
              amountCents: 500000,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(anything),
    );
  });

  test('LocalBootstrapService 幂等初始化默认纯本地账本与种子数据', () async {
    final bootstrap = LocalBootstrapService(
      db: db,
      preferences: prefs,
      idGenerator: idGen,
      clock: clock,
    );

    final firstBookId = await bootstrap.ensureInitialized();
    final secondBookId = await bootstrap.ensureInitialized();

    expect(firstBookId, secondBookId);
    expect(prefs.getActiveBookId(), firstBookId);

    final books = await db.select(db.accountBooks).get();
    expect(books.length, 1);
    expect(books.first.name, '日常账本');
    expect(books.first.syncScope, SyncScope.localOnly.dbValue);

    final categories = await db.select(db.categories).get();
    expect(categories.length, 21); // 15 支出 + 6 收入

    final paymentMethods = await db.select(db.paymentMethods).get();
    expect(paymentMethods.length, 5);
  });

  test('SyncOutboxWriter 跳过纯本地账本，仅对云账本记录变更队列', () async {
    const syncEngine = NoopLocalSyncEngine();
    final writer = SyncOutboxWriter(
      db: db,
      idGenerator: idGen,
      clock: clock,
      syncEngine: syncEngine,
    );
    final now = clock.nowUtcMs();
    final localBookId = idGen.nextId();
    final cloudBookId = idGen.nextId();

    await db
        .into(db.accountBooks)
        .insert(
          AccountBooksCompanion.insert(
            id: localBookId,
            name: '本地账本',
            syncScope: Value(SyncScope.localOnly.dbValue),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.accountBooks)
        .insert(
          AccountBooksCompanion.insert(
            id: cloudBookId,
            name: '云账本',
            syncScope: Value(SyncScope.cloud.dbValue),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final wroteLocal = await writer.recordIfCloud(
      accountBookId: localBookId,
      entityType: 'bill',
      entityId: idGen.nextId(),
      opType: SyncOpType.upsert,
      payload: {'amount_cents': 3250},
    );
    expect(wroteLocal, isFalse);
    expect(await db.select(db.syncOutbox).get(), isEmpty);

    final wroteCloud = await writer.recordIfCloud(
      accountBookId: cloudBookId,
      entityType: 'bill',
      entityId: idGen.nextId(),
      opType: SyncOpType.upsert,
      payload: {'amount_cents': 3250},
    );
    expect(wroteCloud, isTrue);
    expect((await db.select(db.syncOutbox).get()).length, 1);
  });
}
