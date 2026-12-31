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

/// 按账本隔离的轻量支付方式管理页（对齐 `docs/DESIGN.md` 第 14 屏）。
///
/// 新建/编辑抽屉采用半屏真毛玻璃：实时预览块 + 名称 + 8 色板 + 5×3 纯图标网格 + 设为默认支付方式开关。
class PaymentMethodManagePage extends ConsumerWidget {
  const PaymentMethodManagePage({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final methodsAsync = ref.watch(
      bookPaymentMethodsProvider((bookId: bookId, includeArchived: true)),
    );
    final defaultId = ref.watch(defaultPaymentMethodIdProvider(bookId));

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('支付方式'),
          actions: [
            IconButton(
              tooltip: '新增支付方式',
              onPressed: () => _showPaymentEditorSheet(context),
              icon: const Icon(FLucideIcons.plus, size: 20),
            ),
          ],
        ),
        body: methodsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('加载失败：$e')),
          data: (all) {
            final activeList = all.where((p) => !p.isArchived).toList();
            final archivedList = all.where((p) => p.isArchived).toList();
            // 未显式指定默认支付方式时，以首个未停用项作为生效默认
            final resolvedDefaultId =
                (defaultId != null && activeList.any((p) => p.id == defaultId))
                ? defaultId
                : activeList.firstOrNull?.id;

            if (all.isEmpty) {
              return Center(
                child: Text(
                  '暂无支付方式',
                  style: TextStyle(color: tokens.textSecondary),
                ),
              );
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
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
                            .read(paymentMethodRepositoryProvider)
                            .reorderPaymentMethods(
                              reordered.map((p) => p.id).toList(),
                            );
                      },
                      itemBuilder: (ctx, index) {
                        final pm = activeList[index];
                        final isDefault = pm.id == resolvedDefaultId;
                        return ListTile(
                          key: ValueKey(pm.id),
                          leading: PaymentIconWidget(
                            iconKey: pm.iconKey,
                            size: 36,
                          ),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  pm.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                              if (isDefault) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.accentSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '默认',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: tokens.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '编辑',
                                icon: const Icon(FLucideIcons.pencil, size: 16),
                                onPressed: () => _showPaymentEditorSheet(
                                  ctx,
                                  editing: pm,
                                  isDefault: isDefault,
                                ),
                              ),
                              IconButton(
                                tooltip: '停用',
                                icon: const Icon(
                                  FLucideIcons.archive,
                                  size: 16,
                                ),
                                onPressed: () async {
                                  await ref
                                      .read(paymentMethodRepositoryProvider)
                                      .setArchived(pm.id, true);
                                  if (defaultId == pm.id) {
                                    await ref
                                        .read(
                                          defaultPaymentMethodIdProvider(
                                            bookId,
                                          ).notifier,
                                        )
                                        .setDefault(null);
                                  }
                                },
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
                              child: PaymentIconWidget(
                                iconKey: archivedList[i].iconKey,
                                size: 34,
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
                                      .read(paymentMethodRepositoryProvider)
                                      .setArchived(archivedList[i].id, false),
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
                                      .read(paymentMethodRepositoryProvider)
                                      .softDeletePaymentMethod(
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
    );
  }

  Future<void> _showPaymentEditorSheet(
    BuildContext context, {
    PaymentMethodRow? editing,
    bool isDefault = false,
  }) {
    return showFrostedBottomSheet<void>(
      context: context,
      builder: (_) => _PaymentEditorSheetBody(
        bookId: bookId,
        editing: editing,
        initialIsDefault: isDefault,
      ),
    );
  }
}

/// 新建/编辑支付方式半屏真毛玻璃抽屉：实时预览 + 名称 + 8 色板 + 5×3 纯图标网格 + 设为默认开关。
class _PaymentEditorSheetBody extends ConsumerStatefulWidget {
  const _PaymentEditorSheetBody({
    required this.bookId,
    this.editing,
    this.initialIsDefault = false,
  });

  final String bookId;
  final PaymentMethodRow? editing;
  final bool initialIsDefault;

  @override
  ConsumerState<_PaymentEditorSheetBody> createState() =>
      _PaymentEditorSheetBodyState();
}

class _PaymentEditorSheetBodyState
    extends ConsumerState<_PaymentEditorSheetBody> {
  late final TextEditingController _nameCtrl;
  late String _selectedIcon;
  CategoryColorKey? _selectedColor;
  late bool _setAsDefault;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.editing?.name ?? '');
    final parsed = IconCatalog.parsePaymentIconKey(widget.editing?.iconKey);
    _selectedIcon = widget.editing == null
        ? IconCatalog.paymentIcons.first.key
        : parsed.iconKey;
    _selectedColor = parsed.colorKey;
    _setAsDefault = widget.initialIsDefault;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  /// 组合当前选中的图标键与可选语义色板键。
  String get _encodedIconKey => ParsedPaymentIconKey(
    iconKey: _selectedIcon,
    colorKey: _selectedColor,
  ).encode();

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final editing = widget.editing;
    final previewMeta = IconCatalog.paymentMeta(_selectedIcon);
    final activeColor = _selectedColor == null
        ? previewMeta.brandColor
        : tokens.colorForCategory(_selectedColor!.key).foreground;
    final activeBg = _selectedColor == null
        ? previewMeta.brandColor.withValues(alpha: tokens.isDark ? 0.22 : 0.14)
        : tokens.colorForCategory(_selectedColor!.key).background;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            editing == null ? '新增支付方式' : '编辑支付方式',
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          // 实时预览块 + 名称输入框
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PaymentIconWidget(
                iconKey: _encodedIconKey,
                size: 46,
                iconSize: 23,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FTextField(
                  control: .managed(controller: _nameCtrl),
                  hint: '例如：招商信用卡',
                  maxLength: 20,
                  error: _errorText == null ? null : Text(_errorText!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 8 组语义色圆点板（再次点击已选色可切回品牌原色）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: CategoryColorKey.values.map((colorKey) {
              final pair = tokens.colorForCategory(colorKey.key);
              final selected = colorKey == _selectedColor;
              return GestureDetector(
                onTap: () => setState(() {
                  _selectedColor = selected ? null : colorKey;
                }),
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
          // 5×3 纯图标网格（无图标下方文字堆砌）
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: IconCatalog.paymentIcons.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (ctx, index) {
              final meta = IconCatalog.paymentIcons[index];
              final selected = meta.key == _selectedIcon;
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => setState(() {
                  _selectedIcon = meta.key;
                  if (meta.preserveBrandColor) {
                    _selectedColor = null;
                  }
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  decoration: BoxDecoration(
                    color: selected
                        ? activeBg
                        : (tokens.isDark
                              ? const Color(0x40262C3A)
                              : const Color(0x7AFFFFFF)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? activeColor : tokens.cardBorder,
                      width: selected ? 1.5 : 0.8,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    meta.icon,
                    size: 21,
                    color: selected ? activeColor : tokens.textSecondary,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          // 设为默认支付方式开关
          Row(
            children: [
              Expanded(
                child: Text(
                  '设为默认支付方式',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              FSwitch(
                value: _setAsDefault,
                onChange: (val) => setState(() => _setAsDefault = val),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FButton(
            onPress: () async {
              final name = _nameCtrl.text.trim();
              if (name.isEmpty) {
                setState(() => _errorText = '请输入支付方式名称');
                return;
              }
              final repo = ref.read(paymentMethodRepositoryProvider);
              final duplicated = await repo.hasDuplicateName(
                accountBookId: widget.bookId,
                name: name,
                excludeId: editing?.id,
              );
              if (duplicated) {
                setState(() => _errorText = '当前账本已存在同名支付方式');
                return;
              }

              String savedId;
              if (editing == null) {
                final created = await repo.createPaymentMethod(
                  accountBookId: widget.bookId,
                  name: name,
                  iconKey: _encodedIconKey,
                );
                savedId = created.id;
              } else {
                await repo.updatePaymentMethod(
                  paymentMethodId: editing.id,
                  name: name,
                  iconKey: _encodedIconKey,
                );
                savedId = editing.id;
              }

              if (_setAsDefault) {
                await ref
                    .read(defaultPaymentMethodIdProvider(widget.bookId).notifier)
                    .setDefault(savedId);
              } else if (widget.initialIsDefault) {
                await ref
                    .read(defaultPaymentMethodIdProvider(widget.bookId).notifier)
                    .setDefault(null);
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
