import 'package:drift/drift.dart';

import '../../models/budget_models.dart';
import '../../models/enums.dart';
import '../../services/book_templates.dart';
import '../../services/preferences_service.dart';
import '../../utils/app_clock.dart';
import '../../utils/id_generator.dart';
import '../../utils/input_limits.dart';
import '../database/app_database.dart';
import '../sync/sync_contracts.dart';

/// 账本领域仓储：负责多账本查询、三选一新建初始化、编辑与唯一账本删除保护。
class BookRepository {
  const BookRepository({
    required this.db,
    required this.preferences,
    required this.idGenerator,
    required this.clock,
    required this.outboxWriter,
  });

  final AppDatabase db;
  final PreferencesService preferences;
  final IdGenerator idGenerator;
  final AppClock clock;
  final SyncOutboxWriter outboxWriter;

  /// 响应式监听全部未软删除的有效账本列表（按 `sort_order` 与创建时间升序）。
  Stream<List<AccountBookRow>> watchActiveBooks() {
    return (db.select(db.accountBooks)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .watch();
  }

  /// 一次性查询全部有效账本。
  Future<List<AccountBookRow>> getActiveBooks() {
    return (db.select(db.accountBooks)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  /// 检查是否已存在同名有效账本（仅用于界面提示防重，数据库不设硬唯一约束）。
  Future<bool> hasDuplicateName(String name, {String? excludeId}) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.bookNameDbMax,
    );
    final books = await getActiveBooks();
    return books.any((b) => b.name.trim() == trimmed && b.id != excludeId);
  }

  /// 新建纯本地账本，支持「场景模板 / 复制已有账本 / 空白账本」三选一初始化，
  /// 以及显式账本类型（个人/共享）与自定义封面（图标色板或上传封面图 `media_assets.id`）。
  Future<AccountBookRow> createBook({
    required String name,
    String? description,
    required BookInitMode initMode,
    BookType bookType = BookType.personal,
    String? coverAssetId,
    String templateId = 'daily',
    String? sourceBookId,
  }) async {
    final trimmedName = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.bookNameDbMax,
    );
    if (trimmedName.isEmpty) {
      throw ArgumentError('账本名称不能为空');
    }
    final sanitizedDesc = InputLimits.sanitizeNullableMultiline(
      description,
      maxLength: InputLimits.bookDescriptionDbMax,
    );

    return db.transaction(() async {
      final now = clock.nowUtcMs();
      final existing = await getActiveBooks();
      final nextSort = existing.isEmpty
          ? 0
          : existing.map((b) => b.sortOrder).reduce((a, b) => a > b ? a : b) +
                1;

      // 1. 创建账本主体记录（默认 local_only）
      final bookId = idGenerator.nextId();
      await db
          .into(db.accountBooks)
          .insert(
            AccountBooksCompanion.insert(
              id: bookId,
              name: trimmedName,
              description: Value(sanitizedDesc),
              coverAssetId: Value(coverAssetId),
              type: Value(bookType.dbValue),
              sortOrder: Value(nextSort),
              createdAt: now,
              updatedAt: now,
              syncScope: Value(SyncScope.localOnly.dbValue),
            ),
          );

      // 2. 按初始化模式写入分类与支付方式
      switch (initMode) {
        case BookInitMode.sceneTemplate:
          await _seedFromTemplate(
            bookId: bookId,
            template: BookTemplates.byId(templateId),
            now: now,
          );
        case BookInitMode.copyExisting:
          if (sourceBookId == null) {
            throw ArgumentError('复制已有账本模式必须指定源账本');
          }
          await _cloneFromExistingBook(
            targetBookId: bookId,
            sourceBookId: sourceBookId,
            now: now,
          );
        case BookInitMode.blank:
          // 空白账本模式：不预置默认分类与支付方式
          break;
      }

      final created = await (db.select(
        db.accountBooks,
      )..where((t) => t.id.equals(bookId))).getSingle();
      return created;
    });
  }

