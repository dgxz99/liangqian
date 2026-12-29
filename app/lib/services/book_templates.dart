import '../models/enums.dart';

/// 预置分类种子定义（用于首次冷启动或新建场景模板账本）。
class CategorySeed {
  const CategorySeed({
    required this.name,
    required this.iconKey,
    required this.colorKey,
    required this.transactionType,
  });

  final String name;
  final String iconKey;
  final CategoryColorKey colorKey;
  final TransactionType transactionType;
}

/// 预置支付方式种子定义。
class PaymentMethodSeed {
  const PaymentMethodSeed({required this.name, required this.iconKey});

  final String name;
  final String iconKey;
}

/// 新建账本可选的场景模板定义。
class BookSceneTemplate {
  const BookSceneTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.categories,
    required this.paymentMethods,
  });

  final String id;
  final String name;
  final String description;
  final List<CategorySeed> categories;
  final List<PaymentMethodSeed> paymentMethods;
}

/// 两钱内置场景模板库（日常 / 家庭 / 旅行 / 宠物），对齐原型默认分类与支付方式。
abstract final class BookTemplates {
  /// 各场景账本通用的默认支付方式集合。
  static const defaultPaymentMethods = <PaymentMethodSeed>[
    PaymentMethodSeed(name: '微信', iconKey: 'wechat'),
    PaymentMethodSeed(name: '支付宝', iconKey: 'alipay'),
    PaymentMethodSeed(name: '银行卡', iconKey: 'bank_card'),
    PaymentMethodSeed(name: '花呗', iconKey: 'huabei'),
    PaymentMethodSeed(name: '现金', iconKey: 'cash'),
  ];

  /// 日常账本默认分类（15 项支出 + 6 项收入）。
  static const dailyCategories = <CategorySeed>[
    CategorySeed(
      name: '餐饮',
      iconKey: 'food',
      colorKey: CategoryColorKey.orange,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '饮品',
      iconKey: 'coffee',
      colorKey: CategoryColorKey.amber,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '交通',
      iconKey: 'transport',
      colorKey: CategoryColorKey.blue,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '购物',
      iconKey: 'shopping',
      colorKey: CategoryColorKey.rose,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '日用',
      iconKey: 'daily',
      colorKey: CategoryColorKey.teal,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '买菜',
      iconKey: 'grocery',
      colorKey: CategoryColorKey.emerald,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '住房',
      iconKey: 'home',
      colorKey: CategoryColorKey.violet,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '娱乐',
      iconKey: 'entertainment',
      colorKey: CategoryColorKey.rose,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '医疗',
      iconKey: 'medical',
      colorKey: CategoryColorKey.teal,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '通讯',
      iconKey: 'phone',
      colorKey: CategoryColorKey.blue,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '数码',
      iconKey: 'digital',
      colorKey: CategoryColorKey.slate,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '人情',
      iconKey: 'gift',
      colorKey: CategoryColorKey.amber,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '宠物',
      iconKey: 'pet',
      colorKey: CategoryColorKey.orange,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '学习',
      iconKey: 'study',
      colorKey: CategoryColorKey.violet,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '其他',
      iconKey: 'other',
      colorKey: CategoryColorKey.slate,
      transactionType: TransactionType.expense,
    ),
    // 收入分类
    CategorySeed(
      name: '工资',
      iconKey: 'salary',
      colorKey: CategoryColorKey.emerald,
      transactionType: TransactionType.income,
    ),
    CategorySeed(
      name: '奖金',
      iconKey: 'bonus',
      colorKey: CategoryColorKey.amber,
      transactionType: TransactionType.income,
    ),
    CategorySeed(
      name: '副业',
      iconKey: 'side_income',
      colorKey: CategoryColorKey.blue,
      transactionType: TransactionType.income,
    ),
    CategorySeed(
      name: '理财',
      iconKey: 'invest',
      colorKey: CategoryColorKey.teal,
      transactionType: TransactionType.income,
    ),
    CategorySeed(
      name: '报销',
      iconKey: 'refund',
      colorKey: CategoryColorKey.violet,
      transactionType: TransactionType.income,
    ),
    CategorySeed(
      name: '其他',
      iconKey: 'income_other',
      colorKey: CategoryColorKey.slate,
      transactionType: TransactionType.income,
    ),
  ];

