import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../services/local_media_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/amount_expression_evaluator.dart';
import '../../utils/format_utils.dart';
import '../../utils/input_limits.dart';
import '../../widgets/datetime_picker_sheet.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import '../config/category_manage_page.dart';
import '../config/payment_method_manage_page.dart';

/// 极速记一笔全屏页（1:1 对齐 `docs/DESIGN.md` v6 第 02/16 屏与任务 5.4）：
/// - 顶栏：取消 | `支出 / 收入` 分段胶囊 | 临时换账本胶囊；
/// - 中部：4 列大圆角语义色玻璃分类网格（末尾带虚线「管理」快捷入口）；
/// - 附件条：有图时浮现圆角缩略图条（无图零占位）；
/// - 方案 A 48px 单行融合输入条（左侧 112px 支付胶囊 + 右侧备注/大号实时等宽金额/相机）；
/// - 点击「备注...」唤起系统输入法时，键盘上方平滑展开「备注 + 选填商户 + 最近高频商户快选」轻玻璃浮条；
/// - 经典高频单手 4×4 玻璃键盘（`今天/短日期`、`+`、`-`、`⌫`、`完成/=`）。
class QuickEntryPage extends ConsumerStatefulWidget {
  const QuickEntryPage({super.key, this.editingBill});

  /// 非空时进入编辑已有账单模式并完整回填字段与关联图片。
  final BillDetailData? editingBill;

  @override
  ConsumerState<QuickEntryPage> createState() => _QuickEntryPageState();
}

class _QuickEntryPageState extends ConsumerState<QuickEntryPage> {
  final _calc = AmountExpressionEvaluator();
  final _remarkCtrl = TextEditingController();
  final _merchantCtrl = TextEditingController();
  final _remarkFocus = FocusNode();
  final _merchantFocus = FocusNode();

  late String _bookId;
  late TransactionType _type;
  late DateTime _occurredLocal;
  String? _selectedCategoryId;
  String? _selectedPaymentMethodId;
  final List<MediaAssetRow> _attachments = [];

  /// 是否处于备注/选填商户系统输入法展开态。
  bool _editingNote = false;
  bool _saving = false;

