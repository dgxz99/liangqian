import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_catalog.dart';
import '../../utils/input_limits.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import 'scoped_book_header_pill.dart';

/// 按账本隔离的单层扁平分类管理页（对齐 `docs/DESIGN.md` 第 08 / 30 屏）。
///
/// 顶栏内置紧凑账本快切胶囊（仅切本页目标账本，不影响首页）；
/// 新建/编辑分类采用半屏真毛玻璃抽屉：实时预览块 + 名称输入 + 8 组语义色板 + 5 列纯图标网格。
class CategoryManagePage extends ConsumerStatefulWidget {
  const CategoryManagePage({
    super.key,
    required this.bookId,
    this.initialType = TransactionType.expense,
  });

  final String bookId;
  final TransactionType initialType;

  @override
  ConsumerState<CategoryManagePage> createState() => _CategoryManagePageState();
}

class _CategoryManagePageState extends ConsumerState<CategoryManagePage> {
  late TransactionType _type;
  late String _currentBookId;
  List<String>? _optimisticIds;
  String? _optimisticScopeKey;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    _currentBookId = widget.bookId;
  }

  List<CategoryRow> _resolveOrderedList(
    List<CategoryRow> streamList,
    String scopeKey,
  ) {
    final ids = _optimisticIds;
    if (ids == null || _optimisticScopeKey != scopeKey) {
      return streamList;
    }
    if (ids.length != streamList.length) {
      return streamList;
    }
    final byId = {for (final item in streamList) item.id: item};
    if (!ids.every(byId.containsKey)) {
      return streamList;
    }
    // 当 Drift 流已经追平目标顺序时，无需再维持乐观缓存
    var alreadySynced = true;
    for (var i = 0; i < ids.length; i++) {
      if (streamList[i].id != ids[i]) {
        alreadySynced = false;
        break;
      }
    }
    if (alreadySynced) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _optimisticIds == ids) {
          setState(() {
            _optimisticIds = null;
            _optimisticScopeKey = null;
          });
        }
      });
      return streamList;
    }
    return [for (final id in ids) byId[id]!];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final scopeKey = '$_currentBookId|${_type.dbValue}';
    final categoriesAsync = ref.watch(
      bookCategoriesProvider((
        bookId: _currentBookId,
        type: _type,
        includeArchived: false,
      )),
    );

    final deleteIconColor = tokens.isDark
        ? const Color(0xDBFB7185)
        : const Color(0xCCE11D48);

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GlassPageHeader(
                title: '分类管理',
                subtitle: ScopedBookHeaderPill(
                  selectedBookId: _currentBookId,
                  statsMode: ScopedBookStatsMode.categories,
                  onSelectBook: (nextId) => setState(() {
                    _currentBookId = nextId;
                    _optimisticIds = null;
                    _optimisticScopeKey = null;
                  }),
                ),
                trailing: GlassCircleActionButton(
                  tooltip: '新增分类',
                  icon: FLucideIcons.plus,
                  iconColor: tokens.accent,
                  onTap: () => _showCategoryEditorSheet(context),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                child: FrostedSegmentedTabs<TransactionType>(
                  items: TransactionType.values,
                  selected: _type,
                  labelBuilder: (t) => '${t.label}分类',
                  onSelected: (t) => setState(() {
                    _type = t;
                    _optimisticIds = null;
                    _optimisticScopeKey = null;
                  }),
                ),
              ),
              Expanded(
                child: categoriesAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('加载失败：$e')),
                  data: (streamList) {
                    final activeList = _resolveOrderedList(
                      streamList,
                      scopeKey,
                    );
                    if (activeList.isEmpty) {
                      return Center(
                        child: Text(
                          '暂无${_type.label}分类',
                          style: TextStyle(color: tokens.textSecondary),
                        ),
                      );
                    }

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
                      children: [
                        FrostedSurfaceCard(
                          borderRadius: 24,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: ReorderableListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              buildDefaultDragHandles: false,
                              proxyDecorator: (child, index, animation) {
                                return AnimatedBuilder(
                                  animation: animation,
                                  builder: (ctx, _) {
                                    final t = Curves.easeOutCubic.transform(
                                      animation.value,
                                    );
                                    return Transform.scale(
                                      scale: 1.0 + 0.016 * t,
                                      child: Material(
                                        color: Colors.transparent,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: tokens.isDark
                                                ? const Color(0xE8222B38)
                                                : const Color(0xEDFFFFFF),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            border: Border.all(
                                              color: tokens.isDark
                                                  ? const Color(0x28FFFFFF)
                                                  : const Color(0xF5FFFFFF),
                                              width: 1,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: tokens.accent.withValues(
                                                  alpha: 0.16 * t,
                                                ),
                                                blurRadius: 18 * t,
                                                offset: Offset(0, 8 * t),
                                              ),
                                            ],
                                          ),
                                          child: child,
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                              itemCount: activeList.length,
                              onReorderItem: (oldIndex, newIndex) async {
                                final reordered = [...activeList];
                                final moved = reordered.removeAt(oldIndex);
                                reordered.insert(newIndex, moved);
                                final nextIds = reordered
                                    .map((c) => c.id)
                                    .toList();
                                // 同步乐观更新本地顺序，消除等待 SQLite 流刷新时的 1 帧回弹闪烁
                                setState(() {
                                  _optimisticIds = nextIds;
                                  _optimisticScopeKey = scopeKey;
                                });
                                await ref
                                    .read(categoryRepositoryProvider)
                                    .reorderCategories(nextIds);
                              },
                              itemBuilder: (ctx, index) {
                                final cat = activeList[index];
                                return Column(
                                  key: ValueKey(cat.id),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          CategoryIconWidget(
                                            iconKey: cat.iconKey,
                                            colorKey: cat.colorKey,
                                            size: 36,
                                            iconSize: 18,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              cat.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w500,
                                                color: tokens.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          // 紧凑 32×32 轻触三连操作：编辑 / 删除(珊瑚玫红) / 拖拽手柄（对齐 Stitch 第 30 屏）
                                          _CompactRowActionButton(
                                            label: '编辑',
                                            icon: FLucideIcons.pencil,
                                            color: tokens.textSecondary,
                                            onTap: () =>
                                                _showCategoryEditorSheet(
                                                  ctx,
                                                  editing: cat,
                                                ),
                                          ),
                                          const SizedBox(width: 4),
                                          _CompactRowActionButton(
                                            label: '删除',
                                            icon: FLucideIcons.trash2,
                                            color: deleteIconColor,
                                            onTap: () => _confirmDeleteCategory(
                                              ctx,
                                              cat,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          ReorderableDragStartListener(
                                            index: index,
                                            child: SizedBox(
                                              width: 24,
                                              height: 32,
                                              child: Center(
                                                child: Icon(
                                                  FLucideIcons.gripVertical,
                                                  size: 15,
                                                  color: tokens.textTertiary
                                                      .withValues(alpha: 0.55),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (index < activeList.length - 1)
                                      Divider(
                                        height: 1,
                                        thickness: 0.6,
                                        indent: 62,
                                        endIndent: 14,
                                        color: tokens.divider,
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteCategory(
    BuildContext context,
    CategoryRow cat,
  ) async {
    final repo = ref.read(categoryRepositoryProvider);
    final billCount = await repo.countBillsUsingCategory(cat.id);
    if (!context.mounted) return;

    final message = billCount > 0
        ? '「${cat.name}」已关联 $billCount 笔历史账单，历史账单与统计仍保留原分类展示，新记账不再显示。'
        : '确定删除分类「${cat.name}」？';

    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: '删除分类',
      message: message,
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    await repo.deleteOrArchiveCategory(cat.id);
    if (!context.mounted) return;
    showGlassToast(
      context,
      message: '已删除「${cat.name}」',
      icon: FLucideIcons.trash2,
    );
  }

  Future<void> _showCategoryEditorSheet(
    BuildContext context, {
    CategoryRow? editing,
  }) {
    return showFrostedBottomSheet<void>(
      context: context,
      builder: (_) => _CategoryEditorSheetBody(
        bookId: _currentBookId,
        type: _type,
        editing: editing,
      ),
    );
  }
}

/// 新建/编辑分类半屏真毛玻璃抽屉：实时预览块 + 名称 + 8 色圆点 + 5 列纯图标网格。
class _CategoryEditorSheetBody extends ConsumerStatefulWidget {
  const _CategoryEditorSheetBody({
    required this.bookId,
    required this.type,
    this.editing,
  });

  final String bookId;
  final TransactionType type;
  final CategoryRow? editing;

  @override
  ConsumerState<_CategoryEditorSheetBody> createState() =>
      _CategoryEditorSheetBodyState();
}

class _CategoryEditorSheetBodyState
    extends ConsumerState<_CategoryEditorSheetBody> {
  late final TextEditingController _nameCtrl;
  late String _selectedIcon;
  late CategoryColorKey _selectedColor;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.editing?.name ?? '');
    _selectedIcon =
        widget.editing?.iconKey ?? IconCatalog.categoryIcons.first.key;
    _selectedColor = CategoryColorKey.fromKey(widget.editing?.colorKey);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final editing = widget.editing;
    final activePair = tokens.colorForCategory(_selectedColor.key);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            editing == null ? '新增${widget.type.label}分类' : '编辑分类',
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          // 实时预览图标块 + 名称输入框同行
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CategoryIconWidget(
                iconKey: _selectedIcon,
                colorKey: _selectedColor.key,
                size: 46,
                iconSize: 23,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FTextField(
                  control: .managed(controller: _nameCtrl),
                  hint: '分类名称（最多 ${InputLimits.categoryNameUiMax} 字）',
                  maxLength: InputLimits.categoryNameUiMax,
                  inputFormatters: InputLimits.singleLineFormatters(
                    InputLimits.categoryNameUiMax,
                  ),
                  error: _errorText == null ? null : Text(_errorText!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 8 组语义色圆点板
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: CategoryColorKey.values.map((colorKey) {
              final pair = tokens.colorForCategory(colorKey.key);
              final selected = colorKey == _selectedColor;
              return GestureDetector(
                onTap: () => setState(() => _selectedColor = colorKey),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: pair.background,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? pair.foreground : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 15,
                    height: 15,
                    decoration: BoxDecoration(
                      color: pair.foreground,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          // 5 列纯图标网格（严禁在图标下方堆砌文字标签）
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: GridView.builder(
              shrinkWrap: true,
              itemCount: IconCatalog.categoryIcons.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 5,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.0,
              ),
              itemBuilder: (ctx, index) {
                final meta = IconCatalog.categoryIcons[index];
                final selected = meta.key == _selectedIcon;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _selectedIcon = meta.key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    decoration: BoxDecoration(
                      color: selected
                          ? activePair.background
                          : (tokens.isDark
                                ? const Color(0x40262C3A)
                                : const Color(0x7AFFFFFF)),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? activePair.foreground
                            : tokens.cardBorder,
                        width: selected ? 1.5 : 0.8,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      meta.icon,
                      size: 21,
                      color: selected
                          ? activePair.foreground
                          : tokens.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          FButton(
            onPress: _submitting
                ? null
                : () async {
                    final name = _nameCtrl.text.trim();
                    if (name.isEmpty) {
                      setState(() => _errorText = '请输入分类名称');
                      return;
                    }
                    setState(() => _submitting = true);
                    try {
                      final repo = ref.read(categoryRepositoryProvider);
                      final duplicated = await repo.hasDuplicateName(
                        accountBookId: widget.bookId,
                        type: widget.type,
                        name: name,
                        excludeId: editing?.id,
                      );
                      if (!mounted) return;
                      if (duplicated) {
                        setState(() => _errorText = '当前账本已存在同名分类');
                        return;
                      }

                      if (editing == null) {
                        await repo.createCategory(
                          accountBookId: widget.bookId,
                          transactionType: widget.type,
                          name: name,
                          iconKey: _selectedIcon,
                          colorKey: _selectedColor,
                        );
                      } else {
                        await repo.updateCategory(
                          categoryId: editing.id,
                          name: name,
                          iconKey: _selectedIcon,
                          colorKey: _selectedColor,
                        );
                      }
                      if (context.mounted) Navigator.of(context).pop();
                    } finally {
                      if (mounted) setState(() => _submitting = false);
                    }
                  },
            child: Text(editing == null ? '添加' : '保存'),
          ),
        ],
      ),
    );
  }
}

/// 紧凑 `32×32` 行尾图标操作钮（无桌面灰色 Tooltip，替代原生 `48×48` 过宽 IconButton）。
class _CompactRowActionButton extends StatelessWidget {
  const _CompactRowActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Center(child: Icon(icon, size: 16, color: color)),
          ),
        ),
      ),
    );
  }
}
