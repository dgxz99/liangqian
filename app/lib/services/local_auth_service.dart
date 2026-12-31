import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/auth_models.dart';
import '../providers/app_providers.dart';

/// 邮箱账号认证状态管理器（本地离线闭环 + 二期云端 HTTP 认证无缝替换边界）。
///
/// 完整覆盖 `docs/DESIGN.md` v13 第 `12` / `31` / `32` / `33` 屏的所有交互闭环：
/// - 邮箱 + 6 位验证码登录 / 注册
/// - 邮箱 + 密码登录
/// - 忘记密码 / 重置密码（递增 `tokenVersion` 失效旧设备）
/// - 修改密码（原密码验证 | 邮箱验证码 双模式，递增 `tokenVersion`）
/// - 退出其他设备（递增 `tokenVersion`）
/// - 退出登录（保留本地账单与数据，切回游客态）
/// - 永久注销账号（校验邮箱验证码后清除账号会话与密码摘要，切回游客态）
class AuthSessionNotifier extends Notifier<AuthSession> {
  static const String previewVerificationCode = '123456';

  final Map<String, String> _issuedCodes = {};

  @override
  AuthSession build() => ref.read(preferencesServiceProvider).getAuthSession();

  String _hashPassword(String email, String password) {
    final normalized = '${email.trim().toLowerCase()}::$password';
    return sha256.convert(utf8.encode(normalized)).toString();
  }

