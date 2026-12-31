import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/data/repositories/analytics_search_repository.dart';
import 'package:liangqian/data/repositories/category_repository.dart';
import 'package:liangqian/data/repositories/import_repository.dart';
import 'package:liangqian/data/repositories/payment_method_repository.dart';
import 'package:liangqian/data/sync/sync_contracts.dart';
import 'package:liangqian/models/analytics_models.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/services/import_adapters/bill_import_adapters.dart';
import 'package:liangqian/services/local_bootstrap_service.dart';
import 'package:liangqian/services/preferences_service.dart';
import 'package:liangqian/utils/app_clock.dart';
import 'package:liangqian/utils/id_generator.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedClock implements AppClock {
  const _FixedClock(this._utc);
  final DateTime _utc;
  @override
  DateTime nowUtc() => _utc;
  @override
  int nowUtcMs() => _utc.millisecondsSinceEpoch;
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase db;
  late ImportRepository importRepo;
  late CategoryRepository catRepo;
  late PaymentMethodRepository pmRepo;
  late AnalyticsSearchRepository analyticsRepo;
  late String bookId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    db = AppDatabase.inMemory();
    final idGen = UuidV7Generator();
    final clock = _FixedClock(DateTime.utc(2026, 12, 30, 8, 0));
    final outbox = SyncOutboxWriter(
      db: db,
      idGenerator: idGen,
      clock: clock,
      syncEngine: const NoopLocalSyncEngine(),
    );

    final bootstrap = LocalBootstrapService(
      db: db,
      preferences: PreferencesService(sp),
      idGenerator: idGen,
      clock: clock,
    );
    bookId = await bootstrap.ensureInitialized();

    importRepo = ImportRepository(
      db: db,
      idGenerator: idGen,
      clock: clock,
      outboxWriter: outbox,
    );
    catRepo = CategoryRepository(
      db: db,
      idGenerator: idGen,
      clock: clock,
      outboxWriter: outbox,
    );
    pmRepo = PaymentMethodRepository(
      db: db,
      idGenerator: idGen,
      clock: clock,
      outboxWriter: outbox,
    );
    analyticsRepo = AnalyticsSearchRepository(db: db);
  });

  tearDown(() async {
    await db.close();
  });

  test('两阶段自动映射与一键新建、重复导入 dedup_hash 防重以及一键整批撤销彻底回退统计', () async {
    const csv =
        '交易时间,交易分类,交易对方,商品说明,收/支,金额(元),支付方式\n'
        '2026-12-10 12:10:00,餐饮美食,瑞幸咖啡,拿铁,支出,18.50,微信零钱\n'
        '2026-12-11 19:20:00,手办潮玩,泡泡玛特,盲盒,支出,69.00,中信信用卡\n';

    final parsed = const XiaomiWalletCsvAdapter().parse(csv);
    expect(parsed.isValid, isTrue);

    // 1. 阶段一预览：餐饮美食 -> 自动匹配「餐饮」，手办潮玩 & 中信信用卡 -> 待新建
    final preview1 = await importRepo.buildPreview(
      accountBookId: bookId,
      source: BillSource.importXiaomi,
      fileName: 'xiaomi_dec.csv',
      records: parsed.records,
      skippedParseRows: parsed.skippedRows,
    );
    expect(preview1.estimatedImportCount, 2);
    expect(preview1.duplicateCount, 0);
    expect(preview1.unmatchedCategoryCount, 1); // 手办潮玩
    expect(preview1.unmatchedPaymentCount, 1); // 中信信用卡

    // 2. 阶段二确认提交：原子创建新分类/新支付方式并落库 2 笔账单
    final commit1 = await importRepo.commitImport(
      draft: preview1,
      categoryMappings: preview1.categoryMappings,
      paymentMethodMappings: preview1.paymentMethodMappings,
    );
    expect(commit1.importedCount, 2);
    expect(commit1.skippedCount, 0);
    expect(commit1.createdCategoriesCount, 1);
    expect(commit1.createdPaymentMethodsCount, 1);

    // 校验新分类与新支付方式已归属目标账本
    final cats = await catRepo
        .watchCategories(
          accountBookId: bookId,
          type: TransactionType.expense,
          includeArchived: false,
        )
        .first;
    expect(cats.any((c) => c.name == '手办潮玩'), isTrue);
    final pms = await pmRepo
        .watchPaymentMethods(accountBookId: bookId, includeArchived: false)
        .first;
    expect(pms.any((p) => p.name == '中信信用卡'), isTrue);

    // 校验实时统计已包含 87.50 元
    final statsAfterImport = await analyticsRepo
        .watchAnalytics(
          accountBookId: bookId,
          period: AnalyticsPeriod.month,
          year: 2026,
          month: 12,
          type: TransactionType.expense,
        )
        .first;
    expect(statsAfterImport.totalCents, 8750);
    expect(statsAfterImport.billCount, 2);

    // 3. 重复导入同一份文件：dedup_hash 应全部命中并跳过，importedCount = 0
    final preview2 = await importRepo.buildPreview(
      accountBookId: bookId,
      source: BillSource.importXiaomi,
      fileName: 'xiaomi_dec.csv',
      records: parsed.records,
    );
    expect(preview2.duplicateCount, 2);
    expect(preview2.estimatedImportCount, 0);

    final commit2 = await importRepo.commitImport(
      draft: preview2,
      categoryMappings: preview2.categoryMappings,
      paymentMethodMappings: preview2.paymentMethodMappings,
    );
    expect(commit2.importedCount, 0);
    expect(commit2.skippedCount, 2);

    // 4. 一键整批撤销第一批：关联账单全部软删除，统计与流水彻底回退为 0
    final rolledBackCount = await importRepo.rollbackBatch(commit1.batchId);
    expect(rolledBackCount, 2);

    final batches = await importRepo.watchImportBatches(bookId).first;
    final firstBatch = batches.firstWhere((b) => b.id == commit1.batchId);
    expect(firstBatch.rolledBackAt, isNotNull);

    final statsAfterRollback = await analyticsRepo
        .watchAnalytics(
          accountBookId: bookId,
          period: AnalyticsPeriod.month,
          year: 2026,
          month: 12,
          type: TransactionType.expense,
        )
        .first;
    expect(statsAfterRollback.totalCents, 0);
    expect(statsAfterRollback.billCount, 0);
  });
}
