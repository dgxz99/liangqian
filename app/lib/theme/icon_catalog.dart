import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/enums.dart';

/// 分类图标元信息（数据库仅存稳定 `key`，与外部 SVG 资产完全解耦）。
class CategoryIconMeta {
  const CategoryIconMeta({
    required this.key,
    required this.icon,
    required this.label,
  });

  final String key;
  final IconData icon;
  final String label;
}

/// 支付方式图标与默认品牌色元信息。
class PaymentIconMeta {
  const PaymentIconMeta({
    required this.key,
    required this.shortLabel,
    required this.brandColor,
    required this.icon,
    required this.label,
    this.preserveBrandColor = false,
  });

  final String key;
  final String shortLabel;
  final Color brandColor;
  final IconData icon;
  final String label;

  /// 是否属于微信/支付宝等品牌原色图标（未自定义色板时保留品牌原色）。
  final bool preserveBrandColor;
}

/// 解析后的支付方式 `icon_key`（向后兼容纯 key，如 `wechat`，也支持 `credit|violet` 携色编码）。
class ParsedPaymentIconKey {
  const ParsedPaymentIconKey({required this.iconKey, this.colorKey});

  final String iconKey;
  final CategoryColorKey? colorKey;

  /// 编码为落库字符串；未指定自定义色板时保持纯 `iconKey`。
  String encode() => colorKey == null ? iconKey : '$iconKey|${colorKey!.key}';
}

/// 解析后的账本封面配置（支持 `icon:<iconKey>|<colorKey>` 预设或 `media_assets.id` 上传图片）。
class ParsedBookCover {
  const ParsedBookCover({
    this.iconKey,
    this.colorKey,
    this.mediaAssetId,
  });

  final String? iconKey;
  final CategoryColorKey? colorKey;
  final String? mediaAssetId;

  /// 是否为自定义上传封面图（对应 `media_assets.id`）。
  bool get isUploadedImage =>
      mediaAssetId != null && mediaAssetId!.isNotEmpty;

  /// 编码为 `account_books.cover_asset_id` 持久化字符串。
  String? encode() {
    if (isUploadedImage) return mediaAssetId;
    if (iconKey == null && colorKey == null) return null;
    final ik = iconKey ?? 'book';
    final ck = (colorKey ?? CategoryColorKey.teal).key;
    return 'icon:$ik|$ck';
  }
}

/// 账本封面图标元信息。
class BookIconMeta {
  const BookIconMeta({required this.key, required this.icon});

  final String key;
  final IconData icon;
}

/// 全局分类、支付方式与账本图标注册表（对齐 `docs/DESIGN.md` 第 5 节解耦规范）。
///
/// - 内置默认图标全面采用 `forui` 现代细线矢量图标（`FLucideIcons`），视觉通透统一；
/// - 外部设计师提供成套 SVG 后，只需放到 `app/assets/icons/categories/<iconKey>.svg`
///   或 `app/assets/icons/payments/<iconKey>.svg` 并在注册集合中登记，零布局与数据库改动。
abstract final class IconCatalog {
  /// 外部自定义分类 SVG 资产根目录（遵循 `24x24` viewBox + `2px` 安全边距）。
  static const String categorySvgDir = 'assets/icons/categories';

  /// 外部自定义支付方式 SVG 资产根目录。
  static const String paymentSvgDir = 'assets/icons/payments';

  /// 已内置打包的外部 SVG 分类图标键集合（后续放入 SVG 资产后在此登记即可自动启用）。
  static const Set<String> registeredExternalCategorySvgs = <String>{};

  /// 已内置打包的外部 SVG 支付方式图标键集合。
  static const Set<String> registeredExternalPaymentSvgs = <String>{};

