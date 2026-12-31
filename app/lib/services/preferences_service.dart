import 'package:shared_preferences/shared_preferences.dart';

import '../models/enums.dart';

/// 设备本地偏好持久化服务（当前活跃账本、外观主题、本地个人资料与按账本默认支付方式）。
///
/// 按 ADR-003 约定，活跃账本、外观主题与默认支付方式属于设备本地偏好，
/// 不侵入业务同步表，避免多设备切换产生冲突。
class PreferencesService {
  PreferencesService(this._prefs);

  static const _kActiveBookId = 'lq_active_book_id';
  static const _kThemeMode = 'lq_theme_mode';
  static const _kAccentTheme = 'lq_accent_theme';
  static const _kProfileNickname = 'lq_profile_nickname';
  static const _kProfileBio = 'lq_profile_bio';
  static const _kProfileGender = 'lq_profile_gender';
  static const _kDefaultPaymentPrefix = 'lq_default_pm_';

  final SharedPreferences _prefs;

  /// 读取当前设备选中的活跃账本 ID。
  String? getActiveBookId() => _prefs.getString(_kActiveBookId);

  /// 持久化当前设备选中的活跃账本 ID。
  Future<void> setActiveBookId(String? bookId) async {
    if (bookId == null) {
      await _prefs.remove(_kActiveBookId);
    } else {
      await _prefs.setString(_kActiveBookId, bookId);
    }
  }

  /// 读取浅/深色外观偏好（默认跟随系统）。
  AppThemePreference getThemeMode() =>
      AppThemePreference.fromKey(_prefs.getString(_kThemeMode));

  /// 保存浅/深色外观偏好。
  Future<void> setThemeMode(AppThemePreference mode) =>
      _prefs.setString(_kThemeMode, mode.key);

  /// 读取强调色主题偏好（默认海盐青瓷）。
  AccentThemeKey getAccentTheme() =>
      AccentThemeKey.fromKey(_prefs.getString(_kAccentTheme));

  /// 保存强调色主题偏好。
  Future<void> setAccentTheme(AccentThemeKey accent) =>
      _prefs.setString(_kAccentTheme, accent.key);

  /// 读取本地个人资料（昵称、个人简介、性别）。
  LocalUserProfile getUserProfile() => LocalUserProfile(
    nickname: _prefs.getString(_kProfileNickname) ?? '两钱用户',
    bio: _prefs.getString(_kProfileBio) ?? '两钱烟火，三餐四季。',
    gender: UserGender.fromKey(_prefs.getString(_kProfileGender)),
  );

  /// 保存本地个人资料。
  Future<void> setUserProfile(LocalUserProfile profile) async {
    await _prefs.setString(_kProfileNickname, profile.nickname);
    await _prefs.setString(_kProfileBio, profile.bio);
    await _prefs.setString(_kProfileGender, profile.gender.key);
  }

  /// 读取指定账本的默认支付方式 ID（未设置返回 `null`）。
  String? getDefaultPaymentMethodId(String bookId) =>
      _prefs.getString('$_kDefaultPaymentPrefix$bookId');

  /// 持久化指定账本的默认支付方式 ID；传 `null` 表示清除默认标记。
  Future<void> setDefaultPaymentMethodId(
    String bookId,
    String? paymentMethodId,
  ) async {
    final key = '$_kDefaultPaymentPrefix$bookId';
    if (paymentMethodId == null) {
      await _prefs.remove(key);
    } else {
      await _prefs.setString(key, paymentMethodId);
    }
  }
}
