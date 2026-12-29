import 'dart:convert';

import 'package:drift/drift.dart';

import '../../models/enums.dart';
import '../../utils/app_clock.dart';
import '../../utils/id_generator.dart';
import '../database/app_database.dart';

/// 第二批云端认证接口边界。
///
/// 第一批客户端全程以纯本地模式运行，不涉及远端登录与令牌刷新。
abstract interface class AuthGateway {
  /// 当前是否已登录云端账号。
  bool get isSignedIn;

  /// 当前登录用户的全局 UUIDv7；未登录时为 `null`。
  String? get currentUserId;
}

/// 第一批默认注入的纯本地认证占位实现。
class LocalOnlyAuthGateway implements AuthGateway {
  const LocalOnlyAuthGateway();

  @override
  bool get isSignedIn => false;

  @override
  String? get currentUserId => null;
}

/// 第二批后台同步引擎接口边界。
///
/// 第一批注入 [NoopLocalSyncEngine]，确保本地记账与编辑绝不发起任何网络请求；
/// 第二批接入服务端时替换为 HTTP/WS 实现即可无缝衔接。
abstract interface class SyncEngine {
  /// 云同步开关是否启用。
  bool get isCloudSyncEnabled;

  /// 触发一次异步同步（可指定目标账本 ID）。
  Future<void> triggerSync({String? accountBookId});
}

/// 第一批空操作同步引擎：不触发任何网络 IO。
class NoopLocalSyncEngine implements SyncEngine {
  const NoopLocalSyncEngine();

  @override
  bool get isCloudSyncEnabled => false;

  @override
  Future<void> triggerSync({String? accountBookId}) async {
    // 第一批为纯本地离线闭环，不做远端同步调用
  }
}

/// 本地变更队列写入器。
///
/// 仅当所属账本的 `sync_scope == 'cloud'` 时才向 `sync_outbox` 写入事件，
/// 避免纯本地账本在离线阶段产生无用的积压队列记录。
class SyncOutboxWriter {
  const SyncOutboxWriter({
    required this.db,
    required this.idGenerator,
    required this.clock,
    required this.syncEngine,
  });

  final AppDatabase db;
  final IdGenerator idGenerator;
  final AppClock clock;
  final SyncEngine syncEngine;

  /// 若目标账本处于云同步范围，则将实体变更写入 `sync_outbox` 并按需唤醒同步引擎。
  ///
  /// 返回 `true` 表示已入队，返回 `false` 表示纯本地账本已跳过。
  Future<bool> recordIfCloud({
    required String accountBookId,
    required String entityType,
    required String entityId,
    required SyncOpType opType,
    required Map<String, Object?> payload,
    String? dependsOnAssetId,
  }) async {
    // 1. 查询账本同步范围；纯本地账本直接跳过
    final book =
        await (db.select(db.accountBooks)
              ..where((t) => t.id.equals(accountBookId)))
            .getSingleOrNull();
    if (book == null || SyncScope.fromDb(book.syncScope) != SyncScope.cloud) {
      return false;
    }

    // 2. 持久化待推送操作到 sync_outbox（客户端操作 ID 同样使用 UUIDv7）
    await db.into(db.syncOutbox).insert(
      SyncOutboxCompanion.insert(
        opId: idGenerator.nextId(),
        accountBookId: accountBookId,
        entityType: entityType,
        entityId: entityId,
        opType: opType.dbValue,
        payloadJson: jsonEncode(payload),
        dependsOnAssetId: Value(dependsOnAssetId),
        createdAt: clock.nowUtcMs(),
      ),
    );

    // 3. 若已启用云同步引擎，通知后台静默触发推送
    if (syncEngine.isCloudSyncEnabled) {
      await syncEngine.triggerSync(accountBookId: accountBookId);
    }
    return true;
  }
}