  /// 分类可选细线矢量图标集合（5 列纯图标网格，25 项常用收支图标）。
  static const List<CategoryIconMeta> categoryIcons = [
    CategoryIconMeta(key: 'food', icon: FLucideIcons.utensils, label: '餐饮'),
    CategoryIconMeta(key: 'coffee', icon: FLucideIcons.coffee, label: '饮品'),
    CategoryIconMeta(
      key: 'transport',
      icon: FLucideIcons.trainFront,
      label: '交通',
    ),
    CategoryIconMeta(
      key: 'shopping',
      icon: FLucideIcons.shoppingBag,
      label: '购物',
    ),
    CategoryIconMeta(key: 'daily', icon: FLucideIcons.package, label: '日用'),
    CategoryIconMeta(key: 'grocery', icon: FLucideIcons.carrot, label: '买菜'),
    CategoryIconMeta(key: 'home', icon: FLucideIcons.house, label: '住房'),
    CategoryIconMeta(
      key: 'entertainment',
      icon: FLucideIcons.film,
      label: '娱乐',
    ),
    CategoryIconMeta(
      key: 'medical',
      icon: FLucideIcons.briefcaseMedical,
      label: '医疗',
    ),
    CategoryIconMeta(
      key: 'phone',
      icon: FLucideIcons.smartphone,
      label: '通讯',
    ),
    CategoryIconMeta(
      key: 'digital',
      icon: FLucideIcons.headphones,
      label: '数码',
    ),
    CategoryIconMeta(key: 'gift', icon: FLucideIcons.gift, label: '人情'),
    CategoryIconMeta(key: 'pet', icon: FLucideIcons.pawPrint, label: '宠物'),
    CategoryIconMeta(
      key: 'study',
      icon: FLucideIcons.graduationCap,
      label: '学习',
    ),
    CategoryIconMeta(key: 'fashion', icon: FLucideIcons.shirt, label: '服饰'),
    CategoryIconMeta(key: 'travel', icon: FLucideIcons.plane, label: '旅行'),
    CategoryIconMeta(
      key: 'fitness',
      icon: FLucideIcons.dumbbell,
      label: '运动',
    ),
    CategoryIconMeta(
      key: 'salary',
      icon: FLucideIcons.briefcase,
      label: '工资',
    ),
    CategoryIconMeta(key: 'bonus', icon: FLucideIcons.award, label: '奖金'),
    CategoryIconMeta(key: 'side_income', icon: FLucideIcons.zap, label: '副业'),
    CategoryIconMeta(
      key: 'invest',
      icon: FLucideIcons.trendingUp,
      label: '理财',
    ),
    CategoryIconMeta(
      key: 'refund',
      icon: FLucideIcons.receiptText,
      label: '报销',
    ),
    CategoryIconMeta(
      key: 'income_other',
      icon: FLucideIcons.piggyBank,
      label: '储蓄',
    ),
    CategoryIconMeta(
      key: 'other',
      icon: FLucideIcons.layoutGrid,
      label: '其他',
    ),
    CategoryIconMeta(
      key: 'sparkle',
      icon: FLucideIcons.sparkles,
      label: '灵感',
    ),
  ];

