import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../widgets/frosted_widgets.dart';

/// 导入记录独立二级全屏页（1:1 对齐 `docs/DESIGN.md` v11 第 29 屏 · 方案 B）：
/// - 极简对称顶栏（左圆形轻玻璃返回钮 `<` | 中 `导入记录` | 右对称占位）；
/// - 100% 复用 `import_batches` 表，全页列表采用镜面玻璃卡（禁用逐项 `BackdropFilter`），按月降序分组；
/// - 每条批次展示来源图标、`来源 · 账本名`、单行截断时间/笔数与右侧柔和淡玫红「撤销」胶囊（已撤销批次柔和淡化）。
class ImportHistoryPage extends ConsumerWidget {
  const ImportHistoryPage({super.key});

  Future<void> _confirmRollback(
    BuildContext context,
    WidgetRef ref,
    ImportBatchRow batch,
  ) async {
    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: '撤销本次导入',
      message:
          '将软删除「${batch.fileName}」导入的全部 ${batch.importedCount} 笔账单，明细与统计会立即回退。',
      confirmLabel: '确认撤销',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final affected = await ref
        .read(importRepositoryProvider)
        .rollbackBatch(batch.id);
    if (!context.mounted) return;
    showGlassToast(
      context,
      message: '已撤销该批次，共回退 $affected 笔账单',
      icon: FLucideIcons.rotateCcw,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final batchesAsync = ref.watch(allImportBatchesProvider);

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 对称顶栏：左轻玻璃圆钮返回 | 居中标题 | 右侧对称占位
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    _HeaderCircleButton(
                      semanticsLabel: '返回',
                      icon: FLucideIcons.chevronLeft,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          '导入记录',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 36, height: 36),
                  ],
                ),
              ),

              Expanded(
                child: batchesAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('加载失败：$e')),
                  data: (records) {
                    if (records.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FLucideIcons.history,
                              size: 36,
                              color: tokens.textTertiary,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '暂无导入记录',
                              style: TextStyle(
                                fontSize: 14,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    // 按本地自然月分组（保持降序）
                    final monthOrder = <String>[];
                    final groups =
                        <
                          String,
                          List<({ImportBatchRow batch, String bookName})>
                        >{};
                    for (final item in records) {
                      final key = DateTimeBoundary.localMonthKeyFromUtcMs(
                        item.batch.createdAt,
                      );
                      if (!groups.containsKey(key)) {
                        monthOrder.add(key);
                        groups[key] = [];
                      }
                      groups[key]!.add(item);
                    }

                    return ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        4,
                        16,
                        28 + MediaQuery.paddingOf(context).bottom,
                      ),
                      itemCount: monthOrder.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 18),
                      itemBuilder: (ctx, idx) {
                        final monthKey = monthOrder[idx];
                        final monthItems = groups[monthKey]!;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  TabularText(
                                    DateTimeBoundary.formatMonthKeyCn(monthKey),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                  TabularText(
                                    '共 ${monthItems.length} 次',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: tokens.textTertiary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FrostedSurfaceCard(
                              borderRadius: 20,
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < monthItems.length;
                                    i++
                                  ) ...[
                                    _ImportHistoryTile(
                                      batch: monthItems[i].batch,
                                      bookName: monthItems[i].bookName,
                                      onRollback: () => _confirmRollback(
                                        context,
                                        ref,
                                        monthItems[i].batch,
                                      ),
                                    ),
                                    if (i < monthItems.length - 1)
                                      Divider(
                                        height: 1,
                                        thickness: 0.6,
                                        indent: 58,
                                        endIndent: 14,
                                        color: tokens.divider,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      },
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
}

class _ImportHistoryTile extends StatelessWidget {
  const _ImportHistoryTile({
    required this.batch,
    required this.bookName,
    required this.onRollback,
  });

  final ImportBatchRow batch;
  final String bookName;
  final VoidCallback onRollback;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final isRolledBack = batch.rolledBackAt != null;
    final source = BillSource.fromDb(batch.source);

    final (IconData icon, Color tint) = switch (source) {
      BillSource.importXiaomi => (FLucideIcons.wallet, tokens.accent),
      BillSource.importShark => (
        FLucideIcons.fileSpreadsheet,
        const Color(0xFF2563EB),
      ),
      _ => (FLucideIcons.table, const Color(0xFF7C3AED)),
    };

    final local = DateTime.fromMillisecondsSinceEpoch(
      batch.createdAt,
      isUtc: true,
    ).toLocal();
    final timePart =
        '${local.month}月${local.day}日 '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final subLine = batch.skippedCount > 0
        ? '$timePart · 导入 ${batch.importedCount} 笔 · 跳过 ${batch.skippedCount} 笔'
        : '$timePart · 导入 ${batch.importedCount} 笔';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Opacity(
              opacity: isRolledBack ? 0.56 : 1.0,
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tint.withValues(
                        alpha: tokens.isDark ? 0.22 : 0.14,
                      ),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: tokens.isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.white.withValues(alpha: 0.88),
                        width: 0.8,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 17, color: tint),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${source.label} · $bookName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2.5),
                        TabularText(
                          subLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (isRolledBack)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: tokens.divider,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '已撤销',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.textTertiary,
                ),
              ),
            )
          else
            GestureDetector(
              onTap: onRollback,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: tokens.deleteSoftBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: tokens.deleteSoftBorder,
                    width: 0.9,
                  ),
                ),
                child: Text(
                  '撤销',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tokens.deleteSoftText,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeaderCircleButton extends StatelessWidget {
  const _HeaderCircleButton({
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
