import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/data/repositories/book_repository.dart';
import 'package:liangqian/data/repositories/budget_repository.dart';
import 'package:liangqian/data/repositories/category_repository.dart';
import 'package:liangqian/data/repositories/payment_method_repository.dart';
import 'package:liangqian/data/sync/sync_contracts.dart';
import 'package:liangqian/models/budget_models.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/services/local_bootstrap_service.dart';
import 'package:liangqian/services/preferences_service.dart';
import 'package:liangqian/utils/app_clock.dart';
import 'package:liangqian/utils/id_generator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestClock implements AppClock {
  _TestClock(this._ms);
  int _ms;

  @override
  DateTime nowUtc() => DateTime.fromMillisecondsSinceEpoch(_ms, isUtc: true);

  @override
  int nowUtcMs() => _ms;

  void tick([int deltaMs = 1000]) => _ms += deltaMs;
}

void main() {
  late AppDatabase db;
  late PreferencesService prefs;
  late UuidV7Generator idGen;
  late _TestClock clock;
  late SyncOutboxWriter outbox;
  late BookRepository bookRepo;
  late CategoryRepository categoryRepo;
  late PaymentMethodRepository paymentRepo;
  late BudgetRepository budgetRepo;
  late String defaultBookId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = PreferencesService(await SharedPreferences.getInstance());
    db = AppDatabase.inMemory();
    idGen = UuidV7Generator();
    clock = _TestClock(
      DateTime.utc(2026, 12, 29, 10, 0).millisecondsSinceEpoch,
    );
    outbox = SyncOutboxWriter(
      db: db,
      idGenerator: idGen,
      clock: clock,
      syncEngine: const NoopLocalSyncEngine(),
    );
    bookRepo = BookRepository(
      db: db,
      preferences: prefs,
      idGenerator: idGen,
      clock: clock,
      outboxWriter: outbox,
    );
    categoryRepo = CategoryRepository(
      db: db,
      idGenerator: idGen,
      clock: clock,
      outboxWriter: outbox,
    );
    paymentRepo = PaymentMethodRepository(
      db: db,
      idGenerator: idGen,
      clock: clock,
      outboxWriter: outbox,
    );
    budgetRepo = BudgetRepository(
      db: db,
      idGenerator: idGen,
      clock: clock,
      outboxWriter: outbox,
    );

    defaultBookId = await LocalBootstrapService(
      db: db,
      preferences: prefs,
      idGenerator: idGen,
      clock: clock,
    ).ensureInitialized();
  });

  tearDown(() async {
    await db.close();
  });

  group('BookRepository 三选一初始化与删除保护', () {
    test('支持场景模板、复制已有账本与空白账本三种模式，并隔离 UUIDv7 主键', () async {
      // 1. 场景模板（旅行）
      final travelBook = await bookRepo.createBook(
        name: '北海道旅行',
        initMode: BookInitMode.sceneTemplate,
        templateId: 'travel',
      );
      final travelCats = await categoryRepo.getCategories(
        accountBookId: travelBook.id,
      );
      expect(travelCats.any((c) => c.name == '门票'), isTrue);

      // 2. 先在默认账本停用一个分类，再执行「复制已有账本」验证已停用项不被克隆且 ID 独立
      final dailyCats = await categoryRepo.getCategories(
        accountBookId: defaultBookId,
      );
      await categoryRepo.setArchived(dailyCats.first.id, true);

      final copiedBook = await bookRepo.createBook(
        name: '日常副本',
        initMode: BookInitMode.copyExisting,
        sourceBookId: defaultBookId,
      );
      final copiedCats = await categoryRepo.getCategories(
        accountBookId: copiedBook.id,
      );
      expect(copiedCats.length, dailyCats.length - 1);
      expect(
        copiedCats
            .map((c) => c.id)
            .toSet()
            .intersection(dailyCats.map((c) => c.id).toSet()),
        isEmpty,
      );

      // 3. 空白账本：分类与支付方式均为 0
      final blankBook = await bookRepo.createBook(
        name: '纯白账本',
        initMode: BookInitMode.blank,
      );
      expect(
        await categoryRepo.getCategories(accountBookId: blankBook.id),
        isEmpty,
      );
      expect(
        await paymentRepo.getPaymentMethods(accountBookId: blankBook.id),
        isEmpty,
      );
    });

    test('禁止删除最后一个账本；删除当前活跃账本后自动回退到剩余首个账本', () async {
      await expectLater(
        bookRepo.softDeleteBook(defaultBookId),
        throwsStateError,
      );

      final secondBook = await bookRepo.createBook(
        name: '备用账本',
        initMode: BookInitMode.blank,
      );
      await prefs.setActiveBookId(secondBook.id);

      final nextId = await bookRepo.softDeleteBook(secondBook.id);
      expect(nextId, defaultBookId);
      expect(prefs.getActiveBookId(), defaultBookId);
      expect((await bookRepo.getActiveBooks()).length, 1);
    });
  });

  group('CategoryRepository 与 PaymentMethodRepository 归档和防重', () {
    test('停用分类与支付方式在新记账隐藏但历史查询仍保留，且可重新启用', () async {
      final newCat = await categoryRepo.createCategory(
        accountBookId: defaultBookId,
        transactionType: TransactionType.expense,
        name: '咖啡豆',
        iconKey: 'coffee',
        colorKey: CategoryColorKey.amber,
      );
      expect(
        await categoryRepo.hasDuplicateName(
          accountBookId: defaultBookId,
          type: TransactionType.expense,
          name: '咖啡豆',
        ),
        isTrue,
      );

      await categoryRepo.setArchived(newCat.id, true);
      final activeCats = await categoryRepo.getCategories(
        accountBookId: defaultBookId,
        type: TransactionType.expense,
        includeArchived: false,
      );
      final allCats = await categoryRepo.getCategories(
        accountBookId: defaultBookId,
        type: TransactionType.expense,
        includeArchived: true,
      );
      expect(activeCats.any((c) => c.id == newCat.id), isFalse);
      expect(allCats.any((c) => c.id == newCat.id && c.isArchived), isTrue);

      await categoryRepo.setArchived(newCat.id, false);
      final restoredCats = await categoryRepo.getCategories(
        accountBookId: defaultBookId,
        type: TransactionType.expense,
        includeArchived: false,
      );
      expect(restoredCats.any((c) => c.id == newCat.id), isTrue);

      // 支付方式同理
      final pm = await paymentRepo.createPaymentMethod(
        accountBookId: defaultBookId,
        name: '招行信用卡',
        iconKey: 'credit',
      );
      await paymentRepo.setArchived(pm.id, true);
      expect(
        (await paymentRepo.getPaymentMethods(
          accountBookId: defaultBookId,
          includeArchived: false,
        )).any((p) => p.id == pm.id),
        isFalse,
      );
      expect(
        (await paymentRepo.getPaymentMethods(
          accountBookId: defaultBookId,
          includeArchived: true,
        )).any((p) => p.id == pm.id),
        isTrue,
      );
    });
  });

  group('BudgetRepository 默认月预算与特定月覆盖', () {
    test('特定月覆盖优先于 DEFAULT，清除覆盖后回退至默认预算，重新设置可复活墓碑', () async {
      await budgetRepo.upsertBudget(
        accountBookId: defaultBookId,
        scopeKey: BudgetRepository.defaultScopeKey,
        amountCents: 400000,
      );
      clock.tick();
      await budgetRepo.upsertBudget(
        accountBookId: defaultBookId,
        scopeKey: '2026-12',
        amountCents: 500000,
      );

      final decBudget = await budgetRepo
          .watchEffectiveBudget(
            accountBookId: defaultBookId,
            monthKey: '2026-12',
          )
          .first;
      expect(decBudget?.amountCents, 500000);
      expect(decBudget?.isMonthOverride, isTrue);

      final janBudget = await budgetRepo
          .watchEffectiveBudget(
            accountBookId: defaultBookId,
            monthKey: '2027-01',
          )
          .first;
      expect(janBudget?.amountCents, 400000);
      expect(janBudget?.isMonthOverride, isFalse);

      // 清除 2026-12 覆盖后自动回退到 400000
      clock.tick();
      await budgetRepo.clearBudget(
        accountBookId: defaultBookId,
        scopeKey: '2026-12',
      );
      final decAfterClear = await budgetRepo
          .watchEffectiveBudget(
            accountBookId: defaultBookId,
            monthKey: '2026-12',
          )
          .first;
      expect(decAfterClear?.amountCents, 400000);
      expect(decAfterClear?.isMonthOverride, isFalse);

      // 重新写入 2026-12 不触发唯一键冲突，正确复活并更新金额
      clock.tick();
      await budgetRepo.upsertBudget(
        accountBookId: defaultBookId,
        scopeKey: '2026-12',
        amountCents: 620000,
      );
      final decRevived = await budgetRepo
          .watchEffectiveBudget(
            accountBookId: defaultBookId,
            monthKey: '2026-12',
          )
          .first;
      expect(decRevived?.amountCents, 620000);
      expect(decRevived?.isMonthOverride, isTrue);
    });
  });
}