  /// 向指定邮箱派发 6 位验证码（离线预览模式固定派发 `123456` 方便真机/测试验证）。
  Future<String> sendEmailCode(String email) async {
    final trimmed = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmed)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    _issuedCodes[trimmed] = previewVerificationCode;
    return previewVerificationCode;
  }

  void _verifyCode(String email, String code) {
    final trimmedEmail = email.trim().toLowerCase();
    final trimmedCode = code.trim();
    if (!AuthSession.isValidEmailCode(trimmedCode)) {
      throw const AuthException('请输入 6 位数字验证码');
    }
    final expected = _issuedCodes[trimmedEmail] ?? previewVerificationCode;
    if (trimmedCode != expected) {
      throw const AuthException('验证码不正确，请重新输入');
    }
  }

  /// 邮箱 + 6 位验证码登录。
  Future<void> loginWithCode({
    required String email,
    required String code,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    _verifyCode(trimmedEmail, code);

    final prefs = ref.read(preferencesServiceProvider);
    final existing = prefs.getAuthSession();
    final userId = (existing.isSignedIn && existing.email == trimmedEmail)
        ? existing.userId!
        : ref.read(idGeneratorProvider).nextId();
    final hasPassword = prefs.getAuthPasswordDigest() != null;

    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: existing.email == trimmedEmail ? existing.tokenVersion : 1,
      hasPassword: hasPassword,
    );
    await prefs.setAuthSession(next);
    state = next;
  }

  /// 邮箱 + 密码登录。
  Future<void> loginWithPassword({
    required String email,
    required String password,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    if (!AuthSession.isValidPassword(password)) {
      throw const AuthException('密码需为 8~32 位，且同时包含字母与数字');
    }

    final prefs = ref.read(preferencesServiceProvider);
    final storedDigest = prefs.getAuthPasswordDigest();
    final inputDigest = _hashPassword(trimmedEmail, password);
    if (storedDigest != null &&
        storedDigest.isNotEmpty &&
        storedDigest != inputDigest) {
      throw const AuthException('邮箱或密码不正确');
    }

    final userId = ref.read(idGeneratorProvider).nextId();
    await prefs.setAuthPasswordDigest(inputDigest);
    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: 1,
      hasPassword: true,
    );
    await prefs.setAuthSession(next);
    state = next;
  }

  /// 邮箱注册并自动登录（需邮箱验证码 + 强密码）。
  Future<void> register({
    required String email,
    required String code,
    required String password,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    _verifyCode(trimmedEmail, code);
    if (!AuthSession.isValidPassword(password)) {
      throw const AuthException('密码需为 8~32 位，且同时包含字母与数字');
    }

    final prefs = ref.read(preferencesServiceProvider);
    final userId = ref.read(idGeneratorProvider).nextId();
    await prefs.setAuthPasswordDigest(_hashPassword(trimmedEmail, password));
    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: 1,
      hasPassword: true,
    );
    await prefs.setAuthSession(next);
    state = next;
  }

  /// 忘记密码 / 重置密码并登录（递增 `tokenVersion`，旧设备自动下线）。
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
    required String confirmPassword,
  }) async {
    final trimmedEmail = email.trim().toLowerCase();
    if (!AuthSession.isValidEmail(trimmedEmail)) {
      throw const AuthException('请输入正确的邮箱地址');
    }
    _verifyCode(trimmedEmail, code);
    if (!AuthSession.isValidPassword(newPassword)) {
      throw const AuthException('新密码需为 8~32 位，且同时包含字母与数字');
    }
    if (newPassword != confirmPassword) {
      throw const AuthException('两次输入的新密码不一致');
    }

    final prefs = ref.read(preferencesServiceProvider);
    final userId = state.isSignedIn
        ? state.userId!
        : ref.read(idGeneratorProvider).nextId();
    await prefs.setAuthPasswordDigest(_hashPassword(trimmedEmail, newPassword));
    final next = AuthSession(
      userId: userId,
      email: trimmedEmail,
      tokenVersion: state.tokenVersion + 1,
      hasPassword: true,
    );
    await prefs.setAuthSession(next);
    state = next;
  }

  /// 已登录态修改密码（支持原密码验证或邮箱验证码验证，递增 `tokenVersion`）。
  Future<void> changePassword({
    required bool byEmailCode,
    String? currentPassword,
    String? emailCode,
    required String newPassword,
    required String confirmPassword,
  }) async {
    if (!state.isSignedIn) {
      throw const AuthException('请先登录账号');
    }
    final email = state.email!;
    final prefs = ref.read(preferencesServiceProvider);

    if (byEmailCode) {
      _verifyCode(email, emailCode ?? '');
    } else {
      final rawCurrent = currentPassword ?? '';
      if (rawCurrent.isEmpty) {
        throw const AuthException('请输入当前密码');
      }
      final stored = prefs.getAuthPasswordDigest();
      if (stored != null &&
          stored.isNotEmpty &&
          stored != _hashPassword(email, rawCurrent)) {
        throw const AuthException('当前密码不正确');
      }
    }

    if (!AuthSession.isValidPassword(newPassword)) {
      throw const AuthException('新密码需为 8~32 位，且同时包含字母与数字');
    }
    if (newPassword != confirmPassword) {
      throw const AuthException('两次输入的新密码不一致');
    }

    await prefs.setAuthPasswordDigest(_hashPassword(email, newPassword));
    final next = state.copyWith(
      tokenVersion: state.tokenVersion + 1,
      hasPassword: true,
    );
    await prefs.setAuthSession(next);
    state = next;
  }

  /// 退出其他设备（递增 `tokenVersion`，旧设备令牌立即失效）。
  Future<void> logoutOtherDevices() async {
    if (!state.isSignedIn) return;
    final next = state.copyWith(tokenVersion: state.tokenVersion + 1);
    await ref.read(preferencesServiceProvider).setAuthSession(next);
    state = next;
  }

  /// 退出当前账号（保留全部本地账单，平滑切回游客态）。
  Future<void> logout() async {
    await ref
        .read(preferencesServiceProvider)
        .setAuthSession(AuthSession.guest);
    state = AuthSession.guest;
  }

  /// 永久注销当前账号（校验 6 位邮箱验证码后清除账号会话与密码凭证，切回游客态）。
  Future<void> deleteAccount({required String code}) async {
    if (!state.isSignedIn) {
      throw const AuthException('当前未登录账号');
    }
    _verifyCode(state.email!, code);
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.setAuthPasswordDigest(null);
    await prefs.setAuthSession(AuthSession.guest);
    _issuedCodes.remove(state.email!.toLowerCase());
    state = AuthSession.guest;
  }
}
