import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';

import '../../models/enums.dart';
import '../../models/import_models.dart';
import '../../utils/format_utils.dart';
import 'xlsx_table_reader.dart';

/// 第三方账单文件纯 Dart 解析适配器接口（同时原生支持 `.xlsx` 与 `.csv`）。
abstract interface class BillImportAdapter {
  BillSource get source;

  /// 解析原始文件字节（自动识别 `.xlsx` Excel 工作簿与 `.csv` 文本）。
  CsvParseResult parseBytes(Uint8List bytes, {String? fileName});

  /// 直接解析 CSV 文本字符串（单测与文本导入便捷入口）。
  CsvParseResult parse(String rawCsvContent);
}

/// 三源账单适配器注册入口（小米钱包 / 鲨鱼记账 / 通用表格）。
abstract final class BillImportAdapters {
  static final Map<BillSource, BillImportAdapter> _adapters = {
    BillSource.importXiaomi: const XiaomiWalletCsvAdapter(),
    BillSource.importShark: const SharkAccountingCsvAdapter(),
    BillSource.importGeneric: const GenericCsvAdapter(),
  };

  static BillImportAdapter forSource(BillSource source) =>
      _adapters[source] ?? const GenericCsvAdapter();
}

/// 小米钱包账单适配器（`import_xiaomi`）。
///
/// 1:1 适配小米钱包真实导出的 `.xlsx` 6 列格式：
/// `账单日期 | 记账分类 | 分类子类 | 收支类型 | 备注 | 金额`
/// 同时向后兼容带前置说明行与支付方式/交易对方列的 CSV 导出格式。
class XiaomiWalletCsvAdapter implements BillImportAdapter {
  const XiaomiWalletCsvAdapter();

  @override
  BillSource get source => BillSource.importXiaomi;

  @override
  CsvParseResult parseBytes(Uint8List bytes, {String? fileName}) {
    final rows = _TableExtractor.extractRows(bytes, fileName: fileName);
    return _parseRows(rows);
  }

  @override
  CsvParseResult parse(String rawCsvContent) {
    final rows = _TableExtractor.extractCsvRows(rawCsvContent);
    return _parseRows(rows);
  }

  CsvParseResult _parseRows(_ExtractedTable table) {
    if (table.errorMessage != null) {
      return CsvParseResult(
        source: source,
        records: const [],
        skippedRows: 0,
        errorMessage: table.errorMessage,
      );
    }
    return _SharedTableParser.parseRows(
      rows: table.rows,
      source: source,
      timeHeaders: const ['账单日期', '交易时间', '时间', '付款时间', '日期'],
      amountHeaders: const ['金额', '金额(元)', '金额（元）', '交易金额'],
      typeHeaders: const ['收支类型', '收/支', '收支', '交易类型', '类型'],
      categoryHeaders: const ['记账分类', '交易分类', '分类', '类别'],
      subCategoryHeaders: const ['分类子类', '二级分类', '子分类'],
      paymentHeaders: const ['支付方式', '交易方式', '收/付款方式', '账户'],
      merchantHeaders: const ['交易对方', '商户', '商家'],
      remarkHeaders: const ['备注', '商品说明', '商品', '说明'],
      externalRefHeaders: const ['交易单号', '订单号', '商户单号'],
      formatHint: '未识别到小米钱包有效表头（需包含账单日期/交易时间与金额列）',
    );
  }
}

/// 鲨鱼记账账单适配器（`import_shark`），同时支持 `.xlsx` 与 `.csv`。
class SharkAccountingCsvAdapter implements BillImportAdapter {
  const SharkAccountingCsvAdapter();

  @override
  BillSource get source => BillSource.importShark;

  @override
  CsvParseResult parseBytes(Uint8List bytes, {String? fileName}) {
    final rows = _TableExtractor.extractRows(bytes, fileName: fileName);
    return _parseRows(rows);
  }

  @override
  CsvParseResult parse(String rawCsvContent) {
    final rows = _TableExtractor.extractCsvRows(rawCsvContent);
    return _parseRows(rows);
  }

