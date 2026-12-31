import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// 1. 账本表（`account_books`）
///
/// 名称字段不设数据库级唯一索引，避免多端离线并发新建同名账本时发生同步冲突。
@DataClassName('AccountBookRow')
class AccountBooks extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 128)();
  TextColumn get description => text().nullable()();
  TextColumn get coverAssetId => text().nullable()();
  TextColumn get type => text().withDefault(const Constant('personal'))();
  TextColumn get ownerUserId => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  /// 客户端专属字段：`local_only`（纯本地）或 `cloud`（已绑定账号参与云同步）。
  TextColumn get syncScope =>
      text().withDefault(const Constant('local_only'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 2. 账本分类表（`categories` · 单层扁平，按账本完全隔离）
///
/// 数据库层不对名称设唯一约束，由界面层提示防重；区分 `is_archived`（停用）与 `deleted_at`（墓碑）。
@DataClassName('CategoryRow')
@TableIndex(
  name: 'idx_categories_book_type_del_sort',
  columns: {#accountBookId, #transactionType, #deletedAt, #sortOrder},
)
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get accountBookId => text()();
  TextColumn get transactionType => text()();
  TextColumn get name => text().withLength(min: 1, max: 64)();
  TextColumn get iconKey => text()();

  /// 语义色板标识（如 `orange`、`teal`），由主题层按浅/深色自动映射色值。
  TextColumn get colorKey => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get createdByUserId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 3. 账本支付方式表（`payment_methods` · 轻量支付渠道标签，不含余额与转账）
@DataClassName('PaymentMethodRow')
@TableIndex(
  name: 'idx_payment_methods_book_del_sort',
  columns: {#accountBookId, #deletedAt, #sortOrder},
)
class PaymentMethods extends Table {
  TextColumn get id => text()();
  TextColumn get accountBookId => text()();
  TextColumn get name => text().withLength(min: 1, max: 64)();
  TextColumn get iconKey => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get createdByUserId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 4. 核心账单表（`bills` · 全量 UUIDv7 主键 + 整数分金额 + 软删除墓碑）
@DataClassName('BillRow')
@TableIndex(
  name: 'idx_bills_book_del_occ',
  columns: {#accountBookId, #deletedAt, #occurredAt},
)
@TableIndex(
  name: 'idx_bills_book_batch',
  columns: {#accountBookId, #importBatchId},
)
@TableIndex(name: 'idx_bills_book_dedup', columns: {#accountBookId, #dedupHash})
class Bills extends Table {
  TextColumn get id => text()();
  TextColumn get accountBookId => text()();
  TextColumn get transactionType => text()();

  /// 金额统一使用正整数分存储（数据库 CHECK 约束禁止 0 或负数）。
  IntColumn get amountCents =>
      integer().customConstraint('NOT NULL CHECK (amount_cents > 0)')();

  /// 业务发生时间（UTC Epoch 毫秒；展示和按日/月统计按设备本地时区换算）。
  IntColumn get occurredAt => integer()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get paymentMethodId => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get remark => text().nullable()();
  TextColumn get source => text().withDefault(const Constant('manual'))();
  TextColumn get externalRef => text().nullable()();

  /// 第三方导入防重指纹：`sha256(bookId|occurredAtMinute|type|amountCents|merchant|source)`。
  TextColumn get dedupHash => text().nullable()();
  TextColumn get importBatchId => text().nullable()();
  TextColumn get createdByUserId => text().nullable()();
  TextColumn get updatedByUserId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 5. 月度预算配置表（`budgets` · 支持 `DEFAULT` 默认沿用与 `YYYY-MM` 当月覆盖）
///
/// 仅存预算目标金额，已花/剩余/使用率全部由本地 SQLite 实时聚合计算。
@DataClassName('BudgetRow')
class Budgets extends Table {
  TextColumn get id => text()();
  TextColumn get accountBookId => text()();
  TextColumn get budgetScopeKey => text()();
  IntColumn get amountCents =>
      integer().customConstraint('NOT NULL CHECK (amount_cents > 0)')();
  TextColumn get updatedByUserId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {accountBookId, budgetScopeKey},
  ];
}

/// 6. 第三方导入批次表（`import_batches` · 记录导入元信息并支持一键整批撤销）
@DataClassName('ImportBatchRow')
class ImportBatches extends Table {
  TextColumn get id => text()();
  TextColumn get accountBookId => text()();
  TextColumn get source => text()();
  TextColumn get fileName => text()();
  IntColumn get importedCount => integer().withDefault(const Constant(0))();
  IntColumn get skippedCount => integer().withDefault(const Constant(0))();
  TextColumn get createdByUserId => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get rolledBackAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 7. 统一媒体资源表（`media_assets` · 本地沙盒缓存与第二批秒传去重基石）
@DataClassName('MediaAssetRow')
class MediaAssets extends Table {
  TextColumn get id => text()();
  TextColumn get ownerUserId => text().nullable()();
  TextColumn get accountBookId => text().nullable()();
  TextColumn get usageType => text()();
  TextColumn get sha256 => text()();
  TextColumn get storageKey => text().nullable()();
  TextColumn get mimeType => text()();
  IntColumn get sizeBytes => integer()();
  IntColumn get width => integer().nullable()();
  IntColumn get height => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  /// 客户端专属字段：图片在应用本地沙盒中的相对路径。
  TextColumn get localPath => text().nullable()();

  /// 客户端专属字段：上传状态 `pending` / `uploaded` / `failed`。
  TextColumn get uploadStatus =>
      text().withDefault(const Constant('pending'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 8. 账单图片关联表（`bill_attachments` · 支持多图排序与软删除）
@DataClassName('BillAttachmentRow')
@TableIndex(
  name: 'idx_bill_attachments_bill_del',
  columns: {#billId, #deletedAt, #sortOrder},
)
class BillAttachments extends Table {
  TextColumn get id => text()();
  TextColumn get accountBookId => text()();
  TextColumn get billId => text()();
  TextColumn get assetId => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// 9. 客户端同步变更队列（`sync_outbox` · 预留给第二批统一同步网关）
@DataClassName('SyncOutboxRow')
class SyncOutbox extends Table {
  TextColumn get opId => text()();
  TextColumn get accountBookId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get opType => text()();
  TextColumn get payloadJson => text()();

  /// 媒体两阶段同步依赖键：图片二进制上传完成后才允许推送对应关联记录。
  TextColumn get dependsOnAssetId => text().nullable()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  IntColumn get nextRetryAt => integer().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {opId};
}

/// 10. 客户端账本同步游标表（`sync_cursors` · 记录每个账本已拉取的事件水位 `seq`）
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get accountBookId => text()();
  IntColumn get lastSyncedSeq => integer().withDefault(const Constant(0))();
  IntColumn get lastSyncedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {accountBookId};
}

/// 11. 客户端共享成员只读缓存表（`local_book_members` · 展示优先取 `member_nickname`）
@DataClassName('LocalBookMemberRow')
class LocalBookMembers extends Table {
  TextColumn get accountBookId => text()();
  TextColumn get userId => text()();
  TextColumn get nickname => text().nullable()();
  TextColumn get memberNickname => text().nullable()();
  TextColumn get avatarAssetId => text().nullable()();
  TextColumn get role => text().withDefault(const Constant('member'))();
  TextColumn get status => text().withDefault(const Constant('active'))();

  @override
  Set<Column<Object>> get primaryKey => {accountBookId, userId};
}

/// 两钱客户端主数据库（Drift SQLite，作为 UI 读写的唯一本地真理数据源）。
@DriftDatabase(
  tables: [
    AccountBooks,
    Categories,
    PaymentMethods,
    Bills,
    Budgets,
    ImportBatches,
    MediaAssets,
    BillAttachments,
    SyncOutbox,
    SyncCursors,
    LocalBookMembers,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  /// 供单元测试使用的纯内存 SQLite 实例。
  factory AppDatabase.inMemory() => AppDatabase(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    beforeOpen: (details) async {
      // 每次打开连接时开启 SQLite 外键检查支持
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

/// 延迟打开应用文档目录下的 `liangqian.sqlite` 文件，并在后台 Isolate 执行 IO。
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'liangqian.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
