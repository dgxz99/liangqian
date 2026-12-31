import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// 轻量纯 Dart `.xlsx` 工作簿解析器（基于 `archive` + `xml`）。
///
/// 专为小米钱包、鲨鱼记账与常见表格导出的 `.xlsx` 文件设计：
/// - 正确按单元格列字母（如 `A`、`C`、`F`）对齐列索引，空单元格（如空「分类子类」）绝不会导致后续列左移错位；
/// - 完整支持共享字符串（`sharedStrings.xml`）、内联字符串（`inlineStr`）、数值与 Excel 日期序列号转换；
/// - 容错处理缺失 `styles.xml` / `sharedStrings.xml` 或非标准命名空间等常见导出差异。
abstract final class XlsxTableReader {
  /// 单文件压缩体积上限（30 MB），防止超大恶意包阻塞内存。
  static const int maxCompressedBytes = 30 * 1024 * 1024;

  /// 单 XML 条目解压后体积上限（50 MB），防 ZIP 炸弹。
  static const int maxUncompressedEntryBytes = 50 * 1024 * 1024;

  /// 单行最大列索引上限（256 列），防止 `ZZZZ1` 等异常列引用触发 OOM。
  static const int maxColumnsPerRow = 256;

  /// 单表最大读取行数上限（100,000 行）。
  static const int maxRowsPerSheet = 100000;

  /// 判断字节流是否为 `.xlsx`（ZIP 魔数 `PK\x03\x04`）。
  static bool isXlsxBytes(Uint8List bytes) {
    return bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        bytes[2] == 0x03 &&
        bytes[3] == 0x04;
  }