  /// 家庭账本默认分类。
  static const familyCategories = <CategorySeed>[
    CategorySeed(
      name: '买菜',
      iconKey: 'grocery',
      colorKey: CategoryColorKey.emerald,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '聚餐',
      iconKey: 'food',
      colorKey: CategoryColorKey.orange,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '水电煤',
      iconKey: 'home',
      colorKey: CategoryColorKey.violet,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '日用',
      iconKey: 'daily',
      colorKey: CategoryColorKey.teal,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '医疗',
      iconKey: 'medical',
      colorKey: CategoryColorKey.rose,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '教育',
      iconKey: 'study',
      colorKey: CategoryColorKey.blue,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '宠物',
      iconKey: 'pet',
      colorKey: CategoryColorKey.amber,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '其他',
      iconKey: 'other',
      colorKey: CategoryColorKey.slate,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '家庭入账',
      iconKey: 'salary',
      colorKey: CategoryColorKey.emerald,
      transactionType: TransactionType.income,
    ),
    CategorySeed(
      name: '其他',
      iconKey: 'income_other',
      colorKey: CategoryColorKey.slate,
      transactionType: TransactionType.income,
    ),
  ];

  /// 旅行账本默认分类。
  static const travelCategories = <CategorySeed>[
    CategorySeed(
      name: '交通',
      iconKey: 'transport',
      colorKey: CategoryColorKey.blue,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '住宿',
      iconKey: 'home',
      colorKey: CategoryColorKey.violet,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '美食',
      iconKey: 'food',
      colorKey: CategoryColorKey.orange,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '门票',
      iconKey: 'entertainment',
      colorKey: CategoryColorKey.teal,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '伴手礼',
      iconKey: 'gift',
      colorKey: CategoryColorKey.rose,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '其他',
      iconKey: 'other',
      colorKey: CategoryColorKey.slate,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '退改退款',
      iconKey: 'refund',
      colorKey: CategoryColorKey.emerald,
      transactionType: TransactionType.income,
    ),
  ];

  /// 宠物账本默认分类。
  static const petCategories = <CategorySeed>[
    CategorySeed(
      name: '主粮零食',
      iconKey: 'pet',
      colorKey: CategoryColorKey.orange,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '洗护美容',
      iconKey: 'daily',
      colorKey: CategoryColorKey.teal,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '疫苗体检',
      iconKey: 'medical',
      colorKey: CategoryColorKey.rose,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '玩具用品',
      iconKey: 'shopping',
      colorKey: CategoryColorKey.amber,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '其他',
      iconKey: 'other',
      colorKey: CategoryColorKey.slate,
      transactionType: TransactionType.expense,
    ),
    CategorySeed(
      name: '补贴',
      iconKey: 'income_other',
      colorKey: CategoryColorKey.emerald,
      transactionType: TransactionType.income,
    ),
  ];

  /// 全部可用场景模板列表。
  static const List<BookSceneTemplate> all = [
    BookSceneTemplate(
      id: 'daily',
      name: '日常账本',
      description: '个人日常衣食住行',
      categories: dailyCategories,
      paymentMethods: defaultPaymentMethods,
    ),
    BookSceneTemplate(
      id: 'family',
      name: '家庭账本',
      description: '买菜、水电与家庭开销',
      categories: familyCategories,
      paymentMethods: defaultPaymentMethods,
    ),
    BookSceneTemplate(
      id: 'travel',
      name: '旅行账本',
      description: '交通、住宿、美食与门票',
      categories: travelCategories,
      paymentMethods: defaultPaymentMethods,
    ),
    BookSceneTemplate(
      id: 'pet',
      name: '宠物账本',
      description: '主粮、洗护、体检与玩具',
      categories: petCategories,
      paymentMethods: defaultPaymentMethods,
    ),
  ];

  /// 按模板 ID 获取模板，未命中时兜底返回「日常账本」。
  static BookSceneTemplate byId(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first);
}
