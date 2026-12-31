import 'dart:convert';

import 'package:drift/drift.dart';

import '../../models/auth_models.dart';
import '../../models/enums.dart';
import '../../utils/app_clock.dart';
import '../../utils/id_generator.dart';
import '../database/app_database.dart';

/// 账号认证接口边界（一期注入本地离线实现，二期无缝替换为远端 HTTP/JWT 实现）。
abstract interface class AuthGateway {
  /// 当前会话快照。
  AuthSession get currentSession;

  /// 当前是否已登录账号。
  bool get isSignedIn;

  /// 当前登录用户的全局 UUIDv7；未登录时为 `null`。
  String? get currentUserId;

  /// 发送 6 位邮箱验证码。
  Future<String> sendEmailCode(String email);

  /// 邮箱 + 验证码登录。
  Future<AuthSession> loginWithCode({
    required String email,
    required String code,
  });

  /// 邮箱 + 密码登录。
  Future<AuthSession> loginWithPassword({
    required String email,
    required String password,
  });

  /// 邮箱注册并自动登录。
  Future<AuthSession> register({
    required String email,
    required String code,
    required String password,
  });

  /// 忘记密码 / 重置密码并登录（递增 `tokenVersion` 下线旧设备）。
  Future<AuthSession> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  });

  /// 已登录态修改密码（支持原密码验证或邮箱验证码验证）。
  Future<AuthSession> changePassword({
    required bool byEmailCode,
    String? currentPassword,
    String? emailCode,
    required String newPassword,
    required String confirmPassword,
  });

  /// 退出其他设备（递增 `tokenVersion`）。
  Future<AuthSession> logoutOtherDevices();

  /// 退出当前登录态（保留本地账单）。
  Future<AuthSession> logout();

  /// 校验邮箱验证码后永久注销账号。
  Future<AuthSession> deleteAccount({required String code});
}

/// 纯只读游客占位实现（供纯离线单元测试按需注入）。
class LocalOnlyAuthGateway implements AuthGateway {
  const LocalOnlyAuthGateway();

  @override
  AuthSession get currentSession => AuthSession.guest;

  @override
  bool get isSignedIn => false;

  @override
  String? get currentUserId => null;

  @override
  Future<String> sendEmailCode(String email) =>
      throw const AuthException('当前为纯离线只读认证占位');

  @override
  Future<AuthSession> loginWithCode({
    required String email,
    required String code,
  }) => throw const AuthException('当前为纯离线只读认证占位');

  @override
  Future<AuthSession> loginWithPassword({
    required String email,
    required String password,
  }) => throw const AuthException('当前为纯离线只读认证占位');

  @override
  Future<AuthSession> register({
    required String email,
    required String code,
    required String password,
  }) => throw const AuthException('当前为纯离线只读认证占位');

  @override
  Future<AuthSession> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) => throw const AuthException('当前为纯离线只读认证占位');

  @override
  Future<AuthSession> changePassword({
    required bool byEmailCode,
    String? currentPassword,
    String? emailCode,
    required String newPassword,
    required String confirmPassword,
  }) => throw const AuthException('当前为纯离线只读认证占位');

  @override
  Future<AuthSession> logoutOtherDevices() async => AuthSession.guest;

  @override
  Future<AuthSession> logout() async => AuthSession.guest;

  @override
  Future<AuthSession> deleteAccount({required String code}) async =>
      AuthSession.guest;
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
    final book = await (db.select(
      db.accountBooks,
    )..where((t) => t.id.equals(accountBookId))).getSingleOrNull();
    if (book == null || SyncScope.fromDb(book.syncScope) != SyncScope.cloud) {
      return false;
    }

    // 2. 持久化待推送操作到 sync_outbox（客户端操作 ID 同样使用 UUIDv7）
    await db
        .into(db.syncOutbox)
        .insert(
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
