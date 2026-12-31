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
import 'reset_password_page.dart';

enum _AuthTabMode { login, register }

/// 登录 / 注册页（1:1 对齐 Stitch 第 `12` 屏 `AuthLogin.html` 与 `DESIGN.md` v13 4.5 节）：
/// - 纯邮箱账号体系（无手机号输入）；不设左上角 `×` 关闭钮；
/// - 顶部品牌双钱 Logo 光环 + `两钱` + `两钱烟火，三餐四季` 自然居中；
/// - 主卡片两段切换 `登录 | 注册`；登录态支持 `验证码登录 / 密码登录` 与左置 `忘记密码？` 对称布局；
/// - 底部克制居中 `游客进入 >` 轻入口。
class AuthLoginPage extends ConsumerStatefulWidget {
  const AuthLoginPage({super.key});

  @override
  ConsumerState<AuthLoginPage> createState() => _AuthLoginPageState();
}

class _AuthLoginPageState extends ConsumerState<AuthLoginPage> {
  _AuthTabMode _tab = _AuthTabMode.login;
  bool _usePasswordLogin = false;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorText;

  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _sendingCode = false;
  int _cooldownSec = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    _passwordCtrl.dispose();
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
      _startCooldown();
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

  void _startCooldown() {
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
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      final notifier = ref.read(authSessionProvider.notifier);
      if (_tab == _AuthTabMode.register) {
        await notifier.register(
          email: _emailCtrl.text,
          code: _codeCtrl.text,
          password: _passwordCtrl.text,
        );
      } else if (_usePasswordLogin) {
        await notifier.loginWithPassword(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
      } else {
        await notifier.loginWithCode(
          email: _emailCtrl.text,
          code: _codeCtrl.text,
        );
      }
      if (!mounted) return;
      showGlassToast(
        context,
        message: _tab == _AuthTabMode.register ? '注册成功，已自动登录' : '登录成功',
        icon: FLucideIcons.check,
      );
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorText = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openResetPassword() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ResetPasswordPage(initialEmail: _emailCtrl.text.trim()),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. 品牌双钱 Logo 光环 + 标题与标语（无左上角 ×）
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: tokens.isDark
                              ? const [Color(0xB8212A36), Color(0x88151C26)]
                              : const [Color(0xEBFFFFFF), Color(0xADFFFFFF)],
                        ),
                        border: Border.all(
                          color: tokens.isDark
                              ? const Color(0x28FFFFFF)
                              : const Color(0xF5FFFFFF),
                          width: 1.1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0D9488)
                                .withValues(alpha: 0.22),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const BrandLogoView(size: 50, useMarkOnly: true),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '两钱',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: tokens.textPrimary,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '两钱烟火，三餐四季',
                      style: TextStyle(
                        fontSize: 13.5,
                        letterSpacing: 2.2,
                        color: tokens.textSecondary.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 30),

                    // 2. 通透镜面玻璃登录/注册主卡片
                    FrostedSurfaceCard(
                      borderRadius: 24,
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FrostedSegmentedTabs<_AuthTabMode>(
                            items: _AuthTabMode.values,
                            selected: _tab,
                            labelBuilder: (m) =>
                                m == _AuthTabMode.login ? '登录' : '注册',
                            onSelected: (m) => setState(() {
                              _tab = m;
                              _errorText = null;
                            }),
                          ),
                          const SizedBox(height: 18),

                          // 邮箱输入
                          _GlassAuthField(
                            label: '邮箱',
                            controller: _emailCtrl,
                            hintText: '输入邮箱地址',
                            icon: FLucideIcons.mail,
                            keyboardType: TextInputType.emailAddress,
                            inputFormatters: InputLimits.emailFormatters(),
                            onChanged: (_) => setState(() => _errorText = null),
                          ),
                          const SizedBox(height: 14),

                          // 验证码行（注册态或验证码登录态展示）
                          if (_tab == _AuthTabMode.register ||
                              !_usePasswordLogin) ...[
                            _GlassAuthField(
                              label: '验证码',
                              controller: _codeCtrl,
                              hintText: '输入 6 位验证码',
                              icon: FLucideIcons.shieldCheck,
                              keyboardType: TextInputType.number,
                              inputFormatters:
                                  InputLimits.emailCodeFormatters(),
                              onChanged: (_) =>
                                  setState(() => _errorText = null),
                              trailing: _SendCodePillButton(
                                cooldownSec: _cooldownSec,
                                onTap: _sendCode,
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // 密码行（注册态或密码登录态展示）
                          if (_tab == _AuthTabMode.register ||
                              _usePasswordLogin) ...[
                            _GlassAuthField(
                              label: _tab == _AuthTabMode.register
                                  ? '设置密码'
                                  : '密码',
                              controller: _passwordCtrl,
                              hintText: _tab == _AuthTabMode.register
                                  ? '8~32 位，字母与数字（不含空格）'
                                  : '输入登录密码',
                              icon: FLucideIcons.lock,
                              inputFormatters: InputLimits.passwordFormatters(),
                              obscureText: _obscurePassword,
                              onChanged: (_) =>
                                  setState(() => _errorText = null),
                              trailing: Semantics(
                                label: _obscurePassword ? '显示密码' : '隐藏密码',
                                button: true,
                                child: GestureDetector(
                                  onTap: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: Icon(
                                      _obscurePassword
                                          ? FLucideIcons.eye
                                          : FLucideIcons.eyeOff,
                                      size: 17,
                                      color: tokens.textTertiary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          // 登录态对称操作行：左「忘记密码？」| 右「密码登录 / 验证码登录」
                          if (_tab == _AuthTabMode.login) ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                GestureDetector(
                                  onTap: _openResetPassword,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      '忘记密码？',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _usePasswordLogin = !_usePasswordLogin;
                                    _errorText = null;
                                  }),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      _usePasswordLogin ? '验证码登录' : '密码登录',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                          ],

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

                          // 主液态玻璃按钮
                          _PrimaryAuthButton(
                            label: _tab == _AuthTabMode.register
                                ? '注册并登录'
                                : '登录',
                            loading: _submitting,
                            onTap: _submit,
                          ),
                        ],
                      ),
                    ),

                    // 3. 底部极简克制「游客进入 >」入口
                    const SizedBox(height: 24),
                    GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(false),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '游客进入',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: tokens.textSecondary.withValues(
                                  alpha: 0.82,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              FLucideIcons.chevronRight,
                              size: 16,
                              color: tokens.textSecondary.withValues(
                                alpha: 0.72,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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

/// 认证与安全页统一轻玻璃输入框（无冗余 Material 边框）。
class _GlassAuthField extends StatelessWidget {
  const _GlassAuthField({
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

class _SendCodePillButton extends StatelessWidget {
  const _SendCodePillButton({required this.cooldownSec, required this.onTap});

  final int cooldownSec;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final disabled = cooldownSec > 0;
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: disabled
              ? tokens.divider.withValues(alpha: 0.45)
              : tokens.accentSoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: disabled
                ? tokens.cardBorder
                : tokens.accent.withValues(alpha: 0.28),
            width: 0.8,
          ),
        ),
        child: TabularText(
          disabled ? '${cooldownSec}s 后重发' : '获取验证码',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: disabled ? tokens.textTertiary : tokens.accent,
          ),
        ),
      ),
    );
  }
}

class _PrimaryAuthButton extends StatelessWidget {
  const _PrimaryAuthButton({
    required this.label,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: loading ? null : onTap,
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
          child: loading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: tokens.orbIconColor,
                  ),
                )
              : Text(
                  label,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.orbIconColor,
                  ),
                ),
        ),
      ),
    );
  }
}
