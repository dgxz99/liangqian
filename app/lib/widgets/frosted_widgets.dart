import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/icon_catalog.dart';

/// iOS Glassic 氛围微光画布背景（3 段式对角渐变 + 3 处柔和 Ambient Mesh Glows）。
///
/// 纯矢量渐变渲染，无任何 `BackdropFilter`，保障 1.5K/2K + 120Hz 满帧低功耗。
class FrostedMeshBackground extends StatelessWidget {
  const FrostedMeshBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: tokens.isDark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: tokens.isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: tokens.isDark
          ? Brightness.light
          : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: tokens.canvasGradientColors,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 左上主色氛围微光
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.78, -0.88),
                    radius: 0.92,
                    colors: [
                      tokens.canvasGlowPrimary,
                      tokens.canvasGlowPrimary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            // 右上冰蓝/辅助微光
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.85, -0.58),
                    radius: 0.78,
                    colors: [
                      tokens.canvasGlowSecondary,
                      tokens.canvasGlowSecondary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            // 右下克制暖金/冷雾微光
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.75, 0.85),
                    radius: 0.92,
                    colors: [
                      tokens.canvasGlowWarm,
                      tokens.canvasGlowWarm.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

/// 镜面液态玻璃内容卡片（【性能铁律】：严格禁止使用 `BackdropFilter`）。
///
/// 通过 135° 对角半透明实色渐变 + 左上折光内高光（Specular Rim）+ 轻主题色柔影，
/// 在长滚动账单列表、汇总卡、统计卡与配置分组中实现统一 Glassic 质感且零 GPU 模糊开销。
class FrostedSurfaceCard extends StatelessWidget {
  const FrostedSurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 22,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final radius = BorderRadius.circular(borderRadius);

    Widget inner = padding != null
        ? Padding(padding: padding!, child: child)
        : child;
    if (onTap != null) {
      inner = InkWell(borderRadius: radius, onTap: onTap, child: inner);
    }

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.52, 1.0],
          colors: tokens.cardGradientColors,
        ),
        borderRadius: radius,
        border: Border.all(color: tokens.cardBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: tokens.cardShadowColor,
            blurRadius: tokens.isDark ? 22 : 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: _SpecularRimPainter(
          radius: borderRadius,
          highlightColor: tokens.cardInnerHighlight,
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: inner,
        ),
      ),
    );

    if (margin != null) {
      content = Padding(padding: margin!, child: content);
    }
    return content;
  }
}

/// 绘制左上角极细折光内高光弧线（模拟真实玻璃受光折射，开销远低于离屏模糊）。
class _SpecularRimPainter extends CustomPainter {
  const _SpecularRimPainter({
    required this.radius,
    required this.highlightColor,
  });

  final double radius;
  final Color highlightColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).deflate(0.6);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.36, 0.72, 1.0],
        colors: [
          highlightColor,
          highlightColor.withValues(alpha: 0.28),
          highlightColor.withValues(alpha: 0.0),
          highlightColor.withValues(alpha: 0.14),
        ],
      ).createShader(Offset.zero & size);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularRimPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.highlightColor != highlightColor;
}

