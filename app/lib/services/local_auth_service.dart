import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/sync/sync_contracts.dart';
import '../models/auth_models.dart';
import '../providers/app_providers.dart';
import '../utils/app_clock.dart';
import '../utils/id_generator.dart';
import '../utils/input_limits.dart';
import 'preferences_service.dart';

class _IssuedCodeRecord {
  _IssuedCodeRecord({required this.code, required this.expiresAtMs});

  final String code;
  final int expiresAtMs;
  int failedAttempts = 0;
}

/// 一期本地离线认证网关实现（实现 [AuthGateway] 接缝，二期直接替换为 HTTP/JWT 实现）：
/// - 密码按邮箱严格隔离保存，使用 16 字节随机盐 + 10,000 轮 HMAC-SHA256 拉伸；
/// - 验证码必须先调用 [sendEmailCode] 签发，具 5 分钟有效期、最多 5 次试错保护，且校验通过即单次消费清除；
/// - 未设密账号严格拒绝密码登录与「原密码验证」改密分支，杜绝跨账号串扰与空摘要绕过。
class LocalPreviewAuthGateway implements AuthGateway {
  LocalPreviewAuthGateway({
    required this.preferences,
    required this.idGenerator,
    required this.clock,
  });

  static const String previewVerificationCode = '123456';
  static const int _codeTtlMs = 5 * 60 * 1000;
  static const int _maxVerifyAttempts = 5;
  static const int _stretchIterations = 10000;

  final PreferencesService preferences;
  final IdGenerator idGenerator;
  final AppClock clock;

  final Map<String, _IssuedCodeRecord> _issuedCodes = {};
  final Random _secureRandom = Random.secure();

  @override
  AuthSession get currentSession => preferences.getAuthSession();

  @override
  bool get isSignedIn => currentSession.isSignedIn;

  @override
  String? get currentUserId => currentSession.userId;

  String _generateSaltHex() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// 10,000 轮 HMAC-SHA256 迭代拉伸（配合按账号独立随机盐，避免单轮无盐弱哈希）。
  String _stretchPassword({
    required String email,
    required String password,
    required String saltHex,
  }) {
    final key = utf8.encode('$saltHex::${email.trim().toLowerCase()}');
    var digest = Hmac(sha256, key).convert(utf8.encode(password)).bytes;
    for (var i = 1; i < _stretchIterations; i++) {
      digest = Hmac(sha256, key).convert(digest).bytes;
    }
    return base64Encode(digest);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  @override
  Future<String> sendEmailCode(String email) async {
    final trimmed = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmed)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    _issuedCodes[trimmed] = _IssuedCodeRecord(
      code: previewVerificationCode,
      expiresAtMs: clock.nowUtcMs() + _codeTtlMs,
    );
    return previewVerificationCode;
  }

  void _consumeVerifiedCode(String email, String code) {
    final trimmedEmail = email.trim().toLowerCase();
    final trimmedCode = code.trim();
    if (!AuthSession.isValidEmailCode(trimmedCode)) {
      throw const AuthException('请输入 6 位数字验证码');
    }

    final record = _issuedCodes[trimmedEmail];
    if (record == null) {
      throw const AuthException('请先获取邮箱验证码');
    }
    if (clock.nowUtcMs() > record.expiresAtMs) {
      _issuedCodes.remove(trimmedEmail);
      throw const AuthException('验证码已过期，请重新获取');
    }
    if (record.failedAttempts >= _maxVerifyAttempts) {
      _issuedCodes.remove(trimmedEmail);
      throw const AuthException('错误次数过多，请重新获取验证码');
    }
    if (!_constantTimeEquals(trimmedCode, record.code)) {
      record.failedAttempts++;
      throw const AuthException('验证码不正确，请重新输入');
    }
    // 单次消费，防止重放
    _issuedCodes.remove(trimmedEmail);
  }