  /// 更新账本名称、简介、账本类型与封面配置，并刷新 LWW `updated_at`。
  Future<void> updateBook({
    required String bookId,
    required String name,
    String? description,
    BookType? bookType,
    String? coverAssetId,
    bool updateCover = false,
  }) async {
    final trimmed = InputLimits.sanitizeSingleLine(
      name,
      maxLength: InputLimits.bookNameDbMax,
    );
    if (trimmed.isEmpty) {
      throw ArgumentError('账本名称不能为空');
    }
    final now = clock.nowUtcMs();
    final descVal = InputLimits.sanitizeNullableMultiline(
      description,
      maxLength: InputLimits.bookDescriptionDbMax,
    );
    // 同步出口保护：仅真实 media_assets UUID 允许作为云端 cover_asset_id 推送，本地预设图标编码不污染 UUID 外键
    final cloudCoverAssetId =
        (coverAssetId != null && !coverAssetId.startsWith('icon:'))
        ? coverAssetId
        : null;

    await db.transaction(() async {
      await (db.update(
        db.accountBooks,
      )..where((t) => t.id.equals(bookId))).write(
        AccountBooksCompanion(
          name: Value(trimmed),
          description: Value(descVal),
          type: bookType != null
              ? Value(bookType.dbValue)
              : const Value.absent(),
          coverAssetId: updateCover
              ? Value(coverAssetId)
              : const Value.absent(),
          updatedAt: Value(now),
        ),
      );

      await outboxWriter.recordIfCloud(
        accountBookId: bookId,
        entityType: 'account_book',
        entityId: bookId,
        opType: SyncOpType.upsert,
        payload: {
          'id': bookId,
          'name': trimmed,
          'description': descVal,
          if (bookType != null) 'type': bookType.dbValue,
          if (updateCover) 'cover_asset_id': cloudCoverAssetId,
        },
      );
    });
  }

  /// 软删除账本，禁止删除最后一个剩余账本。
  ///
  /// 若删除的是当前活跃账本，返回自动切换后的新活跃账本 ID；否则返回当前活跃账本 ID。
  Future<String> softDeleteBook(String bookId) async {
    return db.transaction(() async {
      final activeBooks = await getActiveBooks();
      if (activeBooks.length <= 1) {
        throw StateError('至少需要保留一个账本，无法删除最后一个账本');
      }
      if (!activeBooks.any((b) => b.id == bookId)) {
        return preferences.getActiveBookId() ?? activeBooks.first.id;
      }

      final now = clock.nowUtcMs();
      await (db.update(
        db.accountBooks,
      )..where((t) => t.id.equals(bookId))).write(
        AccountBooksCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );

      await outboxWriter.recordIfCloud(
        accountBookId: bookId,
        entityType: 'account_book',
        entityId: bookId,
        opType: SyncOpType.delete,
        payload: {'id': bookId, 'deleted_at': now},
      );

      // 若被删账本正好是当前活跃账本，自动切到剩余首个有效账本
      final currentActive = preferences.getActiveBookId();
      if (currentActive == bookId) {
        final fallback = activeBooks.firstWhere((b) => b.id != bookId).id;
        await preferences.setActiveBookId(fallback);
        return fallback;
      }
      return currentActive ?? activeBooks.firstWhere((b) => b.id != bookId).id;
    });
  }

  /// 从内置场景模板向指定账本灌入分类与支付方式。
  Future<void> _seedFromTemplate({
    required String bookId,
    required BookSceneTemplate template,
    required int now,
  }) async {
    var expenseOrder = 0;
    var incomeOrder = 0;
    for (final cat in template.categories) {
      final order = cat.transactionType == TransactionType.expense
          ? expenseOrder++
          : incomeOrder++;
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: idGenerator.nextId(),
              accountBookId: bookId,
              transactionType: cat.transactionType.dbValue,
              name: cat.name,
              iconKey: cat.iconKey,
              colorKey: Value(cat.colorKey.key),
              sortOrder: Value(order),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    for (var i = 0; i < template.paymentMethods.length; i++) {
      final pm = template.paymentMethods[i];
      await db
          .into(db.paymentMethods)
          .insert(
            PaymentMethodsCompanion.insert(
              id: idGenerator.nextId(),
              accountBookId: bookId,
              name: pm.name,
              iconKey: pm.iconKey,
              sortOrder: Value(i),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
  }

  /// 从已有源账本克隆有效分类与支付方式（每条记录分配全新 UUIDv7 保持账本独立）。
  Future<void> _cloneFromExistingBook({
    required String targetBookId,
    required String sourceBookId,
    required int now,
  }) async {
    final sourceCats =
        await (db.select(db.categories)
              ..where(
                (t) =>
                    t.accountBookId.equals(sourceBookId) &
                    t.deletedAt.isNull() &
                    t.isArchived.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();

    for (final cat in sourceCats) {
      await db
          .into(db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: idGenerator.nextId(),
              accountBookId: targetBookId,
              transactionType: cat.transactionType,
              name: cat.name,
              iconKey: cat.iconKey,
              colorKey: Value(cat.colorKey),
              sortOrder: Value(cat.sortOrder),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    final sourcePays =
        await (db.select(db.paymentMethods)
              ..where(
                (t) =>
                    t.accountBookId.equals(sourceBookId) &
                    t.deletedAt.isNull() &
                    t.isArchived.equals(false),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
            .get();

    for (final pm in sourcePays) {
      await db
          .into(db.paymentMethods)
          .insert(
            PaymentMethodsCompanion.insert(
              id: idGenerator.nextId(),
              accountBookId: targetBookId,
              name: pm.name,
              iconKey: pm.iconKey,
              sortOrder: Value(pm.sortOrder),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }
  }
}
