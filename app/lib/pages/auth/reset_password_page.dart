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

/// 忘记密码 / 重置密码页（1:1 对齐 Stitch 第 `31` 屏 `ResetPassword.html`）：
/// - 绑定邮箱 + 6 位验证码 + 新密码（8~32 位含字母与数字）+ 确认新密码 + `重置并登录`；
/// - 提交成功后递增 `token_version` 使旧设备自动下线；底部提供「改用邮箱验证码直接登录」返回入口。
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  late final TextEditingController _emailCtrl;
  final _codeCtrl = TextEditingController();
  final _newPwdCtrl = TextEditingController();
  final _confirmPwdCtrl = TextEditingController();

  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  bool _sendingCode = false;
  String? _errorText;
  int _cooldownSec = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _newPwdCtrl.dispose();
    _confirmPwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_cooldownSec > 0 || _sendingCode) return;
    setState(() {
      _sendingCode = true;
      _errorText = null;
    });
    try {
      final code = await ref
          .read(authSessionProvider.notifier)
          .sendEmailCode(_emailCtrl.text);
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
          .resetPassword(
            email: _emailCtrl.text,
            code: _codeCtrl.text,
            newPassword: _newPwdCtrl.text,
            confirmPassword: _confirmPwdCtrl.text,
          );
      if (!mounted) return;
      showGlassToast(
        context,
        message: '密码已重置并登录，旧设备已自动下线',
        icon: FLucideIcons.shieldCheck,
      );
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final passwordsMatch =
        _newPwdCtrl.text.isNotEmpty &&
        AuthSession.isValidPassword(_newPwdCtrl.text) &&
        _newPwdCtrl.text == _confirmPwdCtrl.text;

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const GlassPageHeader(title: '重置密码'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '找回登录密码',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '通过绑定邮箱验证后设置新密码，旧设备将自动下线',
                            style: TextStyle(
                              fontSize: 13,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    FrostedSurfaceCard(
                      borderRadius: 24,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _ResetField(
                            label: '绑定邮箱',
                            controller: _emailCtrl,
                            hintText: '输入绑定邮箱',
                            icon: FLucideIcons.mail,
                            keyboardType: TextInputType.emailAddress,
                            inputFormatters: InputLimits.emailFormatters(),
                            onChanged: (_) => setState(() => _errorText = null),
                          ),
                          const SizedBox(height: 14),

                          _ResetField(
                            label: '验证码',
                            controller: _codeCtrl,
                            hintText: '输入 6 位验证码',
                            icon: FLucideIcons.shieldCheck,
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
                                  border: Border.all(
                                    color: _cooldownSec > 0
                                        ? tokens.cardBorder
                                        : tokens.accent.withValues(alpha: 0.28),
                                    width: 0.8,
                                  ),
                                ),
                                child: TabularText(
                                  _cooldownSec > 0
                                      ? '${_cooldownSec}s 后重发'
                                      : '获取验证码',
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
                          const SizedBox(height: 14),

                          _ResetField(
                            label: '新密码',
                            controller: _newPwdCtrl,
                            hintText: '8~32 位，字母与数字（不含空格）',
                            icon: FLucideIcons.lock,
                            inputFormatters: InputLimits.passwordFormatters(),
                            obscureText: _obscureNew,
                            onChanged: (_) => setState(() => _errorText = null),
                            trailing: GestureDetector(
                              onTap: () =>
                                  setState(() => _obscureNew = !_obscureNew),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(
                                  _obscureNew
                                      ? FLucideIcons.eye
                                      : FLucideIcons.eyeOff,
                                  size: 17,
                                  color: tokens.textTertiary,
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 5, 4, 14),
                            child: Text(
                              InputLimits.passwordRuleHint,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: tokens.textTertiary,
                              ),
                            ),
                          ),

                          _ResetField(
                            label: '确认新密码',
                            controller: _confirmPwdCtrl,
                            hintText: '再次输入新密码',
                            icon: FLucideIcons.lockKeyhole,
                            inputFormatters: InputLimits.passwordFormatters(),
                            obscureText: _obscureConfirm,
                            onChanged: (_) => setState(() => _errorText = null),
                            trailing: passwordsMatch
                                ? Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: tokens.accentSoft,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Icon(
                                      FLucideIcons.check,
                                      size: 13,
                                      color: tokens.accent,
                                    ),
                                  )
                                : GestureDetector(
                                    onTap: () => setState(
                                      () => _obscureConfirm = !_obscureConfirm,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: Icon(
                                        _obscureConfirm
                                            ? FLucideIcons.eye
                                            : FLucideIcons.eyeOff,
                                        size: 17,
                                        color: tokens.textTertiary,
                                      ),
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 16),

                          if (_errorText != null) ...[
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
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
                                      color: tokens.accent.withValues(
                                        alpha: 0.28,
                                      ),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '重置并登录',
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
                    const SizedBox(height: 22),

                    Center(
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).pop(false),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            '改用邮箱验证码直接登录',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: tokens.textSecondary,
                            ),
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

class _ResetField extends StatelessWidget {
  const _ResetField({
    required this.label,
    required this.controller,
    required this.hintText,
    required this.icon,
    this.keyboardType,
    this.inputFormatters,
    this.obscureText = false,
    this.trailing,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String hintText;
  final IconData icon;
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
          padding: const EdgeInsets.only(left: 4, bottom: 6),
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
          height: 48,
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
              Icon(icon, size: 17, color: tokens.textTertiary),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  inputFormatters: inputFormatters,
                  obscureText: obscureText,
                  onChanged: onChanged,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: tokens.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: TextStyle(
                      fontSize: 14.5,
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
