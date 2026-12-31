import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/database/app_database.dart';
import '../data/repositories/analytics_search_repository.dart';
import '../data/repositories/bill_repository.dart';
import '../data/repositories/book_repository.dart';
import '../data/repositories/budget_repository.dart';
import '../data/repositories/category_repository.dart';
import '../data/repositories/import_repository.dart';
import '../data/repositories/payment_method_repository.dart';
import '../data/sync/sync_contracts.dart';
import '../models/analytics_models.dart';
import '../models/auth_models.dart';
import '../models/bill_models.dart';
import '../models/budget_models.dart';
import '../models/enums.dart';
import '../services/bill_export_service.dart';
import '../services/book_cover_service.dart';
import '../services/local_auth_service.dart';
import '../services/local_bootstrap_service.dart';
import '../services/local_media_service.dart';
import '../services/preferences_service.dart';
import '../utils/app_clock.dart';
import '../utils/format_utils.dart';
import '../utils/id_generator.dart';

/// 应用启动前必须在 `ProviderScope.overrides` 中注入的 [SharedPreferences] 实例。
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('请在 ProviderScope 中注入 SharedPreferences'),
);

/// 本地偏好服务 Provider。
final preferencesServiceProvider = Provider<PreferencesService>(
  (ref) => PreferencesService(ref.watch(sharedPreferencesProvider)),
);

/// 本地主数据库（Drift SQLite）Provider，随容器销毁自动关闭连接。
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// UUIDv7 主键生成器 Provider。
final idGeneratorProvider = Provider<IdGenerator>((ref) => UuidV7Generator());

/// UTC 时钟 Provider。
final clockProvider = Provider<AppClock>((ref) => const SystemClock());

