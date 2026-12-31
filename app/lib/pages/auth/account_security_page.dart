import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/auth_models.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/input_limits.dart';
import '../../widgets/frosted_widgets.dart';
import 'account_delete_page.dart';

enum _ChangePwdMode { byCurrentPassword, byEmailCode }

/// 账号与安全页（1:1 对齐 Stitch 第 `32` 屏 `AccountSecurity.html`）：
/// - 第一组玻璃卡：`绑定邮箱`（只读脱敏） / `修改密码 >`（单层毛玻璃抽屉内置 `原密码验证 | 邮箱验证码` 原地切换） / `退出其他设备 >`；
/// - 底部视觉隔离的柔和淡玫红轻玻璃卡：`注销账号 >`（进入第 `33` 屏）。
class AccountSecurityPage extends ConsumerWidget {
  const AccountSecurityPage({super.key});

  Future<void> _confirmLogoutOtherDevices(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: '退出其他设备',
      message: '将立即下线除当前设备外的全部已登录会话，其他设备需重新登录。',
      confirmLabel: '确认退出',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(authSessionProvider.notifier).logoutOtherDevices();
    if (!context.mounted) return;
    showGlassToast(
      context,
      message: '已下线其他全部登录设备',
      icon: FLucideIcons.shieldCheck,
    );
  }

