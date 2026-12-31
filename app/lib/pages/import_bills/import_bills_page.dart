import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database/app_database.dart';
import '../../models/analytics_models.dart';
import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../models/import_models.dart';
import '../../providers/app_providers.dart';
import '../../services/bill_export_service.dart';
import '../../services/import_adapters/bill_import_adapters.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../widgets/datetime_picker_sheet.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import 'import_history_page.dart';

/// 文件选择回调：返回 `(fileName, bytes)`，取消返回 `null`（便于支持 `.xlsx` / `.csv` 与测试注入）。
typedef ImportFilePickerCallback =
    Future<({String fileName, Uint8List bytes})?> Function();

/// 导出保存回调：返回保存结果路径或提示文本，取消返回 `null`（便于测试注入）。
typedef ExportFileSaverCallback = Future<String?> Function({
  required String fileName,
  required Uint8List bytes,
});

/// 账单导入/导出页（1:1 对齐 `docs/DESIGN.md` v11 第 27/28 屏）：
/// - 对称顶栏：左轻玻璃圆钮返回 `<` | 中 `导入/导出` | 右轻玻璃圆钮 `🕒` 跳转第 29 屏「导入记录」独立全屏页；
/// - 两段对称胶囊：仅保留 `导入` | `导出`（彻底移除第 3 个历史 Tab）；
/// - 「导入」视图（27）：两端对齐 `目标账本` 卡 + 合并式单张 `账单来源` 分组卡（无废话截断文案）+ 两阶段映射预览与事务落库；
/// - 「导出」视图（28）：筛选分组卡（`导出账本` + `日期范围: 全部/本月/自定义起止日期块` + `收支类型: 全部/支出/收入`）+
///   2 列文件格式卡（`Excel (.xlsx)` / `CSV (.csv)`）+ 底部等宽笔数摘要与 `导出账单` 主按钮。
class ImportBillsPage extends ConsumerStatefulWidget {
  const ImportBillsPage({
    super.key,
    this.initialBookId,
    this.onPickImportFile,
    this.onSaveExportFile,
  });

  /// 可选预选目标账本（从第 25 屏「账本操作抽屉 -> 导入 / 导出」进入时直接定位该账本）。
  final String? initialBookId;
  final ImportFilePickerCallback? onPickImportFile;
  final ExportFileSaverCallback? onSaveExportFile;

  @override
  ConsumerState<ImportBillsPage> createState() => _ImportBillsPageState();
}

enum _IoTab { importTab, exportTab }

enum _ExportDateRange { all, thisMonth, custom }

class _ImportBillsPageState extends ConsumerState<ImportBillsPage> {
  _IoTab _tab = _IoTab.importTab;
  String? _selectedBookId;

  // 导入状态
  BillSource _selectedSource = BillSource.importXiaomi;
  ImportPreviewDraft? _preview;
  List<CategoryMappingEntry> _catMappings = const [];
  List<PaymentMethodMappingEntry> _pmMappings = const [];
  String? _defaultPaymentMethodId;
  bool _parsing = false;
  bool _committing = false;

