import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/bill_models.dart';
import '../utils/format_utils.dart';

/// 账单导出文件格式（原生支持 Excel `.xlsx` 与带 BOM 的 `.csv`）。
enum ExportFileFormat {
  xlsx('xlsx', 'Excel (.xlsx)', 'WPS / Excel 直接打开，推荐'),
  csv('csv', 'CSV (.csv)', 'UTF-8 BOM 通用纯文本表格');

  const ExportFileFormat(this.extension, this.label, this.description);
  final String extension;
  final String label;
  final String description;
}

/// 100% 本地纯 Dart 账单导出服务（零网络、零外部原生依赖）。
///
/// 导出表头：`账单日期 | 记账分类 | 收支类型 | 金额 | 支付方式 | 商户 | 备注`，
/// 同时完全兼容本应用「通用表格」导入适配器，支持完整无损往返。
class BillExportService {
  const BillExportService();

  static const List<String> headers = [
    '账单日期',
    '记账分类',
    '收支类型',
    '金额',
    '支付方式',
    '商户',
    '备注',
  ];

  /// 将账单列表编码为标准 `.xlsx` 工作簿字节流。
  Uint8List encodeXlsx(List<BillListItem> items) {
    final rows = <List<_XlsxCell>>[
      [for (final h in headers) _XlsxCell.text(h)],
      for (final item in items) _toXlsxRow(item),
    ];

    final sheetXml = _buildSheetXml(rows);
    final archive = Archive()
      ..addFile(_utf8File('[Content_Types].xml', _contentTypesXml))
      ..addFile(_utf8File('_rels/.rels', _rootRelsXml))
      ..addFile(_utf8File('xl/workbook.xml', _workbookXml))
      ..addFile(_utf8File('xl/_rels/workbook.xml.rels', _workbookRelsXml))
      ..addFile(_utf8File('xl/worksheets/sheet1.xml', sheetXml));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// 将账单列表编码为 UTF-8 BOM `.csv` 字节流（兼容 Windows Excel 中文不乱码）。
  Uint8List encodeCsv(List<BillListItem> items) {
    final buf = StringBuffer('\uFEFF');
    buf.writeln(headers.map(_escapeCsv).join(','));
    for (final item in items) {
      final row = _toPlainRow(item);
      buf.writeln(row.map(_escapeCsv).join(','));
    }
    return Uint8List.fromList(utf8.encode(buf.toString()));
  }

  /// 生成建议导出文件名（不含路径非法字符）。
  String buildFileName({
    required String bookName,
    required String scopeLabel,
    required ExportFileFormat format,
  }) {
    final safeBook = bookName
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final prefix = safeBook.isEmpty ? '两钱账单' : safeBook;
    return '两钱_${prefix}_$scopeLabel.${format.extension}';
  }

  List<String> _toPlainRow(BillListItem item) {
    final local = item.occurredLocal;
    final dateStr =
        '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}:'
        '${local.second.toString().padLeft(2, '0')}';
    final amountStr = MoneyFormatter.formatCents(
      item.bill.amountCents,
      withSymbol: false,
    ).replaceAll(',', '');

    return [
      dateStr,
      item.category?.name ?? '',
      item.type.label,
      amountStr,
      item.paymentMethod?.name ?? '',
      item.bill.merchant?.trim() ?? '',
      item.bill.remark?.trim() ?? '',
    ];
  }

  List<_XlsxCell> _toXlsxRow(BillListItem item) {
    final plain = _toPlainRow(item);
    return [
      _XlsxCell.text(plain[0]),
      _XlsxCell.text(plain[1]),
      _XlsxCell.text(plain[2]),
      _XlsxCell.number(plain[3]),
      _XlsxCell.text(plain[4]),
      _XlsxCell.text(plain[5]),
      _XlsxCell.text(plain[6]),
    ];
  }

  static String _escapeCsv(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  static final RegExp _xmlIllegalControlChars = RegExp(
    r'[\x00-\x08\x0B\x0C\x0E-\x1F]',
  );

  static String _escapeXml(String value) {
    return value
        .replaceAll(_xmlIllegalControlChars, '')
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _colLetters(int zeroBasedCol) {
    var col = zeroBasedCol + 1;
    final buf = StringBuffer();
    while (col > 0) {
      final rem = (col - 1) % 26;
      buf.writeCharCode(65 + rem);
      col = (col - 1) ~/ 26;
    }
    return buf.toString().split('').reversed.join();
  }

  static String _buildSheetXml(List<List<_XlsxCell>> rows) {
    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      )
      ..write('<sheetData>');

    for (var r = 0; r < rows.length; r++) {
      final rowNum = r + 1;
      buf.write('<row r="$rowNum">');
      final cells = rows[r];
      for (var c = 0; c < cells.length; c++) {
        final cell = cells[c];
        if (cell.value.isEmpty) continue;
        final ref = '${_colLetters(c)}$rowNum';
        if (cell.isNumber) {
          buf.write('<c r="$ref"><v>${_escapeXml(cell.value)}</v></c>');
        } else {
          buf.write(
            '<c r="$ref" t="inlineStr"><is><t>${_escapeXml(cell.value)}</t></is></c>',
          );
        }
      }
      buf.write('</row>');
    }

    buf
      ..write('</sheetData>')
      ..write('</worksheet>');
    return buf.toString();
  }

  static ArchiveFile _utf8File(String name, String content) {
    final bytes = utf8.encode(content);
    return ArchiveFile(name, bytes.length, bytes);
  }

  static const _contentTypesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '</Types>';

  static const _rootRelsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';

  static const _workbookXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets><sheet name="账单明细" sheetId="1" r:id="rId1"/></sheets>'
      '</workbook>';

  static const _workbookRelsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '</Relationships>';
}

class _XlsxCell {
  const _XlsxCell.text(this.value) : isNumber = false;
  const _XlsxCell.number(this.value) : isNumber = true;

  final String value;
  final bool isNumber;
}
