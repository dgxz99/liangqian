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

/// 按账本隔离的轻量支付方式管理页（对齐 `docs/DESIGN.md` 第 14 / 30 屏）。
///
/// 顶栏内置紧凑账本快切胶囊（仅切本页目标账本，不影响首页）；
/// 新建/编辑抽屉采用半屏真毛玻璃：实时预览块 + 名称 + 8 色板 + 5×3 纯图标网格 + 设为默认支付方式开关。
class PaymentMethodManagePage extends ConsumerStatefulWidget {
  const PaymentMethodManagePage({super.key, required this.bookId});

  final String bookId;

  @override
  ConsumerState<PaymentMethodManagePage> createState() =>
      _PaymentMethodManagePageState();
}

class _PaymentMethodManagePageState
    extends ConsumerState<PaymentMethodManagePage> {
  late String _currentBookId;
  List<String>? _optimisticIds;
  String? _optimisticScopeKey;

  @override
  void initState() {
    super.initState();
    _currentBookId = widget.bookId;
  }

  List<PaymentMethodRow> _resolveOrderedList(
    List<PaymentMethodRow> streamList,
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
    final scopeKey = _currentBookId;
    final methodsAsync = ref.watch(
      bookPaymentMethodsProvider((
        bookId: _currentBookId,
        includeArchived: false,
      )),
    );
    final defaultId = ref.watch(defaultPaymentMethodIdProvider(_currentBookId));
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
                title: '支付方式',
                subtitle: ScopedBookHeaderPill(
                  selectedBookId: _currentBookId,
                  statsMode: ScopedBookStatsMode.paymentMethods,
                  onSelectBook: (nextId) => setState(() {
                    _currentBookId = nextId;
                    _optimisticIds = null;
                    _optimisticScopeKey = null;
                  }),
                ),
                trailing: GlassCircleActionButton(
                  tooltip: '新增支付方式',
                  icon: FLucideIcons.plus,
                  iconColor: tokens.accent,
                  onTap: () => _showPaymentEditorSheet(context),
                ),
              ),
              Expanded(
                child: methodsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('加载失败：$e')),
                  data: (streamList) {
                    final activeList = _resolveOrderedList(
                      streamList,
                      scopeKey,
                    );
                    // 未显式指定默认支付方式时，以首个有效项作为生效默认
                    final resolvedDefaultId =
                        (defaultId != null &&
                            activeList.any((p) => p.id == defaultId))
                        ? defaultId
                        : activeList.firstOrNull?.id;

                    if (activeList.isEmpty) {
                      return Center(
                        child: Text(
                          '暂无支付方式',
                          style: TextStyle(color: tokens.textSecondary),
                        ),
                      );
                    }

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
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
                                    .map((p) => p.id)
                                    .toList();
                                // 同步乐观更新本地顺序，消除等待 SQLite 流刷新时的 1 帧回弹闪烁
                                setState(() {
                                  _optimisticIds = nextIds;
                                  _optimisticScopeKey = scopeKey;
                                });
                                await ref
                                    .read(paymentMethodRepositoryProvider)
                                    .reorderPaymentMethods(nextIds);
                              },
                              itemBuilder: (ctx, index) {
                                final pm = activeList[index];
                                final isDefault = pm.id == resolvedDefaultId;
                                return Column(
                                  key: ValueKey(pm.id),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          PaymentIconWidget(
                                            iconKey: pm.iconKey,
                                            size: 36,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    pm.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 15,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: tokens.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                if (isDefault) ...[
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 7,
                                                          vertical: 2,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: tokens.accentSoft,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            999,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      '默认',
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: tokens.accent,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          // 紧凑 32×32 轻触三连操作（与分类管理 100% 统一）
                                          _CompactPaymentActionButton(
                                            label: '编辑',
                                            icon: FLucideIcons.pencil,
                                            color: tokens.textSecondary,
                                            onTap: () =>
                                                _showPaymentEditorSheet(
                                                  ctx,
                                                  editing: pm,
                                                  isDefault: isDefault,
                                                ),
                                          ),
                                          const SizedBox(width: 4),
                                          _CompactPaymentActionButton(
                                            label: '删除',
                                            icon: FLucideIcons.trash2,
                                            color: deleteIconColor,
                                            onTap: () => _confirmDeletePayment(
                                              ctx,
                                              pm,
                                              defaultId,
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

  Future<void> _confirmDeletePayment(
    BuildContext context,
    PaymentMethodRow pm,
    String? currentDefaultId,
  ) async {
    final repo = ref.read(paymentMethodRepositoryProvider);
    final billCount = await repo.countBillsUsingPaymentMethod(pm.id);
    if (!context.mounted) return;

    final message = billCount > 0
        ? '「${pm.name}」已关联 $billCount 笔历史账单，历史账单仍保留原支付方式展示，新记账不再显示。'
        : '确定删除支付方式「${pm.name}」？';

    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: '删除支付方式',
      message: message,
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    await repo.deleteOrArchivePaymentMethod(pm.id);
    if (currentDefaultId == pm.id) {
      await ref
          .read(defaultPaymentMethodIdProvider(_currentBookId).notifier)
          .setDefault(null);
    }
    if (!context.mounted) return;
    showGlassToast(
      context,
      message: '已删除「${pm.name}」',
      icon: FLucideIcons.trash2,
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
        bookId: _currentBookId,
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
  bool _submitting = false;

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
                  hint: '例如：招商信用卡（最多 ${InputLimits.paymentMethodNameUiMax} 字）',
                  maxLength: InputLimits.paymentMethodNameUiMax,
                  inputFormatters: InputLimits.singleLineFormatters(
                    InputLimits.paymentMethodNameUiMax,
                  ),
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
            onPress: _submitting
                ? null
                : () async {
                    final name = _nameCtrl.text.trim();
                    if (name.isEmpty) {
                      setState(() => _errorText = '请输入支付方式名称');
                      return;
                    }
                    setState(() => _submitting = true);
                    try {
                      final repo = ref.read(paymentMethodRepositoryProvider);
                      final duplicated = await repo.hasDuplicateName(
                        accountBookId: widget.bookId,
                        name: name,
                        excludeId: editing?.id,
                      );
                      if (!mounted) return;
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
                            .read(
                              defaultPaymentMethodIdProvider(widget.bookId)
                                  .notifier,
                            )
                            .setDefault(savedId);
                      } else if (widget.initialIsDefault) {
                        await ref
                            .read(
                              defaultPaymentMethodIdProvider(widget.bookId)
                                  .notifier,
                            )
                            .setDefault(null);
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

/// 紧凑 `32×32` 行尾图标操作钮（与分类管理 100% 统一）。
class _CompactPaymentActionButton extends StatelessWidget {
  const _CompactPaymentActionButton({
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