  Future<void> _openChangePasswordSheet(BuildContext context) {
    return showFrostedBottomSheet<void>(
      context: context,
      builder: (_) => _ChangePasswordSheetBody(hostContext: context),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.lqTokens;
    final session = ref.watch(authSessionProvider);

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const GlassPageHeader(title: '账号与安全'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
                  children: [
                    // 1. 绑定邮箱 / 修改密码 / 退出其他设备
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      child: Column(
                        children: [
                          GlassTileRow(
                            title: '绑定邮箱',
                            trailingText: session.maskedEmail,
                            trailing: const SizedBox.shrink(),
                            showDivider: true,
                          ),
                          GlassTileRow(
                            title: '修改密码',
                            showDivider: true,
                            onTap: () => _openChangePasswordSheet(context),
                          ),
                          GlassTileRow(
                            title: '退出其他设备',
                            onTap: () =>
                                _confirmLogoutOtherDevices(context, ref),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 2. 底部视觉隔离的柔和淡玫红「注销账号 >」入口
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () async {
                          final deleted = await Navigator.of(context)
                              .push<bool>(
                                MaterialPageRoute<bool>(
                                  builder: (_) => const AccountDeletePage(),
                                ),
                              );
                          if (deleted == true && context.mounted) {
                            Navigator.of(context).pop(true);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 16,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: tokens.isDark
                                  ? const [Color(0x2EFB7185), Color(0x1EE11D48)]
                                  : const [
                                      Color(0xC7FFFFFF),
                                      Color(0x94FFF1F2),
                                    ],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: tokens.deleteSoftBorder,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '注销账号',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.deleteSoftText,
                                  ),
                                ),
                              ),
                              Icon(
                                FLucideIcons.chevronRight,
                                size: 17,
                                color: tokens.deleteSoftText.withValues(
                                  alpha: 0.72,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 单层真毛玻璃「修改密码」底部抽屉（内置 `原密码验证 | 邮箱验证码` 原地切换，遵守 Anti-Stacking 规范）。
class _ChangePasswordSheetBody extends ConsumerStatefulWidget {
  const _ChangePasswordSheetBody({required this.hostContext});

  final BuildContext hostContext;

  @override
  ConsumerState<_ChangePasswordSheetBody> createState() =>
      _ChangePasswordSheetBodyState();
}

class _ChangePasswordSheetBodyState
    extends ConsumerState<_ChangePasswordSheetBody> {
  _ChangePwdMode _mode = _ChangePwdMode.byCurrentPassword;
  final _currentPwdCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _newPwdCtrl = TextEditingController();
  final _confirmPwdCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String? _errorText;
  bool _sendingCode = false;
  int _cooldownSec = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _currentPwdCtrl.dispose();
    _codeCtrl.dispose();
    _newPwdCtrl.dispose();
    _confirmPwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_cooldownSec > 0 || _sendingCode) return;
    final email = ref.read(authSessionProvider).email ?? '';
    setState(() {
      _sendingCode = true;
      _errorText = null;
    });
    try {
      final code = await ref
          .read(authSessionProvider.notifier)
          .sendEmailCode(email);
      if (!mounted) return;
      _cooldownTimer?.cancel();
      setState(() => _cooldownSec = 60);
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_cooldownSec <= 1) {
          timer.cancel();
          setState(() => _cooldownSec = 0);
        } else {
          setState(() => _cooldownSec -= 1);
        }
      });
      showGlassToast(
        context,
        message: '验证码已发送（本地预览：$code）',
        icon: FLucideIcons.mailCheck,
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await ref
          .read(authSessionProvider.notifier)
          .changePassword(
            byEmailCode: _mode == _ChangePwdMode.byEmailCode,
            currentPassword: _currentPwdCtrl.text,
            emailCode: _codeCtrl.text,
            newPassword: _newPwdCtrl.text,
            confirmPassword: _confirmPwdCtrl.text,
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      if (widget.hostContext.mounted) {
        showGlassToast(
          widget.hostContext,
          message: '密码已更新，其他设备已自动下线',
          icon: FLucideIcons.shieldCheck,
        );
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final session = ref.watch(authSessionProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        2,
        18,
        16 + MediaQuery.paddingOf(context).bottom + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '修改密码',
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
                    onTap: () => Navigator.of(context).pop(),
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
            const SizedBox(height: 14),

            FrostedSegmentedTabs<_ChangePwdMode>(
              items: _ChangePwdMode.values,
              selected: _mode,
              labelBuilder: (m) =>
                  m == _ChangePwdMode.byCurrentPassword ? '原密码验证' : '邮箱验证码',
              onSelected: (m) => setState(() {
                _mode = m;
                _errorText = null;
              }),
            ),
            const SizedBox(height: 14),

            if (_mode == _ChangePwdMode.byCurrentPassword)
              _SheetInputRow(
                label: '当前密码',
                controller: _currentPwdCtrl,
                hintText: '输入当前密码',
                inputFormatters: InputLimits.passwordFormatters(),
                obscureText: _obscureCurrent,
                onChanged: (_) => setState(() => _errorText = null),
                trailing: GestureDetector(
                  onTap: () =>
                      setState(() => _obscureCurrent = !_obscureCurrent),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(
                      _obscureCurrent ? FLucideIcons.eye : FLucideIcons.eyeOff,
                      size: 17,
                      color: tokens.textTertiary,
                    ),
                  ),
                ),
              )
            else
              _SheetInputRow(
                label: '邮箱验证码（${session.maskedEmail}）',
                controller: _codeCtrl,
                hintText: '输入 6 位验证码',
                keyboardType: TextInputType.number,
                inputFormatters: InputLimits.emailCodeFormatters(),
                onChanged: (_) => setState(() => _errorText = null),
                trailing: GestureDetector(
                  onTap: _cooldownSec > 0 ? null : _sendCode,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _cooldownSec > 0
                          ? tokens.divider.withValues(alpha: 0.45)
                          : tokens.accentSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: TabularText(
                      _cooldownSec > 0 ? '${_cooldownSec}s 后重发' : '获取验证码',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _cooldownSec > 0
                            ? tokens.textTertiary
                            : tokens.accent,
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),

            _SheetInputRow(
              label: '新密码',
              controller: _newPwdCtrl,
              hintText: '8~32 位，字母与数字（不含空格）',
              inputFormatters: InputLimits.passwordFormatters(),
              obscureText: _obscureNew,
              onChanged: (_) => setState(() => _errorText = null),
              trailing: GestureDetector(
                onTap: () => setState(() => _obscureNew = !_obscureNew),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    _obscureNew ? FLucideIcons.eye : FLucideIcons.eyeOff,
                    size: 17,
                    color: tokens.textTertiary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            _SheetInputRow(
              label: '确认新密码',
              controller: _confirmPwdCtrl,
              hintText: '再次输入新密码',
              inputFormatters: InputLimits.passwordFormatters(),
              obscureText: _obscureConfirm,
              onChanged: (_) => setState(() => _errorText = null),
              trailing: GestureDetector(
                onTap: () => setState(() => _obscureConfirm = !_obscureConfirm),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    _obscureConfirm ? FLucideIcons.eye : FLucideIcons.eyeOff,
                    size: 17,
                    color: tokens.textTertiary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),

            if (_errorText != null) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _errorText!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: tokens.dangerColor,
                  ),
                ),
              ),
            ],

            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _submitting ? null : _submit,
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: tokens.orbGradientColors,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.accent.withValues(alpha: 0.28),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '保存新密码',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.orbIconColor,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetInputRow extends StatelessWidget {
  const _SheetInputRow({
    required this.label,
    required this.controller,
    required this.hintText,
    this.keyboardType,
    this.inputFormatters,
    this.obscureText = false,
    this.trailing,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 5),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
        ),
        Container(
          height: 46,
          padding: EdgeInsets.only(left: 14, right: trailing != null ? 8 : 14),
          decoration: BoxDecoration(
            color: tokens.isDark
                ? const Color(0x66161C26)
                : const Color(0xB8FFFFFF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: tokens.isDark
                  ? const Color(0x22FFFFFF)
                  : const Color(0xE8FFFFFF),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  inputFormatters: inputFormatters,
                  obscureText: obscureText,
                  onChanged: onChanged,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: tokens.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: tokens.textTertiary,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 6), trailing!],
            ],
          ),
        ),
      ],
    );
  }
}