  /// 读取工作簿首个工作表的全部行列，返回二维字符串矩阵。
  static List<List<String>> readFirstSheetRows(Uint8List bytes) {
    if (bytes.length > maxCompressedBytes) {
      throw const FormatException('Excel 文件体积过大，超过 30MB 限制');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    final filesByPath = <String, ArchiveFile>{
      for (final f in archive.files)
        if (f.isFile) _normalizeZipPath(f.name): f,
    };

    // 1. 解析共享字符串表（xl/sharedStrings.xml）
    final sharedStrings = _readSharedStrings(
      filesByPath['xl/sharedstrings.xml'],
    );

    // 2. 解析样式表中的日期格式索引（xl/styles.xml，可选）
    final dateStyleIndexes = _readDateStyleIndexes(
      filesByPath['xl/styles.xml'],
    );

    // 3. 定位首个工作表 XML 路径
    final sheetFile = _findFirstWorksheet(filesByPath);
    if (sheetFile == null) return const [];

    final sheetXml = utf8.decode(
      _safeFileBytes(sheetFile),
      allowMalformed: true,
    );
    final doc = XmlDocument.parse(sheetXml);

    final rows = <List<String>>[];
    for (final rowEl in doc.findAllElements('row')) {
      if (rows.length >= maxRowsPerSheet) break;
      final cellsByCol = <int, String>{};
      var maxCol = -1;
      var sequentialCol = 0;

      for (final cellEl in rowEl.findElements('c')) {
        final refAttr = cellEl.getAttribute('r');
        final colIndex = refAttr != null
            ? (_parseColumnIndex(refAttr) ?? sequentialCol)
            : sequentialCol;
        sequentialCol = colIndex + 1;
        if (colIndex < 0 || colIndex >= maxColumnsPerRow) {
          continue;
        }

        final value = _extractCellValue(
          cellEl: cellEl,
          sharedStrings: sharedStrings,
          dateStyleIndexes: dateStyleIndexes,
        );
        if (value.isNotEmpty) {
          cellsByCol[colIndex] = value;
          if (colIndex > maxCol) maxCol = colIndex;
        }
      }

      if (maxCol < 0) {
        rows.add(const []);
      } else {
        rows.add([for (var c = 0; c <= maxCol; c++) cellsByCol[c] ?? '']);
      }
    }
    return rows;
  }

  static String _normalizeZipPath(String raw) {
    var p = raw.replaceAll('\\', '/').toLowerCase();
    while (p.startsWith('/')) {
      p = p.substring(1);
    }
    return p;
  }

  static Uint8List _safeFileBytes(ArchiveFile file) {
    if (file.size > maxUncompressedEntryBytes) {
      throw const FormatException('Excel 内容解压体积超过安全上限');
    }
    final data = file.content;
    if (data.length > maxUncompressedEntryBytes) {
      throw const FormatException('Excel 内容解压体积超过安全上限');
    }
    return data;
  }

  static Uint8List _fileBytes(ArchiveFile file) => _safeFileBytes(file);

  static List<String> _readSharedStrings(ArchiveFile? file) {
    if (file == null) return const [];
    try {
      final text = utf8.decode(_fileBytes(file), allowMalformed: true);
      final doc = XmlDocument.parse(text);
      final list = <String>[];
      for (final si in doc.findAllElements('si')) {
        final buf = StringBuffer();
        for (final t in si.findAllElements('t')) {
          buf.write(t.innerText);
        }
        list.add(buf.toString());
      }
      return list;
    } catch (_) {
      return const [];
    }
  }

  /// 收集 `styles.xml` 中属于日期/时间格式的 `cellXfs` 样式索引集合。
  static Set<int> _readDateStyleIndexes(ArchiveFile? file) {
    if (file == null) return const {};
    try {
      final text = utf8.decode(_fileBytes(file), allowMalformed: true);
      final doc = XmlDocument.parse(text);

      // 自定义 numFmt 映射
      final customFormats = <int, String>{};
      for (final nf in doc.findAllElements('numFmt')) {
        final id = int.tryParse(nf.getAttribute('numFmtId') ?? '');
        final code = nf.getAttribute('formatCode') ?? '';
        if (id != null) customFormats[id] = code;
      }

      final dateStyleIndices = <int>{};
      final cellXfsList = doc.findAllElements('cellXfs');
      if (cellXfsList.isEmpty) return const {};

      var idx = 0;
      for (final xf in cellXfsList.first.findElements('xf')) {
        final numFmtId = int.tryParse(xf.getAttribute('numFmtId') ?? '');
        if (numFmtId != null && _isDateNumFmt(numFmtId, customFormats)) {
          dateStyleIndices.add(idx);
        }
        idx++;
      }
      return dateStyleIndices;
    } catch (_) {
      return const {};
    }
  }

  static bool _isDateNumFmt(int numFmtId, Map<int, String> customFormats) {
    // OOXML 标准内置日期/时间格式 ID
    if ((numFmtId >= 14 && numFmtId <= 22) ||
        (numFmtId >= 27 && numFmtId <= 36) ||
        (numFmtId >= 45 && numFmtId <= 47) ||
        (numFmtId >= 50 && numFmtId <= 58)) {
      return true;
    }
    final code = customFormats[numFmtId];
    if (code == null) return false;
    final lower = code.replaceAll(RegExp(r'"[^"]*"'), '').toLowerCase();
    return lower.contains('yy') ||
        (lower.contains('mm') && lower.contains('dd')) ||
        (lower.contains('hh') && lower.contains('ss'));
  }

  static ArchiveFile? _findFirstWorksheet(
    Map<String, ArchiveFile> filesByPath,
  ) {
    // 优先尝试解析 xl/workbook.xml + xl/_rels/workbook.xml.rels 找到首个 sheet
    try {
      final wbFile = filesByPath['xl/workbook.xml'];
      final relsFile = filesByPath['xl/_rels/workbook.xml.rels'];
      if (wbFile != null && relsFile != null) {
        final wbDoc = XmlDocument.parse(
          utf8.decode(_fileBytes(wbFile), allowMalformed: true),
        );
        final relsDoc = XmlDocument.parse(
          utf8.decode(_fileBytes(relsFile), allowMalformed: true),
        );
        final relMap = <String, String>{};
        for (final rel in relsDoc.findAllElements('Relationship')) {
          final id = rel.getAttribute('Id');
          final target = rel.getAttribute('Target');
          if (id != null && target != null) relMap[id] = target;
        }
        for (final sheet in wbDoc.findAllElements('sheet')) {
          final rid =
              sheet.getAttribute('r:id') ??
              sheet.attributes
                  .where((a) => a.name.local == 'id')
                  .firstOrNull
                  ?.value;
          if (rid != null && relMap.containsKey(rid)) {
            var target = relMap[rid]!.replaceAll('\\', '/');
            if (target.startsWith('/')) {
              target = target.substring(1);
            } else if (!target.toLowerCase().startsWith('xl/')) {
              target = 'xl/$target';
            }
            final matched = filesByPath[target.toLowerCase()];
            if (matched != null) return matched;
          }
        }
      }
    } catch (_) {
      // 回退到默认 sheet1.xml
    }

    if (filesByPath.containsKey('xl/worksheets/sheet1.xml')) {
      return filesByPath['xl/worksheets/sheet1.xml'];
    }
    final fallbackKey =
        filesByPath.keys
            .where(
              (k) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml'),
            )
            .toList()
          ..sort();
    return fallbackKey.isEmpty ? null : filesByPath[fallbackKey.first];
  }

  /// 将 Excel 单元格引用（如 `A1`、`F12`、`AA3`）解析为 0 基列索引。
  static int? _parseColumnIndex(String cellRef) {
    var col = 0;
    var hasLetter = false;
    for (var i = 0; i < cellRef.length; i++) {
      final code = cellRef.codeUnitAt(i);
      if (code >= 65 && code <= 90) {
        hasLetter = true;
        col = col * 26 + (code - 64);
      } else if (code >= 97 && code <= 122) {
        hasLetter = true;
        col = col * 26 + (code - 96);
      } else {
        break;
      }
    }
    return hasLetter ? col - 1 : null;
  }

  static String _extractCellValue({
    required XmlElement cellEl,
    required List<String> sharedStrings,
    required Set<int> dateStyleIndexes,
  }) {
    final type = cellEl.getAttribute('t');
    if (type == 'inlineStr') {
      final buf = StringBuffer();
      for (final t in cellEl.findAllElements('t')) {
        buf.write(t.innerText);
      }
      return buf.toString().trim();
    }

    final vEl = cellEl.findElements('v').firstOrNull;
    if (vEl == null) return '';
    final raw = vEl.innerText.trim();
    if (raw.isEmpty) return '';

    if (type == 's') {
      final idx = int.tryParse(raw);
      if (idx != null && idx >= 0 && idx < sharedStrings.length) {
        return sharedStrings[idx].trim();
      }
      return '';
    }
    if (type == 'str' || type == 'b' || type == 'e') {
      return raw;
    }

    // 数值单元格：若绑定了日期样式，将 Excel 序列号转为 `YYYY-MM-DD HH:mm:ss`
    final styleIdx = int.tryParse(cellEl.getAttribute('s') ?? '');
    if (styleIdx != null && dateStyleIndexes.contains(styleIdx)) {
      final serial = double.tryParse(raw);
      if (serial != null && serial > 20000 && serial < 80000) {
        return _excelSerialToDateTimeString(serial);
      }
    }
    return raw;
  }

  /// 将 Excel 1900 纪元日期序列号转换为时钟格式字符串 `YYYY-MM-DD HH:mm:ss`（UTC 基准，规避 DST 偏移）。
  static String _excelSerialToDateTimeString(double serial) {
    final days = serial.floor();
    final fractionSeconds = ((serial - days) * 86400).round();
    final base = DateTime.utc(
      1899,
      12,
      30,
    ).add(Duration(days: days, seconds: fractionSeconds));
    final y = base.year.toString().padLeft(4, '0');
    final m = base.month.toString().padLeft(2, '0');
    final d = base.day.toString().padLeft(2, '0');
    final hh = base.hour.toString().padLeft(2, '0');
    final mm = base.minute.toString().padLeft(2, '0');
    final ss = base.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }
}
