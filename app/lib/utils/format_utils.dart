import 'input_limits.dart';

/// 整数分金额格式化与解析工具（全链路禁止浮点数算金额，杜绝精度漂移）。
abstract final class MoneyFormatter {
  /// 将整数分格式化为千分位两位小数字符串，例如 `1650000` -> `16,500.00`。
  ///
  /// - [withSymbol]：是否附加人民币符号 `¥`。
  /// - [showSign]：正数时是否强制显示 `+` 号。
  /// - [signedExpense]：是否强制按支出展示负号 `-`。
  static String formatCents(
    int cents, {
    bool withSymbol = false,
    bool showSign = false,
    bool signedExpense = false,
  }) {
    // 1. 拆分符号、整数元与两位分
    final isNegative = cents < 0;
    final absCents = cents.abs();
    final yuan = absCents ~/ 100;
    final fen = absCents % 100;

    // 2. 整数部分每 3 位插入千分位逗号，小数部分固定补齐 2 位
    final yuanStr = _formatWithCommas(yuan);
    final fenStr = fen.toString().padLeft(2, '0');
    final number = '$yuanStr.$fenStr';

    // 3. 拼装符号与币种前缀（0 分不附加负号）
    final prefix = StringBuffer();
    if (isNegative || (signedExpense && cents != 0)) {
      prefix.write('-');
    } else if (showSign && cents > 0) {
      prefix.write('+');
    }
    if (withSymbol) {
      prefix.write('¥');
    }
    return '$prefix$number';
  }

  /// 支持的最大金额（整数元上界，与业务金额上限 ¥999,999,999.99 对齐）。
  static const int _maxSafeYuan = InputLimits.maxAmountYuan;

  /// 将“元”字符串（如 `"32.5"`、`"¥1,200.05"`）纯字符串解析为整数分。
  ///
  /// 若小数位超过 2 位（常见于第三方账单导出），对第 3 位做四舍五入；
  /// 解析失败或超出安全整数范围返回 `null`。
  static int? parseYuanToCents(String raw) {
    // 1. 清洗常见货币符号、千分位逗号与空白
    final cleaned = raw
        .trim()
        .replaceAll('¥', '')
        .replaceAll('￥', '')
        .replaceAll(',', '')
        .replaceAll(' ', '');
    if (cleaned.isEmpty) return null;

    // 2. 提取正负号
    var sign = 1;
    var body = cleaned;
    if (body.startsWith('-')) {
      sign = -1;
      body = body.substring(1);
    } else if (body.startsWith('+')) {
      body = body.substring(1);
    }
    if (body.isEmpty) return null;

    // 3. 拆分整数部分与小数部分，严格校验纯数字并拒绝孤立 `.`
    final parts = body.split('.');
    if (parts.length > 2) return null;

    final rawIntPart = parts[0];
    var fracPartStr = parts.length == 2 ? parts[1] : '';
    if (rawIntPart.isEmpty && fracPartStr.isEmpty) return null;

    final intPartStr = rawIntPart.isEmpty ? '0' : rawIntPart;
    if (!RegExp(r'^\d+$').hasMatch(intPartStr)) return null;
    if (fracPartStr.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracPartStr)) {
      return null;
    }

    final yuan = int.tryParse(intPartStr);
    if (yuan == null || yuan > _maxSafeYuan) return null;

    // 4. 小数位超过 2 位时按第 3 位四舍五入转整数分
    if (fracPartStr.length > 2) {
      final thirdDigit = int.tryParse(fracPartStr[2]);
      final fen = int.tryParse(fracPartStr.substring(0, 2));
      if (thirdDigit == null || fen == null) return null;
      final base = yuan * 100 + fen;
      final roundedAbs = thirdDigit >= 5 ? base + 1 : base;
      if (roundedAbs > InputLimits.maxAmountCents) return null;
      return sign * roundedAbs;
    }

    // 5. 不足 2 位右补零后合并计算总分数
    final paddedFrac = fracPartStr.padRight(2, '0');
    final fen = int.tryParse(paddedFrac);
    if (fen == null) return null;
    final totalAbs = yuan * 100 + fen;
    if (totalAbs > InputLimits.maxAmountCents) return null;
    return sign * totalAbs;
  }

  /// 为非负整数添加千分位逗号。
  static String _formatWithCommas(int value) {
    final digits = value.toString();
    if (digits.length <= 3) return digits;
    final buffer = StringBuffer();
    final remainder = digits.length % 3;
    if (remainder > 0) {
      buffer.write(digits.substring(0, remainder));
      if (digits.length > remainder) buffer.write(',');
    }
    for (var i = remainder; i < digits.length; i += 3) {
      buffer.write(digits.substring(i, i + 3));
      if (i + 3 < digits.length) buffer.write(',');
    }
    return buffer.toString();
  }
}

