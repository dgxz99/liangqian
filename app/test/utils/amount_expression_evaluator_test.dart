import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/utils/amount_expression_evaluator.dart';

void main() {
  group('AmountExpressionEvaluator 纯整数分加减算式求值器', () {
    test('0.1 + 0.2 严格等于 30 分，无 IEEE 754 浮点误差', () {
      expect(AmountExpressionEvaluator.evaluateExpressionCents('0.1+0.2'), 30);
      expect(
        AmountExpressionEvaluator.evaluateExpressionCents('18.5+24-2.5'),
        4000,
      );
      expect(
        AmountExpressionEvaluator.evaluateExpressionCents('99.99+0.01'),
        10000,
      );
    });

    test('支持连续按键输入、小数点最多 2 位、退格与重复运算符替换', () {
      final calc = AmountExpressionEvaluator();
      calc.inputDigit('1');
      calc.inputDigit('8');
      calc.inputDecimalPoint();
      calc.inputDigit('5');
      calc.inputDigit('9');
      calc.inputDigit('7'); // 第 3 位小数被拦截
      expect(calc.expression, '18.59');

      calc.inputOperator('+');
      calc.inputOperator('-'); // 连续运算符替换末尾符号
      expect(calc.expression, '18.59-');
      expect(calc.hasPendingOperator, isTrue);
      // 尾随未完成运算符时，实时求值自动忽略尾随符号
      expect(calc.evaluateCents(), 1859);

      calc.inputDigit('8');
      calc.inputDecimalPoint();
      calc.inputDigit('5');
      calc.inputDigit('9');
      expect(calc.evaluateCents(), 1000);

      // 按 = 原地收口求值
      expect(calc.evaluateInPlace(), isTrue);
      expect(calc.expression, '10');
      expect(calc.hasPendingOperator, isFalse);

      // 退格与清空
      calc.backspace();
      expect(calc.expression, '1');
      calc.clear();
      expect(calc.isEmpty, isTrue);
      expect(calc.evaluateCents(), isNull);
    });

    test('连续按运算符时立即实时计算折叠（如 20+30 再按 + 变成 50+）', () {
      final calc = AmountExpressionEvaluator();
      for (final d in ['2', '0']) {
        calc.inputDigit(d);
      }
      calc.inputOperator('+');
      for (final d in ['3', '0']) {
        calc.inputDigit(d);
      }
      expect(calc.expression, '20+30');

      // 按第二个 `+` 时立即算出 50+
      calc.inputOperator('+');
      expect(calc.expression, '50+');

      // 继续输入 50 再按 `-` 时立即算出 100-
      for (final d in ['5', '0']) {
        calc.inputDigit(d);
      }
      calc.inputOperator('-');
      expect(calc.expression, '100-');

      // 小数精度 0.1 + 0.2 再按 + 应严格折叠为 0.3+
      calc.clear();
      for (final ch in ['0', '.', '1', '+', '0', '.', '2', '+']) {
        if (ch == '.') {
          calc.inputDecimalPoint();
        } else if (ch == '+') {
          calc.inputOperator('+');
        } else {
          calc.inputDigit(ch);
        }
      }
      expect(calc.expression, '0.3+');

      // 中间结果为 0 或负数时也支持继续运算至正数
      calc.clear();
      for (final ch in ['2', '0', '-', '3', '0', '+', '5', '0']) {
        if (ch == '+' || ch == '-') {
          calc.inputOperator(ch);
        } else {
          calc.inputDigit(ch);
        }
      }
      expect(calc.expression, '-10+50');
      expect(calc.evaluateInPlace(), isTrue);
      expect(calc.expression, '40');
    });

    test('拦截零值、负数及超出 ¥999,999,999.99 上限的连加算式', () {
      final calc = AmountExpressionEvaluator('10-15');
      expect(calc.evaluateCents(), -500);
      expect(calc.isPositiveValid, isFalse);
      expect(calc.evaluateInPlace(), isFalse);

      final zero = AmountExpressionEvaluator('5.5-5.5');
      expect(zero.evaluateCents(), 0);
      expect(zero.isPositiveValid, isFalse);

      final overflow = AmountExpressionEvaluator('999999999+1');
      expect(overflow.isExceedingMax, isTrue);
      expect(overflow.isPositiveValid, isFalse);
      expect(overflow.evaluateInPlace(), isFalse);
      overflow.inputOperator('+');
      expect(overflow.expression, '999999999+1');
    });

    test('setFromCents 精确回填整数分金额', () {
      final calc = AmountExpressionEvaluator();
      calc.setFromCents(4250);
      expect(calc.expression, '42.5');
      calc.setFromCents(4205);
      expect(calc.expression, '42.05');
      calc.setFromCents(10000);
      expect(calc.expression, '100');
    });
  });
}
