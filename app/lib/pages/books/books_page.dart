import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../models/budget_models.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../services/book_templates.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_catalog.dart';
import '../../utils/format_utils.dart';
import '../../utils/input_limits.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import '../import_bills/import_bills_page.dart';

/// 账本管理页（1:1 对齐 Stitch 第 `09` 屏 `BookManagement.html`）。
///
/// - 每张玻璃卡左侧展示 `44×44` 自定义上传封面图或「封面色 + 图标」，顶部含类型徽标与「当前」圆点徽章，
///   底部分割线下方展示本月支出与笔数（第 3 批接入账单表后自动实时聚合）；
/// - 底部悬浮全宽液态玻璃「+ 新建账本」主按钮，同时顶栏保留快捷 `+` 按钮。
class BooksPage extends ConsumerWidget {
  const BooksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final booksAsync = ref.watch(activeBooksProvider);
    final activeBook = ref.watch(activeBookProvider);
    final monthKey = ref.watch(selectedMonthProvider);
    final monthNum = DateTimeBoundary.parseMonthKey(monthKey).month;

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  const GlassPageHeader(title: '账本与共享'),
                  Expanded(
                    child: booksAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (e, _) => Center(child: Text('加载失败：$e')),
                      data: (books) => ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          2,
                          16,
                          96 + MediaQuery.paddingOf(context).bottom,
                        ),
                        itemCount: books.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (ctx, index) {
                          final book = books[index];
                          final isActive = book.id == activeBook?.id;
                          final bookType = BookType.fromDb(book.type);
                          final stat = ref
                              .watch(
                                bookMonthStatProvider((
                                  bookId: book.id,
                                  monthKey: monthKey,
                                )),
                              )
                              .valueOrNull;
                          return _BookGlassCard(
                            book: book,
                            bookType: bookType,
                            isActive: isActive,
                            monthNum: monthNum,
                            monthExpenseCents: stat?.expenseCents ?? 0,
                            monthBillCount: stat?.billCount ?? 0,
                            canDelete: books.length > 1,
                            onTap: () => showCreateOrEditBookSheet(
                              context: ctx,
                              ref: ref,
                              editingBook: book,
                            ),
                            onOpenActions: () => _showBookActionsSheet(
                              hostContext: ctx,
                              ref: ref,
                              book: book,
                              bookType: bookType,
                              totalCount: books.length,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),

              // 底部全宽液态玻璃「+ 新建账本」主按钮（对齐 Stitch 第 09 屏）
              Positioned(
                left: 16,
                right: 16,
                bottom: 18 + MediaQuery.paddingOf(context).bottom,
                child: _LiquidPrimaryPillButton(
                  label: '新建账本',
                  icon: FLucideIcons.plus,
                  tokens: tokens,
                  onTap: () =>
                      showCreateOrEditBookSheet(context: context, ref: ref),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 弹出第 25 屏「账本操作」紧凑真毛玻璃底部抽屉（替代原生 Material 白框 PopupMenuButton）。
  Future<void> _showBookActionsSheet({
    required BuildContext hostContext,
    required WidgetRef ref,
    required AccountBookRow book,
    required BookType bookType,
    required int totalCount,
  }) {
    final canDelete = totalCount > 1;
    return showFrostedBottomSheet<void>(
      context: hostContext,
      builder: (sheetCtx) {
        final tokens = sheetCtx.lqTokens;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. 顶部账本摘要头 + 右侧圆钮关闭
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  children: [
                    BookCoverWidget(
                      coverAssetId: book.coverAssetId,
                      sortOrder: book.sortOrder,
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            book.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: bookType == BookType.shared
                                  ? tokens.accentSoft
                                  : (tokens.isDark
                                        ? const Color(0x33FFFFFF)
                                        : const Color(0xB3FFFFFF)),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: bookType == BookType.shared
                                    ? tokens.accent.withValues(alpha: 0.28)
                                    : tokens.cardBorder,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              bookType == BookType.shared ? '共享' : '个人',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: bookType == BookType.shared
                                    ? tokens.accent
                                    : tokens.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.of(sheetCtx).pop(),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: tokens.isDark
                              ? const Color(0x40FFFFFF)
                              : const Color(0xB8FFFFFF),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: tokens.cardBorder,
                            width: 0.8,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          FLucideIcons.x,
                          size: 16,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. 中段内嵌微透圆角分组卡（1:1 对齐 Stitch 第 25 屏：编辑账本 / 成员与邀请[仅共享] / 导入导出）
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: tokens.isDark
                        ? const [Color(0x9E222A36), Color(0x82161C26)]
                        : const [Color(0xC2FFFFFF), Color(0x99FFFFFF)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: tokens.isDark
                        ? const Color(0x1CFFFFFF)
                        : const Color(0xEBFFFFFF),
                    width: 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _BookActionRow(
                      icon: FLucideIcons.pencil,
                      iconColor: tokens.accent,
                      label: '编辑账本',
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        showCreateOrEditBookSheet(
                          context: hostContext,
                          ref: ref,
                          editingBook: book,
                        );
                      },
                    ),
                    if (bookType == BookType.shared) ...[
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 56,
                        endIndent: 16,
                        color: tokens.divider,
                      ),
                      _BookActionRow(
                        icon: FLucideIcons.users,
                        iconColor: const Color(0xFF2563EB),
                        label: '成员与邀请',
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          showGlassToast(
                            hostContext,
                            message: '多人云共享将在后续版本开放',
                            icon: FLucideIcons.users,
                          );
                        },
                      ),
                    ],
                    Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 56,
                      endIndent: 16,
                      color: tokens.divider,
                    ),
                    _BookActionRow(
                      icon: FLucideIcons.arrowLeftRight,
                      iconColor: const Color(0xFFD97706),
                      label: '导入 / 导出',
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        Navigator.of(hostContext).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ImportBillsPage(initialBookId: book.id),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. 底部拉开 12px 视觉隔离的柔和淡玫红轻玻璃「删除账本」按钮
              Opacity(
                opacity: canDelete ? 1.0 : 0.45,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: canDelete
                        ? () {
                            Navigator.of(sheetCtx).pop();
                            _confirmDeleteBook(
                              hostContext,
                              ref,
                              book,
                              totalCount,
                            );
                          }
                        : null,
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: tokens.deleteSoftBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: tokens.deleteSoftBorder,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            FLucideIcons.trash2,
                            size: 16,
                            color: tokens.deleteSoftText,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            canDelete ? '删除账本' : '唯一账本不可删除',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: tokens.deleteSoftText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmDeleteBook(
    BuildContext context,
    WidgetRef ref,
    AccountBookRow book,
    int totalCount,
  ) async {
    if (totalCount <= 1) return;

    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: '删除账本',
      message: '确定删除「${book.name}」？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;

    final nextActiveId = await ref
        .read(bookRepositoryProvider)
        .softDeleteBook(book.id);
    await ref.read(activeBookIdProvider.notifier).selectBook(nextActiveId);
    if (context.mounted) {
      showGlassToast(
        context,
        message: '已删除「${book.name}」',
        icon: FLucideIcons.trash2,
      );
    }
  }
}

class _BookActionRow extends StatelessWidget {
  const _BookActionRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconColor.withValues(
                    alpha: tokens.isDark ? 0.22 : 0.14,
                  ),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tokens.isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : Colors.white.withValues(alpha: 0.85),
                    width: 0.8,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 15.5, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              Icon(
                FLucideIcons.chevronRight,
                size: 16,
                color: tokens.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 账本管理页双层结构玻璃卡片（对齐 Stitch 第 09 屏）。
class _BookGlassCard extends StatelessWidget {
  const _BookGlassCard({
    required this.book,
    required this.bookType,
    required this.isActive,
    required this.monthNum,
    required this.monthExpenseCents,
    required this.monthBillCount,
    required this.canDelete,
    required this.onTap,
    required this.onOpenActions,
  });

  final AccountBookRow book;
  final BookType bookType;
  final bool isActive;
  final int monthNum;
  final int monthExpenseCents;
  final int monthBillCount;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onOpenActions;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      decoration: isActive
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(23),
              border: Border.all(
                color: tokens.accent.withValues(alpha: 0.34),
                width: 1.2,
              ),
            )
          : null,
      child: FrostedSurfaceCard(
        borderRadius: 22,
        padding: const EdgeInsets.all(16),
        onTap: onTap,
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                BookCoverWidget(
                  coverAssetId: book.coverAssetId,
                  sortOrder: book.sortOrder,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: bookType == BookType.shared
                              ? tokens.accentSoft
                              : (tokens.isDark
                                    ? const Color(0x33FFFFFF)
                                    : const Color(0xB3FFFFFF)),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: bookType == BookType.shared
                                ? tokens.accent.withValues(alpha: 0.28)
                                : tokens.cardBorder,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          bookType == BookType.shared ? '共享' : '个人',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: bookType == BookType.shared
                                ? tokens.accent
                                : tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (isActive) ...[
                      Container(
                        height: 26,
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: tokens.accent.withValues(alpha: 0.28),
                            width: 0.8,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: tokens.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '当前',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: tokens.accent,
                                height: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    // 对齐第 09/25 屏：28×28 轻玻璃 `⋯` 圆钮，与左侧「当前」胶囊水平中线严格对齐
                    Semantics(
                      label: '更多账本操作',
                      button: true,
                      child: GestureDetector(
                        onTap: onOpenActions,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: tokens.isDark
                                ? const Color(0x3DFFFFFF)
                                : const Color(0xB8FFFFFF),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: tokens.cardBorder,
                              width: 0.8,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            FLucideIcons.ellipsis,
                            size: 16,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(height: 1, thickness: 0.6, color: tokens.divider),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '本月支出',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      TabularText(
                        MoneyFormatter.formatCents(
                          monthExpenseCents,
                          withSymbol: true,
                        ),
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  TabularText(
                    '$monthNum月 · $monthBillCount笔',
                    style: TextStyle(fontSize: 12, color: tokens.textSecondary),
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

/// 全宽海盐青瓷 / 主题色液态玻璃胶囊主按钮（对齐 Stitch `primary-celadon-btn`）。
class _LiquidPrimaryPillButton extends StatelessWidget {
  const _LiquidPrimaryPillButton({
    required this.label,
    required this.tokens,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final LiangqianThemeTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 48,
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
              color: tokens.accent.withValues(
                alpha: tokens.isDark ? 0.32 : 0.38,
              ),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: tokens.orbIconColor),
              const SizedBox(width: 6),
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

/// 弹出新建/编辑账本真毛玻璃半屏抽屉（1:1 对齐 `docs/DESIGN.md` v6 第 21 屏与 Anti-Stacking 规范）。
///
/// - 严禁多层抽屉嵌套：点击 `48×48` 封面预览块后在**同一个抽屉内原地平滑切页**
///   （`AnimatedSize` + `AnimatedSwitcher` 切换至带 `< 返回` 的「选择封面」子视图）；
/// - 「选择封面」子视图包含 5×3 纯图标网格，底部直接平铺「相册选择 | 拍照」两枚轻玻璃按钮直调系统能力；
/// - 名称校验克制：初次打开清爽默认态，仅提交为空或输入后主动清空才提示；
/// - 账本类型（个人/共享）+ 初始化方式（场景模板 2×2 / 复制已有 / 空白）+ 底部全宽液态玻璃主按钮。
Future<void> showCreateOrEditBookSheet({
  required BuildContext context,
  required WidgetRef ref,
  AccountBookRow? editingBook,
}) {
  return showFrostedBottomSheet<void>(
    context: context,
    builder: (_) => _CreateOrEditBookSheetBody(editingBook: editingBook),
  );
}

class _CreateOrEditBookSheetBody extends ConsumerStatefulWidget {
  const _CreateOrEditBookSheetBody({this.editingBook});

  final AccountBookRow? editingBook;

  @override
  ConsumerState<_CreateOrEditBookSheetBody> createState() =>
      _CreateOrEditBookSheetBodyState();
}

class _CreateOrEditBookSheetBodyState
    extends ConsumerState<_CreateOrEditBookSheetBody> {
  static const int _maxNameLen = InputLimits.bookNameUiMax;

  late final TextEditingController _nameCtrl;
  late BookType _bookType;
  BookInitMode _initMode = BookInitMode.sceneTemplate;
  String _selectedTemplateId = BookTemplates.all.first.id;
  String? _sourceBookId;

  // 单抽屉内原地切页状态：`false` 为主表单视图，`true` 为「选择封面」子视图（绝不叠第 2 层抽屉）
  bool _inCoverPickerView = false;

  // 封面配置状态：自定义上传图优先，否则为 图标 + 8 组封面色板
  String? _uploadedCoverAssetId;
  String _selectedIconKey = 'book';
  CategoryColorKey _selectedColorKey = CategoryColorKey.teal;
  bool _coverModified = false;

  // 表单校验克制：仅提交时或用户输入过又主动清空时触发提示
  bool _hasTypedName = false;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final editing = widget.editingBook;
    _nameCtrl = TextEditingController(text: editing?.name ?? '');
    _bookType = editing == null
        ? BookType.personal
        : BookType.fromDb(editing.type);

    if (editing != null && editing.coverAssetId != null) {
      final parsed = IconCatalog.parseBookCover(editing.coverAssetId);
      if (parsed.isUploadedImage) {
        _uploadedCoverAssetId = parsed.mediaAssetId;
      } else {
        _selectedIconKey = parsed.iconKey ?? 'book';
        _selectedColorKey = parsed.colorKey ?? CategoryColorKey.teal;
      }
    }

    final existingBooks = ref.read(activeBooksProvider).valueOrNull ?? const [];
    if (existingBooks.isNotEmpty) {
      _sourceBookId = existingBooks.first.id;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  /// 当前生效的 `cover_asset_id` 持久化值。
  String? get _effectiveCoverAssetId {
    if (_uploadedCoverAssetId != null) return _uploadedCoverAssetId;
    if (widget.editingBook != null &&
        widget.editingBook!.coverAssetId == null &&
        !_coverModified) {
      return null;
    }
    return ParsedBookCover(
      iconKey: _selectedIconKey,
      colorKey: _selectedColorKey,
    ).encode();
  }

  /// 原地切入「选择封面」子视图（收起键盘，不弹出新抽屉）。
  void _enterCoverPickerView() {
    FocusScope.of(context).unfocus();
    setState(() => _inCoverPickerView = true);
  }

  /// 直调系统相册或相机选择账本封面图，压缩落盘后自动切回主表单视图。
  Future<void> _pickCoverImage(ImageSource source) async {
    final assetId = await ref
        .read(bookCoverServiceProvider)
        .pickAndSaveCover(source: source);
    if (assetId != null && mounted) {
      setState(() {
        _uploadedCoverAssetId = assetId;
        _coverModified = true;
        _inCoverPickerView = false;
      });
    }
  }

  /// 按模板 ID 映射图标、推荐色、简短示例与分类数量文案（对齐 `BookCreate.html`）。
  ({
    IconData icon,
    CategoryColorKey colorKey,
    String subtitle,
    String countLabel,
  })
  _templateMeta(BookSceneTemplate tpl) {
    final expCount = tpl.categories
        .where((c) => c.transactionType == TransactionType.expense)
        .length;
    final incCount = tpl.categories
        .where((c) => c.transactionType == TransactionType.income)
        .length;
    return switch (tpl.id) {
      'daily' => (
        icon: FLucideIcons.book,
        colorKey: CategoryColorKey.teal,
        subtitle: '餐饮 · 交通 · 购物等',
        countLabel: '$expCount支出 · $incCount收入',
      ),
      'family' => (
        icon: FLucideIcons.house,
        colorKey: CategoryColorKey.amber,
        subtitle: '居家 · 买菜 · 水电等',
        countLabel: '$expCount支出 · $incCount收入',
      ),
      'travel' => (
        icon: FLucideIcons.plane,
        colorKey: CategoryColorKey.violet,
        subtitle: '交通 · 住宿 · 美食',
        countLabel: '$expCount支出 · $incCount收入',
      ),
      'pet' => (
        icon: FLucideIcons.pawPrint,
        colorKey: CategoryColorKey.orange,
        subtitle: '主粮 · 洗护 · 体检',
        countLabel: '$expCount支出 · $incCount收入',
      ),
      _ => (
        icon: FLucideIcons.layoutGrid,
        colorKey: CategoryColorKey.slate,
        subtitle: tpl.description,
        countLabel: '$expCount支出 · $incCount收入',
      ),
    };
  }

  Future<void> _submit(List<AccountBookRow> existingBooks) async {
    if (_submitting) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = '请输入账本名称');
      return;
    }
    setState(() => _submitting = true);
    try {
      final repo = ref.read(bookRepositoryProvider);
      final duplicate = await repo.hasDuplicateName(
        name,
        excludeId: widget.editingBook?.id,
      );
      if (!mounted) return;
      if (duplicate) {
        setState(() => _errorText = '已存在同名账本');
        return;
      }

      if (widget.editingBook != null) {
        await repo.updateBook(
          bookId: widget.editingBook!.id,
          name: name,
          bookType: _bookType,
          coverAssetId: _effectiveCoverAssetId,
          updateCover: _coverModified,
        );
      } else {
        final created = await repo.createBook(
          name: name,
          initMode: _initMode,
          bookType: _bookType,
          coverAssetId: _effectiveCoverAssetId,
          templateId: _selectedTemplateId,
          sourceBookId: _sourceBookId ?? existingBooks.firstOrNull?.id,
        );
        await ref.read(activeBookIdProvider.notifier).selectBook(created.id);
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingBooks =
        ref.watch(activeBooksProvider).valueOrNull ?? const [];

    // 单抽屉内平滑高度过渡 + 水平切换主表单与「选择封面」子视图
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isCoverView = child.key == const ValueKey('book_cover_picker');
          final beginOffset = isCoverView
              ? const Offset(0.08, 0)
              : const Offset(-0.08, 0);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: beginOffset,
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: _inCoverPickerView
            ? _BookCoverInlinePickerView(
                key: const ValueKey('book_cover_picker'),
                selectedIconKey: _selectedIconKey,
                selectedColorKey: _selectedColorKey,
                hasUploadedImage: _uploadedCoverAssetId != null,
                onBack: () => setState(() => _inCoverPickerView = false),
                onSelectIcon: (iconKey) {
                  setState(() {
                    _uploadedCoverAssetId = null;
                    _selectedIconKey = iconKey;
                    _coverModified = true;
                    _inCoverPickerView = false;
                  });
                },
                onPickImage: _pickCoverImage,
                onResetDefault: () {
                  setState(() {
                    _uploadedCoverAssetId = null;
                    _coverModified = true;
                    _inCoverPickerView = false;
                  });
                },
              )
            : _buildMainFormView(context, existingBooks),
      ),
    );
  }

  Widget _buildMainFormView(
    BuildContext context,
    List<AccountBookRow> existingBooks,
  ) {
    final tokens = context.lqTokens;
    final isEdit = widget.editingBook != null;
    final currentLen = _nameCtrl.text.runes.length;

    // 8 组封面纯色圆点顺序（对齐 Stitch 第 21 屏）
    const orderedColors = <CategoryColorKey>[
      CategoryColorKey.teal,
      CategoryColorKey.blue,
      CategoryColorKey.violet,
      CategoryColorKey.rose,
      CategoryColorKey.orange,
      CategoryColorKey.amber,
      CategoryColorKey.emerald,
      CategoryColorKey.slate,
    ];

    return SingleChildScrollView(
      key: const ValueKey('book_main_form'),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 顶部标题栏 + 圆形关闭按钮
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  isEdit ? '编辑账本' : '新建账本',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: tokens.isDark
                        ? const Color(0x28FFFFFF)
                        : const Color(0xB8FFFFFF),
                    shape: BoxShape.circle,
                    border: Border.all(color: tokens.cardBorder, width: 0.9),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    FLucideIcons.x,
                    size: 16,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 1. 名称行：左 48×48 封面预览（右下角 19×19 主题画笔圆标）+ 右 48px 玻璃名称输入框
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Semantics(
                label: '编辑账本封面',
                button: true,
                child: GestureDetector(
                  onTap: _enterCoverPickerView,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      BookCoverWidget(
                        coverAssetId: _effectiveCoverAssetId,
                        sortOrder: widget.editingBook?.sortOrder ?? 1,
                        size: 48,
                        preferBrandMarkWhenDefault: isEdit,
                      ),
                      Positioned(
                        right: -3,
                        bottom: -3,
                        child: Container(
                          width: 19,
                          height: 19,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: tokens.orbGradientColors,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: tokens.isDark
                                  ? const Color(0xFF161D28)
                                  : Colors.white,
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            FLucideIcons.pencil,
                            size: 10,
                            color: tokens.orbIconColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: tokens.isDark
                        ? const Color(0x66121722)
                        : const Color(0xCCFFFFFF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _errorText != null
                          ? tokens.dangerColor
                          : tokens.cardBorder,
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nameCtrl,
                          maxLength: _maxNameLen,
                          inputFormatters: InputLimits.singleLineFormatters(
                            _maxNameLen,
                          ),
                          onChanged: (value) {
                            setState(() {
                              if (value.trim().isNotEmpty) {
                                _hasTypedName = true;
                                _errorText = null;
                              } else if (_hasTypedName) {
                                _errorText = '请输入账本名称';
                              }
                            });
                          },
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: '账本名称，如京都旅行',
                            hintStyle: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w400,
                              color: tokens.textTertiary,
                            ),
                            counterText: '',
                            isCollapsed: true,
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TabularText(
                        '$currentLen/$_maxNameLen',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: tokens.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(left: 62),
              child: Text(
                _errorText!,
                style: TextStyle(fontSize: 12, color: tokens.dangerColor),
              ),
            ),
          ],
          const SizedBox(height: 14),

          // 2. 单行 8 组纯色封面圆点（选中态外环 + 白勾 ✓，对齐 Stitch 第 21 屏）
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: orderedColors.map((colorKey) {
                final pair = tokens.colorForCategory(colorKey.key);
                final selected =
                    _uploadedCoverAssetId == null &&
                    colorKey == _selectedColorKey;
                return GestureDetector(
                  onTap: () => setState(() {
                    _uploadedCoverAssetId = null;
                    _selectedColorKey = colorKey;
                    _coverModified = true;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 30,
                    height: 30,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? pair.foreground : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: pair.foreground,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.78),
                          width: selected ? 0 : 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: selected
                          ? const Icon(
                              FLucideIcons.check,
                              size: 13,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          // 3. 账本类型（必选二选一：带人物图标的圆角玻璃分段胶囊）
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(
              '账本类型',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
            ),
          ),
          _IconSegmentedBookType(
            selected: _bookType,
            onSelected: (type) => setState(() => _bookType = type),
          ),

          // 4. 初始化方式（新建态三选一：场景模板 2×2 卡片 / 复制已有 / 空白账本）
          if (!isEdit) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 6),
              child: Text(
                '初始化方式',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: tokens.textSecondary,
                ),
              ),
            ),
            FrostedSegmentedTabs<BookInitMode>(
              items: BookInitMode.values,
              selected: _initMode,
              labelBuilder: (m) => m.label,
              onSelected: (mode) => setState(() => _initMode = mode),
            ),
            if (_initMode == BookInitMode.sceneTemplate) ...[
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: BookTemplates.all.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.72,
                ),
                itemBuilder: (ctx, index) {
                  final tpl = BookTemplates.all[index];
                  final selected = _selectedTemplateId == tpl.id;
                  final meta = _templateMeta(tpl);
                  final pair = tokens.colorForCategory(meta.colorKey.key);
                  return GestureDetector(
                    onTap: () => setState(() {
                      _selectedTemplateId = tpl.id;
                      if (!_coverModified) {
                        _selectedIconKey = switch (tpl.id) {
                          'family' => 'home',
                          'travel' => 'travel',
                          'pet' => 'pet',
                          _ => 'book',
                        };
                        _selectedColorKey = meta.colorKey;
                      }
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: selected
                            ? tokens.accentSoft
                            : (tokens.isDark
                                  ? const Color(0x40262C3A)
                                  : const Color(0xB8FFFFFF)),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected
                              ? tokens.accent.withValues(alpha: 0.72)
                              : tokens.cardBorder,
                          width: selected ? 1.5 : 0.9,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: pair.background,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  meta.icon,
                                  size: 16,
                                  color: pair.foreground,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  tpl.name.replaceAll('账本', ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? tokens.accent
                                        : tokens.textPrimary,
                                  ),
                                ),
                              ),
                              if (selected)
                                Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: tokens.accent,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    FLucideIcons.check,
                                    size: 11,
                                    color: tokens.onAccent,
                                  ),
                                ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                meta.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: selected
                                      ? tokens.textPrimary
                                      : tokens.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 1),
                              TabularText(
                                meta.countLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: selected
                                      ? tokens.accent.withValues(alpha: 0.85)
                                      : tokens.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
            if (_initMode == BookInitMode.copyExisting &&
                existingBooks.isNotEmpty) ...[
              const SizedBox(height: 12),
              Column(
                children: existingBooks.map((b) {
                  final selected =
                      (_sourceBookId ?? existingBooks.first.id) == b.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _sourceBookId = b.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? tokens.accentSoft
                              : (tokens.isDark
                                    ? const Color(0x40262C3A)
                                    : const Color(0x99FFFFFF)),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? tokens.accent : tokens.cardBorder,
                            width: selected ? 1.4 : 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            BookCoverWidget(
                              coverAssetId: b.coverAssetId,
                              sortOrder: b.sortOrder,
                              size: 28,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                b.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                            if (selected)
                              Icon(
                                FLucideIcons.check,
                                size: 16,
                                color: tokens.accent,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
          const SizedBox(height: 18),

          // 5. 底部全宽液态玻璃圆角主按钮
          _LiquidPrimaryPillButton(
            label: isEdit ? '保存' : '创建账本',
            tokens: tokens,
            onTap: () => _submit(existingBooks),
          ),
        ],
      ),
    );
  }
}

/// 带人物矢量图标的「个人账本 / 共享账本」轻玻璃分段胶囊。
class _IconSegmentedBookType extends StatelessWidget {
  const _IconSegmentedBookType({
    required this.selected,
    required this.onSelected,
  });

  final BookType selected;
  final ValueChanged<BookType> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: tokens.isDark
            ? const Color(0x660A0D13)
            : const Color(0x140D9488),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: tokens.isDark
              ? const Color(0x14FFFFFF)
              : const Color(0x66FFFFFF),
          width: 0.8,
        ),
      ),
      child: Row(
        children: BookType.values.map((type) {
          final isSelected = type == selected;
          final icon = type == BookType.personal
              ? FLucideIcons.user
              : FLucideIcons.users;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelected(type),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (tokens.isDark
                            ? tokens.accentSoft
                            : Colors.white.withValues(alpha: 0.94))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: tokens.cardShadowColor,
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      size: 14.5,
                      color: isSelected ? tokens.accent : tokens.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      type.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? tokens.textPrimary
                            : tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 单抽屉原地切页「选择封面」子视图（1:1 对齐 Stitch 设计稿，严禁叠开第 2/3 层抽屉）：
/// - 顶栏：左侧无框主题色 `< 返回` + 水平居中「选择封面」+（已上传自定义图时）右侧「恢复图标」
/// - 中间：5×3 现代细线纯图标网格（15 项 `FLucideIcons`）
/// - 分割提示线：`─── 或上传自定义图片 ───`
/// - 底部：直接平铺「相册选择 | 拍照」两枚主题色轻玻璃按钮直调系统能力。
class _BookCoverInlinePickerView extends StatelessWidget {
  const _BookCoverInlinePickerView({
    super.key,
    required this.selectedIconKey,
    required this.selectedColorKey,
    required this.hasUploadedImage,
    required this.onBack,
    required this.onSelectIcon,
    required this.onPickImage,
    required this.onResetDefault,
  });

  final String selectedIconKey;
  final CategoryColorKey selectedColorKey;
  final bool hasUploadedImage;
  final VoidCallback onBack;
  final ValueChanged<String> onSelectIcon;
  final ValueChanged<ImageSource> onPickImage;
  final VoidCallback onResetDefault;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final activePair = tokens.colorForCategory(selectedColorKey.key);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. 顶栏：左置无框主题色 `< 返回`，正中居中「选择封面」，右置可选「恢复图标」
          SizedBox(
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onBack,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FLucideIcons.chevronLeft,
                            size: 16,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '返回',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Text(
                  '选择封面',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
                if (hasUploadedImage)
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onResetDefault,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        child: Text(
                          '恢复图标',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. 5×3 现代细线纯图标网格（15 项，白透圆角方块 + 选中语义色高亮）
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: IconCatalog.bookIcons.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 11,
              crossAxisSpacing: 11,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (ctx, index) {
              final meta = IconCatalog.bookIcons[index];
              final selected = !hasUploadedImage && meta.key == selectedIconKey;
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => onSelectIcon(meta.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  decoration: BoxDecoration(
                    color: selected
                        ? activePair.background
                        : (tokens.isDark
                              ? const Color(0x4D262C3A)
                              : const Color(0xE8FFFFFF)),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected
                          ? activePair.foreground.withValues(alpha: 0.75)
                          : (tokens.isDark
                                ? tokens.cardBorder
                                : const Color(0xE6FFFFFF)),
                      width: selected ? 1.25 : 0.9,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.isDark
                            ? const Color(0x22000000)
                            : const Color(0x0A0F172A),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    meta.icon,
                    size: 22,
                    color: selected
                        ? activePair.foreground
                        : tokens.textPrimary.withValues(alpha: 0.78),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),

          // 3. 轻分割线提示：「或上传自定义图片」
          Row(
            children: [
              Expanded(
                child: Divider(
                  height: 1,
                  thickness: 0.7,
                  color: tokens.divider,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  '或上传自定义图片',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: tokens.textTertiary,
                  ),
                ),
              ),
              Expanded(
                child: Divider(
                  height: 1,
                  thickness: 0.7,
                  color: tokens.divider,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 4. 底部直接平铺「相册选择 | 拍照」两枚主题色轻玻璃按钮（直调系统原生能力）
          Row(
            children: [
              Expanded(
                child: _InlineMediaActionButton(
                  icon: FLucideIcons.image,
                  label: '相册选择',
                  onTap: () => onPickImage(ImageSource.gallery),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _InlineMediaActionButton(
                  icon: FLucideIcons.camera,
                  label: '拍照',
                  onTap: () => onPickImage(ImageSource.camera),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 「选择封面」子视图底部轻玻璃双按钮（主题色细线图标 + 主题色文字 + 轻青瓷描边）。
class _InlineMediaActionButton extends StatelessWidget {
  const _InlineMediaActionButton({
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
            boxShadow: [
              BoxShadow(
                color: tokens.isDark
                    ? const Color(0x22000000)
                    : tokens.cardShadowColor.withValues(alpha: 0.14),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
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