  CsvParseResult _parseRows(_ExtractedTable table) {
    if (table.errorMessage != null) {
      return CsvParseResult(
        source: source,
        records: const [],
        skippedRows: 0,
        errorMessage: table.errorMessage,
      );
    }
    return _SharedTableParser.parseRows(
      rows: table.rows,
      source: source,
      timeHeaders: const ['日期', '账单日期', '时间', '记账时间', '交易时间'],
      amountHeaders: const ['金额', '金额(元)', '金额（元）'],
      typeHeaders: const ['类型', '收支类型', '收支', '收/支'],
      categoryHeaders: const ['类别', '记账分类', '分类', '交易分类'],
      subCategoryHeaders: const ['分类子类', '子分类', '二级分类'],
      paymentHeaders: const ['账户', '支付方式', '付款方式', '渠道'],
      merchantHeaders: const ['商户', '商家', '交易对方'],
      remarkHeaders: const ['备注', '说明', '描述'],
      externalRefHeaders: const ['单号', '交易单号', '编号'],
      formatHint: '未识别到鲨鱼记账有效表头（需包含日期、类型、类别与金额列）',
    );
  }
}

/// 通用表格账单适配器（`import_generic`），兼容 `.xlsx` / `.csv` 与常见中英文表头别名。
class GenericCsvAdapter implements BillImportAdapter {
  const GenericCsvAdapter();

  @override
  BillSource get source => BillSource.importGeneric;

  @override
  CsvParseResult parseBytes(Uint8List bytes, {String? fileName}) {
    final rows = _TableExtractor.extractRows(bytes, fileName: fileName);
    return _parseRows(rows);
  }

  @override
  CsvParseResult parse(String rawCsvContent) {
    final rows = _TableExtractor.extractCsvRows(rawCsvContent);
    return _parseRows(rows);
  }

  CsvParseResult _parseRows(_ExtractedTable table) {
    if (table.errorMessage != null) {
      return CsvParseResult(
        source: source,
        records: const [],
        skippedRows: 0,
        errorMessage: table.errorMessage,
      );
    }
    return _SharedTableParser.parseRows(
      rows: table.rows,
      source: source,
      timeHeaders: const [
        '账单日期',
        '日期',
        '时间',
        '交易时间',
        '记账时间',
        '消费时间',
        'date',
        'time',
        'datetime',
        'occurred_at',
      ],
      amountHeaders: const [
        '金额',
        '金额(元)',
        '金额（元）',
        '交易金额',
        'amount',
        'money',
        'price',
      ],
      typeHeaders: const [
        '收支类型',
        '收支',
        '类型',
        '收/支',
        '交易类型',
        'type',
        'direction',
      ],
      categoryHeaders: const ['记账分类', '分类', '类别', '交易分类', '消费分类', 'category'],
      subCategoryHeaders: const ['分类子类', '子分类', '二级分类', 'subcategory'],
      paymentHeaders: const [
        '支付方式',
        '账户',
        '支付渠道',
        '付款方式',
        'payment',
        'account',
        'payment_method',
      ],
      merchantHeaders: const ['商户', '交易对方', '商家', '对方', 'merchant', 'payee'],
      remarkHeaders: const [
        '备注',
        '说明',
        '商品说明',
        '描述',
        'remark',
        'note',
        'memo',
        'description',
      ],
      externalRefHeaders: const [
        '单号',
        '交易单号',
        '订单号',
        'external_ref',
        'order_id',
      ],
      formatHint: '未识别到有效账单表头（至少需包含日期/时间列与金额列）',
    );
  }
}

class _ExtractedTable {
  const _ExtractedTable({required this.rows, this.errorMessage});

  final List<List<dynamic>> rows;
  final String? errorMessage;
}

/// 统一文件格式探测：自动识别 `.xlsx` Excel 工作簿与 `.csv` 文本并输出二维行列矩阵。
abstract final class _TableExtractor {
  static _ExtractedTable extractRows(Uint8List bytes, {String? fileName}) {
    if (bytes.isEmpty) {
      return const _ExtractedTable(
        rows: [],
        errorMessage: '文件内容为空，请选择有效的 .xlsx 或 .csv 账单文件',
      );
    }

    final lowerName = (fileName ?? '').toLowerCase();
    final isXlsx =
        XlsxTableReader.isXlsxBytes(bytes) || lowerName.endsWith('.xlsx');
    if (isXlsx) {
      try {
        final rows = XlsxTableReader.readFirstSheetRows(bytes);
        if (rows.isEmpty) {
          return const _ExtractedTable(
            rows: [],
            errorMessage: '工作簿为空，未读取到任何表格行',
          );
        }
        return _ExtractedTable(rows: rows);
      } catch (_) {
        return const _ExtractedTable(
          rows: [],
          errorMessage: 'Excel（.xlsx）解析失败，请确认文件未加密且格式完整',
        );
      }
    }

    final rawText = utf8.decode(bytes, allowMalformed: true);
    return extractCsvRows(rawText);
  }

