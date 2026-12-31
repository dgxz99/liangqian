import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../utils/format_utils.dart';
import 'enums.dart';

/// 第三方 CSV 解析出的单条标准化待导入账单记录（阶段一中间态，尚未写库）。
class ParsedBillRecord {
  const ParsedBillRecord({
    required this.transactionType,
    required this.amountCents,
    required this.occurredAtUtcMs,
    required this.rawCategoryName,
    required this.rawPaymentMethodName,
    required this.source,
    this.merchant,
    this.remark,
    this.externalRef,
  });

  final TransactionType transactionType;
  final int amountCents;
  final int occurredAtUtcMs;
  final String rawCategoryName;
  final String rawPaymentMethodName;
  final BillSource source;
  final String? merchant;
  final String? remark;
  final String? externalRef;

  /// 计算第三方导入防重指纹：`sha256(bookId|occurredAtMinute|type|amountCents|merchant|source)`。
  String computeDedupHash(String accountBookId) {
    final minuteKey = DateTimeBoundary.utcMinuteKeyFromUtcMs(occurredAtUtcMs);
    final normalizedMerchant = (merchant ?? '').trim().toLowerCase();
    final raw =
        '$accountBookId|$minuteKey|${transactionType.dbValue}|$amountCents|$normalizedMerchant|${source.dbValue}';
    return sha256.convert(utf8.encode(raw)).toString();
  }
}

/// CSV 解析阶段结果（含有效账单清单、跳过的非收支/异常行计数与格式错误信息）。
class CsvParseResult {
  const CsvParseResult({
    required this.source,
    required this.records,
    required this.skippedRows,
    this.errorMessage,
  });

  final BillSource source;
  final List<ParsedBillRecord> records;
  final int skippedRows;
  final String? errorMessage;

  bool get isValid => errorMessage == null && records.isNotEmpty;
}

/// 单个外部源名称（分类或支付方式）的映射决策目标。
class MappingTarget {
  const MappingTarget.existing(this.existingId)
    : createNew = false,
      newName = null;

  const MappingTarget.createNew(this.newName)
    : existingId = null,
      createNew = true;

  const MappingTarget.unassigned()
    : existingId = null,
      createNew = false,
      newName = null;

  final String? existingId;
  final bool createNew;
  final String? newName;
}

/// 阶段一预览：单个源分类名的自动匹配或待确认映射项。
class CategoryMappingEntry {
  const CategoryMappingEntry({
    required this.rawName,
    required this.type,
    required this.recordCount,
    required this.autoMatched,
    required this.target,
  });

  final String rawName;
  final TransactionType type;
  final int recordCount;
  final bool autoMatched;
  final MappingTarget target;

  /// 用于字典索引的复合键（区分同名支出/收入分类）。
  String get compositeKey => '${type.dbValue}::$rawName';

  CategoryMappingEntry copyWith({MappingTarget? target, bool? autoMatched}) =>
      CategoryMappingEntry(
        rawName: rawName,
        type: type,
        recordCount: recordCount,
        autoMatched: autoMatched ?? this.autoMatched,
        target: target ?? this.target,
      );
}

/// 阶段一预览：单个源支付方式名的自动匹配或待确认映射项。
class PaymentMethodMappingEntry {
  const PaymentMethodMappingEntry({
    required this.rawName,
    required this.recordCount,
    required this.autoMatched,
    required this.target,
  });

  final String rawName;
  final int recordCount;
  final bool autoMatched;
  final MappingTarget target;

  PaymentMethodMappingEntry copyWith({
    MappingTarget? target,
    bool? autoMatched,
  }) => PaymentMethodMappingEntry(
    rawName: rawName,
    recordCount: recordCount,
    autoMatched: autoMatched ?? this.autoMatched,
    target: target ?? this.target,
  );
}

/// 阶段一完整导入预览草稿（供用户检视映射与防重预计跳过条数后再确认落库）。
class ImportPreviewDraft {
  const ImportPreviewDraft({
    required this.accountBookId,
    required this.source,
    required this.fileName,
    required this.records,
    required this.skippedParseRows,
    required this.duplicateCount,
    required this.categoryMappings,
    required this.paymentMethodMappings,
  });

  final String accountBookId;
  final BillSource source;
  final String fileName;
  final List<ParsedBillRecord> records;
  final int skippedParseRows;
  final int duplicateCount;
  final List<CategoryMappingEntry> categoryMappings;
  final List<PaymentMethodMappingEntry> paymentMethodMappings;

  int get estimatedImportCount =>
      (records.length - duplicateCount).clamp(0, records.length);

  int get unmatchedCategoryCount =>
      categoryMappings.where((e) => !e.autoMatched).length;

  int get unmatchedPaymentCount =>
      paymentMethodMappings.where((e) => !e.autoMatched).length;
}

/// 阶段二事务落库后的导入结果摘要。
class ImportCommitResult {
  const ImportCommitResult({
    required this.batchId,
    required this.importedCount,
    required this.skippedCount,
    required this.createdCategoriesCount,
    required this.createdPaymentMethodsCount,
  });

  final String batchId;
  final int importedCount;
  final int skippedCount;
  final int createdCategoriesCount;
  final int createdPaymentMethodsCount;
}
