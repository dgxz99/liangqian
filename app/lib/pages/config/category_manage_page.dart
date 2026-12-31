import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_catalog.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';

/// 按账本隔离的单层扁平分类管理页（对齐 `docs/DESIGN.md` 第 08 屏）。
///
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

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final categoriesAsync = ref.watch(
      bookCategoriesProvider((
        bookId: widget.bookId,
        type: _type,
        includeArchived: true,
      )),
    );

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('分类管理'),
          actions: [
            IconButton(
              tooltip: '新增分类',
              onPressed: () => _showCategoryEditorSheet(context),
              icon: const Icon(FLucideIcons.plus, size: 20),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: FrostedSegmentedTabs<TransactionType>(
                items: TransactionType.values,
                selected: _type,
                labelBuilder: (t) => '${t.label}分类',
                onSelected: (t) => setState(() => _type = t),
              ),
            ),
            Expanded(
              child: categoriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('加载失败：$e')),
                data: (all) {
                  final activeList = all.where((c) => !c.isArchived).toList();
                  final archivedList = all.where((c) => c.isArchived).toList();

                  if (all.isEmpty) {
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
                      if (activeList.isNotEmpty)
                        FrostedSurfaceCard(
                          borderRadius: 22,
                          child: ReorderableListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: activeList.length,
                            onReorderItem: (oldIndex, newIndex) async {
                              final reordered = [...activeList];
                              final moved = reordered.removeAt(oldIndex);
                              reordered.insert(newIndex, moved);
                              await ref
                                  .read(categoryRepositoryProvider)
                                  .reorderCategories(
                                    reordered.map((c) => c.id).toList(),
                                  );
                            },
                            itemBuilder: (ctx, index) {
                              final cat = activeList[index];
                              return ListTile(
                                key: ValueKey(cat.id),
                                leading: CategoryIconWidget(
                                  iconKey: cat.iconKey,
                                  colorKey: cat.colorKey,
                                  size: 38,
                                  iconSize: 19,
                                ),
                                title: Text(
                                  cat.name,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: '编辑',
                                      icon: const Icon(
                                        FLucideIcons.pencil,
                                        size: 16,
                                      ),
                                      onPressed: () => _showCategoryEditorSheet(
                                        ctx,
                                        editing: cat,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '停用',
                                      icon: const Icon(
                                        FLucideIcons.archive,
                                        size: 16,
                                      ),
                                      onPressed: () => ref
                                          .read(categoryRepositoryProvider)
                                          .setArchived(cat.id, true),
                                    ),
                                    Icon(
                                      FLucideIcons.gripVertical,
                                      size: 16,
                                      color: tokens.textTertiary,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      if (archivedList.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                          child: Text(
                            '已停用',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                        FrostedSurfaceCard(
                          borderRadius: 22,
                          child: Column(
                            children: [
                              for (var i = 0; i < archivedList.length; i++)
                                GlassTileRow(
                                  leading: Opacity(
                                    opacity: 0.6,
                                    child: CategoryIconWidget(
                                      iconKey: archivedList[i].iconKey,
                                      colorKey: archivedList[i].colorKey,
                                      size: 36,
                                      iconSize: 18,
                                    ),
                                  ),
                                  title: archivedList[i].name,
                                  showDivider: i < archivedList.length - 1,
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      FButton(
                                        variant: .ghost,
                                        size: .xs,
                                        mainAxisSize: .min,
                                        onPress: () => ref
                                            .read(categoryRepositoryProvider)
                                            .setArchived(
                                              archivedList[i].id,
                                              false,
                                            ),
                                        child: const Text('重新启用'),
                                      ),
                                      IconButton(
                                        tooltip: '删除',
                                        icon: Icon(
                                          FLucideIcons.trash2,
                                          size: 16,
                                          color: tokens.dangerColor,
                                        ),
                                        onPressed: () => ref
                                            .read(categoryRepositoryProvider)
                                            .softDeleteCategory(
                                              archivedList[i].id,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showCategoryEditorSheet(
    BuildContext context, {
    CategoryRow? editing,
  }) {
    return showFrostedBottomSheet<void>(
      context: context,
      builder: (_) => _CategoryEditorSheetBody(
        bookId: widget.bookId,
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
                  hint: '分类名称',
                  maxLength: 16,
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
            onPress: () async {
              final name = _nameCtrl.text.trim();
              if (name.isEmpty) {
                setState(() => _errorText = '请输入分类名称');
                return;
              }
              final repo = ref.read(categoryRepositoryProvider);
              final duplicated = await repo.hasDuplicateName(
                accountBookId: widget.bookId,
                type: widget.type,
                name: name,
                excludeId: editing?.id,
              );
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
            },
            child: Text(editing == null ? '添加' : '保存'),
          ),
        ],
      ),
    );
  }
}