  // 导出状态（支持 全部 / 本月 / 自定义起止日期区间 + 收支类型筛选）
  _ExportDateRange _exportRange = _ExportDateRange.all;
  late DateTime _customStartDate;
  late DateTime _customEndDate;
  TransactionType? _exportTypeFilter; // null 表示全部
  ExportFileFormat _exportFormat = ExportFileFormat.xlsx;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _selectedBookId = widget.initialBookId ?? ref.read(activeBookProvider)?.id;
    final nowLocal = ref.read(clockProvider).nowUtc().toLocal();
    _customStartDate = DateTime(nowLocal.year, nowLocal.month, 1);
    _customEndDate = DateTime(
      nowLocal.year,
      nowLocal.month,
      DateTimeBoundary.daysInMonth(nowLocal.year, nowLocal.month),
    );
  }

  /// 弹出单层真毛玻璃抽屉：快捷切换目标账本。
  Future<void> _pickTargetBook(
    List<AccountBookRow> books,
    String currentBookId,
  ) async {
    if (books.isEmpty) return;
    await showFrostedBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final tokens = ctx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                child: Text(
                  '选择目标账本',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              for (var i = 0; i < books.length; i++) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    setState(() {
                      if (_selectedBookId != books[i].id) {
                        _selectedBookId = books[i].id;
                        _preview = null;
                        _catMappings = const [];
                        _pmMappings = const [];
                        _defaultPaymentMethodId = null;
                      }
                    });
                    Navigator.of(ctx).pop();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        BookCoverWidget(
                          coverAssetId: books[i].coverAssetId,
                          sortOrder: books[i].sortOrder,
                          size: 34,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            books[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: books[i].id == currentBookId
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (books[i].id == currentBookId)
                          Icon(
                            FLucideIcons.check,
                            size: 17,
                            color: tokens.accent,
                          ),
                      ],
                    ),
                  ),
                ),
                if (i < books.length - 1)
                  Divider(
                    height: 1,
                    thickness: 0.6,
                    indent: 52,
                    color: tokens.divider,
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// 复用第 22 屏月历单层抽屉选择自定义导出开始或结束日期。
  Future<void> _pickCustomDate({required bool isStart}) async {
    final nowLocal = ref.read(clockProvider).nowUtc().toLocal();
    final picked = await showDateTimePickerSheet(
      context: context,
      initialDateTime: isStart ? _customStartDate : _customEndDate,
      now: nowLocal,
      showTimeRow: false,
      title: isStart ? '选择开始日期' : '选择结束日期',
    );
    if (picked == null || !mounted) return;
    final dateOnly = DateTime(picked.year, picked.month, picked.day);
    setState(() {
      if (isStart) {
        _customStartDate = dateOnly;
        if (_customStartDate.isAfter(_customEndDate)) {
          _customEndDate = dateOnly;
        }
      } else {
        _customEndDate = dateOnly;
        if (_customEndDate.isBefore(_customStartDate)) {
          _customStartDate = dateOnly;
        }
      }
    });
  }

  Future<({String fileName, Uint8List bytes})?> _defaultPickImportFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'csv', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.first;
    Uint8List bytes;
    if (file.bytes != null) {
      bytes = file.bytes!;
    } else if (file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    } else {
      return null;
    }
    return (fileName: file.name, bytes: bytes);
  }

  Future<String?> _defaultSaveExportFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    try {
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: '导出账单文件',
        fileName: fileName,
        bytes: bytes,
      );
      // 用户取消系统保存对话框时直接返回 null，绝不静默落盘并伪报成功
      if (savedPath == null || savedPath.isEmpty) {
        return null;
      }
      return savedPath;
    } on UnsupportedError {
      // 仅在平台不支持 saveFile 对话框时回退到应用文档导出目录
      final docs = await getApplicationDocumentsDirectory();
      final exportDir = Directory(p.join(docs.path, 'exports'));
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }
      final target = File(p.join(exportDir.path, fileName));
      await target.writeAsBytes(bytes, flush: true);
      return target.path;
    }
  }

  /// 阶段一：选取 `.xlsx` / `.csv` 文件、在后台 Isolate 解析并构建映射预览草稿。
  Future<void> _pickAndPreview(String bookId) async {
    if (_parsing) return;
    setState(() => _parsing = true);
    try {
      final picked =
          await (widget.onPickImportFile ?? _defaultPickImportFile)();
      if (picked == null || !mounted) return;

      final source = _selectedSource;
      final fileBytes = picked.bytes;
      final fileName = picked.fileName;
      // 大于 64KB 的文件移交后台 Isolate 解析避免掉帧，小文件直接同步解析零额外调度开销
      final parsed = fileBytes.length > 64 * 1024
          ? await Isolate.run(() {
              final adapter = BillImportAdapters.forSource(source);
              return adapter.parseBytes(fileBytes, fileName: fileName);
            })
          : BillImportAdapters.forSource(
              source,
            ).parseBytes(fileBytes, fileName: fileName);
      if (!mounted) return;
      if (!parsed.isValid) {
        showGlassToast(
          context,
          message: parsed.errorMessage ?? '账单格式不匹配，未导入任何数据',
          icon: FLucideIcons.alertCircle,
        );
        return;
      }

      final draft = await ref
          .read(importRepositoryProvider)
          .buildPreview(
            accountBookId: bookId,
            source: source,
            fileName: fileName,
            records: parsed.records,
            skippedParseRows: parsed.skippedRows,
          );
      if (!mounted) return;
      setState(() {
        _preview = draft;
        _catMappings = List<CategoryMappingEntry>.from(draft.categoryMappings);
        _pmMappings = List<PaymentMethodMappingEntry>.from(
          draft.paymentMethodMappings,
        );
      });
    } catch (e) {
      if (mounted) {
        showGlassToast(
          context,
          message: '读取或解析文件失败：$e',
          icon: FLucideIcons.alertCircle,
        );
      }
    } finally {
      if (mounted) setState(() => _parsing = false);
    }
  }

  /// 阶段二：确认执行事务导入，完成后跳转第 29 屏「导入记录」页查看新批次。
  Future<void> _commitImport() async {
    final draft = _preview;
    if (draft == null || _committing) return;
    setState(() => _committing = true);
    try {
      final result = await ref
          .read(importRepositoryProvider)
          .commitImport(
            draft: draft,
            categoryMappings: _catMappings,
            paymentMethodMappings: _pmMappings,
            defaultPaymentMethodId: _defaultPaymentMethodId,
          );
      if (!mounted) return;
      setState(() {
        _preview = null;
        _catMappings = const [];
        _pmMappings = const [];
        _defaultPaymentMethodId = null;
      });
      showGlassToast(
        context,
        message: '已导入 ${result.importedCount} 笔（跳过 ${result.skippedCount} 笔）',
        icon: FLucideIcons.checkCircle2,
      );
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ImportHistoryPage()),
      );
    } catch (e) {
      if (mounted) {
        showGlassToast(
          context,
          message: '导入失败，已自动回滚：$e',
          icon: FLucideIcons.alertCircle,
        );
      }
    } finally {
      if (mounted) setState(() => _committing = false);
    }
  }

  /// 执行导出账单文件（`.xlsx` / `.csv`），编解码放至后台 Isolate 避免大账本阻塞 UI。
  Future<void> _handleExport({
    required String bookName,
    required List<BillListItem> items,
  }) async {
    if (_exporting) return;
    if (items.isEmpty) {
      showGlassToast(
        context,
        message: '所选范围内没有可导出的账单',
        icon: FLucideIcons.alertCircle,
      );
      return;
    }

    setState(() => _exporting = true);
    try {
      final exportService = ref.read(billExportServiceProvider);
      final nowLocal = ref.read(clockProvider).nowUtc().toLocal();
      final scopeLabel = switch (_exportRange) {
        _ExportDateRange.all => '全部',
        _ExportDateRange.thisMonth => DateTimeBoundary.formatMonthKey(
          nowLocal.year,
          nowLocal.month,
        ),
        _ExportDateRange.custom =>
          '${DateTimeBoundary.formatLocalDateKey(_customStartDate)}_${DateTimeBoundary.formatLocalDateKey(_customEndDate)}',
      };
      final fileName = exportService.buildFileName(
        bookName: bookName,
        scopeLabel: scopeLabel,
        format: _exportFormat,
      );
      final format = _exportFormat;
      final bytes = items.length > 200
          ? await Isolate.run(() {
              return format == ExportFileFormat.xlsx
                  ? exportService.encodeXlsx(items)
                  : exportService.encodeCsv(items);
            })
          : (format == ExportFileFormat.xlsx
                ? exportService.encodeXlsx(items)
                : exportService.encodeCsv(items));
      if (!mounted) return;

      final saved = await (widget.onSaveExportFile ?? _defaultSaveExportFile)(
        fileName: fileName,
        bytes: bytes,
      );
      if (!mounted || saved == null) return;
      showGlassToast(
        context,
        message: '已导出 ${items.length} 笔：$fileName',
        icon: FLucideIcons.checkCircle2,
      );
    } catch (e) {
      if (mounted) {
        showGlassToast(
          context,
          message: '导出失败：$e',
          icon: FLucideIcons.alertCircle,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// 单层真毛玻璃抽屉：修改单个源分类的映射目标（一键新建 / 选已有 / 暂不归类）。
  Future<void> _editCategoryMapping({
    required int index,
    required List<CategoryRow> existingCategories,
  }) async {
    final entry = _catMappings[index];
    final typed = existingCategories
        .where((c) => c.transactionType == entry.type.dbValue)
        .toList();

    final selected = await showFrostedBottomSheet<MappingTarget>(
      context: context,
      builder: (ctx) {
        final tokens = ctx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                child: Text(
                  '映射分类「${entry.rawName}」',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () =>
                    Navigator.of(ctx)
                        .pop(MappingTarget.createNew(entry.rawName)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          FLucideIcons.plus,
                          size: 16,
                          color: tokens.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '一键新建「${entry.rawName}」',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.accent,
                          ),
                        ),
                      ),
                      if (entry.target.createNew)
                        Icon(
                          FLucideIcons.check,
                          size: 17,
                          color: tokens.accent,
                        ),
                    ],
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () =>
                    Navigator.of(ctx).pop(const MappingTarget.unassigned()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: tokens.divider,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          FLucideIcons.circleOff,
                          size: 15,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '暂不归类（留空）',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      if (!entry.target.createNew &&
                          entry.target.existingId == null)
                        Icon(
                          FLucideIcons.check,
                          size: 17,
                          color: tokens.accent,
                        ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, thickness: 0.6, color: tokens.divider),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final cat in typed)
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () =>
                              Navigator.of(ctx)
                                  .pop(MappingTarget.existing(cat.id)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                CategoryIconWidget(
                                  iconKey: cat.iconKey,
                                  colorKey: cat.colorKey,
                                  size: 32,
                                  iconSize: 16,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    cat.name,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight:
                                          entry.target.existingId == cat.id
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                ),
                                if (entry.target.existingId == cat.id)
                                  Icon(
                                    FLucideIcons.check,
                                    size: 17,
                                    color: tokens.accent,
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() {
        _catMappings[index] = entry.copyWith(
          target: selected,
          autoMatched: selected.existingId != null,
        );
      });
    }
  }

  Future<void> _editPaymentMapping({
    required int index,
    required List<PaymentMethodRow> existingMethods,
  }) async {
    final entry = _pmMappings[index];
    final selected = await showFrostedBottomSheet<MappingTarget>(
      context: context,
      builder: (ctx) {
        final tokens = ctx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                child: Text(
                  '映射支付方式「${entry.rawName}」',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () =>
                    Navigator.of(ctx)
                        .pop(MappingTarget.createNew(entry.rawName)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          FLucideIcons.plus,
                          size: 16,
                          color: tokens.accent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '一键新建「${entry.rawName}」',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.accent,
                          ),
                        ),
                      ),
                      if (entry.target.createNew)
                        Icon(
                          FLucideIcons.check,
                          size: 17,
                          color: tokens.accent,
                        ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, thickness: 0.6, color: tokens.divider),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final pm in existingMethods)
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () =>
                              Navigator.of(ctx)
                                  .pop(MappingTarget.existing(pm.id)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                PaymentIconWidget(
                                  iconKey: pm.iconKey,
                                  size: 30,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    pm.name,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight:
                                          entry.target.existingId == pm.id
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                ),
                                if (entry.target.existingId == pm.id)
                                  Icon(
                                    FLucideIcons.check,
                                    size: 17,
                                    color: tokens.accent,
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (selected != null && mounted) {
      setState(() {
        _pmMappings[index] = entry.copyWith(
          target: selected,
          autoMatched: selected.existingId != null,
        );
      });
    }
  }

  Future<void> _pickDefaultPaymentMethod(List<PaymentMethodRow> methods) async {
    await showFrostedBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final tokens = ctx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                child: Text(
                  '指定默认支付方式（选填）',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() => _defaultPaymentMethodId = null);
                  Navigator.of(ctx).pop();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '不指定（留空）',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: _defaultPaymentMethodId == null
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      if (_defaultPaymentMethodId == null)
                        Icon(
                          FLucideIcons.check,
                          size: 17,
                          color: tokens.accent,
                        ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, thickness: 0.6, color: tokens.divider),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final pm in methods)
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() => _defaultPaymentMethodId = pm.id);
                            Navigator.of(ctx).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                PaymentIconWidget(
                                  iconKey: pm.iconKey,
                                  size: 30,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    pm.name,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight:
                                          _defaultPaymentMethodId == pm.id
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                ),
                                if (_defaultPaymentMethodId == pm.id)
                                  Icon(
                                    FLucideIcons.check,
                                    size: 17,
                                    color: tokens.accent,
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 按当前导出视图的日期区间与收支方向过滤待导出账单清单。
  List<BillListItem> _filterExportItems(List<BillListItem> allItems) {
    final nowLocal = ref.read(clockProvider).nowUtc().toLocal();
    final thisMonthKey = DateTimeBoundary.formatMonthKey(
      nowLocal.year,
      nowLocal.month,
    );
    final customStartMs = DateTime(
      _customStartDate.year,
      _customStartDate.month,
      _customStartDate.day,
    ).toUtc().millisecondsSinceEpoch;
    final customEndExclusiveMs = DateTime(
      _customEndDate.year,
      _customEndDate.month,
      _customEndDate.day + 1,
    ).toUtc().millisecondsSinceEpoch;

    return allItems.where((it) {
      if (_exportTypeFilter != null && it.type != _exportTypeFilter) {
        return false;
      }
      return switch (_exportRange) {
        _ExportDateRange.all => true,
        _ExportDateRange.thisMonth =>
          DateTimeBoundary.localMonthKeyFromUtcMs(it.bill.occurredAt) ==
              thisMonthKey,
        _ExportDateRange.custom =>
          it.bill.occurredAt >= customStartMs &&
              it.bill.occurredAt < customEndExclusiveMs,
      };
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final books = ref.watch(activeBooksProvider).valueOrNull ?? const [];
    final targetBook =
        books.where((b) => b.id == _selectedBookId).firstOrNull ??
        ref.watch(activeBookProvider) ??
        books.firstOrNull;
    final bookId = targetBook?.id ?? '';

    final categories = bookId.isEmpty
        ? const <CategoryRow>[]
        : (ref
                  .watch(
                    bookCategoriesProvider((
                      bookId: bookId,
                      type: null,
                      includeArchived: false,
                    )),
                  )
                  .valueOrNull ??
              const <CategoryRow>[]);

    final paymentMethods = bookId.isEmpty
        ? const <PaymentMethodRow>[]
        : (ref
                  .watch(
                    bookPaymentMethodsProvider((
                      bookId: bookId,
                      includeArchived: false,
                    )),
                  )
                  .valueOrNull ??
              const <PaymentMethodRow>[]);

    final allBillsAsync = (bookId.isEmpty || _tab != _IoTab.exportTab)
        ? const AsyncValue<SearchResultSummary>.data(
            SearchResultSummary(
              items: [],
              totalExpenseCents: 0,
              totalIncomeCents: 0,
            ),
          )
        : ref.watch(
            billSearchProvider((bookId: bookId, filter: const SearchFilter())),
          );

    final exportItems = _filterExportItems(
      allBillsAsync.valueOrNull?.items ?? const <BillListItem>[],
    );

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 1. 对称顶栏（第 27/28 屏）：< | 导入/导出 | 🕒 导入记录
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    _TopCircleGlassButton(
                      semanticsLabel: '返回',
                      icon: FLucideIcons.chevronLeft,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          '导入/导出',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    _TopCircleGlassButton(
                      semanticsLabel: '导入记录',
                      icon: FLucideIcons.history,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ImportHistoryPage(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),

              // 2. 两段对称玻璃胶囊：仅保留「导入 | 导出」
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: FrostedSegmentedTabs<_IoTab>(
                  items: _IoTab.values,
                  selected: _tab,
                  labelBuilder: (t) => t == _IoTab.importTab ? '导入' : '导出',
                  onSelected: (next) => setState(() => _tab = next),
                ),
              ),

              Expanded(
                child: _tab == _IoTab.importTab
                    ? _buildImportView(
                        context: context,
                        tokens: tokens,
                        books: books,
                        targetBook: targetBook,
                        bookId: bookId,
                        categories: categories,
                        paymentMethods: paymentMethods,
                      )
                    : _buildExportView(
                        context: context,
                        tokens: tokens,
                        books: books,
                        targetBook: targetBook,
                        bookId: bookId,
                        exportItems: exportItems,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 第 27 屏：导入视图（两端对齐目标账本 + 单张合并账单来源卡 + 全宽主按钮；选完文件切换两阶段映射预览）。
  Widget _buildImportView({
    required BuildContext context,
    required LiangqianThemeTokens tokens,
    required List<AccountBookRow> books,
    required AccountBookRow? targetBook,
    required String bookId,
    required List<CategoryRow> categories,
    required List<PaymentMethodRow> paymentMethods,
  }) {
    final preview = _preview;
    final bottomPad = 24 + MediaQuery.paddingOf(context).bottom;

    if (preview == null) {
      return Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                // 1. 目标账本（严格两端对齐：左标签，右 [封面小标] 账本名 ⌄）
                if (targetBook != null)
                  FrostedSurfaceCard(
                    borderRadius: 20,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    onTap: () => _pickTargetBook(books, bookId),
                    child: Row(
                      children: [
                        Text(
                          '目标账本',
                          style: TextStyle(
                            fontSize: 14,
                            color: tokens.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                BookCoverWidget(
                                  coverAssetId: targetBook.coverAssetId,
                                  sortOrder: targetBook.sortOrder,
                                  size: 22,
                                ),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    targetBook.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  FLucideIcons.chevronDown,
                                  size: 15,
                                  color: tokens.textTertiary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),

                // 2. 合并式单张「账单来源」圆角玻璃分组卡（零冗长废话）
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 8),
                  child: Text(
                    '账单来源',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
                FrostedSurfaceCard(
                  borderRadius: 20,
                  child: Column(
                    children: [
                      _SourceGroupedRow(
                        title: '小米钱包',
                        subtitle: 'Excel / CSV',
                        icon: FLucideIcons.wallet,
                        iconColor: tokens.accent,
                        selected: _selectedSource == BillSource.importXiaomi,
                        onTap: () => setState(
                          () => _selectedSource = BillSource.importXiaomi,
                        ),
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 62,
                        endIndent: 16,
                        color: tokens.divider,
                      ),
                      _SourceGroupedRow(
                        title: '鲨鱼记账',
                        subtitle: 'Excel / CSV',
                        icon: FLucideIcons.fileSpreadsheet,
                        iconColor: const Color(0xFF2563EB),
                        selected: _selectedSource == BillSource.importShark,
                        onTap: () => setState(
                          () => _selectedSource = BillSource.importShark,
                        ),
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 62,
                        endIndent: 16,
                        color: tokens.divider,
                      ),
                      _SourceGroupedRow(
                        title: '通用表格',
                        subtitle: '自定义表头映射',
                        icon: FLucideIcons.table,
                        iconColor: const Color(0xFF7C3AED),
                        selected: _selectedSource == BillSource.importGeneric,
                        onTap: () => setState(
                          () => _selectedSource = BillSource.importGeneric,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 底部全宽液态玻璃「选择账单文件」主按钮
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
            child: _PrimaryActionPill(
              label: '选择账单文件',
              icon: FLucideIcons.fileUp,
              loading: _parsing,
              onTap: bookId.isEmpty || _parsing
                  ? null
                  : () => _pickAndPreview(bookId),
            ),
          ),
        ],
      );
    }

    // 阶段 1B：映射预览与防重摘要
    final catMap = {for (final c in categories) c.id: c.name};
    final pmMap = {for (final p in paymentMethods) p.id: p.name};
    final hasFilePaymentColumn = _pmMappings.isNotEmpty;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomPad),
      children: [
        FrostedSurfaceCard(
          borderRadius: 20,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    FLucideIcons.fileSpreadsheet,
                    size: 18,
                    color: tokens.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      preview.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PreviewStatItem(
                      label: '预计导入',
                      value: '${preview.estimatedImportCount} 笔',
                      highlight: true,
                    ),
                  ),
                  Expanded(
                    child: _PreviewStatItem(
                      label: '重复跳过',
                      value: '${preview.duplicateCount} 笔',
                    ),
                  ),
                  Expanded(
                    child: _PreviewStatItem(
                      label: '异常跳过',
                      value: '${preview.skippedParseRows} 行',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (_catMappings.isNotEmpty) ...[
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '分类映射（未匹配项可一键新建、归入已有或留空）',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
            ),
          ),
          FrostedSurfaceCard(
            borderRadius: 20,
            child: Column(
              children: [
                for (var i = 0; i < _catMappings.length; i++) ...[
                  _MappingRowTile(
                    rawName: _catMappings[i].rawName,
                    subBadge:
                        '${_catMappings[i].type.label} · ${_catMappings[i].recordCount}笔',
                    targetLabel: _catMappings[i].target.createNew
                        ? '新建「${_catMappings[i].target.newName}」'
                        : (_catMappings[i].target.existingId != null
                              ? (catMap[_catMappings[i].target.existingId] ??
                                    '未分类')
                              : '暂不归类'),
                    isCreateNew: _catMappings[i].target.createNew,
                    onTap: () => _editCategoryMapping(
                      index: i,
                      existingCategories: categories,
                    ),
                  ),
                  if (i < _catMappings.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 16,
                      endIndent: 16,
                      color: tokens.divider,
                    ),
                ],
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),
        if (hasFilePaymentColumn) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              '支付方式映射（点击可调整或一键新建）',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
            ),
          ),
          FrostedSurfaceCard(
            borderRadius: 20,
            child: Column(
              children: [
                for (var i = 0; i < _pmMappings.length; i++) ...[
                  _MappingRowTile(
                    rawName: _pmMappings[i].rawName,
                    subBadge: '${_pmMappings[i].recordCount}笔',
                    targetLabel: _pmMappings[i].target.createNew
                        ? '新建「${_pmMappings[i].target.newName}」'
                        : (pmMap[_pmMappings[i].target.existingId] ?? '未设置'),
                    isCreateNew: _pmMappings[i].target.createNew,
                    onTap: () => _editPaymentMapping(
                      index: i,
                      existingMethods: paymentMethods,
                    ),
                  ),
                  if (i < _pmMappings.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 16,
                      endIndent: 16,
                      color: tokens.divider,
                    ),
                ],
              ],
            ),
          ),
        ] else
          FrostedSurfaceCard(
            borderRadius: 20,
            child: GlassTileRow(
              leading: Icon(
                FLucideIcons.creditCard,
                size: 18,
                color: tokens.accent,
              ),
              title: '默认支付方式',
              trailingText: _defaultPaymentMethodId == null
                  ? '不指定（留空）'
                  : (pmMap[_defaultPaymentMethodId] ?? '不指定（留空）'),
              onTap: () => _pickDefaultPaymentMethod(paymentMethods),
            ),
          ),
        const SizedBox(height: 20),

        Row(
          children: [
            Expanded(
              child: FrostedSurfaceCard(
                borderRadius: 999,
                onTap: _committing
                    ? null
                    : () => setState(() => _preview = null),
                child: SizedBox(
                  height: 48,
                  child: Center(
                    child: Text(
                      '重选文件',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _PrimaryActionPill(
                label: '确认导入',
                loading: _committing,
                onTap: _committing ? null : _commitImport,
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 第 28 屏：导出视图（筛选分组卡含自定义起止日期块 + 2 列文件格式卡 + 命中笔数摘要与导出主按钮）。
  Widget _buildExportView({
    required BuildContext context,
    required LiangqianThemeTokens tokens,
    required List<AccountBookRow> books,
    required AccountBookRow? targetBook,
    required String bookId,
    required List<BillListItem> exportItems,
  }) {
    final bottomPad = 24 + MediaQuery.paddingOf(context).bottom;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              // 1. 导出筛选分组卡（导出账本 / 日期范围 / 收支类型）
              FrostedSurfaceCard(
                borderRadius: 20,
                child: Column(
                  children: [
                    // 1.1 导出账本（两端对齐）
                    if (targetBook != null) ...[
                      InkWell(
                        onTap: () => _pickTargetBook(books, bookId),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Text(
                                '导出账本',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: tokens.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      BookCoverWidget(
                                        coverAssetId: targetBook.coverAssetId,
                                        sortOrder: targetBook.sortOrder,
                                        size: 22,
                                      ),
                                      const SizedBox(width: 7),
                                      Flexible(
                                        child: Text(
                                          targetBook.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                            color: tokens.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        FLucideIcons.chevronDown,
                                        size: 15,
                                        color: tokens.textTertiary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 16,
                        endIndent: 16,
                        color: tokens.divider,
                      ),
                    ],

                    // 1.2 日期范围（全部 / 本月 / 自定义 + 平滑展开开始/结束日期块）
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '日期范围',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: tokens.textSecondary,
                                ),
                              ),
                              _MiniSegmentPills<_ExportDateRange>(
                                items: _ExportDateRange.values,
                                selected: _exportRange,
                                labelBuilder: (r) => switch (r) {
                                  _ExportDateRange.all => '全部',
                                  _ExportDateRange.thisMonth => '本月',
                                  _ExportDateRange.custom => '自定义',
                                },
                                onSelected: (r) =>
                                    setState(() => _exportRange = r),
                              ),
                            ],
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            child: _exportRange == _ExportDateRange.custom
                                ? Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _DateRangeTile(
                                            label: '开始日期',
                                            dateText:
                                                DateTimeBoundary.formatLocalDateKey(
                                                  _customStartDate,
                                                ),
                                            onTap: () =>
                                                _pickCustomDate(isStart: true),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Icon(
                                            FLucideIcons.arrowRight,
                                            size: 14,
                                            color: tokens.textTertiary,
                                          ),
                                        ),
                                        Expanded(
                                          child: _DateRangeTile(
                                            label: '结束日期',
                                            dateText:
                                                DateTimeBoundary.formatLocalDateKey(
                                                  _customEndDate,
                                                ),
                                            onTap: () =>
                                                _pickCustomDate(isStart: false),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 16,
                      endIndent: 16,
                      color: tokens.divider,
                    ),

                    // 1.3 收支类型（全部 / 支出 / 收入）
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '收支类型',
                            style: TextStyle(
                              fontSize: 14,
                              color: tokens.textSecondary,
                            ),
                          ),
                          _MiniSegmentPills<TransactionType?>(
                            items: const [
                              null,
                              TransactionType.expense,
                              TransactionType.income,
                            ],
                            selected: _exportTypeFilter,
                            labelBuilder: (t) => t?.label ?? '全部',
                            onSelected: (t) =>
                                setState(() => _exportTypeFilter = t),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. 文件格式 2 列轻玻璃卡片（对齐第 28 屏）
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  '文件格式',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _ExportFormatCard(
                      title: 'Excel (.xlsx)',
                      subtitle: '表格查看',
                      icon: FLucideIcons.fileSpreadsheet,
                      iconColor: tokens.accent,
                      selected: _exportFormat == ExportFileFormat.xlsx,
                      onTap: () =>
                          setState(() => _exportFormat = ExportFileFormat.xlsx),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ExportFormatCard(
                      title: 'CSV (.csv)',
                      subtitle: '通用纯文本',
                      icon: FLucideIcons.fileText,
                      iconColor: const Color(0xFF2563EB),
                      selected: _exportFormat == ExportFileFormat.csv,
                      onTap: () =>
                          setState(() => _exportFormat = ExportFileFormat.csv),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 3. 底部克制等宽笔数摘要 + 导出账单主按钮
        Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TabularText(
                '所选范围内共 ${exportItems.length} 笔账单',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              _PrimaryActionPill(
                label: '导出账单',
                icon: FLucideIcons.download,
                loading: _exporting,
                onTap: _exporting
                    ? null
                    : () => _handleExport(
                        bookName: targetBook?.name ?? '日常账本',
                        items: exportItems,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TopCircleGlassButton extends StatelessWidget {
  const _TopCircleGlassButton({
    required this.semanticsLabel,
    required this.icon,
    required this.onTap,
  });

  final String semanticsLabel;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Semantics(
      label: semanticsLabel,
      button: true,
      child: FrostedSurfaceCard(
        borderRadius: 999,
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Center(child: Icon(icon, size: 18, color: tokens.textPrimary)),
        ),
      ),
    );
  }
}

class _SourceGroupedRow extends StatelessWidget {
  const _SourceGroupedRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Material(
      color: selected
          ? tokens.accent.withValues(alpha: tokens.isDark ? 0.14 : 0.06)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconColor.withValues(
                    alpha: tokens.isDark ? 0.22 : 0.14,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: tokens.isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : Colors.white.withValues(alpha: 0.88),
                    width: 0.8,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 18, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: selected ? tokens.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? tokens.accent
                        : tokens.textTertiary.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: tokens.accent.withValues(alpha: 0.36),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: selected
                    ? Icon(FLucideIcons.check, size: 12, color: tokens.onAccent)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniSegmentPills<T> extends StatelessWidget {
  const _MiniSegmentPills({
    required this.items,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
  });

  final List<T> items;
  final T selected;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: tokens.isDark
            ? const Color(0x521B2230)
            : const Color(0x88FFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.cardBorder, width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items)
            GestureDetector(
              onTap: () => onSelected(item),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  color: item == selected
                      ? (tokens.isDark
                            ? tokens.accentSoft
                            : const Color(0xF0FFFFFF))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  labelBuilder(item),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: item == selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: item == selected
                        ? tokens.accent
                        : tokens.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DateRangeTile extends StatelessWidget {
  const _DateRangeTile({
    required this.label,
    required this.dateText,
    required this.onTap,
  });

  final String label;
  final String dateText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: tokens.isDark
              ? const Color(0x661C2433)
              : const Color(0xBAFFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: tokens.isDark
                ? const Color(0x1EFFFFFF)
                : const Color(0xE8FFFFFF),
            width: 0.9,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  FLucideIcons.calendar,
                  size: 11.5,
                  color: tokens.textTertiary,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            TabularText(
              dateText,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportFormatCard extends StatelessWidget {
  const _ExportFormatCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      decoration: selected
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              border: Border.all(
                color: tokens.accent.withValues(alpha: 0.42),
                width: 1.3,
              ),
            )
          : null,
      child: FrostedSurfaceCard(
        borderRadius: 18,
        padding: const EdgeInsets.all(15),
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: selected ? tokens.accent : Colors.transparent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected
                        ? tokens.accent
                        : tokens.textTertiary.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: selected
                    ? Icon(FLucideIcons.check, size: 12, color: tokens.onAccent)
                    : null,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(
                      alpha: tokens.isDark ? 0.22 : 0.14,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: tokens.isDark
                          ? Colors.white.withValues(alpha: 0.14)
                          : Colors.white.withValues(alpha: 0.88),
                      width: 0.8,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, size: 19, color: iconColor),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PrimaryActionPill extends StatelessWidget {
  const _PrimaryActionPill({
    required this.label,
    required this.onTap,
    this.icon,
    this.loading = false,
  });

  final String label;
  final IconData? icon;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: tokens.orbGradientColors,
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: tokens.isDark ? 0.22 : 0.58),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: tokens.accent.withValues(alpha: 0.34),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: loading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: tokens.orbIconColor,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: tokens.orbIconColor),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.orbIconColor,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PreviewStatItem extends StatelessWidget {
  const _PreviewStatItem({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: tokens.textTertiary),
        ),
        const SizedBox(height: 3),
        TabularText(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: highlight ? tokens.accent : tokens.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _MappingRowTile extends StatelessWidget {
  const _MappingRowTile({
    required this.rawName,
    required this.subBadge,
    required this.targetLabel,
    required this.isCreateNew,
    required this.onTap,
  });

  final String rawName;
  final String subBadge;
  final String targetLabel;
  final bool isCreateNew;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rawName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  TabularText(
                    subBadge,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: tokens.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isCreateNew
                    ? tokens.budgetWarningBadgeBg
                    : tokens.accentSoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: isCreateNew
                      ? tokens.budgetWarningBadgeBorder
                      : tokens.accent.withValues(alpha: 0.24),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    targetLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isCreateNew
                          ? tokens.budgetWarningText
                          : tokens.accent,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    FLucideIcons.chevronRight,
                    size: 13,
                    color: isCreateNew
                        ? tokens.budgetWarningText
                        : tokens.accent,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