  bool get _isEditMode => widget.editingBill != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editingBill;
    if (editing != null) {
      final bill = editing.item.bill;
      _bookId = bill.accountBookId;
      _type = editing.item.type;
      _occurredLocal = editing.item.occurredLocal;
      _selectedCategoryId = bill.categoryId;
      _selectedPaymentMethodId = bill.paymentMethodId;
      _calc.setFromCents(bill.amountCents);
      _remarkCtrl.text = bill.remark ?? '';
      _merchantCtrl.text = bill.merchant ?? '';
      _attachments.addAll(editing.attachments.map((a) => a.asset));
    } else {
      final activeBook = ref.read(activeBookProvider);
      _bookId = activeBook?.id ?? '';
      _type = TransactionType.expense;
      _occurredLocal = ref.read(clockProvider).nowUtc().toLocal();
    }
  }

  @override
  void dispose() {
    _remarkCtrl.dispose();
    _merchantCtrl.dispose();
    _remarkFocus.dispose();
    _merchantFocus.dispose();
    super.dispose();
  }

  /// 生成单行融合条内的备注/商户回显摘要（例如 `瑞幸咖啡 · 生椰拿铁少冰`）。
  String get _noteSummary {
    final m = _merchantCtrl.text.trim();
    final r = _remarkCtrl.text.trim();
    if (m.isNotEmpty && r.isNotEmpty) return '$m · $r';
    if (m.isNotEmpty) return m;
    return r;
  }

  /// 判断所选日期是否为设备本地自然「今天」。
  bool get _isToday {
    final now = ref.read(clockProvider).nowUtc().toLocal();
    return _occurredLocal.year == now.year &&
        _occurredLocal.month == now.month &&
        _occurredLocal.day == now.day;
  }

  String get _dateKeyLabel =>
      _isToday ? '今天' : '${_occurredLocal.month}/${_occurredLocal.day}';

  /// 展开系统输入法进入备注 + 选填商户编辑态。
  void _openNoteEditor() {
    setState(() => _editingNote = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _remarkFocus.requestFocus();
    });
  }

  /// 收起系统输入法回到 4×4 数字键盘。
  void _closeNoteEditor() {
    FocusScope.of(context).unfocus();
    setState(() => _editingNote = false);
  }

  /// 弹出单层真毛玻璃临时换账本抽屉。
  Future<void> _pickBook() async {
    final books = ref.read(activeBooksProvider).valueOrNull ?? const [];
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
                  '选择入账账本',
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
                      if (_bookId != books[i].id) {
                        _bookId = books[i].id;
                        _selectedCategoryId = null;
                        _selectedPaymentMethodId = null;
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
                              fontWeight: books[i].id == _bookId
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (books[i].id == _bookId)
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

  /// 弹出单层真毛玻璃支付方式选择抽屉。
  Future<void> _pickPaymentMethod(List<PaymentMethodRow> methods) async {
    await showFrostedBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final tokens = ctx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    Text(
                      '支付方式',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    FButton(
                      variant: .ghost,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () {
                        Navigator.of(ctx).pop();
                        if (_bookId.isEmpty) return;
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PaymentMethodManagePage(bookId: _bookId),
                          ),
                        );
                      },
                      child: Text(
                        '管理',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: tokens.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (methods.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    '暂无可用支付方式',
                    style: TextStyle(color: tokens.textSecondary),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (var i = 0; i < methods.length; i++) ...[
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              setState(
                                () => _selectedPaymentMethodId = methods[i].id,
                              );
                              Navigator.of(ctx).pop();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  PaymentIconWidget(
                                    iconKey: methods[i].iconKey,
                                    size: 32,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      methods[i].name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight:
                                            methods[i].id ==
                                                _selectedPaymentMethodId
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (methods[i].id == _selectedPaymentMethodId)
                                    Icon(
                                      FLucideIcons.check,
                                      size: 17,
                                      color: tokens.accent,
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (i < methods.length - 1)
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              indent: 50,
                              color: tokens.divider,
                            ),
                        ],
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

  /// 弹出唯一 1 层真毛玻璃一体化日期与时间选择抽屉（支持月历 / 年月滚轮 / 24h 时刻原地切页）。
  Future<void> _pickDateTime() async {
    final picked = await showDateTimePickerSheet(
      context: context,
      initialDateTime: _occurredLocal,
      now: ref.read(clockProvider).nowUtc().toLocal(),
    );
    if (picked != null && mounted) {
      setState(() => _occurredLocal = picked);
    }
  }

  /// 弹出单层轻玻璃图片来源选择抽屉（相册选择 | 拍照）。
  Future<void> _pickAttachmentImage() async {
    final remaining =
        LocalMediaService.maxAttachmentsPerBill - _attachments.length;
    if (remaining <= 0) {
      showGlassToast(
        context,
        message: '单笔账单最多添加 ${LocalMediaService.maxAttachmentsPerBill} 张图片',
        icon: FLucideIcons.image,
      );
      return;
    }

    final source = await showFrostedBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) {
        final tokens = ctx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '添加账单图片',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _SheetSourceButton(
                      icon: FLucideIcons.image,
                      label: '相册选择',
                      onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SheetSourceButton(
                      icon: FLucideIcons.camera,
                      label: '拍照',
                      onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (source == null || !mounted) return;
    final added = await ref
        .read(localMediaServiceProvider)
        .pickAndSaveBillImages(
          accountBookId: _bookId,
          source: source,
          maxCount: remaining,
        );
    if (added.isNotEmpty && mounted) {
      setState(() => _attachments.addAll(added));
    }
  }

  /// 点击键盘右下角 `=` 或 `完成` 按钮。
  Future<void> _handleConfirmOrEval(
    List<CategoryRow> categories,
    List<PaymentMethodRow> paymentMethods,
  ) async {
    // 若当前算式含未求值的 `+` / `-`，先原地求值展示最终金额
    if (_calc.hasPendingOperator) {
      final exceeding = _calc.isExceedingMax;
      late final bool ok;
      setState(() {
        ok = _calc.evaluateInPlace();
      });
      if (!ok) {
        showGlassToast(
          context,
          message: exceeding ? '单笔金额不能超过 ¥999,999,999.99' : '金额需大于 0',
          icon: FLucideIcons.alertCircle,
        );
      }
      return;
    }

    final cents = _calc.evaluateCents();
    if (cents == null || cents <= 0) {
      showGlassToast(
        context,
        message: '请输入大于 0 的金额',
        icon: FLucideIcons.alertCircle,
      );
      return;
    }
    if (cents > InputLimits.maxAmountCents) {
      showGlassToast(
        context,
        message: '单笔金额不能超过 ¥999,999,999.99',
        icon: FLucideIcons.alertCircle,
      );
      return;
    }
    if (_bookId.isEmpty) {
      showGlassToast(
        context,
        message: '请先选择账本',
        icon: FLucideIcons.alertCircle,
      );
      return;
    }
    if (_saving) return;

    // 自动兜底当前类型首个有效分类与默认支付方式
    final effectiveCategoryId =
        (_selectedCategoryId != null &&
            categories.any((c) => c.id == _selectedCategoryId))
        ? _selectedCategoryId
        : categories.firstOrNull?.id;

    final defaultPmId = ref.read(defaultPaymentMethodIdProvider(_bookId));
    final effectivePaymentId =
        (_selectedPaymentMethodId != null &&
            paymentMethods.any((p) => p.id == _selectedPaymentMethodId))
        ? _selectedPaymentMethodId
        : (defaultPmId != null && paymentMethods.any((p) => p.id == defaultPmId)
              ? defaultPmId
              : paymentMethods.firstOrNull?.id);

    setState(() => _saving = true);
    try {
      final repo = ref.read(billRepositoryProvider);
      final occurredUtcMs = _occurredLocal.toUtc().millisecondsSinceEpoch;
      final assetIds = _attachments.map((a) => a.id).toList();

      if (_isEditMode) {
        await repo.updateBill(
          billId: widget.editingBill!.item.bill.id,
          accountBookId: _bookId,
          transactionType: _type,
          amountCents: cents,
          occurredAtUtcMs: occurredUtcMs,
          categoryId: effectiveCategoryId,
          paymentMethodId: effectivePaymentId,
          merchant: _merchantCtrl.text,
          remark: _remarkCtrl.text,
          attachmentAssetIds: assetIds,
        );
      } else {
        await repo.createBill(
          accountBookId: _bookId,
          transactionType: _type,
          amountCents: cents,
          occurredAtUtcMs: occurredUtcMs,
          categoryId: effectiveCategoryId,
          paymentMethodId: effectivePaymentId,
          merchant: _merchantCtrl.text,
          remark: _remarkCtrl.text,
          attachmentAssetIds: assetIds,
        );
      }

      // 刷新商户缓存，并将活跃月份切到记账所在月，方便返回首页立即看到新流水
      ref.invalidate(recentMerchantsProvider(_bookId));
      final targetMonthKey = DateTimeBoundary.formatMonthKey(
        _occurredLocal.year,
        _occurredLocal.month,
      );
      ref.read(selectedMonthProvider.notifier).setMonth(targetMonthKey);
      if (ref.read(activeBookProvider)?.id != _bookId) {
        await ref.read(activeBookIdProvider.notifier).selectBook(_bookId);
      }

      if (mounted) {
        showGlassToast(
          context,
          message: _isEditMode
              ? '账单已更新'
              : '已记录 ${MoneyFormatter.formatCents(cents, withSymbol: true)}',
        );
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final books = ref.watch(activeBooksProvider).valueOrNull ?? const [];
    final currentBook =
        books.where((b) => b.id == _bookId).firstOrNull ?? books.firstOrNull;
    if (_bookId.isEmpty && currentBook != null) {
      _bookId = currentBook.id;
    }

    final rawCategories = _bookId.isEmpty
        ? const <CategoryRow>[]
        : (ref
                  .watch(
                    bookCategoriesProvider((
                      bookId: _bookId,
                      type: _type,
                      includeArchived: false,
                    )),
                  )
                  .valueOrNull ??
              const <CategoryRow>[]);

    // 编辑历史账单时保留其关联的已归档分类，避免保存时静默篡改原分类
    final editingCategory = widget.editingBill?.item.category;
    final categories =
        (_isEditMode &&
            editingCategory != null &&
            editingCategory.accountBookId == _bookId &&
            editingCategory.transactionType == _type.dbValue &&
            !rawCategories.any((c) => c.id == editingCategory.id))
        ? [editingCategory, ...rawCategories]
        : rawCategories;

    final rawPaymentMethods = _bookId.isEmpty
        ? const <PaymentMethodRow>[]
        : (ref
                  .watch(
                    bookPaymentMethodsProvider((
                      bookId: _bookId,
                      includeArchived: false,
                    )),
                  )
                  .valueOrNull ??
              const <PaymentMethodRow>[]);

    // 编辑历史账单时保留其关联的已归档支付方式，避免静默覆盖为默认渠道
    final editingPayment = widget.editingBill?.item.paymentMethod;
    final paymentMethods =
        (_isEditMode &&
            editingPayment != null &&
            editingPayment.accountBookId == _bookId &&
            !rawPaymentMethods.any((p) => p.id == editingPayment.id))
        ? [editingPayment, ...rawPaymentMethods]
        : rawPaymentMethods;

    final defaultPmId = _bookId.isEmpty
        ? null
        : ref.watch(defaultPaymentMethodIdProvider(_bookId));

    // 解析当前高亮分类与支付方式（首次加载时自动选中首项/默认项）
    final activeCategoryId =
        (_selectedCategoryId != null &&
            categories.any((c) => c.id == _selectedCategoryId))
        ? _selectedCategoryId
        : categories.firstOrNull?.id;

    final activePayment =
        paymentMethods
            .where((p) => p.id == _selectedPaymentMethodId)
            .firstOrNull ??
        (defaultPmId != null
            ? paymentMethods.where((p) => p.id == defaultPmId).firstOrNull
            : null) ??
        paymentMethods.firstOrNull;

    final recentMerchants = _bookId.isEmpty
        ? const <String>[]
        : (ref.watch(recentMerchantsProvider(_bookId)).valueOrNull ??
              const <String>[]);

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 1. 极简顶栏：取消 | 支出/收入分段胶囊 | 账本胶囊
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                child: Row(
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(context).pop(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        child: Text(
                          '取消',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 148,
                      child: FrostedSegmentedTabs<TransactionType>(
                        items: TransactionType.values,
                        selected: _type,
                        labelBuilder: (t) => t.label,
                        onSelected: (next) {
                          if (next == _type) return;
                          setState(() {
                            _type = next;
                            _selectedCategoryId = null;
                          });
                        },
                      ),
                    ),
                    const Spacer(),
                    FrostedSurfaceCard(
                      borderRadius: 999,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      onTap: _pickBook,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 104),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                currentBook?.name ?? '日常账本',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              FLucideIcons.chevronDown,
                              size: 13,
                              color: tokens.textTertiary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 2. 4 列大圆角语义色玻璃分类网格（末尾带虚线「管理」入口）
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: FrostedSurfaceCard(
                    borderRadius: 24,
                    padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
                    child: GridView.builder(
                      itemCount: categories.length + 1,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 14,
                            crossAxisSpacing: 6,
                            childAspectRatio: 0.92,
                          ),
                      itemBuilder: (ctx, index) {
                        // 末尾虚线「管理」入口
                        if (index == categories.length) {
                          return _CategoryManageShortcutTile(
                            onTap: () {
                              if (_bookId.isEmpty) return;
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CategoryManagePage(
                                    bookId: _bookId,
                                    initialType: _type,
                                  ),
                                ),
                              );
                            },
                          );
                        }

                        final cat = categories[index];
                        final selected = cat.id == activeCategoryId;
                        final pair = tokens.colorForCategory(cat.colorKey);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (_editingNote) _closeNoteEditor();
                            setState(() => _selectedCategoryId = cat.id);
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? pair.foreground
                                      : pair.background,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: selected
                                        ? Colors.white.withValues(alpha: 0.72)
                                        : pair.foreground.withValues(
                                            alpha: 0.16,
                                          ),
                                    width: selected ? 1.4 : 0.8,
                                  ),
                                  boxShadow: selected
                                      ? [
                                          BoxShadow(
                                            color: pair.foreground.withValues(
                                              alpha: 0.34,
                                            ),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ]
                                      : null,
                                ),
                                alignment: Alignment.center,
                                child: CategoryIconWidget(
                                  iconKey: cat.iconKey,
                                  colorKey: cat.colorKey,
                                  size: 24,
                                  iconSize: 23,
                                  showContainer: false,
                                  colorOverride: selected ? Colors.white : null,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                cat.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? tokens.textPrimary
                                      : tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),

              // 3. 图片缩略图条（有图才浮现，无图零占位）
              if (_attachments.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: _EntryAttachmentStrip(
                    attachments: _attachments,
                    onRemoveAt: (idx) =>
                        setState(() => _attachments.removeAt(idx)),
                    onAddMore: _pickAttachmentImage,
                  ),
                ),

              // 4. 底部操作托盘：输入法展开态（备注 + 选填商户 + 最近商户）或 融合条 + 4×4 键盘
              if (_editingNote)
                _ExpandedNoteMerchantTray(
                  remarkController: _remarkCtrl,
                  merchantController: _merchantCtrl,
                  remarkFocus: _remarkFocus,
                  merchantFocus: _merchantFocus,
                  recentMerchants: recentMerchants,
                  onPickMerchant: (m) {
                    setState(() => _merchantCtrl.text = m);
                  },
                  onDone: _closeNoteEditor,
                )
              else
                _KeypadTray(
                  paymentMethod: activePayment,
                  noteSummary: _noteSummary,
                  amountDisplay: _calc.formattedDisplay,
                  dateLabel: _dateKeyLabel,
                  showEqualsKey: _calc.hasPendingOperator,
                  saving: _saving,
                  onTapPayment: () => _pickPaymentMethod(paymentMethods),
                  onTapNote: _openNoteEditor,
                  onTapCamera: _pickAttachmentImage,
                  onTapDate: _pickDateTime,
                  onInputDigit: (d) => setState(() => _calc.inputDigit(d)),
                  onInputDot: () => setState(() => _calc.inputDecimalPoint()),
                  onInputOp: (op) => setState(() => _calc.inputOperator(op)),
                  onBackspace: () => setState(() => _calc.backspace()),
                  onConfirm: () =>
                      _handleConfirmOrEval(categories, paymentMethods),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 分类网格末尾虚线「管理」快捷格。
class _CategoryManageShortcutTile extends StatelessWidget {
  const _CategoryManageShortcutTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: tokens.isDark
                  ? const Color(0x33262C3A)
                  : const Color(0x66FFFFFF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: tokens.textTertiary.withValues(alpha: 0.45),
                width: 1,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              FLucideIcons.settings2,
              size: 21,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '管理',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: tokens.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 方案 A 单行融合输入条 + 经典高频单手 4×4 玻璃键盘托盘。
class _KeypadTray extends StatelessWidget {
  const _KeypadTray({
    required this.paymentMethod,
    required this.noteSummary,
    required this.amountDisplay,
    required this.dateLabel,
    required this.showEqualsKey,
    required this.saving,
    required this.onTapPayment,
    required this.onTapNote,
    required this.onTapCamera,
    required this.onTapDate,
    required this.onInputDigit,
    required this.onInputDot,
    required this.onInputOp,
    required this.onBackspace,
    required this.onConfirm,
  });

  final PaymentMethodRow? paymentMethod;
  final String noteSummary;
  final String amountDisplay;
  final String dateLabel;
  final bool showEqualsKey;
  final bool saving;
  final VoidCallback onTapPayment;
  final VoidCallback onTapNote;
  final VoidCallback onTapCamera;
  final VoidCallback onTapDate;
  final ValueChanged<String> onInputDigit;
  final VoidCallback onInputDot;
  final ValueChanged<String> onInputOp;
  final VoidCallback onBackspace;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: tokens.chromeGradientColors,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: tokens.chromeBorder, width: 1)),
        boxShadow: [
          BoxShadow(
            color: tokens.isDark
                ? const Color(0x52000000)
                : tokens.cardShadowColor.withValues(alpha: 0.20),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. 方案 A 单行融合输入条（高度 48px）
          SizedBox(
            height: 48,
            child: Row(
              children: [
                // 左侧：支付方式轻玻璃胶囊（max-width 112px，2~5 字完整展示不截断）
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: FrostedSurfaceCard(
                    borderRadius: 14,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 0,
                    ),
                    onTap: onTapPayment,
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          PaymentIconWidget(
                            iconKey: paymentMethod?.iconKey,
                            size: 16,
                            filledBadge: false,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              paymentMethod?.name ?? '支付',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                          Icon(
                            FLucideIcons.chevronDown,
                            size: 12,
                            color: tokens.textTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // 右侧：一体化通透玻璃框（备注 + 大号等宽实时金额 + 相机按钮）
                Expanded(
                  child: FrostedSurfaceCard(
                    borderRadius: 14,
                    padding: const EdgeInsets.fromLTRB(12, 0, 5, 0),
                    child: SizedBox(
                      height: 48,
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: onTapNote,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  noteSummary.isEmpty ? '备注...' : noteSummary,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: noteSummary.isEmpty
                                        ? tokens.textTertiary
                                        : tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 130),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: TabularText(
                                amountDisplay,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Semantics(
                            label: '添加图片',
                            button: true,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: onTapCamera,
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: tokens.isDark
                                      ? const Color(0x40262C3A)
                                      : const Color(0x99FFFFFF),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: tokens.cardBorder,
                                    width: 0.8,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  FLucideIcons.camera,
                                  size: 17,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 2. 经典单手 4×4 玻璃键盘（Row 1~4）
          _KeypadRow(
            children: [
              _NumKey(label: '7', onTap: () => onInputDigit('7')),
              _NumKey(label: '8', onTap: () => onInputDigit('8')),
              _NumKey(label: '9', onTap: () => onInputDigit('9')),
              _OpKey(
                onTap: onTapDate,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(FLucideIcons.calendar, size: 15, color: tokens.accent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: TabularText(
                        dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _KeypadRow(
            children: [
              _NumKey(label: '4', onTap: () => onInputDigit('4')),
              _NumKey(label: '5', onTap: () => onInputDigit('5')),
              _NumKey(label: '6', onTap: () => onInputDigit('6')),
              _OpKey(
                onTap: () => onInputOp('+'),
                child: Text(
                  '+',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: tokens.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _KeypadRow(
            children: [
              _NumKey(label: '1', onTap: () => onInputDigit('1')),
              _NumKey(label: '2', onTap: () => onInputDigit('2')),
              _NumKey(label: '3', onTap: () => onInputDigit('3')),
              _OpKey(
                onTap: () => onInputOp('-'),
                child: Text(
                  '−',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: tokens.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _KeypadRow(
            children: [
              _NumKey(label: '.', onTap: onInputDot),
              _NumKey(label: '0', onTap: () => onInputDigit('0')),
              _OpKey(
                semanticsLabel: '退格删除',
                onTap: onBackspace,
                child: Icon(
                  FLucideIcons.delete,
                  size: 20,
                  color: tokens.textPrimary,
                ),
              ),
              _PrimaryConfirmKey(
                label: showEqualsKey ? '=' : '完成',
                loading: saving,
                onTap: onConfirm,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KeypadRow extends StatelessWidget {
  const _KeypadRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: children[i]),
        ],
      ],
    );
  }
}

class _NumKey extends StatelessWidget {
  const _NumKey({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return FrostedSurfaceCard(
      borderRadius: 14,
      onTap: onTap,
      child: SizedBox(
        height: 52,
        child: Center(
          child: TabularText(
            label,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _OpKey extends StatelessWidget {
  const _OpKey({required this.child, required this.onTap, this.semanticsLabel});

  final Widget child;
  final VoidCallback onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final button = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: tokens.isDark
                ? const Color(0x521F2836)
                : const Color(0xB8EAF5F4),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tokens.cardBorder, width: 0.9),
          ),
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
    if (semanticsLabel == null) return button;
    return Semantics(label: semanticsLabel, button: true, child: button);
  }
}

class _PrimaryConfirmKey extends StatelessWidget {
  const _PrimaryConfirmKey({
    required this.label,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: tokens.orbGradientColors,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: Colors.white.withValues(alpha: tokens.isDark ? 0.20 : 0.56),
            width: 0.9,
          ),
          boxShadow: [
            BoxShadow(
              color: tokens.accent.withValues(alpha: 0.30),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: loading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: tokens.orbIconColor,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  fontSize: label == '=' ? 24 : 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.orbIconColor,
                ),
              ),
      ),
    );
  }
}

/// 记一笔输入法展开态轻玻璃输入浮条（对齐 `docs/DESIGN.md` v6 第 4.2 节）：
/// 包含默认聚焦的「备注」主行、可选的「商户 / 交易方（选填）」辅行，以及本地高频最近商户快选胶囊。
class _ExpandedNoteMerchantTray extends StatelessWidget {
  const _ExpandedNoteMerchantTray({
    required this.remarkController,
    required this.merchantController,
    required this.remarkFocus,
    required this.merchantFocus,
    required this.recentMerchants,
    required this.onPickMerchant,
    required this.onDone,
  });

  final TextEditingController remarkController;
  final TextEditingController merchantController;
  final FocusNode remarkFocus;
  final FocusNode merchantFocus;
  final List<String> recentMerchants;
  final ValueChanged<String> onPickMerchant;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: tokens.chromeGradientColors,
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: tokens.chromeBorder, width: 1)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 备注主行 + 收起确认按钮
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: tokens.isDark
                        ? const Color(0x66121722)
                        : const Color(0xD9FFFFFF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tokens.cardBorder, width: 0.9),
                  ),
                  alignment: Alignment.center,
                  child: TextField(
                    controller: remarkController,
                    focusNode: remarkFocus,
                    maxLength: InputLimits.billRemarkUiMax,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onDone(),
                    style: TextStyle(fontSize: 14.5, color: tokens.textPrimary),
                    decoration: InputDecoration(
                      hintText: '写点备注（如生椰拿铁少冰）',
                      hintStyle: TextStyle(
                        fontSize: 13.5,
                        color: tokens.textTertiary,
                      ),
                      counterText: '',
                      isCollapsed: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onDone,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: tokens.accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '收起',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.onAccent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 2. 商户 / 交易方（选填）辅行
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: tokens.isDark
                  ? const Color(0x52121722)
                  : const Color(0xB8FFFFFF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.cardBorder, width: 0.8),
            ),
            child: Row(
              children: [
                Icon(FLucideIcons.store, size: 15, color: tokens.textTertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: merchantController,
                    focusNode: merchantFocus,
                    maxLength: InputLimits.billMerchantUiMax,
                    inputFormatters: InputLimits.singleLineFormatters(
                      InputLimits.billMerchantUiMax,
                    ),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => onDone(),
                    style: TextStyle(fontSize: 13.5, color: tokens.textPrimary),
                    decoration: InputDecoration(
                      hintText: '商户 / 交易方（选填）',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: tokens.textTertiary,
                      ),
                      counterText: '',
                      isCollapsed: true,
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. 本地 SQLite 高频最近商户快选胶囊
          if (recentMerchants.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 30,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: recentMerchants.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final name = recentMerchants[i];
                  return GestureDetector(
                    onTap: () => onPickMerchant(name),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: tokens.accent.withValues(alpha: 0.25),
                          width: 0.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        name,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tokens.accent,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 记一笔有图才浮现的圆角缩略图条（带删除徽标与追加 `+` 按钮）。
class _EntryAttachmentStrip extends ConsumerWidget {
  const _EntryAttachmentStrip({
    required this.attachments,
    required this.onRemoveAt,
    required this.onAddMore,
  });

  final List<MediaAssetRow> attachments;
  final ValueChanged<int> onRemoveAt;
  final VoidCallback onAddMore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    const size = 56.0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = (size * dpr).round().clamp(96, 320);

    return SizedBox(
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount:
            attachments.length +
            (attachments.length < LocalMediaService.maxAttachmentsPerBill
                ? 1
                : 0),
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, index) {
          if (index == attachments.length) {
            return GestureDetector(
              onTap: onAddMore,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: tokens.isDark
                      ? const Color(0x40262C3A)
                      : const Color(0xA6FFFFFF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tokens.cardBorder, width: 0.9),
                ),
                alignment: Alignment.center,
                child: Icon(
                  FLucideIcons.plus,
                  size: 20,
                  color: tokens.textSecondary,
                ),
              ),
            );
          }

          final asset = attachments[index];
          final file = asset.localPath == null
              ? null
              : ref.watch(localMediaFileProvider(asset.localPath!)).valueOrNull;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: tokens.divider,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tokens.cardBorder, width: 0.9),
                ),
                clipBehavior: Clip.antiAlias,
                child: file == null
                    ? Icon(
                        FLucideIcons.image,
                        size: 20,
                        color: tokens.textTertiary,
                      )
                    : Image.file(file, fit: BoxFit.cover, cacheWidth: cachePx),
              ),
              Positioned(
                top: -4,
                right: -4,
                child: GestureDetector(
                  onTap: () => onRemoveAt(index),
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      FLucideIcons.x,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SheetSourceButton extends StatelessWidget {
  const _SheetSourceButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            color: tokens.isDark
                ? const Color(0x521F2A34)
                : const Color(0xECF8FCFB),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: tokens.accent.withValues(
                alpha: tokens.isDark ? 0.34 : 0.24,
              ),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: tokens.accent),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tokens.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