/// 真毛玻璃悬浮容器（【性能铁律】：同屏严格收敛至 1~2 处静态/悬浮层）。
///
/// 仅用于：底部对称 3 项悬浮液态玻璃胶囊、顶部浮岛式 Toast、单层真毛玻璃抽屉、
/// 极简确认弹窗与全屏灯箱操作条。
class FrostedChromeContainer extends StatelessWidget {
  const FrostedChromeContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.padding,
    this.blurSigma = 24,
    this.showBorder = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: tokens.chromeGradientColors,
            ),
            borderRadius: borderRadius,
            border: showBorder
                ? Border.all(color: tokens.chromeBorder, width: 1)
                : null,
            boxShadow: [
              BoxShadow(
                color: tokens.isDark
                    ? const Color(0x5C000000)
                    : tokens.cardShadowColor.withValues(alpha: 0.24),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: CustomPaint(
            foregroundPainter: _SpecularRimPainter(
              radius: borderRadius.topLeft.x,
              highlightColor: tokens.chromeInnerHighlight,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: padding != null
                  ? Padding(padding: padding!, child: child)
                  : child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 弹出单层真毛玻璃底部抽屉（28px 顶部圆角，无盒套盒，自动避让键盘与安全区）。
Future<T?> showFrostedBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.34),
    builder: (ctx) {
      final viewInsets = MediaQuery.viewInsetsOf(ctx);
      return Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: FrostedChromeContainer(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          blurSigma: 24,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顶部极细拖拽手柄
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  decoration: BoxDecoration(
                    color: ctx.lqTokens.textTertiary.withValues(alpha: 0.36),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Flexible(child: builder(ctx)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// 顶部浮岛式现代液态玻璃 Toast（对齐 `docs/DESIGN.md` 第 05 屏，支持可选「撤销」操作）。
///
/// 取代传统底部黑色 SnackBar；自动避让顶部安全区，并在超时或点击操作后平滑收起。
OverlayEntry? _activeToastEntry;

void showGlassToast(
  BuildContext context, {
  required String message,
  IconData? icon,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 3),
}) {
  _dismissActiveToast();
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _FloatingIslandToast(
      message: message,
      icon: icon ?? FLucideIcons.check,
      actionLabel: actionLabel,
      duration: duration,
      onAction: () {
        _dismissActiveToast();
        onAction?.call();
      },
      onDismiss: () {
        if (_activeToastEntry == entry) {
          _dismissActiveToast();
        }
      },
    ),
  );
  _activeToastEntry = entry;
  overlay.insert(entry);
}

void _dismissActiveToast() {
  final entry = _activeToastEntry;
  _activeToastEntry = null;
  if (entry != null && entry.mounted) {
    entry.remove();
  }
}

class _FloatingIslandToast extends StatefulWidget {
  const _FloatingIslandToast({
    required this.message,
    required this.icon,
    required this.duration,
    this.actionLabel,
    this.onAction,
    required this.onDismiss,
  });

  final String message;
  final IconData icon;
  final Duration duration;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  @override
  State<_FloatingIslandToast> createState() => _FloatingIslandToastState();
}

class _FloatingIslandToastState extends State<_FloatingIslandToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  Timer? _autoDismissTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..forward();
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _slide = Tween(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(curve);
    _fade = Tween(begin: 0.0, end: 1.0).animate(curve);
    // 将定时关闭托管于 State 生命周期内，确保组件卸载时自动清理不泄漏计时器
    _autoDismissTimer = Timer(widget.duration, widget.onDismiss);
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final topInset = MediaQuery.paddingOf(context).top;

    return Positioned(
      top: topInset + 10,
      left: 20,
      right: 20,
      child: Center(
        child: SlideTransition(
          position: _slide,
          child: FadeTransition(
            opacity: _fade,
            child: GestureDetector(
              onVerticalDragEnd: (_) => widget.onDismiss(),
              child: FrostedChromeContainer(
                borderRadius: BorderRadius.circular(999),
                blurSigma: 22,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(widget.icon, size: 13, color: tokens.accent),
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Text(
                        widget.message,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    if (widget.actionLabel != null &&
                        widget.onAction != null) ...[
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: widget.onAction,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            widget.actionLabel!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: tokens.onAccent,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 极简液态玻璃二次确认弹窗（对齐 `docs/DESIGN.md` 第 06 屏：克制直给、高对比主次按钮）。
Future<bool> showGlassConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭确认弹窗',
    barrierColor: Colors.black.withValues(alpha: 0.36),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) {
      final tokens = ctx.lqTokens;
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: FrostedChromeContainer(
              borderRadius: BorderRadius.circular(26),
              blurSigma: 24,
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: tokens.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: FButton(
                          variant: .secondary,
                          onPress: () => Navigator.of(ctx).pop(false),
                          child: Text(cancelLabel),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FButton(
                          variant: destructive ? .destructive : .primary,
                          onPress: () => Navigator.of(ctx).pop(true),
                          child: Text(confirmLabel),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(begin: 0.94, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
  return result == true;
}

/// 强制启用等宽数字（`FontFeature.tabularFigures()`）的金额/日期/统计文本组件。
class TabularText extends StatelessWidget {
  const TabularText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = (style ?? DefaultTextStyle.of(context).style)
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return Text(
      text,
      style: effectiveStyle,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}

/// 品牌矢量 Logo 展示组件（严格遵守 Brand Logo Invariant）。
///
/// 双钱叠透图形在任意 4 套强调色与浅/深色模式下始终保留海盐青瓷 + 暖金原色，绝不染色。
class BrandLogoView extends StatelessWidget {
  const BrandLogoView({super.key, this.size = 56, this.useMarkOnly = false});

  final double size;
  final bool useMarkOnly;

  @override
  Widget build(BuildContext context) {
    final isDark = context.lqTokens.isDark;
    final assetPath = useMarkOnly
        ? 'assets/logo/logo-mark.svg'
        : (isDark ? 'assets/logo/logo-dark.svg' : 'assets/logo/logo-light.svg');
    return SvgPicture.asset(assetPath, width: size, height: size);
  }
}

/// 账本封面首字渐变徽标。
class BookCoverBadge extends StatelessWidget {
  const BookCoverBadge({
    super.key,
    required this.name,
    required this.colorIndex,
    this.size = 24,
  });

  final String name;
  final int colorIndex;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final abbr = trimmed.isEmpty
        ? '账'
        : String.fromCharCode(trimmed.runes.first);
    final colors = IconCatalog.bookGradient(colorIndex);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      alignment: Alignment.center,
      child: Text(
        abbr,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.5,
          fontWeight: FontWeight.w700,
          height: 1.0,
        ),
      ),
    );
  }
}

/// 液态玻璃分组行容器（替代带白底色差的默认组件，确保与 8 套玻璃卡融为一体）。
class GlassTileRow extends StatelessWidget {
  const GlassTileRow({
    super.key,
    this.leading,
    required this.title,
    this.trailingText,
    this.trailing,
    this.onTap,
    this.showDivider = false,
  });

  final Widget? leading;
  final String title;
  final String? trailingText;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                if (trailingText != null) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 168),
                    child: Text(
                      trailingText!,
                      maxLines: 1,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
                if (trailing != null) ...[
                  const SizedBox(width: 6),
                  trailing!,
                ] else if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(
                    FLucideIcons.chevronRight,
                    size: 16,
                    color: tokens.textTertiary,
                  ),
                ],
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 0.6,
            indent: leading != null ? 46 : 16,
            endIndent: 16,
            color: tokens.divider,
          ),
      ],
    );
  }
}

/// 极简现代液态玻璃分段控制器（滑槽微透 + 浮起高亮胶囊）。
class FrostedSegmentedTabs<T> extends StatelessWidget {
  const FrostedSegmentedTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
  });

  final List<T> items;
  final T selected;
  final String Function(T item) labelBuilder;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.isDark
            ? const Color(0x660A0D13)
            : const Color(0x14171D1C),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: tokens.isDark
              ? const Color(0x14FFFFFF)
              : const Color(0x66FFFFFF),
          width: 0.8,
        ),
      ),
      child: Row(
        children: items.map((item) {
          final isSelected = item == selected;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelected(item),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: tokens.dockLensGradientColors,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(11),
                  border: isSelected
                      ? Border.all(color: tokens.cardBorder, width: 0.8)
                      : null,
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
                alignment: Alignment.center,
                child: Text(
                  labelBuilder(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? tokens.dockLensTextColor
                        : tokens.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 精致轻玻璃单选胶囊。
class FrostedChoicePill extends StatelessWidget {
  const FrostedChoicePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.activeColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final accent = activeColor ?? tokens.accent;
    final softBg = accent.withValues(alpha: tokens.isDark ? 0.22 : 0.13);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? softBg
                : (tokens.isDark
                      ? const Color(0x4D262C3A)
                      : const Color(0x7AFFFFFF)),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : tokens.cardBorder,
              width: selected ? 1.3 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 6)],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? accent : tokens.textPrimary,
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

/// 内嵌于月度汇总玻璃卡顶部的极简月份切换器：`< 2026年12月 ⌄ >`（不再独立成孤立白胶囊）。
class EmbeddedMonthSwitcher extends StatelessWidget {
  const EmbeddedMonthSwitcher({
    super.key,
    required this.label,
    required this.onPrev,
    required this.onNext,
    required this.onTapPicker,
  });

  final String label;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onTapPicker;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CompactArrowButton(
          tooltip: '上个月',
          icon: FLucideIcons.chevronLeft,
          onTap: onPrev,
        ),
        InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTapPicker,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TabularText(
                  label,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  FLucideIcons.chevronDown,
                  size: 14,
                  color: tokens.textTertiary,
                ),
              ],
            ),
          ),
        ),
        _CompactArrowButton(
          tooltip: '下个月',
          icon: FLucideIcons.chevronRight,
          onTap: onNext,
        ),
      ],
    );
  }
}

class _CompactArrowButton extends StatelessWidget {
  const _CompactArrowButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Semantics(
      label: tooltip,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: SizedBox(
          width: 28,
          height: 28,
          child: Icon(icon, size: 16, color: tokens.textSecondary),
        ),
      ),
    );
  }
}

/// 二级页统一液态玻璃顶栏（对齐 Stitch `04` / `08` / `09` / `13` / `14` / `27` / `29` / `30`）：
/// 左侧 `36×36` 圆形轻玻璃 `<` 返回钮 + 绝对居中标题（可选紧凑双行副胶囊如 `30` 账本快切）+ 右侧可选动作钮。
class GlassPageHeader extends StatelessWidget {
  const GlassPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onBack,
  });

  final String title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, subtitle != null ? 8 : 10),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              GlassCircleActionButton(
                tooltip: '返回',
                icon: FLucideIcons.chevronLeft,
                iconSize: 19,
                onTap: onBack ?? () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              trailing ?? const SizedBox(width: 36, height: 36),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 72),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: subtitle != null ? 16 : 16.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                    letterSpacing: -0.3,
                    height: 1.2,
                  ),
                ),
                if (subtitle != null) ...[const SizedBox(height: 3), subtitle!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 顶栏 `36×36` 圆形轻玻璃动作按钮（无 BackdropFilter，且仅用 Semantics 标注无障碍，绝不弹出桌面灰色 Tooltip）。
class GlassCircleActionButton extends StatelessWidget {
  const GlassCircleActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.iconSize = 18,
    this.iconColor,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Semantics(
      label: tooltip,
      button: true,
      child: FrostedSurfaceCard(
        borderRadius: 999,
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: iconSize,
            color: iconColor ?? tokens.textPrimary,
          ),
        ),
      ),
    );
  }
}
