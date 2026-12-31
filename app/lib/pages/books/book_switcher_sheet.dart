import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';
import 'books_page.dart';

/// 弹出顶栏账本快切单层真毛玻璃抽屉（无盒套盒）。
///
/// 传入的 [context] 为宿主页面上下文；点击「新建账本」或「管理」时会先关闭当前抽屉，
/// 再在稳定的宿主上下文上打开目标抽屉或页面，避免在已弹出上下文上触发二次弹窗异常。
Future<void> showBookSwitcherSheet(BuildContext context) {
  final hostContext = context;
  return showFrostedBottomSheet<void>(
    context: hostContext,
    builder: (sheetCtx) => _BookSwitcherContent(hostContext: hostContext),
  );
}

class _BookSwitcherContent extends ConsumerWidget {
  const _BookSwitcherContent({required this.hostContext});

  final BuildContext hostContext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final books = ref.watch(activeBooksProvider).valueOrNull ?? const [];
    final activeBook = ref.watch(activeBookProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Text(
                  '切换账本',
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
                    Navigator.of(context).pop();
                    if (!hostContext.mounted) return;
                    Navigator.of(hostContext).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const BooksPage(),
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
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 300),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < books.length; i++) ...[
                    _SwitcherBookItem(
                      name: books[i].name,
                      coverAssetId: books[i].coverAssetId,
                      sortOrder: books[i].sortOrder,
                      selected: books[i].id == activeBook?.id,
                      onTap: () async {
                        await ref
                            .read(activeBookIdProvider.notifier)
                            .selectBook(books[i].id);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                    if (i < books.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 48,
                        endIndent: 8,
                        color: tokens.divider,
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // 使用宿主页面上下文拉起 v6 新建账本真毛玻璃抽屉
          SizedBox(
            width: double.infinity,
            height: 46,
            child: GestureDetector(
              onTap: () {
                Navigator.of(context).pop();
                if (!hostContext.mounted) return;
                showCreateOrEditBookSheet(context: hostContext, ref: ref);
              },
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: tokens.orbGradientColors,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: tokens.accent.withValues(alpha: 0.30),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      FLucideIcons.plus,
                      size: 17,
                      color: tokens.orbIconColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '新建账本',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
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
    );
  }
}

class _SwitcherBookItem extends StatelessWidget {
  const _SwitcherBookItem({
    required this.name,
    required this.coverAssetId,
    required this.sortOrder,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String? coverAssetId;
  final int sortOrder;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        child: Row(
          children: [
            BookCoverWidget(
              coverAssetId: coverAssetId,
              sortOrder: sortOrder,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: tokens.textPrimary,
                ),
              ),
            ),
            if (selected)
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(FLucideIcons.check, size: 14, color: tokens.accent),
              ),
          ],
        ),
      ),
    );
  }
}