  static _ExtractedTable extractCsvRows(String rawCsvContent) {
    final cleaned = rawCsvContent
        .replaceFirst('\uFEFF', '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (cleaned.isEmpty) {
      return const _ExtractedTable(rows: [], errorMessage: '文件内容为空，请选择有效的账单文件');
    }
    try {
      final rows = const CsvToListConverter(
        eol: '\n',
        shouldParseNumbers: false,
      ).convert(cleaned);
      return _ExtractedTable(rows: rows);
    } catch (_) {
      return const _ExtractedTable(
        rows: [],
        errorMessage: 'CSV 文件解析失败，请确认文件为标准逗号分隔 UTF-8 编码',
      );
    }
  }
}

/// 统一二维表格清洗、动态表头定位、分类子类保留、金额整数分解析与时间换算引擎。
abstract final class _SharedTableParser {
  static CsvParseResult parseRows({
    required List<List<dynamic>> rows,
    required BillSource source,
    required List<String> timeHeaders,
    required List<String> amountHeaders,
    required List<String> typeHeaders,
    required List<String> categoryHeaders,
    required List<String> subCategoryHeaders,
    required List<String> paymentHeaders,
    required List<String> merchantHeaders,
    required List<String> remarkHeaders,
    required List<String> externalRefHeaders,
    required String formatHint,
  }) {
    // 1. 动态扫描前 30 行定位真实表头行（兼容前置账单汇总说明行）
    var headerRowIndex = -1;
    var timeIdx = -1;
    var amountIdx = -1;
    var typeIdx = -1;
    var categoryIdx = -1;
    var subCategoryIdx = -1;
    var paymentIdx = -1;
    var merchantIdx = -1;
    var remarkIdx = -1;
    var externalRefIdx = -1;

    final scanLimit = rows.length < 30 ? rows.length : 30;
    for (var i = 0; i < scanLimit; i++) {
      final cells = rows[i].map(_normalizeHeader).toList();
      final tIdx = _findHeaderIndex(cells, timeHeaders);
      final aIdx = _findHeaderIndex(cells, amountHeaders);
      if (tIdx != -1 && aIdx != -1) {
        headerRowIndex = i;
        timeIdx = tIdx;
        amountIdx = aIdx;
        typeIdx = _findHeaderIndex(cells, typeHeaders);
        categoryIdx = _findHeaderIndex(cells, categoryHeaders);
        subCategoryIdx = _findHeaderIndex(cells, subCategoryHeaders);
        paymentIdx = _findHeaderIndex(cells, paymentHeaders);
        merchantIdx = _findHeaderIndex(cells, merchantHeaders);
        remarkIdx = _findHeaderIndex(cells, remarkHeaders);
        externalRefIdx = _findHeaderIndex(cells, externalRefHeaders);
        break;
      }
    }

    if (headerRowIndex == -1) {
      return CsvParseResult(
        source: source,
        records: const [],
        skippedRows: 0,
        errorMessage: formatHint,
      );
    }

    // 2. 逐行解析有效收支记录，保留分类子类到备注（契合两钱单层扁平分类且零信息丢失）
    final records = <ParsedBillRecord>[];
    var skippedRows = 0;

    for (var r = headerRowIndex + 1; r < rows.length; r++) {
      final row = rows[r];
      if (row.every((c) => c.toString().trim().isEmpty)) {
        continue;
      }

      final timeStr = _cellAt(row, timeIdx);
      final amountStr = _cellAt(row, amountIdx);
      final typeStr = _cellAt(row, typeIdx);

      final occurredLocal = _parseDateTime(timeStr);
      final signedCents = MoneyFormatter.parseYuanToCents(amountStr);
      if (occurredLocal == null || signedCents == null || signedCents == 0) {
        skippedRows++;
        continue;
      }

      final txType = _resolveTransactionType(typeStr, signedCents);
      if (txType == null) {
        skippedRows++;
        continue;
      }

      final amountCents = signedCents.abs();
      final primaryCat = _cellAt(row, categoryIdx);
      final subCat = _cellAt(row, subCategoryIdx);
      final rawCat = primaryCat.isNotEmpty ? primaryCat : subCat;
      final rawPm = _cellAt(row, paymentIdx);
      final merchant = _cellAt(row, merchantIdx);
      final baseRemark = _cellAt(row, remarkIdx);
      final extRef = _cellAt(row, externalRefIdx);

      // 若同时存在主分类与分类子类（如「购物」+「超市」），将子类自然并入备注前段避免信息丢失
      String? mergedRemark;
      if (primaryCat.isNotEmpty && subCat.isNotEmpty && subCat != primaryCat) {
        mergedRemark = baseRemark.isEmpty ? subCat : '$subCat · $baseRemark';
      } else {
        mergedRemark = baseRemark.isEmpty ? null : baseRemark;
      }

      records.add(
        ParsedBillRecord(
          transactionType: txType,
          amountCents: amountCents,
          occurredAtUtcMs: occurredLocal.toUtc().millisecondsSinceEpoch,
          rawCategoryName: rawCat,
          rawPaymentMethodName: rawPm,
          source: source,
          merchant: merchant.isEmpty ? null : merchant,
          remark: mergedRemark,
          externalRef: extRef.isEmpty ? null : extRef,
        ),
      );
    }

    if (records.isEmpty) {
      return CsvParseResult(
        source: source,
        records: const [],
        skippedRows: skippedRows,
        errorMessage: '未从文件中解析到任何有效的收支账单记录',
      );
    }

    return CsvParseResult(
      source: source,
      records: records,
      skippedRows: skippedRows,
    );
  }

