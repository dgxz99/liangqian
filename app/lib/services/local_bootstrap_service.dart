import 'package:drift/drift.dart';

import '../data/database/app_database.dart';
import '../models/enums.dart';
import '../utils/app_clock.dart';
import '../utils/id_generator.dart';
import 'book_templates.dart';
import 'preferences_service.dart';

/// 离线冷启动幂等初始化服务。
///
/// 负责在首次启动（无网络、未登录）时原子创建默认 `local_only` 账本及内置分类/支付方式，
/// 并确保本地偏好中的 `active_book_id` 始终指向一个有效未删除的账本。
class LocalBootstrapService {
  const LocalBootstrapService({
    required this.db,
    required this.preferences,
    required this.idGenerator,
    required this.clock,
  });

  final AppDatabase db;
  final PreferencesService preferences;
  final IdGenerator idGenerator;
  final AppClock clock;

  /// 执行冷启动检查与初始化，返回最终生效的活跃账本 ID。
  Future<String> ensureInitialized() async {
    return db.transaction(() async {
      // 1. 查询当前所有未软删除的有效账本
      final activeBooks =
          await (db.select(db.accountBooks)
                ..where((t) => t.deletedAt.isNull())
                ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
              .get();

      // 2. 若本地尚无账本（首次安装），原子写入默认日常账本及其分类与支付方式
      if (activeBooks.isEmpty) {
        final bookId = await _seedDefaultBook();
        await preferences.setActiveBookId(bookId);
        return bookId;
      }

      // 3. 若本地偏好中已记录有效活跃账本，直接沿用
      final savedBookId = preferences.getActiveBookId();
      final hasSaved =
          savedBookId != null && activeBooks.any((b) => b.id == savedBookId);
      if (hasSaved) {
        return savedBookId;
      }

      // 4. 偏好缺失或指向已删除账本时，自动回退到排序第一的有效账本
      final fallbackId = activeBooks.first.id;
      await preferences.setActiveBookId(fallbackId);
      return fallbackId;
    });
  }

  /// 按「日常账本」场景模板创建默认本地账本与初始种子数据。
  Future<String> _seedDefaultBook() async {
    final now = clock.nowUtcMs();
    final template = BookTemplates.byId('daily');
    final bookId = idGenerator.nextId();

    // 1. 插入默认纯本地个人账本
    await db
        .into(db.accountBooks)
        .insert(
          AccountBooksCompanion.insert(
            id: bookId,
            name: template.name,
            description: Value(template.description),
            type: Value(BookType.personal.dbValue),
            sortOrder: const Value(0),
            createdAt: now,
            updatedAt: now,
            syncScope: Value(SyncScope.localOnly.dbValue),
          ),
        );

    // 2. 分别按支出与收入递增 sortOrder 写入单层扁平分类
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

    // 3. 写入默认轻量支付方式列表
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

    return bookId;
  }
}
