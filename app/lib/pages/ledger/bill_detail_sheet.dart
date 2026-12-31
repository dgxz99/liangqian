import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/bill_models.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/format_utils.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import 'image_lightbox_page.dart';

/// 弹出单层真毛玻璃半屏账单详情抽屉（任务 5.3）：
/// 展示分类、商户（如有）、等宽金额、支付方式、完整时间、备注与 `1:1` 图片画廊（点击进全屏灯箱），
/// 以及编辑与删除（含二次确认弹窗与 3 秒撤销浮岛提示）。
Future<void> showBillDetailSheet({
  required BuildContext context,
  required String billId,
  required ValueChanged<BillDetailData> onEditBill,
}) {
  final hostContext = context;
  return showFrostedBottomSheet<void>(
    context: hostContext,
    builder: (_) => _BillDetailSheetBody(
      billId: billId,
      hostContext: hostContext,
      onEditBill: onEditBill,
    ),
  );
}

class _BillDetailSheetBody extends ConsumerWidget {
  const _BillDetailSheetBody({
    required this.billId,
    required this.hostContext,
    required this.onEditBill,
  });

  final String billId;
  final BuildContext hostContext;
  final ValueChanged<BillDetailData> onEditBill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final detailAsync = ref.watch(billDetailProvider(billId));

