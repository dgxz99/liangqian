/// 收支方向枚举（与数据库 `transaction_type` 字段一一对应）。
enum TransactionType {
  expense('expense', '支出'),
  income('income', '收入');

  const TransactionType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static TransactionType fromDb(String value) => switch (value) {
    'income' => TransactionType.income,
    _ => TransactionType.expense,
  };
}

/// 账本业务类型枚举（个人账本 / 多人共享账本）。
enum BookType {
  personal('personal', '个人账本'),
  shared('shared', '共享账本');

  const BookType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BookType fromDb(String value) => switch (value) {
    'shared' => BookType.shared,
    _ => BookType.personal,
  };
}

/// 客户端本地账本同步范围（区别于业务类型 `BookType`）。
enum SyncScope {
  /// 纯本地模式：未绑定云端账号，不向 `sync_outbox` 写待同步事件。
  localOnly('local_only'),

  /// 已绑定云端账号：本地变更同步入队 `sync_outbox`（第二批启用）。
  cloud('cloud');

  const SyncScope(this.dbValue);
  final String dbValue;

  static SyncScope fromDb(String value) => switch (value) {
    'cloud' => SyncScope.cloud,
    _ => SyncScope.localOnly,
  };
}

/// 账单录入来源枚举（与数据库 `bills.source` 对齐）。
enum BillSource {
  manual('manual', '手动记账'),
  importXiaomi('import_xiaomi', '小米钱包导入'),
  importShark('import_shark', '鲨鱼记账导入'),
  importGeneric('import_generic', '通用 CSV 导入'),
  autoCapture('auto_capture', '自动记账'),
  ocr('ocr', '识图记账');

  const BillSource(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BillSource fromDb(String value) => switch (value) {
    'import_xiaomi' => BillSource.importXiaomi,
    'import_shark' => BillSource.importShark,
    'import_generic' => BillSource.importGeneric,
    'auto_capture' => BillSource.autoCapture,
    'ocr' => BillSource.ocr,
    _ => BillSource.manual,
  };
}

/// 媒体资源用途分类（头像 / 账本封面 / 账单通用图片）。
enum MediaUsageType {
  avatar('avatar'),
  bookCover('book_cover'),
  billAttachment('bill_attachment');

  const MediaUsageType(this.dbValue);
  final String dbValue;

  static MediaUsageType fromDb(String value) => switch (value) {
    'avatar' => MediaUsageType.avatar,
    'book_cover' => MediaUsageType.bookCover,
    _ => MediaUsageType.billAttachment,
  };
}

/// 媒体文件本地上传状态（第一批落盘后保持 `pending`，第二批联网秒传更新）。
enum MediaUploadStatus {
  pending('pending'),
  uploaded('uploaded'),
  failed('failed');

  const MediaUploadStatus(this.dbValue);
  final String dbValue;

  static MediaUploadStatus fromDb(String value) => switch (value) {
    'uploaded' => MediaUploadStatus.uploaded,
    'failed' => MediaUploadStatus.failed,
    _ => MediaUploadStatus.pending,
  };
}

/// 共享账本成员权限角色。
enum BookMemberRole {
  owner('owner', '所有者'),
  admin('admin', '管理员'),
  member('member', '普通成员');

  const BookMemberRole(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BookMemberRole fromDb(String value) => switch (value) {
    'owner' => BookMemberRole.owner,
    'admin' => BookMemberRole.admin,
    _ => BookMemberRole.member,
  };
}

/// 共享账本成员有效状态（移出后保留历史记录以便追溯记账人）。
enum BookMemberStatus {
  active('active'),
  removed('removed');

  const BookMemberStatus(this.dbValue);
  final String dbValue;

  static BookMemberStatus fromDb(String value) => switch (value) {
    'removed' => BookMemberStatus.removed,
    _ => BookMemberStatus.active,
  };
}

/// 同步队列操作类型（与统一同步网关协议一致）。
enum SyncOpType {
  upsert('UPSERT'),
  delete('DELETE'),
  importBatchRollback('IMPORT_BATCH_ROLLBACK');

  const SyncOpType(this.dbValue);
  final String dbValue;
}

/// 4 套内置强调色主题（默认海盐青瓷）。
enum AccentThemeKey {
  teal('teal', '海盐青瓷'),
  blue('blue', '清爽蓝'),
  amber('amber', '柔和琥珀'),
  charcoal('charcoal', '极简炭黑');

  const AccentThemeKey(this.key, this.label);
  final String key;
  final String label;

  static AccentThemeKey fromKey(String? value) => switch (value) {
    'blue' => AccentThemeKey.blue,
    'amber' => AccentThemeKey.amber,
    'charcoal' => AccentThemeKey.charcoal,
    _ => AccentThemeKey.teal,
  };
}

/// 8 组分类语义色板键（由客户端按浅/深色模式自动映射背景色与前景色）。
enum CategoryColorKey {
  orange('orange', '暖橙'),
  blue('blue', '清蓝'),
  rose('rose', '莓红'),
  emerald('emerald', '翠绿'),
  violet('violet', '紫罗兰'),
  amber('amber', '琥珀'),
  teal('teal', '青瓷'),
  slate('slate', '岩灰');

  const CategoryColorKey(this.key, this.label);
  final String key;
  final String label;

  static CategoryColorKey fromKey(String? value) => switch (value) {
    'orange' => CategoryColorKey.orange,
    'blue' => CategoryColorKey.blue,
    'rose' => CategoryColorKey.rose,
    'emerald' => CategoryColorKey.emerald,
    'violet' => CategoryColorKey.violet,
    'amber' => CategoryColorKey.amber,
    'teal' => CategoryColorKey.teal,
    _ => CategoryColorKey.slate,
  };
}

/// 用户资料性别选项。
enum UserGender {
  unspecified('unspecified', '保密'),
  male('male', '男'),
  female('female', '女');

  const UserGender(this.key, this.label);
  final String key;
  final String label;

  static UserGender fromKey(String? value) => switch (value) {
    'male' => UserGender.male,
    'female' => UserGender.female,
    _ => UserGender.unspecified,
  };
}

/// 外观浅/深色模式偏好。
enum AppThemePreference {
  system('system', '跟随系统'),
  light('light', '浅色模式'),
  dark('dark', '深色模式');

  const AppThemePreference(this.key, this.label);
  final String key;
  final String label;

  static AppThemePreference fromKey(String? value) => switch (value) {
    'light' => AppThemePreference.light,
    'dark' => AppThemePreference.dark,
    _ => AppThemePreference.system,
  };
}

/// 本地个人资料模型（第一批保存在设备本地偏好中）。
class LocalUserProfile {
  const LocalUserProfile({
    this.nickname = '两钱用户',
    this.bio = '两钱烟火，三餐四季。',
    this.gender = UserGender.unspecified,
  });

  final String nickname;
  final String bio;
  final UserGender gender;

  /// 提取昵称首字符作为默认圆形头像缩写。
  String get avatarInitial {
    final trimmed = nickname.trim();
    if (trimmed.isEmpty) return '两';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  LocalUserProfile copyWith({
    String? nickname,
    String? bio,
    UserGender? gender,
  }) => LocalUserProfile(
    nickname: nickname ?? this.nickname,
    bio: bio ?? this.bio,
    gender: gender ?? this.gender,
  );
}