/// 账号认证边界 Provider（一期注入本地离线可测实现，二期直接替换为云端 HTTP 实现）。
final authGatewayProvider = Provider<AuthGateway>(
  (ref) => LocalPreviewAuthGateway(
    preferences: ref.watch(preferencesServiceProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// 第二批云端同步引擎边界 Provider（第一批固定为无网络空操作实现）。
final syncEngineProvider = Provider<SyncEngine>(
  (ref) => const NoopLocalSyncEngine(),
);

/// 变更队列写入器 Provider。
final syncOutboxWriterProvider = Provider<SyncOutboxWriter>(
  (ref) => SyncOutboxWriter(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
    syncEngine: ref.watch(syncEngineProvider),
  ),
);

/// 冷启动初始化服务 Provider。
final bootstrapServiceProvider = Provider<LocalBootstrapService>(
  (ref) => LocalBootstrapService(
    db: ref.watch(databaseProvider),
    preferences: ref.watch(preferencesServiceProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// 账本自定义封面选图压缩服务 Provider。
final bookCoverServiceProvider = Provider<BookCoverService>(
  (ref) => BookCoverService(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// 按 `media_assets.id` 异步解析账本本地封面图片文件（缺失返回 `null`）。
final bookCoverFileProvider = FutureProvider.autoDispose.family<File?, String>((
  ref,
  assetId,
) {
  return ref.watch(bookCoverServiceProvider).resolveCoverFile(assetId);
});

/// 按 `media_assets.localPath` 缓存解析沙盒内账单图片文件（避免在 `build()` 内重复执行磁盘 IO）。
final localMediaFileProvider = FutureProvider.autoDispose.family<File?, String>(
  (ref, relativePath) {
    return ref.watch(localMediaServiceProvider).resolveLocalFile(relativePath);
  },
);

/// 账本仓储 Provider。
final bookRepositoryProvider = Provider<BookRepository>(
  (ref) => BookRepository(
    db: ref.watch(databaseProvider),
    preferences: ref.watch(preferencesServiceProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
    outboxWriter: ref.watch(syncOutboxWriterProvider),
  ),
);

/// 分类仓储 Provider。
final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => CategoryRepository(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
    outboxWriter: ref.watch(syncOutboxWriterProvider),
  ),
);

/// 支付方式仓储 Provider。
final paymentMethodRepositoryProvider = Provider<PaymentMethodRepository>(
  (ref) => PaymentMethodRepository(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
    outboxWriter: ref.watch(syncOutboxWriterProvider),
  ),
);

/// 账单图片选图压缩落盘服务 Provider。
final localMediaServiceProvider = Provider<LocalMediaService>(
  (ref) => LocalMediaService(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// 核心账单仓储 Provider。
final billRepositoryProvider = Provider<BillRepository>(
  (ref) => BillRepository(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
    outboxWriter: ref.watch(syncOutboxWriterProvider),
  ),
);

/// 本地实时统计与多条件搜索仓储 Provider。
final analyticsSearchRepositoryProvider = Provider<AnalyticsSearchRepository>(
  (ref) => AnalyticsSearchRepository(db: ref.watch(databaseProvider)),
);

/// 本地账单导出服务 Provider（原生支持 `.xlsx` 与 UTF-8 BOM `.csv`）。
final billExportServiceProvider = Provider<BillExportService>(
  (ref) => const BillExportService(),
);

/// 第三方账单两阶段导入与整批撤销仓储 Provider。
final importRepositoryProvider = Provider<ImportRepository>(
  (ref) => ImportRepository(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
    outboxWriter: ref.watch(syncOutboxWriterProvider),
  ),
);

/// 预算仓储 Provider。
final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => BudgetRepository(
    db: ref.watch(databaseProvider),
    idGenerator: ref.watch(idGeneratorProvider),
    clock: ref.watch(clockProvider),
    outboxWriter: ref.watch(syncOutboxWriterProvider),
  ),
);

/// 浅/深色模式状态管理器（变更实时持久化到本地偏好）。
class ThemeModeNotifier extends Notifier<AppThemePreference> {
  @override
  AppThemePreference build() =>
      ref.read(preferencesServiceProvider).getThemeMode();

  Future<void> setMode(AppThemePreference mode) async {
    state = mode;
    await ref.read(preferencesServiceProvider).setThemeMode(mode);
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, AppThemePreference>(
      ThemeModeNotifier.new,
    );

/// 强调色主题状态管理器（默认海盐青瓷，变更实时持久化）。
class AccentThemeNotifier extends Notifier<AccentThemeKey> {
  @override
  AccentThemeKey build() =>
      ref.read(preferencesServiceProvider).getAccentTheme();

  Future<void> setAccent(AccentThemeKey accent) async {
    state = accent;
    await ref.read(preferencesServiceProvider).setAccentTheme(accent);
  }
}

final accentThemeProvider =
    NotifierProvider<AccentThemeNotifier, AccentThemeKey>(
      AccentThemeNotifier.new,
    );

/// 本地个人资料状态管理器。
class UserProfileNotifier extends Notifier<LocalUserProfile> {
  @override
  LocalUserProfile build() =>
      ref.read(preferencesServiceProvider).getUserProfile();

  Future<void> updateProfile(LocalUserProfile profile) async {
    state = profile;
    await ref.read(preferencesServiceProvider).setUserProfile(profile);
  }
}

final userProfileProvider =
    NotifierProvider<UserProfileNotifier, LocalUserProfile>(
      UserProfileNotifier.new,
    );

/// 邮箱账号认证会话状态 Provider（游客态 <-> 已登录态，支持离线完整演示与二期无缝切云端）。
final authSessionProvider = NotifierProvider<AuthSessionNotifier, AuthSession>(
  AuthSessionNotifier.new,
);

/// 当前活跃账本 ID 状态管理器（仅保存在设备本地偏好）。
class ActiveBookIdNotifier extends Notifier<String?> {
  @override
  String? build() => ref.read(preferencesServiceProvider).getActiveBookId();

  Future<void> selectBook(String bookId) async {
    state = bookId;
    await ref.read(preferencesServiceProvider).setActiveBookId(bookId);
  }
}

final activeBookIdProvider = NotifierProvider<ActiveBookIdNotifier, String?>(
  ActiveBookIdNotifier.new,
);

/// 当前明细/统计所选月份（`YYYY-MM`）。
class SelectedMonthNotifier extends Notifier<String> {
  @override
  String build() {
    final now = ref.read(clockProvider).nowUtc().toLocal();
    return DateTimeBoundary.formatMonthKey(now.year, now.month);
  }

  void shift(int deltaMonths) {
    state = DateTimeBoundary.shiftMonthKey(state, deltaMonths);
  }

  void setMonth(String monthKey) {
    state = monthKey;
  }
}

final selectedMonthProvider = NotifierProvider<SelectedMonthNotifier, String>(
  SelectedMonthNotifier.new,
);

/// 全部有效账本流。
final activeBooksProvider = StreamProvider<List<AccountBookRow>>((ref) {
  return ref.watch(bookRepositoryProvider).watchActiveBooks();
});

/// 当前正在查看的活跃账本（若偏好 ID 未命中，自动兜底到首个有效账本）。
final activeBookProvider = Provider<AccountBookRow?>((ref) {
  final books = ref.watch(activeBooksProvider).valueOrNull;
  if (books == null || books.isEmpty) return null;
  final activeId = ref.watch(activeBookIdProvider);
  if (activeId == null) return books.first;
  for (final book in books) {
    if (book.id == activeId) return book;
  }
  return books.first;
});

/// 指定账本与收支方向的分类列表流（参数记录类型）。
typedef CategoryQueryArgs = ({
  String bookId,
  TransactionType? type,
  bool includeArchived,
});

final bookCategoriesProvider = StreamProvider.autoDispose
    .family<List<CategoryRow>, CategoryQueryArgs>((ref, args) {
      return ref
          .watch(categoryRepositoryProvider)
          .watchCategories(
            accountBookId: args.bookId,
            type: args.type,
            includeArchived: args.includeArchived,
          );
    });

/// 指定账本的支付方式列表流。
typedef PaymentMethodQueryArgs = ({String bookId, bool includeArchived});

final bookPaymentMethodsProvider = StreamProvider.autoDispose
    .family<List<PaymentMethodRow>, PaymentMethodQueryArgs>((ref, args) {
      return ref
          .watch(paymentMethodRepositoryProvider)
          .watchPaymentMethods(
            accountBookId: args.bookId,
            includeArchived: args.includeArchived,
          );
    });

/// 按账本持久化默认支付方式 ID（用于记一笔默认选中与支付方式管理页标记）。
class DefaultPaymentMethodNotifier extends FamilyNotifier<String?, String> {
  @override
  String? build(String arg) =>
      ref.read(preferencesServiceProvider).getDefaultPaymentMethodId(arg);

  Future<void> setDefault(String? paymentMethodId) async {
    state = paymentMethodId;
    await ref
        .read(preferencesServiceProvider)
        .setDefaultPaymentMethodId(arg, paymentMethodId);
  }
}

final defaultPaymentMethodIdProvider =
    NotifierProvider.family<DefaultPaymentMethodNotifier, String?, String>(
      DefaultPaymentMethodNotifier.new,
    );

/// 指定账本与月份的生效预算流（覆盖预算优先于默认预算）。
typedef EffectiveBudgetArgs = ({String bookId, String monthKey});

final effectiveBudgetProvider = StreamProvider.autoDispose
    .family<EffectiveBudget?, EffectiveBudgetArgs>((ref, args) {
      return ref
          .watch(budgetRepositoryProvider)
          .watchEffectiveBudget(
            accountBookId: args.bookId,
            monthKey: args.monthKey,
          );
    });

/// 指定账本与月份的实时明细汇总与按日分组流水流。
typedef MonthlyLedgerArgs = ({String bookId, String monthKey});

final monthlyLedgerProvider = StreamProvider.autoDispose
    .family<MonthlyLedgerSummary, MonthlyLedgerArgs>((ref, args) {
      return ref
          .watch(billRepositoryProvider)
          .watchMonthlyLedger(
            accountBookId: args.bookId,
            monthKey: args.monthKey,
          );
    });

/// 指定账本与月份的轻量支出/笔数流（供账本管理卡片实时显示）。
final bookMonthStatProvider = StreamProvider.autoDispose
    .family<BookMonthStat, MonthlyLedgerArgs>((ref, args) {
      return ref
          .watch(billRepositoryProvider)
          .watchBookMonthStat(
            accountBookId: args.bookId,
            monthKey: args.monthKey,
          );
    });

/// 单笔账单完整详情流（含关联图片附件）。
final billDetailProvider = StreamProvider.autoDispose
    .family<BillDetailData?, String>((ref, billId) {
      return ref.watch(billRepositoryProvider).watchBillDetail(billId);
    });

/// 指定账本最近高频使用的非空商户列表（供记一笔展开态快捷点选）。
final recentMerchantsProvider = FutureProvider.autoDispose
    .family<List<String>, String>((ref, bookId) {
      return ref
          .watch(billRepositoryProvider)
          .getRecentMerchants(accountBookId: bookId);
    });

/// 统计页实时聚合查询参数。
typedef AnalyticsQueryArgs = ({
  String bookId,
  AnalyticsPeriod period,
  int year,
  int month,
  TransactionType type,
});

final analyticsSummaryProvider = StreamProvider.autoDispose
    .family<AnalyticsSummary, AnalyticsQueryArgs>((ref, args) {
      return ref
          .watch(analyticsSearchRepositoryProvider)
          .watchAnalytics(
            accountBookId: args.bookId,
            period: args.period,
            year: args.year,
            month: args.month,
            type: args.type,
          );
    });

/// 统计分类下钻查询参数。
typedef CategoryDrilldownArgs = ({
  String bookId,
  AnalyticsPeriod period,
  int year,
  int month,
  TransactionType type,
  String? categoryId,
});

final categoryDrilldownProvider = StreamProvider.autoDispose
    .family<List<BillListItem>, CategoryDrilldownArgs>((ref, args) {
      return ref
          .watch(analyticsSearchRepositoryProvider)
          .watchCategoryDrilldown(
            accountBookId: args.bookId,
            period: args.period,
            year: args.year,
            month: args.month,
            type: args.type,
            categoryId: args.categoryId,
          );
    });

/// 多条件本地搜索查询参数。
typedef BillSearchArgs = ({String bookId, SearchFilter filter});

final billSearchProvider = StreamProvider.autoDispose
    .family<SearchResultSummary, BillSearchArgs>((ref, args) {
      return ref
          .watch(analyticsSearchRepositoryProvider)
          .watchSearch(accountBookId: args.bookId, filter: args.filter);
    });

/// 指定账本的第三方导入批次历史流。
final importBatchesProvider = StreamProvider.autoDispose
    .family<List<ImportBatchRow>, String>((ref, bookId) {
      return ref.watch(importRepositoryProvider).watchImportBatches(bookId);
    });

/// 全账本第三方导入批次历史流（供「导入记录」独立二级全屏页按月分组展示）。
final allImportBatchesProvider =
    StreamProvider<List<({ImportBatchRow batch, String bookName})>>((ref) {
      return ref.watch(importRepositoryProvider).watchAllImportBatches();
    });