  /// 支付方式 5×3 纯细线图标网格集合（15 项，对齐 `docs/DESIGN.md` 第 14 屏）。
  static const List<PaymentIconMeta> paymentIcons = [
    PaymentIconMeta(
      key: 'wechat',
      shortLabel: '微',
      brandColor: Color(0xFF07C160),
      icon: FLucideIcons.messageCircle,
      label: '微信',
      preserveBrandColor: true,
    ),
    PaymentIconMeta(
      key: 'alipay',
      shortLabel: '支',
      brandColor: Color(0xFF1677FF),
      icon: FLucideIcons.wallet,
      label: '支付宝',
      preserveBrandColor: true,
    ),
    PaymentIconMeta(
      key: 'bank_card',
      shortLabel: '卡',
      brandColor: Color(0xFFD97706),
      icon: FLucideIcons.creditCard,
      label: '银行卡',
    ),
    PaymentIconMeta(
      key: 'credit',
      shortLabel: '信',
      brandColor: Color(0xFF7C3AED),
      icon: FLucideIcons.walletCards,
      label: '信用卡',
    ),
    PaymentIconMeta(
      key: 'huabei',
      shortLabel: '呗',
      brandColor: Color(0xFF0EA5E9),
      icon: FLucideIcons.zap,
      label: '花呗',
    ),
    PaymentIconMeta(
      key: 'cash',
      shortLabel: '现',
      brandColor: Color(0xFF059669),
      icon: FLucideIcons.banknote,
      label: '现金',
    ),
    PaymentIconMeta(
      key: 'bank',
      shortLabel: '银',
      brandColor: Color(0xFFDC2626),
      icon: FLucideIcons.landmark,
      label: '储蓄卡',
    ),
    PaymentIconMeta(
      key: 'nfc',
      shortLabel: '闪',
      brandColor: Color(0xFF0D9488),
      icon: FLucideIcons.nfc,
      label: '闪付',
    ),
    PaymentIconMeta(
      key: 'qr',
      shortLabel: '码',
      brandColor: Color(0xFF2563EB),
      icon: FLucideIcons.qrCode,
      label: '扫码',
    ),
    PaymentIconMeta(
      key: 'mobile_pay',
      shortLabel: '机',
      brandColor: Color(0xFF475569),
      icon: FLucideIcons.smartphone,
      label: '手机付',
    ),
    PaymentIconMeta(
      key: 'red_packet',
      shortLabel: '红',
      brandColor: Color(0xFFE11D48),
      icon: FLucideIcons.gift,
      label: '红包',
    ),
    PaymentIconMeta(
      key: 'card_gift',
      shortLabel: '券',
      brandColor: Color(0xFFEA580C),
      icon: FLucideIcons.ticket,
      label: '卡券',
    ),
    PaymentIconMeta(
      key: 'coins',
      shortLabel: '零',
      brandColor: Color(0xFFD97706),
      icon: FLucideIcons.coins,
      label: '零钱',
    ),
    PaymentIconMeta(
      key: 'transit',
      shortLabel: '交',
      brandColor: Color(0xFF0284C7),
      icon: FLucideIcons.bus,
      label: '交通卡',
    ),
    PaymentIconMeta(
      key: 'other_pay',
      shortLabel: '付',
      brandColor: Color(0xFF64748B),
      icon: FLucideIcons.handCoins,
      label: '其他',
    ),
  ];

