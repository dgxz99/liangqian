import 'package:flutter/services.dart';

/// 全局输入长度、字符格式与金额业务边界单一事实来源（前后端校验基线）。
///
/// 采用两层分工：
/// - **UI 软上限（`*UiMax`）**：面向移动端窄屏排版防截断（如 4 列分类格 8 字、支付胶囊 12 字）；
/// - **存储/后端硬上限（`*DbMax` 与认证/金额硬规则）**：与二期 Spring Boot 4 + PostgreSQL DDL
///   一一对齐，确保本地落盘、第三方账单导入与未来多端云同步永不因超长或非法字符失败。
abstract final class InputLimits {
  // ── 1. 账号认证与安全（前后端强一致硬规则） ────────────────────────────
  static const int emailMax = 254;
  static const int passwordMin = 8;
  static const int passwordMax = 32;
  static const int emailCodeLength = 6;

  /// 密码仅允许可见 ASCII 字符（`!`~`~`，不含空格、换行、控制字符与全角/中文）。
  static final RegExp passwordVisibleAsciiRegex = RegExp(
    r'^[\x21-\x7E]{8,32}$',
  );

  static const String passwordRuleHint = '8~32 位英文/数字/符号（不含空格），需含字母与数字';
  static const String passwordRuleError =
      '密码需为 8~32 位可见英文/数字/符号（不含空格），且同时包含字母与数字';

  // ── 2. 金额业务硬上限（前后端强一致硬规则） ──────────────────────────────
  static const int maxAmountIntegerDigits = 9;
  static const int maxAmountYuan = 999999999;
  static const int maxAmountCents = 99999999999; // ¥999,999,999.99

  // ── 3. 移动端 UI 录入软上限（面向窄屏排版优化） ──────────────────────────
  static const int nicknameUiMax = 24;
  static const int bioUiMax = 40;
  static const int bookNameUiMax = 16;
  static const int categoryNameUiMax = 8;
  static const int paymentMethodNameUiMax = 12;
  static const int billRemarkUiMax = 120;
  static const int billMerchantUiMax = 40;
  static const int searchKeywordUiMax = 60;

  // ── 4. 存储层 / 后端 PostgreSQL DDL 硬上限 ───────────────────────────────
  static const int nicknameDbMax = 64;
  static const int bioDbMax = 200;
  static const int bookNameDbMax = 128;
  static const int bookDescriptionDbMax = 512;
  static const int categoryNameDbMax = 64;
  static const int paymentMethodNameDbMax = 64;
  static const int billMerchantDbMax = 128;
  static const int billRemarkDbMax = 512;
  static const int billExternalRefDbMax = 128;
  static const int importFileNameDbMax = 255;

  static final RegExp _singleLineWhitespaceRegex = RegExp(r'[\r\n\t]+');
  static final RegExp _singleLineControlRegex = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _multilineControlRegex = RegExp(
    r'[\x00-\x09\x0B\x0C\x0E-\x1F\x7F]',
  );
  static final RegExp _decimalAmountRegex = RegExp(r'^\d{0,9}(\.\d{0,2})?$');

  // ── 5. 常用 TextInputFormatter ──────────────────────────────────────────

  /// 邮箱输入：禁止空白字符并限制 254 字符。
  static List<TextInputFormatter> emailFormatters() => [
    FilteringTextInputFormatter.deny(RegExp(r'\s')),
    LengthLimitingTextInputFormatter(emailMax),
  ];

  /// 密码输入：仅允许可见 ASCII（拦截空格、换行与中文全角）并限制 32 位。
  static List<TextInputFormatter> passwordFormatters() => [
    FilteringTextInputFormatter.allow(RegExp(r'[\x21-\x7E]')),
    LengthLimitingTextInputFormatter(passwordMax),
  ];

  /// 邮箱验证码输入：6 位纯数字。
  static List<TextInputFormatter> emailCodeFormatters() => [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(emailCodeLength),
  ];

  /// 单行文本输入：禁止换行符并限制最大字符数。
  static List<TextInputFormatter> singleLineFormatters(int maxLength) => [
    FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
    LengthLimitingTextInputFormatter(maxLength),
  ];

  /// 预算等非负小数金额输入：最多 9 位整数 + 2 位小数（上限 ¥999,999,999.99）。
  static TextInputFormatter decimalAmountFormatter() {
    return TextInputFormatter.withFunction((oldValue, newValue) {
      final text = newValue.text;
      if (text.isEmpty) return newValue;
      // 允许用户直接点 `.` 自动补齐 `0.`
      if (text == '.') {
        return const TextEditingValue(
          text: '0.',
          selection: TextSelection.collapsed(offset: 2),
        );
      }
      if (_decimalAmountRegex.hasMatch(text)) {
        return newValue;
      }
      return oldValue;
    });
  }

  // ── 6. 文本清洗与 Unicode 码点安全截断（与 PostgreSQL varchar(N) 一致） ──

  /// 按 Unicode 码点安全截断字符串，避免切断 UTF-16 代理对（如 Emoji）。
  static String clampCodePoints(String value, int maxLength) {
    if (maxLength <= 0 || value.isEmpty) return '';
    final runes = value.runes;
    if (runes.length <= maxLength) return value;
    return String.fromCharCodes(runes.take(maxLength));
  }

  /// 清洗单行文本（昵称/账本名/分类名/支付方式/商户/文件名）：替换换行制表符、剔除控制字符并安全截断。
  static String sanitizeSingleLine(String raw, {int? maxLength}) {
    final cleaned = raw
        .replaceAll(_singleLineWhitespaceRegex, ' ')
        .replaceAll(_singleLineControlRegex, '')
        .trim();
    if (maxLength == null) return cleaned;
    return clampCodePoints(cleaned, maxLength).trim();
  }

  /// 清洗可空单行文本，空串返回 `null`。
  static String? sanitizeNullableSingleLine(String? raw, {int? maxLength}) {
    if (raw == null) return null;
    final cleaned = sanitizeSingleLine(raw, maxLength: maxLength);
    return cleaned.isEmpty ? null : cleaned;
  }

  /// 清洗多行文本（简介/账本描述/备注）：归一化换行、剔除非换行控制字符并安全截断。
  static String sanitizeMultiline(String raw, {int? maxLength}) {
    final cleaned = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_multilineControlRegex, '')
        .trim();
    if (maxLength == null) return cleaned;
    return clampCodePoints(cleaned, maxLength).trim();
  }

  /// 清洗可空多行文本，空串返回 `null`。
  static String? sanitizeNullableMultiline(String? raw, {int? maxLength}) {
    if (raw == null) return null;
    final cleaned = sanitizeMultiline(raw, maxLength: maxLength);
    return cleaned.isEmpty ? null : cleaned;
  }
}