  @override
  Future<AuthSession> loginWithCode({
    required String email,
    required String code,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    _consumeVerifiedCode(trimmedEmail, code);

    final cred = preferences.getEmailCredential(trimmedEmail);
    final userId = (cred?['userId'] as String?) ?? idGenerator.nextId();
    final tokenVersion = (cred?['tokenVersion'] as int?) ?? 1;
    final existingHash = cred?['hash'] as String?;

    await preferences.setEmailCredential(trimmedEmail, {
      'userId': userId,
      'tokenVersion': tokenVersion,
      'salt': ?cred?['salt'],
      'hash': ?existingHash,
    });

    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: tokenVersion,
      hasPassword: existingHash != null && existingHash.isNotEmpty,
    );
    await preferences.setAuthSession(next);
    return next;
  }

  @override
  Future<AuthSession> loginWithPassword({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    if (!AuthSession.isValidPassword(password)) {
      throw const AuthException(InputLimits.passwordRuleError);
    }

    final cred = preferences.getEmailCredential(trimmedEmail);
    final salt = cred?['salt'] as String?;
    final storedHash = cred?['hash'] as String?;
    if (cred == null ||
        salt == null ||
        salt.isEmpty ||
        storedHash == null ||
        storedHash.isEmpty) {
      throw const AuthException('该邮箱尚未设置密码，请使用验证码登录或先注册');
    }

    final inputHash = _stretchPassword(
      email: trimmedEmail,
      password: password,
      saltHex: salt,
    );
    if (!_constantTimeEquals(storedHash, inputHash)) {
      throw const AuthException('邮箱或密码不正确');
    }

    final userId = (cred['userId'] as String?) ?? idGenerator.nextId();
    final tokenVersion = (cred['tokenVersion'] as int?) ?? 1;
    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: tokenVersion,
      hasPassword: true,
    );
    await preferences.setAuthSession(next);
    return next;
  }

  @override
  Future<AuthSession> register({
    required String email,
    required String code,
    required String password,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    if (!AuthSession.isValidPassword(password)) {
      throw const AuthException(InputLimits.passwordRuleError);
    }
    _consumeVerifiedCode(trimmedEmail, code);

    final existingCred = preferences.getEmailCredential(trimmedEmail);
    final userId = (existingCred?['userId'] as String?) ?? idGenerator.nextId();
    final salt = _generateSaltHex();
    final hash = _stretchPassword(
      email: trimmedEmail,
      password: password,
      saltHex: salt,
    );

    await preferences.setEmailCredential(trimmedEmail, {
      'userId': userId,
      'tokenVersion': 1,
      'salt': salt,
      'hash': hash,
    });
    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: 1,
      hasPassword: true,
    );
    await preferences.setAuthSession(next);
    return next;
  }

  @override
  Future<AuthSession> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    if (!AuthSession.isValidPassword(newPassword)) {
      throw const AuthException('新${InputLimits.passwordRuleError}');
    }
    if (newPassword != confirmPassword) {
      throw const AuthException('两次输入的新密码不一致');
    }
    _consumeVerifiedCode(trimmedEmail, code);

    final existingCred = preferences.getEmailCredential(trimmedEmail);
    final userId = (existingCred?['userId'] as String?) ?? idGenerator.nextId();
    final nextVersion = ((existingCred?['tokenVersion'] as int?) ?? 1) + 1;
    final salt = _generateSaltHex();
    final hash = _stretchPassword(
      email: trimmedEmail,
      password: newPassword,
      saltHex: salt,
    );

