import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/database/app_database.dart';
import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/frosted_widgets.dart';
import '../../widgets/icon_registry.dart';

/// 管理页顶栏账本快捷切换作用域（决定抽屉每行副标题统计项）。
enum ScopedBookStatsMode { categories, paymentMethods }

/// 分类管理 / 支付方式顶栏居中紧凑账本切换胶囊（1:1 对齐 Stitch 第 `30` 屏）：
/// - 样式：`[14×14 封面微标] 账本名 ⌄`（限宽 `max-width: 176px` 单行省略）；
/// - 点击弹出单层真毛玻璃「切换账本」抽屉，**仅切换当前管理页目标账本，绝不篡改首页当前选中账本**。
class ScopedBookHeaderPill extends ConsumerWidget {
  const ScopedBookHeaderPill({
    super.key,
    required this.selectedBookId,
    required this.statsMode,
    required this.onSelectBook,
  });

  final String selectedBookId;
  final ScopedBookStatsMode statsMode;
  final ValueChanged<String> onSelectBook;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final books = ref.watch(activeBooksProvider).valueOrNull ?? const [];
    AccountBookRow? current;
    for (final b in books) {
      if (b.id == selectedBookId) {
        current = b;
        break;
      }
    }
    current ??= books.firstOrNull;
    if (current == null) return const SizedBox.shrink();

    final resolved = current;
    return Semantics(
      label: '切换所属账本',
      button: true,
      child: GestureDetector(
        onTap: () => _showScopedBookPickerSheet(
          context: context,
          books: books,
          selectedBookId: resolved.id,
          statsMode: statsMode,
          onSelectBook: onSelectBook,
        ),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 176),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: tokens.isDark
                  ? const [Color(0xA6232B38), Color(0x7A181F2A)]
                  : const [Color(0xD1FFFFFF), Color(0x8AFFFFFF)],
            ),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: tokens.isDark
                  ? const Color(0x26FFFFFF)
                  : const Color(0xE0FFFFFF),
              width: 0.9,
            ),
            boxShadow: [
              BoxShadow(
                color: tokens.accent.withValues(alpha: 0.14),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BookCoverWidget(
                coverAssetId: resolved.coverAssetId,
                sortOrder: resolved.sortOrder,
                size: 16,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  resolved.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.accent,
                    height: 1.15,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Icon(FLucideIcons.chevronDown, size: 12, color: tokens.accent),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showScopedBookPickerSheet({
  required BuildContext context,
  required List<AccountBookRow> books,
  required String selectedBookId,
  required ScopedBookStatsMode statsMode,
  required ValueChanged<String> onSelectBook,
}) {
  return showFrostedBottomSheet<void>(
    context: context,
    builder: (sheetCtx) {
      final tokens = sheetCtx.lqTokens;
      return Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          2,
          18,
          16 + MediaQuery.paddingOf(sheetCtx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                children: [
                  Text(
                    '切换账本',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Semantics(
                    label: '关闭',
                    button: true,
                    child: GestureDetector(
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
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.56,
              ),
              child: SingleChildScrollView(
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: tokens.isDark
                          ? const [Color(0x9E222A36), Color(0x78161C26)]
                          : const [Color(0xC2FFFFFF), Color(0x80FFFFFF)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: tokens.isDark
                          ? const Color(0x1EFFFFFF)
                          : const Color(0xDBFFFFFF),
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < books.length; i++) ...[
                        _ScopedBookOptionRow(
                          book: books[i],
                          selected: books[i].id == selectedBookId,
                          statsMode: statsMode,
                          onTap: () {
                            Navigator.of(sheetCtx).pop();
                            onSelectBook(books[i].id);
                          },
                        ),
                        if (i < books.length - 1)
                          Divider(
                            height: 1,
                            thickness: 0.6,
                            color: tokens.divider,
                          ),
                      ],
                    ],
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

class _ScopedBookOptionRow extends ConsumerWidget {
  const _ScopedBookOptionRow({
    required this.book,
    required this.selected,
    required this.statsMode,
    required this.onTap,
  });

  final AccountBookRow book;
  final bool selected;
  final ScopedBookStatsMode statsMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final bookType = BookType.fromDb(book.type);

    String subtitle;
    if (statsMode == ScopedBookStatsMode.categories) {
      final expCount =
          ref
              .watch(
                bookCategoriesProvider((
                  bookId: book.id,
                  type: TransactionType.expense,
                  includeArchived: false,
                )),
              )
              .valueOrNull
              ?.length ??
          0;
      final incCount =
          ref
              .watch(
                bookCategoriesProvider((
                  bookId: book.id,
                  type: TransactionType.income,
                  includeArchived: false,
                )),
              )
              .valueOrNull
              ?.length ??
          0;
      subtitle = '支出 $expCount 项 · 收入 $incCount 项';
    } else {
      final pmCount =
          ref
              .watch(
                bookPaymentMethodsProvider((
                  bookId: book.id,
                  includeArchived: false,
                )),
              )
              .valueOrNull
              ?.length ??
          0;
      subtitle = '共 $pmCount 种支付方式';
    }

    return Material(
      color: selected
          ? tokens.accent.withValues(alpha: tokens.isDark ? 0.14 : 0.08)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              BookCoverWidget(
                coverAssetId: book.coverAssetId,
                sortOrder: book.sortOrder,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            book.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: bookType == BookType.shared
                                ? const Color(0x1FD97706)
                                : tokens.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: bookType == BookType.shared
                                  ? const Color(0x40D97706)
                                  : tokens.accent.withValues(alpha: 0.25),
                              width: 0.7,
                            ),
                          ),
                          child: Text(
                            bookType == BookType.shared ? '共享' : '个人',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: bookType == BookType.shared
                                  ? const Color(0xFFB45309)
                                  : tokens.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    TabularText(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (selected)
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: tokens.accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: tokens.accent.withValues(alpha: 0.28),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    FLucideIcons.check,
                    size: 14,
                    color: Colors.white,
                  ),
                )
              else
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: tokens.textTertiary.withValues(alpha: 0.55),
                      width: 1.4,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