    return detailAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text('加载失败：$e'),
      ),
      data: (detail) {
        if (detail == null) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('账单已删除')),
          );
        }

        final item = detail.item;
        final bill = item.bill;
        final isIncome = item.type == TransactionType.income;
        final local = item.occurredLocal;
        final fullTimeText =
            '${local.year}年${local.month}月${local.day}日 '
            '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
        final remark = bill.remark?.trim() ?? '';
        final books = ref.watch(activeBooksProvider).valueOrNull ?? const [];
        final bookName =
            books.where((b) => b.id == bill.accountBookId).firstOrNull?.name ??
            ref.watch(activeBookProvider)?.name ??
            '日常账本';

        final metaRows = <Widget>[
          _DetailMetaRow(
            label: '支付方式',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.paymentMethod != null) ...[
                  PaymentIconWidget(
                    iconKey: item.paymentMethod!.iconKey,
                    size: 16,
                    filledBadge: false,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  item.paymentMethod?.name ?? '未设置',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          _DetailMetaRow(
            label: '记账时间',
            trailing: TabularText(
              fullTimeText,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: tokens.textPrimary,
              ),
            ),
          ),
          if (remark.isNotEmpty)
            _DetailMetaRow(
              label: '备注',
              trailing: Text(
                remark,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: tokens.textPrimary,
                ),
              ),
            ),
        ];

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. 顶行（对齐第 24 屏）：双色分类图标 + `分类 · 商户` + `支出/收入 · 账本名` + 防挤压等宽金额
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  children: [
                    CategoryIconWidget(
                      iconKey: item.category?.iconKey,
                      colorKey: item.category?.colorKey,
                      size: 44,
                      iconSize: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.type.label} · $bookName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 155),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: TabularText(
                          '${isIncome ? '+' : '-'}${MoneyFormatter.formatCents(bill.amountCents, withSymbol: true)}',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: isIncome
                                ? tokens.incomeColor
                                : tokens.expenseColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. 微透内嵌圆角分组卡（个人账本隐藏记录人，严禁裸排在抽屉底板上）
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: tokens.isDark
                        ? const [Color(0x9E222A36), Color(0x82161C26)]
                        : const [Color(0xB8FFFFFF), Color(0x94FFFFFF)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: tokens.isDark
                        ? const Color(0x1CFFFFFF)
                        : const Color(0xEBFFFFFF),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.cardShadowColor.withValues(
                        alpha: tokens.isDark ? 0.24 : 0.08,
                      ),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < metaRows.length; i++) ...[
                      metaRows[i],
                      if (i < metaRows.length - 1)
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

              // 3. 图片三层展示 · 第二层：1:1 居中裁切横向画廊（带 cacheWidth 解码优化）
              if (detail.attachments.isNotEmpty) ...[
                const SizedBox(height: 14),
                _DetailAttachmentGallery(attachments: detail.attachments),
              ],
              const SizedBox(height: 18),

              // 4. 底部操作双胶囊按钮（对齐第 24 屏）：左柔和淡玫红轻玻璃「删除」 + 右主题液态玻璃「编辑」
              Row(
                children: [
                  Expanded(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _handleDelete(context, ref, bill.id),
                        child: Container(
                          height: 48,
                          decoration: BoxDecoration(
                            color: tokens.deleteSoftBg,
                            borderRadius: BorderRadius.circular(999),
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
                              const SizedBox(width: 6),
                              Text(
                                '删除',
                                style: TextStyle(
                                  fontSize: 15.5,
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
                  const SizedBox(width: 12),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        Navigator.of(context).pop();
                        onEditBill(detail);
                      },
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: tokens.orbGradientColors,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: tokens.isDark ? 0.22 : 0.58,
                            ),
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
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              FLucideIcons.pencil,
                              size: 16,
                              color: tokens.orbIconColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '编辑',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                color: tokens.orbIconColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleDelete(
    BuildContext sheetContext,
    WidgetRef ref,
    String targetBillId,
  ) async {
    final confirmed = await showGlassConfirmDialog(
      context: sheetContext,
      title: '删除账单',
      message: '删除后可在 3 秒内点击顶部提示撤销恢复。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!confirmed) return;

    final repo = ref.read(billRepositoryProvider);
    await repo.softDeleteBill(targetBillId);
    if (sheetContext.mounted) {
      Navigator.of(sheetContext).pop();
    }
    if (hostContext.mounted) {
      showGlassToast(
        hostContext,
        message: '已删除账单',
        icon: FLucideIcons.trash2,
        actionLabel: '撤销',
        onAction: () => repo.restoreBill(targetBillId),
      );
    }
  }
}

class _DetailMetaRow extends StatelessWidget {
  const _DetailMetaRow({required this.label, required this.trailing});

  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: tokens.textSecondary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: trailing),
          ),
        ],
      ),
    );
  }
}

/// 详情抽屉底部 `1:1` 居中裁切横向图片画廊（按 `devicePixelRatio` 计算 `cacheWidth` 避免高分屏掉帧）。
class _DetailAttachmentGallery extends ConsumerWidget {
  const _DetailAttachmentGallery({required this.attachments});

  final List<BillAttachmentItem> attachments;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mediaService = ref.watch(localMediaServiceProvider);
    final tokens = context.lqTokens;
    const thumbSize = 84.0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cachePx = (thumbSize * dpr).round().clamp(120, 480);

    return FutureBuilder<List<File?>>(
      future: Future.wait(
        attachments.map((a) => mediaService.resolveLocalFile(a.asset.localPath)),
      ),
      builder: (ctx, snapshot) {
        final files = snapshot.data;
        if (files == null) {
          return const SizedBox(height: thumbSize);
        }
        final validFiles = files.whereType<File>().toList();
        if (validFiles.isEmpty) return const SizedBox.shrink();

        return SizedBox(
          height: thumbSize,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: validFiles.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (itemCtx, index) {
              final file = validFiles[index];
              return GestureDetector(
                onTap: () {
                  Navigator.of(itemCtx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ImageLightboxPage(
                        files: validFiles,
                        initialIndex: index,
                      ),
                    ),
                  );
                },
                child: Container(
                  width: thumbSize,
                  height: thumbSize,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: tokens.cardBorder, width: 0.9),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.file(
                    file,
                    fit: BoxFit.cover,
                    cacheWidth: cachePx,
                    errorBuilder: (_, _, _) => Center(
                      child: Icon(
                        FLucideIcons.imageOff,
                        size: 20,
                        color: tokens.textTertiary,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