    await preferences.setEmailCredential(trimmedEmail, {
      'userId': userId,
      'tokenVersion': nextVersion,
      'salt': salt,
      'hash': hash,
    });
    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: nextVersion,
      hasPassword: true,
    );
    await preferences.setAuthSession(next);
    return next;
  }

  @override
  Future<AuthSession> changePassword({
    required bool byEmailCode,
    String? currentPassword,
    String? emailCode,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final session = currentSession;
    if (!session.isSignedIn) {
      throw const AuthException('请先登录账号');
    }
    final email = session.email!.trim().toLowerCase();

    if (!AuthSession.isValidPassword(newPassword)) {
      throw const AuthException('新${InputLimits.passwordRuleError}');
    }
    if (newPassword != confirmPassword) {
      throw const AuthException('两次输入的新密码不一致');
    }

    final cred = preferences.getEmailCredential(email);
    if (byEmailCode) {
      _consumeVerifiedCode(email, emailCode ?? '');
    } else {
      final rawCurrent = currentPassword ?? '';
      if (rawCurrent.isEmpty) {
        throw const AuthException('请输入当前密码');
      }
      final salt = cred?['salt'] as String?;
      final storedHash = cred?['hash'] as String?;
      if (salt == null || storedHash == null || storedHash.isEmpty) {
        throw const AuthException('当前账号尚未设置密码，请改用邮箱验证码设置');
      }
      final inputHash = _stretchPassword(
        email: email,
        password: rawCurrent,
        saltHex: salt,
      );
      if (!_constantTimeEquals(storedHash, inputHash)) {
        throw const AuthException('当前密码不正确');
      }
    }

    final nextVersion = session.tokenVersion + 1;
    final newSalt = _generateSaltHex();
    final newHash = _stretchPassword(
      email: email,
      password: newPassword,
      saltHex: newSalt,
    );
    await preferences.setEmailCredential(email, {
      'userId': session.userId!,
      'tokenVersion': nextVersion,
      'salt': newSalt,
      'hash': newHash,
    });
    final next = session.copyWith(tokenVersion: nextVersion, hasPassword: true);
    await preferences.setAuthSession(next);
    return next;
  }

  @override
  Future<AuthSession> logoutOtherDevices() async {
    final session = currentSession;
    if (!session.isSignedIn) return AuthSession.guest;
    final email = session.email!.trim().toLowerCase();
    final nextVersion = session.tokenVersion + 1;
    final cred = preferences.getEmailCredential(email);
    if (cred != null) {
      await preferences.setEmailCredential(email, {
        ...cred,
        'tokenVersion': nextVersion,
      });
    }
    final next = session.copyWith(tokenVersion: nextVersion);
    await preferences.setAuthSession(next);
    return next;
  }

  @override
  Future<AuthSession> logout() async {
    await preferences.setAuthSession(AuthSession.guest);
    return AuthSession.guest;
  }

  @override
  Future<AuthSession> deleteAccount({required String code}) async {
    final session = currentSession;
    if (!session.isSignedIn) {
      throw const AuthException('当前未登录账号');
    }
    final email = session.email!.trim().toLowerCase();
    _consumeVerifiedCode(email, code);
    await preferences.setEmailCredential(email, null);
    await preferences.setAuthSession(AuthSession.guest);
    _issuedCodes.remove(email);
    return AuthSession.guest;
  }
}

/// 邮箱账号认证状态管理器（统一委托给 [authGatewayProvider]，二期替换网关零 UI 改动）。
class AuthSessionNotifier extends Notifier<AuthSession> {
  AuthGateway get _gateway => ref.read(authGatewayProvider);

  @override
  AuthSession build() => ref.watch(authGatewayProvider).currentSession;

  Future<String> sendEmailCode(String email) => _gateway.sendEmailCode(email);

  Future<void> loginWithCode({
    required String email,
    required String code,
  }) async {
    state = await _gateway.loginWithCode(email: email, code: code);
  }

  Future<void> loginWithPassword({
    required String email,
    required String password,
  }) async {
    state = await _gateway.loginWithPassword(email: email, password: password);
  }

  Future<void> register({
    required String email,
    required String code,
    required String password,
  }) async {
    state = await _gateway.register(
      email: email,
      code: code,
      password: password,
    );
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) async {
    state = await _gateway.resetPassword(
      email: email,
      code: code,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );
  }

  Future<void> changePassword({
    required bool byEmailCode,
    String? currentPassword,
    String? emailCode,
    required String newPassword,
    required String confirmPassword,
  }) async {
    state = await _gateway.changePassword(
      byEmailCode: byEmailCode,
      currentPassword: currentPassword,
      emailCode: emailCode,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );
  }

  Future<void> logoutOtherDevices() async {
    state = await _gateway.logoutOtherDevices();
  }

  Future<void> logout() async {
    state = await _gateway.logout();
  }

  Future<void> deleteAccount({required String code}) async {
    state = await _gateway.deleteAccount(code: code);
  }
}
