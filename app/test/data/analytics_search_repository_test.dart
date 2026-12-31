import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/data/repositories/analytics_search_repository.dart';
import 'package:liangqian/data/repositories/bill_repository.dart';
import 'package:liangqian/data/repositories/category_repository.dart';
import 'package:liangqian/data/repositories/payment_method_repository.dart';
import 'package:liangqian/data/sync/sync_contracts.dart';
import 'package:liangqian/models/analytics_models.dart';
import 'package:liangqian/models/enums.dart';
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
  late BillRepository billRepo;
  late CategoryRepository catRepo;
  late PaymentMethodRepository pmRepo;
  late AnalyticsSearchRepository analyticsRepo;
  late String bookId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    db = AppDatabase.inMemory();
    final idGen = UuidV7Generator();
    final clock = _FixedClock(DateTime.utc(2026, 12, 15, 10, 0));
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

    billRepo = BillRepository(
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

  test('月/年统计聚合、跨年边界、已停用分类历史保留及分类下钻准确', () async {
    final cats = await catRepo
        .watchCategories(
          accountBookId: bookId,
          type: TransactionType.expense,
          includeArchived: false,
        )
        .first;
    final food = cats.firstWhere((c) => c.name == '餐饮');
    final transport = cats.firstWhere((c) => c.name == '交通');

    final pms = await pmRepo
        .watchPaymentMethods(accountBookId: bookId, includeArchived: false)
        .first;
    final wechat = pms.firstWhere((p) => p.name == '微信');

    // 2026-12-05 餐饮 310 元
    await billRepo.createBill(
      accountBookId: bookId,
      transactionType: TransactionType.expense,
      amountCents: 31000,
      occurredAtUtcMs: DateTime(
        2026,
        12,
        5,
        12,
        0,
      ).toUtc().millisecondsSinceEpoch,
      categoryId: food.id,
      paymentMethodId: wechat.id,
      merchant: '海底捞',
      remark: '聚餐',
    );
    // 2026-12-20 交通 620 元（停用交通后历史统计仍应保留）
    await billRepo.createBill(
      accountBookId: bookId,
      transactionType: TransactionType.expense,
      amountCents: 62000,
      occurredAtUtcMs: DateTime(
        2026,
        12,
        20,
        9,
        0,
      ).toUtc().millisecondsSinceEpoch,
      categoryId: transport.id,
      paymentMethodId: wechat.id,
      remark: '高铁票',
    );
    // 2026-06-10 餐饮 1200 元（全年统计包含，12 月不包含）
    await billRepo.createBill(
      accountBookId: bookId,
      transactionType: TransactionType.expense,
      amountCents: 120000,
      occurredAtUtcMs: DateTime(
        2026,
        6,
        10,
        18,
        0,
      ).toUtc().millisecondsSinceEpoch,
      categoryId: food.id,
      paymentMethodId: wechat.id,
    );
    // 2027-01-01 00:05 餐饮 500 元（跨年边界，不应计入 2026 年）
    await billRepo.createBill(
      accountBookId: bookId,
      transactionType: TransactionType.expense,
      amountCents: 50000,
      occurredAtUtcMs: DateTime(
        2027,
        1,
        1,
        0,
        5,
      ).toUtc().millisecondsSinceEpoch,
      categoryId: food.id,
      paymentMethodId: wechat.id,
    );

    // 停用「交通」分类，核验历史统计依然保留
    await catRepo.setArchived(transport.id, true);

    // 1. 按月统计 2026-12
    final decStats = await analyticsRepo
        .watchAnalytics(
          accountBookId: bookId,
          period: AnalyticsPeriod.month,
          year: 2026,
          month: 12,
          type: TransactionType.expense,
        )
        .first;
    expect(decStats.totalCents, 93000);
    expect(decStats.averageCents, 3000); // 93000 / 31
    expect(decStats.billCount, 2);
    expect(decStats.trendBuckets.length, 31);
    expect(decStats.trendBuckets[4].amountCents, 31000); // 12月5日
    expect(decStats.trendBuckets[19].amountCents, 62000); // 12月20日
    expect(decStats.peakBucketIndex, 20);
    expect(decStats.categoryRanks.length, 2);
    expect(decStats.categoryRanks.first.categoryName, '交通');
    expect(decStats.categoryRanks.first.isArchived, isTrue);

    // 2. 按年统计 2026（排除 2027-01-01）
    final yearStats = await analyticsRepo
        .watchAnalytics(
          accountBookId: bookId,
          period: AnalyticsPeriod.year,
          year: 2026,
          month: 12,
          type: TransactionType.expense,
        )
        .first;
    expect(yearStats.totalCents, 213000);
    expect(yearStats.billCount, 3);
    expect(yearStats.trendBuckets.length, 12);
    expect(yearStats.trendBuckets[5].amountCents, 120000); // 6月
    expect(yearStats.trendBuckets[11].amountCents, 93000); // 12月
    expect(yearStats.categoryRanks.first.categoryName, '餐饮');

    // 3. 分类下钻（2026 全年餐饮应命中 2 笔）
    final foodDrilldown = await analyticsRepo
        .watchCategoryDrilldown(
          accountBookId: bookId,
          period: AnalyticsPeriod.year,
          year: 2026,
          month: 12,
          type: TransactionType.expense,
          categoryId: food.id,
        )
        .first;
    expect(foodDrilldown.length, 2);
  });

  test('多条件全文检索支持备注/商户/分类/支付方式匹配与收支/渠道筛选汇总', () async {
    final expCats = await catRepo
        .watchCategories(
          accountBookId: bookId,
          type: TransactionType.expense,
          includeArchived: false,
        )
        .first;
    final incCats = await catRepo
        .watchCategories(
          accountBookId: bookId,
          type: TransactionType.income,
          includeArchived: false,
        )
        .first;
    final pms = await pmRepo
        .watchPaymentMethods(accountBookId: bookId, includeArchived: false)
        .first;
    final wechat = pms.firstWhere((p) => p.name == '微信');
    final alipay = pms.firstWhere((p) => p.name == '支付宝');

    await billRepo.createBill(
      accountBookId: bookId,
      transactionType: TransactionType.expense,
      amountCents: 1850,
      occurredAtUtcMs: DateTime(
        2026,
        12,
        10,
        9,
        0,
      ).toUtc().millisecondsSinceEpoch,
      categoryId: expCats.first.id,
      paymentMethodId: wechat.id,
      merchant: '瑞幸咖啡',
      remark: '生椰拿铁',
    );
    await billRepo.createBill(
      accountBookId: bookId,
      transactionType: TransactionType.expense,
      amountCents: 3600,
      occurredAtUtcMs: DateTime(
        2026,
        12,
        11,
        14,
        0,
      ).toUtc().millisecondsSinceEpoch,
      categoryId: expCats.first.id,
      paymentMethodId: alipay.id,
      merchant: '星巴克',
      remark: '拿铁咖啡',
    );
    await billRepo.createBill(
      accountBookId: bookId,
      transactionType: TransactionType.income,
      amountCents: 500000,
      occurredAtUtcMs: DateTime(
        2026,
        12,
        12,
        10,
        0,
      ).toUtc().millisecondsSinceEpoch,
      categoryId: incCats.first.id,
      paymentMethodId: wechat.id,
      remark: '咖啡项目兼职收入',
    );

    // 关键词 "咖啡" 应匹配商户/备注，命中 3 笔并准确汇总收支
    final allCoffee = await analyticsRepo
        .watchSearch(
          accountBookId: bookId,
          filter: const SearchFilter(keyword: '咖啡'),
        )
        .first;
    expect(allCoffee.hitCount, 3);
    expect(allCoffee.totalExpenseCents, 5450);
    expect(allCoffee.totalIncomeCents, 500000);

    // 叠加支付方式「微信」+ 仅「支出」，应仅命中瑞幸咖啡 1 笔
    final filtered = await analyticsRepo
        .watchSearch(
          accountBookId: bookId,
          filter: SearchFilter(
            keyword: '咖啡',
            type: TransactionType.expense,
            paymentMethodId: wechat.id,
          ),
        )
        .first;
    expect(filtered.hitCount, 1);
    expect(filtered.items.first.bill.merchant, '瑞幸咖啡');
    expect(filtered.totalExpenseCents, 1850);
    expect(filtered.totalIncomeCents, 0);
  });
}
