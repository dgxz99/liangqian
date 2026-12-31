import 'input_limits.dart';

/// 记一笔纯整数分加减算式求值器（杜绝 IEEE 754 二进制浮点误差，如 `0.1+0.2=0.30`）。
///
/// 支持：
/// - 连续 `+` / `-` 实时折叠计算（如输入 `20+30` 后再按 `+` 立即算成 `50+`，不堆积冗长连加串）
///   与防重复运算符（连续输入运算符自动替换末尾运算符）；
/// - 单个数字最多保留 2 位小数、整数部分限 9 位以防金额溢出；
/// - 退格与清空；
/// - `hasPendingOperator` 供 4×4 键盘将右下角「完成」键动态切换为 `=`；
/// - `evaluateCents()` 全程以整数分求值并返回精确结果。
class AmountExpressionEvaluator {
  AmountExpressionEvaluator([String initial = '']) : _expression = initial;

  static const int _maxIntegerDigits = InputLimits.maxAmountIntegerDigits;

  String _expression;

  /// 当前原始算式字符串（例如 `18.5+24-2.5`）。
  String get expression => _expression;

  /// 是否尚未输入任何金额。
  bool get isEmpty => _expression.isEmpty;

  /// 是否包含未收口的 `+` 或 `-` 运算符（用于决定键盘右下角显示 `=` 还是 `完成`）。
  bool get hasPendingOperator {
    if (_expression.isEmpty) return false;
    // 跳过可能存在的首位负号（极端情况），仅检查中后段二元运算符
    for (var i = 1; i < _expression.length; i++) {
      final ch = _expression[i];
      if (ch == '+' || ch == '-') return true;
    }
    return false;
  }

  /// 是否超出单笔业务最大金额上限（¥999,999,999.99）。
  bool get isExceedingMax {
    final cents = evaluateCents();
    return cents != null && cents > InputLimits.maxAmountCents;
  }

  /// 是否存在合法且在业务范围内的正数结果。
  bool get isPositiveValid {
    final cents = evaluateCents();
    return cents != null && cents > 0 && cents <= InputLimits.maxAmountCents;
  }

  /// 从已有整数分初始化（编辑账单回填时使用）。
  void setFromCents(int cents) {
    if (cents <= 0) {
      _expression = '';
      return;
    }
    _expression = _formatCentsToToken(cents);
  }

  /// 清空当前算式。
  void clear() {
    _expression = '';
  }

  /// 输入数字键 `0`~`9`。
  void inputDigit(String digit) {
    if (digit.length != 1 ||
        digit.codeUnitAt(0) < 48 ||
        digit.codeUnitAt(0) > 57) {
      return;
    }

    final currentToken = _currentOperand();

    // 若当前操作数已有小数点，限制小数位最多 2 位
    final dotIndex = currentToken.indexOf('.');
    if (dotIndex != -1) {
      final fractionLen = currentToken.length - dotIndex - 1;
      if (fractionLen >= 2) return;
      _expression += digit;
      return;
    }

    // 处理前导零：单独的 `0` 后面再按非零数字时直接替换，按 `0` 忽略
    if (currentToken == '0') {
      if (digit == '0') return;
      _expression = '${_expression.substring(0, _expression.length - 1)}$digit';
      return;
    }

    // 限制整数部分最长 9 位（最大约 9.99 亿元）
    if (currentToken.length >= _maxIntegerDigits) return;
    _expression += digit;
  }

  /// 输入小数点 `.`。
  void inputDecimalPoint() {
    final currentToken = _currentOperand();
    if (currentToken.contains('.')) return;
    if (currentToken.isEmpty) {
      // 刚输入运算符或为空时直接补 `0.`
      _expression += '0.';
    } else {
      _expression += '.';
    }
  }

  /// 输入运算符 `+` 或 `-`。
  ///
  /// 若当前已存在未收口的二元算式（如 `20+30`），按下下一个运算符时会先以纯整数分
  /// 立即实时求值折叠为 `50+`（或 `50-`），避免单行金额栏出现冗长连加串。
  void inputOperator(String op) {
    if (op != '+' && op != '-') return;
    if (_expression.isEmpty) return;

    final last = _expression[_expression.length - 1];
    if (last == '+' || last == '-') {
      // 孤立符号不处理；否则直接替换末尾运算符，防止出现 `10++5` 或 `10+-5`
      if (_expression.length == 1) return;
      _expression = '${_expression.substring(0, _expression.length - 1)}$op';
      return;
    }
    if (last == '.') {
      // 先剥离末尾孤立小数点，避免 `12.+` 或 `20+30.+`
      _expression = _expression.substring(0, _expression.length - 1);
      if (_expression.isEmpty) return;
    }

    if (hasPendingOperator) {
      final cents = evaluateCents();
      if (cents != null) {
        if (cents.abs() > InputLimits.maxAmountCents) {
          return;
        }
        _expression = '${_formatCentsToToken(cents)}$op';
        return;
      }
    }

    _expression += op;
  }

