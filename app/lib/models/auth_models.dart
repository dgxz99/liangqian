import '../utils/input_limits.dart';

/// 邮箱账号认证会话状态模型（支持本地离线预览与二期云端 JWT 无缝切换）。
class AuthSession {
  const AuthSession({
    this.userId,
    this.email,
    this.tokenVersion = 1,
    this.hasPassword = false,
  });

  static const guest = AuthSession();

  final String? userId;
  final String? email;
  final int tokenVersion;
  final bool hasPassword;

  bool get isSignedIn =>
      userId != null &&
      userId!.isNotEmpty &&
      email != null &&
      email!.isNotEmpty;

  /// 返回脱敏后的邮箱文本（例如 `linqingqian@example.com` -> `lin***@example.com`）。
  String get maskedEmail => maskEmail(email ?? '');

  AuthSession copyWith({
    String? userId,
    String? email,
    int? tokenVersion,
    bool? hasPassword,
  }) {
    return AuthSession(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      tokenVersion: tokenVersion ?? this.tokenVersion,
      hasPassword: hasPassword ?? this.hasPassword,
    );
  }

  /// 对邮箱执行脱敏展示。
  static String maskEmail(String raw) {
    final trimmed = raw.trim();
    final at = trimmed.indexOf('@');
    if (at <= 0 || at == trimmed.length - 1) return trimmed;
    final local = trimmed.substring(0, at);
    final domain = trimmed.substring(at);
    final keep = local.length >= 3 ? 3 : 1;
    return '${local.substring(0, keep)}***$domain';
  }

  /// 校验标准邮箱格式（RFC 5321 上限 254 字符，不允许含空白字符）。
  static bool isValidEmail(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > InputLimits.emailMax) return false;
    return RegExp(r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$')
        .hasMatch(trimmed);
  }

  /// 校验密码强度：8~32 位可见 ASCII 字符（不含空格与中文/全角），同时包含字母与数字。
  static bool isValidPassword(String raw) {
    if (!InputLimits.passwordVisibleAsciiRegex.hasMatch(raw)) return false;
    final hasLetter = RegExp(r'[A-Za-z]').hasMatch(raw);
    final hasDigit = RegExp(r'\d').hasMatch(raw);
    return hasLetter && hasDigit;
  }

  /// 校验 6 位纯数字邮箱验证码。
  static bool isValidEmailCode(String raw) {
    return RegExp(r'^\d{6}$').hasMatch(raw.trim());
  }
}

/// 账号认证表单校验或执行失败异常。
class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}
