import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/enums.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../theme/icon_catalog.dart';
import 'frosted_widgets.dart';

/// 解耦式分类图标渲染组件（对齐 `docs/DESIGN.md` 第 5 节 `Icon Registry` 规范）。
///
/// 优先加载 `app/assets/icons/categories/<iconKey>.svg` 外部矢量资产，
/// 尚未接入外部图标包时自动回退至内置矢量图标；背景采用液态玻璃语义色微透块。
class CategoryIconWidget extends StatelessWidget {
  const CategoryIconWidget({
    super.key,
    required this.iconKey,
    required this.colorKey,
    this.size = 40,
    this.iconSize,
    this.showContainer = true,
    this.colorOverride,
  });

  final String? iconKey;
  final String? colorKey;
  final double size;
  final double? iconSize;
  final bool showContainer;

  /// 可选前景图标覆写色（如记一笔分类选中态在实心语义色底块上展示纯白图标）。
  final Color? colorOverride;

  @override
  Widget build(BuildContext context) {
    final pair = context.lqTokens.colorForCategory(colorKey);
    final fgColor = colorOverride ?? pair.foreground;
    final resolvedIconSize = iconSize ?? size * 0.50;
    final svgPath = IconCatalog.externalCategorySvgPath(iconKey);

    final glyph = svgPath != null
        ? SvgPicture.asset(
            svgPath,
            width: resolvedIconSize,
            height: resolvedIconSize,
            colorFilter: ColorFilter.mode(fgColor, BlendMode.srcIn),
          )
        : Icon(
            IconCatalog.categoryIcon(iconKey),
            size: resolvedIconSize,
            color: fgColor,
          );

    if (!showContainer) return glyph;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: pair.background,
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(
          color: pair.foreground.withValues(alpha: 0.16),
          width: 0.8,
        ),
      ),
      alignment: Alignment.center,
      child: glyph,
    );
  }
}

/// 解耦式支付方式图标渲染组件（对齐 `docs/DESIGN.md` 第 5 节 `Icon Registry` 规范）。
///
/// 支持 `wechat` 等品牌原色图标与 `credit|violet` 等携 8 组语义色板自定义图标，
/// 优先加载外部 `app/assets/icons/payments/<iconKey>.svg`，未登记时优雅回退内置矢量图标。
class PaymentIconWidget extends StatelessWidget {
  const PaymentIconWidget({
    super.key,
    required this.iconKey,
    this.colorKeyOverride,
    this.size = 28,
    this.iconSize,
    this.filledBadge = true,
  });

  final String? iconKey;
  final CategoryColorKey? colorKeyOverride;
  final double size;
  final double? iconSize;

  /// `true` 时以微透圆角底块展示；`false` 时直接展示紧凑纯图标（用于列表副行与融合条胶囊）。
  final bool filledBadge;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final parsed = IconCatalog.parsePaymentIconKey(iconKey);
    final meta = IconCatalog.paymentMeta(iconKey);
    final effectiveColorKey = colorKeyOverride ?? parsed.colorKey;

    // 品牌原色或自定义 8 色板解析
    final Color foreground;
    final Color background;
    if (effectiveColorKey != null) {
      final pair = tokens.colorForCategory(effectiveColorKey.key);
      foreground = pair.foreground;
      background = pair.background;
    } else {
      foreground = meta.brandColor;
      background = meta.brandColor.withValues(
        alpha: tokens.isDark ? 0.20 : 0.14,
      );
    }

    final resolvedIconSize = iconSize ?? (filledBadge ? size * 0.54 : size);
    final svgPath = IconCatalog.externalPaymentSvgPath(iconKey);

    final glyph = svgPath != null
        ? SvgPicture.asset(
            svgPath,
            width: resolvedIconSize,
            height: resolvedIconSize,
            colorFilter: meta.preserveBrandColor && effectiveColorKey == null
                ? null
                : ColorFilter.mode(foreground, BlendMode.srcIn),
          )
        : Icon(meta.icon, size: resolvedIconSize, color: foreground);

    if (!filledBadge) return glyph;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(
          color: foreground.withValues(alpha: 0.18),
          width: 0.8,
        ),
      ),
      alignment: Alignment.center,
      child: glyph,
    );
  }
}

/// 账本封面统一渲染组件（对齐 `docs/DESIGN.md` 第 4.7 节回退优先级）：
/// 1. 自定义上传封面图（`media_assets.id`，`1:1` 裁切 + `cacheWidth` 内存优化）
/// 2. 预设封面色 + 图标（`icon:<iconKey>|<colorKey>`）
/// 3. 未自定义封面时：默认账本（`sortOrder == 0`）优先展示品牌双钱微标，其余账本展示渐变+图标。
class BookCoverWidget extends ConsumerWidget {
  const BookCoverWidget({
    super.key,
    required this.coverAssetId,
    required this.sortOrder,
    this.size = 44,
    this.preferBrandMarkWhenDefault = true,
  });

  final String? coverAssetId;
  final int sortOrder;
  final double size;
  final bool preferBrandMarkWhenDefault;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final parsed = IconCatalog.parseBookCover(coverAssetId);
    final radius = BorderRadius.circular(size * 0.28);

    // 1. 自定义上传封面图
    if (parsed.isUploadedImage) {
      final fileAsync = ref.watch(bookCoverFileProvider(parsed.mediaAssetId!));
      final file = fileAsync.valueOrNull;
      if (file is File) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final cachePx = (size * dpr).round().clamp(64, 512);
        return ClipRRect(
          borderRadius: radius,
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: cachePx,
            errorBuilder: (_, _, _) => _buildFallback(tokens, parsed, radius),
          ),
        );
      }
    }

    return _buildFallback(tokens, parsed, radius);
  }

  Widget _buildFallback(
    LiangqianThemeTokens tokens,
    ParsedBookCover parsed,
    BorderRadius radius,
  ) {
    // 2. 预设封面色 + 图标
    if (parsed.iconKey != null || parsed.colorKey != null) {
      final pair = tokens.colorForCategory(
        (parsed.colorKey ?? CategoryColorKey.teal).key,
      );
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: pair.background,
          borderRadius: radius,
          border: Border.all(
            color: pair.foreground.withValues(alpha: 0.22),
            width: 0.9,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          IconCatalog.bookIcon(parsed.iconKey),
          size: size * 0.52,
          color: pair.foreground,
        ),
      );
    }

    // 3. 默认账本未定制封面时展示海盐青瓷 + 暖金双钱品牌微标
    if (preferBrandMarkWhenDefault && sortOrder == 0) {
      if (size <= 26) {
        return BrandLogoView(size: size, useMarkOnly: true);
      }
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tokens.isDark
              ? const Color(0x282DD4BF)
              : const Color(0x1E0D9488),
          borderRadius: radius,
          border: Border.all(
            color: const Color(0xFF0D9488).withValues(alpha: 0.22),
            width: 0.9,
          ),
        ),
        alignment: Alignment.center,
        child: BrandLogoView(size: size * 0.62, useMarkOnly: true),
      );
    }

    // 4. 其余未定制账本兜底渐变 + 图标
    final colors = IconCatalog.bookGradient(sortOrder);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: radius,
      ),
      alignment: Alignment.center,
      child: Icon(
        FLucideIcons.book,
        size: size * 0.52,
        color: Colors.white,
      ),
    );
  }
}