  /// 退格删除最后一个字符。
  void backspace() {
    if (_expression.isEmpty) return;
    _expression = _expression.substring(0, _expression.length - 1);
    if (_expression == '-' || _expression == '+') {
      _expression = '';
    }
  }

  /// 点击 `=` 时将当前算式收口求值为标准金额字符串；返回是否求值成功且结果在 `(0, maxAmountCents]` 范围内。
  bool evaluateInPlace() {
    final cents = evaluateCents();
    if (cents == null || cents <= 0 || cents > InputLimits.maxAmountCents) {
      return false;
    }
    setFromCents(cents);
    return true;
  }

  /// 纯整数分求值当前算式；空算式或语法异常返回 `null`。
  ///
  /// 若末尾带有未写完的运算符（如 `18.5+`），实时预览阶段自动忽略该尾随运算符。
  int? evaluateCents() {
    return evaluateExpressionCents(_expression);
  }

  /// 静态纯函数：直接将任意合法加减算式字符串求值为整数分。
  static int? evaluateExpressionCents(String raw) {
    var expr = raw.replaceAll(' ', '');
    if (expr.isEmpty) return null;

    // 剥离尾随未完成的运算符或孤立小数点
    while (expr.isNotEmpty &&
        (expr.endsWith('+') || expr.endsWith('-') || expr.endsWith('.'))) {
      expr = expr.substring(0, expr.length - 1);
    }
    if (expr.isEmpty) return null;

    int totalCents = 0;
    int sign = 1;
    var index = 0;

    // 兼容可能出现的首位符号
    if (expr[0] == '+') {
      index = 1;
    } else if (expr[0] == '-') {
      sign = -1;
      index = 1;
    }

    var tokenStart = index;
    while (index <= expr.length) {
      final atEnd = index == expr.length;
      final ch = atEnd ? '' : expr[index];
      if (atEnd || ch == '+' || ch == '-') {
        final token = expr.substring(tokenStart, index);
        final tokenCents = _parsePositiveTokenToCents(token);
        if (tokenCents == null) return null;
        totalCents += sign * tokenCents;

        if (!atEnd) {
          sign = ch == '-' ? -1 : 1;
          tokenStart = index + 1;
        }
      }
      index++;
    }

    return totalCents;
  }

  /// 供单行融合输入条展示的实时金额文本（如 `¥0.00`、`¥42.5`、`¥18.5+24`）。
  String get formattedDisplay {
    if (_expression.isEmpty) return '¥0.00';
    return '¥$_expression';
  }

  /// 获取当前最后一个运算符之后的数字片段。
  String _currentOperand() {
    if (_expression.isEmpty) return '';
    for (var i = _expression.length - 1; i >= 0; i--) {
      final ch = _expression[i];
      if (ch == '+' || ch == '-') {
        return _expression.substring(i + 1);
      }
    }
    return _expression;
  }

  /// 将整数分格式化为最简数字串（支持 0 与中间负数，全程整数运算）。
  static String _formatCentsToToken(int cents) {
    if (cents == 0) return '0';
    final isNegative = cents < 0;
    final absCents = cents.abs();
    final yuan = absCents ~/ 100;
    final rem = absCents % 100;
    final String body;
    if (rem == 0) {
      body = '$yuan';
    } else if (rem % 10 == 0) {
      body = '$yuan.${rem ~/ 10}';
    } else {
      body = '$yuan.${rem.toString().padLeft(2, '0')}';
    }
    return isNegative ? '-$body' : body;
  }

  /// 将单个非负数字字符串（最多 2 位小数）精确解析为整数分，全程无浮点参与。
  static int? _parsePositiveTokenToCents(String token) {
    if (token.isEmpty) return null;
    final parts = token.split('.');
    if (parts.length > 2) return null;

    final intPartStr = parts[0].isEmpty ? '0' : parts[0];
    final intPart = int.tryParse(intPartStr);
    if (intPart == null || intPart < 0) return null;

    var fracCents = 0;
    if (parts.length == 2) {
      final fracStr = parts[1];
      if (fracStr.length > 2) return null;
      if (fracStr.isNotEmpty) {
        final padded = fracStr.padRight(2, '0');
        final parsed = int.tryParse(padded);
        if (parsed == null || parsed < 0) return null;
        fracCents = parsed;
      }
    }
    return intPart * 100 + fracCents;
  }
}