/// 左闭右开 `[startUtcMs, endUtcMs)` 的 UTC 毫秒时间区间。
typedef UtcRangeMs = ({int startUtcMs, int endUtcMs});

/// 本地时区自然日/月/年与数据库 UTC 毫秒时间戳之间的边界换算工具。
///
/// 数据库统一存 UTC Epoch 毫秒，所有按月、按年查询和按日分组必须先按设备本地时区
/// 计算边界再转 UTC，避免东八区等时区在零点前后发生跨日/跨月错位。
abstract final class DateTimeBoundary {
  static const _weekdaysCn = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

  /// 计算设备本地自然月 `[月初 00:00, 次月初 00:00)` 对应的 UTC 毫秒区间。
  static UtcRangeMs monthRangeUtcMs(int year, int month) {
    final startLocal = DateTime(year, month, 1);
    final endLocal = DateTime(year, month + 1, 1);
    return (
      startUtcMs: startLocal.toUtc().millisecondsSinceEpoch,
      endUtcMs: endLocal.toUtc().millisecondsSinceEpoch,
    );
  }

  /// 计算设备本地自然年 `[年初 00:00, 次年初 00:00)` 对应的 UTC 毫秒区间。
  static UtcRangeMs yearRangeUtcMs(int year) {
    final startLocal = DateTime(year, 1, 1);
    final endLocal = DateTime(year + 1, 1, 1);
    return (
      startUtcMs: startLocal.toUtc().millisecondsSinceEpoch,
      endUtcMs: endLocal.toUtc().millisecondsSinceEpoch,
    );
  }

  /// 返回指定自然月的总天数（自动处理闰年 2 月）。
  static int daysInMonth(int year, int month) {
    return DateTime(year, month + 1, 0).day;
  }

  /// 生成 `YYYY-MM` 格式的月份键（同步用于预算 `budget_scope_key`）。
  static String formatMonthKey(int year, int month) {
    return '$year-${month.toString().padLeft(2, '0')}';
  }

  /// 解析 `YYYY-MM` 月份键为年与月。
  static ({int year, int month}) parseMonthKey(String monthKey) {
    final parts = monthKey.split('-');
    return (year: int.parse(parts[0]), month: int.parse(parts[1]));
  }

  /// 对 `YYYY-MM` 月份键增减指定月数，自动处理跨年进位/借位。
  static String shiftMonthKey(String monthKey, int deltaMonths) {
    final parsed = parseMonthKey(monthKey);
    final shifted = DateTime(parsed.year, parsed.month + deltaMonths, 1);
    return formatMonthKey(shifted.year, shifted.month);
  }

  /// 格式化中文年月标题，例如 `2026年12月`。
  static String formatMonthCn(int year, int month) => '$year年$month月';

  /// 将 `YYYY-MM` 格式化为中文年月标题。
  static String formatMonthKeyCn(String monthKey) {
    final parsed = parseMonthKey(monthKey);
    return formatMonthCn(parsed.year, parsed.month);
  }

  /// 将 UTC 毫秒转为设备本地自然日键 `YYYY-MM-DD`，用于流水按日分组。
  static String localDateKeyFromUtcMs(int utcMs) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      utcMs,
      isUtc: true,
    ).toLocal();
    return formatLocalDateKey(local);
  }

  /// 将本地 [DateTime] 格式化为 `YYYY-MM-DD`。
  static String formatLocalDateKey(DateTime local) {
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// 将 UTC 毫秒转为设备本地月份键 `YYYY-MM`。
  static String localMonthKeyFromUtcMs(int utcMs) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      utcMs,
      isUtc: true,
    ).toLocal();
    return formatMonthKey(local.year, local.month);
  }

  /// 将 UTC 毫秒转为本地 `HH:mm` 时间文本。
  static String localTimeLabelFromUtcMs(int utcMs) {
    final local = DateTime.fromMillisecondsSinceEpoch(
      utcMs,
      isUtc: true,
    ).toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  /// 将 UTC 毫秒归一化到分钟级字符串 `YYYY-MM-DD HH:mm`（UTC），用于生成导入防重指纹 `dedup_hash`。
  static String utcMinuteKeyFromUtcMs(int utcMs) {
    final utc = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true);
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    final hh = utc.hour.toString().padLeft(2, '0');
    final mm = utc.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  /// 将 `YYYY-MM-DD` 格式化为日分组标题，例如 `12月29日 周二`。
  static String formatDayHeaderCn(String localDateKey) {
    final parts = localDateKey.split('-');
    final local = DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    final weekday = _weekdaysCn[local.weekday - 1];
    return '${local.month}月${local.day}日 $weekday';
  }
}