  static String _normalizeHeader(dynamic raw) {
    return raw.toString().replaceFirst('\uFEFF', '').trim().toLowerCase();
  }

  static int _findHeaderIndex(List<String> normalizedCells, List<String> keys) {
    for (final key in keys) {
      final target = key.toLowerCase();
      final exact = normalizedCells.indexOf(target);
      if (exact != -1) return exact;
    }
    for (final key in keys) {
      final target = key.toLowerCase();
      for (var i = 0; i < normalizedCells.length; i++) {
        if (normalizedCells[i].contains(target)) return i;
      }
    }
    return -1;
  }

  static String _cellAt(List<dynamic> row, int index) {
    if (index < 0 || index >= row.length) return '';
    final value = row[index].toString().trim();
    if (value == '/' || value == '-' || value == '--') return '';
    return value;
  }

  /// 解析收支方向；返回 `null` 表示非收支行（如「不计收支」「转账」「中性交易」）。
  static TransactionType? _resolveTransactionType(
    String rawType,
    int signedCents,
  ) {
    final t = rawType.trim().toLowerCase();
    if (t.isNotEmpty) {
      if (t.contains('不计') ||
          t.contains('中性') ||
          t.contains('转账') ||
          t.contains('transfer') ||
          t.contains('ignore')) {
        return null;
      }
      if (t.contains('收入') ||
          t == '收' ||
          t == 'income' ||
          t == 'in' ||
          t == '+') {
        return TransactionType.income;
      }
      if (t.contains('支出') ||
          t == '支' ||
          t == 'expense' ||
          t == 'out' ||
          t == '-') {
        return TransactionType.expense;
      }
    }
    return signedCents < 0 ? TransactionType.expense : TransactionType.income;
  }

  /// 解析常见中文/ISO 日期时间格式（按设备本地时区构建 [DateTime]）。
  ///
  /// 严格校验月/日/时/分/秒及真实日历存在性（例如拒绝 `2026-02-31` 静默滚动到 `2026-03-03`）。
  static DateTime? _parseDateTime(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final match = RegExp(
      r'^(\d{4})[-/年.](\d{1,2})[-/月.](\d{1,2})日?(?:[ T]+(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?)?(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})?$',
    ).firstMatch(text);
    if (match != null) {
      final year = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      final day = int.tryParse(match.group(3)!);
      final hour = int.tryParse(match.group(4) ?? '0');
      final minute = int.tryParse(match.group(5) ?? '0');
      final second = int.tryParse(match.group(6) ?? '0');
      final tz = match.group(7);
      if (year == null ||
          month == null ||
          day == null ||
          hour == null ||
          minute == null ||
          second == null) {
        return null;
      }
      if (month < 1 ||
          month > 12 ||
          day < 1 ||
          day > 31 ||
          hour < 0 ||
          hour > 23 ||
          minute < 0 ||
          minute > 59 ||
          second < 0 ||
          second > 59) {
        return null;
      }

      // 校验日历合法性（拒绝 2 月 30/31、4 月 31 等溢出日期）
      final calendarCheck = DateTime.utc(year, month, day);
      if (calendarCheck.year != year ||
          calendarCheck.month != month ||
          calendarCheck.day != day) {
        return null;
      }

      if (tz != null && tz.isNotEmpty) {
        final parsed = DateTime.tryParse(text);
        if (parsed != null) {
          return parsed.isUtc ? parsed.toLocal() : parsed;
        }
      }
      return DateTime(year, month, day, hour, minute, second);
    }

    final direct = DateTime.tryParse(text);
    if (direct != null) {
      return direct.isUtc ? direct.toLocal() : direct;
    }
    return null;
  }
}
