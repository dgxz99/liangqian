import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/utils/format_utils.dart';
import 'package:liangqian/utils/id_generator.dart';
import 'package:liangqian/utils/input_limits.dart';

void main() {
  group('UuidV7Generator', () {
    test('生成符合 RFC 9562 且字典序单调递增的 36 位 UUIDv7', () {
      final generator = UuidV7Generator();
      final ids = List.generate(50, (_) => generator.nextId());

      final uuidV7Regex = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      for (final id in ids) {
        expect(id.length, 36);
        expect(uuidV7Regex.hasMatch(id), isTrue, reason: '非法 UUIDv7: $id');
      }

      // 连续生成的 ID 必须严格递增且无重复
      for (var i = 1; i < ids.length; i++) {
        expect(ids[i].compareTo(ids[i - 1]), greaterThan(0));
      }
      expect(ids.toSet().length, ids.length);
    });
  });

  group('MoneyFormatter', () {
    test('整数分格式化支持千分位、币种符号与正负号', () {
      expect(MoneyFormatter.formatCents(0), '0.00');
      expect(MoneyFormatter.formatCents(5), '0.05');
      expect(MoneyFormatter.formatCents(3250), '32.50');
      expect(MoneyFormatter.formatCents(1650000), '16,500.00');
      expect(MoneyFormatter.formatCents(3250, withSymbol: true), '¥32.50');
      expect(
        MoneyFormatter.formatCents(3250, showSign: true, withSymbol: true),
        '+¥32.50',
      );
      expect(MoneyFormatter.formatCents(-12500, withSymbol: true), '-¥125.00');
      expect(MoneyFormatter.formatCents(0, signedExpense: true), '0.00');
      expect(MoneyFormatter.formatCents(100, signedExpense: true), '-1.00');
    });

    test('元字符串解析为整数分无浮点误差且安全拦截异常输入与大数溢出', () {
      expect(MoneyFormatter.parseYuanToCents('32.50'), 3250);
      expect(MoneyFormatter.parseYuanToCents('32.5'), 3250);
      expect(MoneyFormatter.parseYuanToCents('¥1,200.05'), 120005);
      expect(MoneyFormatter.parseYuanToCents('0.1'), 10);
      expect(MoneyFormatter.parseYuanToCents('0.2'), 20);
      expect(MoneyFormatter.parseYuanToCents('19.99'), 1999);
      expect(MoneyFormatter.parseYuanToCents('10.005'), 1001);
      expect(MoneyFormatter.parseYuanToCents('abc'), isNull);
      expect(MoneyFormatter.parseYuanToCents(''), isNull);
      expect(MoneyFormatter.parseYuanToCents('.'), isNull);
      expect(MoneyFormatter.parseYuanToCents('-.'), isNull);
      expect(MoneyFormatter.parseYuanToCents('999999999.99'), 99999999999);
      expect(MoneyFormatter.parseYuanToCents('999999999.999'), isNull);
      expect(MoneyFormatter.parseYuanToCents('1000000000'), isNull);
      expect(
        MoneyFormatter.parseYuanToCents('99999999999999999999.999'),
        isNull,
      );
      expect(MoneyFormatter.parseYuanToCents('99999999999999999'), isNull);
    });
  });

  group('InputLimits 清洗与格式化工具', () {
    test('单行/多行清洗剔除控制字符并按 Unicode 码点安全截断（不切破 Emoji）', () {
      expect(
        InputLimits.sanitizeSingleLine('  餐\r\n饮\t\x00美食  ', maxLength: 6),
        '餐 饮 美食',
      );
      // 3 个 Emoji 码点（UTF-16 长度为 6），按码点截断为 2 仍保持完整 Emoji
      expect(InputLimits.clampCodePoints('🍜☕🍰', 2), '🍜☕');
      expect(
        InputLimits.sanitizeNullableSingleLine('   \r\n\t  ', maxLength: 16),
        isNull,
      );
      expect(
        InputLimits.sanitizeMultiline('第一行\r\n第二行\x07', maxLength: 20),
        '第一行\n第二行',
      );
    });

    test('decimalAmountFormatter 限制 9 位整数 + 2 位小数并支持首位小数点补零', () {
      final formatter = InputLimits.decimalAmountFormatter();
      TextEditingValue apply(String oldText, String newText) =>
          formatter.formatEditUpdate(
            TextEditingValue(text: oldText),
            TextEditingValue(text: newText),
          );

      expect(apply('', '.').text, '0.');
      expect(apply('', '999999999.99').text, '999999999.99');
      expect(apply('999999999', '9999999999').text, '999999999');
      expect(apply('12.34', '12.345').text, '12.34');
      expect(apply('12', '12a').text, '12');
    });
  });

  group('DateTimeBoundary', () {
    test('正确换算本地自然月 UTC 毫秒区间及跨零点边界', () {
      final range = DateTimeBoundary.monthRangeUtcMs(2026, 12);
      final decStartLocal = DateTime(2026, 12, 1, 0, 0, 0);
      final decEndInclusive = DateTime(2026, 12, 31, 23, 59, 59, 999);
      final janStartLocal = DateTime(2027, 1, 1, 0, 0, 0);

      expect(decStartLocal.toUtc().millisecondsSinceEpoch, range.startUtcMs);
      expect(
        decEndInclusive.toUtc().millisecondsSinceEpoch,
        lessThan(range.endUtcMs),
      );
      expect(janStartLocal.toUtc().millisecondsSinceEpoch, range.endUtcMs);

      expect(
        DateTimeBoundary.localDateKeyFromUtcMs(
          decStartLocal.toUtc().millisecondsSinceEpoch,
        ),
        '2026-12-01',
      );
      expect(
        DateTimeBoundary.localDateKeyFromUtcMs(
          decEndInclusive.toUtc().millisecondsSinceEpoch,
        ),
        '2026-12-31',
      );
    });

    test('支持跨年切月与中文日期标题格式化', () {
      expect(DateTimeBoundary.shiftMonthKey('2026-12', 1), '2027-01');
      expect(DateTimeBoundary.shiftMonthKey('2026-01', -1), '2025-12');
      expect(DateTimeBoundary.formatMonthKeyCn('2026-12'), '2026年12月');
      expect(DateTimeBoundary.formatDayHeaderCn('2026-12-29'), '12月29日 周二');
    });
  });
}