  /// 解析支付方式存储字符串（兼容旧格式 `wechat` 与新携色格式 `credit|violet`）。
  static ParsedPaymentIconKey parsePaymentIconKey(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const ParsedPaymentIconKey(iconKey: 'other_pay');
    }
    final parts = raw.split('|');
    final iconKey = parts.first.trim();
    final colorKey = parts.length > 1
        ? CategoryColorKey.fromKey(parts[1].trim())
        : null;
    return ParsedPaymentIconKey(
      iconKey: iconKey.isEmpty ? 'other_pay' : iconKey,
      colorKey: colorKey,
    );
  }

  /// 获取外部自定义分类 SVG 路径（仅在登记集合命中时返回非空路径）。
  static String? externalCategorySvgPath(String? iconKey) {
    if (iconKey == null || !registeredExternalCategorySvgs.contains(iconKey)) {
      return null;
    }
    return '$categorySvgDir/$iconKey.svg';
  }

  /// 获取外部自定义支付方式 SVG 路径（仅在登记集合命中时返回非空路径）。
  static String? externalPaymentSvgPath(String? rawKey) {
    final parsed = parsePaymentIconKey(rawKey);
    if (!registeredExternalPaymentSvgs.contains(parsed.iconKey)) {
      return null;
    }
    return '$paymentSvgDir/${parsed.iconKey}.svg';
  }

  /// 按 `icon_key` 获取分类内置细线矢量图标，未知键兜底返回通用分类图标。
  static IconData categoryIcon(String? iconKey) {
    for (final meta in categoryIcons) {
      if (meta.key == iconKey) return meta.icon;
    }
    return FLucideIcons.layoutGrid;
  }

  /// 按 `icon_key`（含携色格式）获取支付方式默认元信息，未知键兜底返回默认灰标。
  static PaymentIconMeta paymentMeta(String? rawKey) {
    final parsed = parsePaymentIconKey(rawKey);
    for (final meta in paymentIcons) {
      if (meta.key == parsed.iconKey) return meta;
    }
    return paymentIcons.last;
  }

  /// 账本封面 5×3 纯细线图标集合（1:1 对齐 Stitch「选择封面」15 项设计稿）。
  static const List<BookIconMeta> bookIcons = [
    BookIconMeta(key: 'book', icon: FLucideIcons.book),
    BookIconMeta(key: 'home', icon: FLucideIcons.house),
    BookIconMeta(key: 'travel', icon: FLucideIcons.plane),
    BookIconMeta(key: 'pet', icon: FLucideIcons.pawPrint),
    BookIconMeta(key: 'heart', icon: FLucideIcons.heart),
    BookIconMeta(key: 'coffee', icon: FLucideIcons.coffee),
    BookIconMeta(key: 'shopping', icon: FLucideIcons.shoppingBag),
    BookIconMeta(key: 'car', icon: FLucideIcons.car),
    BookIconMeta(key: 'savings', icon: FLucideIcons.piggyBank),
    BookIconMeta(key: 'study', icon: FLucideIcons.graduationCap),
    BookIconMeta(key: 'film', icon: FLucideIcons.film),
    BookIconMeta(key: 'gift', icon: FLucideIcons.gift),
    BookIconMeta(key: 'medical', icon: FLucideIcons.briefcaseMedical),
    BookIconMeta(key: 'star', icon: FLucideIcons.sparkles),
    BookIconMeta(key: 'wallet', icon: FLucideIcons.wallet),
  ];

  /// 解析 `account_books.cover_asset_id`（区分预设 `icon:<icon>|<color>` 与上传图 UUID）。
  static ParsedBookCover parseBookCover(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const ParsedBookCover();
    }
    final trimmed = raw.trim();
    if (trimmed.startsWith('icon:')) {
      final body = trimmed.substring(5);
      final parts = body.split('|');
      final iconKey = parts.first.trim();
      final colorKey = parts.length > 1
          ? CategoryColorKey.fromKey(parts[1].trim())
          : CategoryColorKey.teal;
      return ParsedBookCover(
        iconKey: iconKey.isEmpty ? 'book' : iconKey,
        colorKey: colorKey,
      );
    }
    return ParsedBookCover(mediaAssetId: trimmed);
  }

  /// 按 `iconKey` 获取账本封面细线图标，未命中返回默认账本图标。
  static IconData bookIcon(String? iconKey) {
    for (final meta in bookIcons) {
      if (meta.key == iconKey) return meta.icon;
    }
    return FLucideIcons.book;
  }

  /// 账本封面渐变色预设（按账本排序值轮换，保证多账本清晰可辨）。
  static const List<List<Color>> bookCoverGradients = [
    [Color(0xFF0D9488), Color(0xFF2DD4BF)], // 海盐青瓷
    [Color(0xFFD97706), Color(0xFFFBBF24)], // 柔和琥珀
    [Color(0xFF2563EB), Color(0xFF60A5FA)], // 清爽蓝
    [Color(0xFFE11D48), Color(0xFFFB7185)], // 玫瑰红
    [Color(0xFF7C3AED), Color(0xFFA78BFA)], // 紫罗兰
    [Color(0xFF059669), Color(0xFF34D399)], // 翠绿
  ];

  static List<Color> bookGradient(int index) =>
      bookCoverGradients[index.abs() % bookCoverGradients.length];
}
