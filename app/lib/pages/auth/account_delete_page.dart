import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/auth_models.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/frosted_widgets.dart';

/// 注销账号独立页（1:1 对齐 Stitch 第 `33` 屏 `AccountDelete.html`）：
/// - 顶部柔和珊瑚玫红警示徽章 + 3 条不可逆后果清单（含 `已注销用户#XXXX` 脱敏说明）；
/// - 绑定邮箱脱敏展示 + 6 位邮箱验证码 + 显式勾选 `我已知晓注销账号不可逆`；
/// - 勾选并填完验证码后方可触发底部全宽珊瑚玫红「确认永久注销」。
class AccountDeletePage extends ConsumerStatefulWidget {
  const AccountDeletePage({super.key});

  @override
  ConsumerState<AccountDeletePage> createState() => _AccountDeletePageState();
}

class _AccountDeletePageState extends ConsumerState<AccountDeletePage> {
  final _codeCtrl = TextEditingController();
  bool _acknowledged = false;
  bool _submitting = false;
  bool _sendingCode = false;
  String? _errorText;
  int _cooldownSec = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeCtrl.dispose();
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

  Future<void> _submitDelete() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    try {
      await ref
          .read(authSessionProvider.notifier)
          .deleteAccount(code: _codeCtrl.text);
      if (!mounted) return;
      showGlassToast(
        context,
        message: '账号已永久注销，当前已切换为游客模式',
        icon: FLucideIcons.userX,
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
    final session = ref.watch(authSessionProvider);
    final canSubmit =
        _acknowledged &&
        AuthSession.isValidEmailCode(_codeCtrl.text) &&
        !_submitting;

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const GlassPageHeader(title: '注销账号'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                  children: [
                    // 1. 顶部柔和珊瑚玫红警示徽章与主标题
                    Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: tokens.deleteSoftBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: tokens.deleteSoftBorder,
                              width: 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            FLucideIcons.triangleAlert,
                            size: 26,
                            color: tokens.dangerColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '永久注销两钱账号',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '注销前请确认以下不可逆影响',
                          style: TextStyle(
                            fontSize: 13,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // 2. 3 条不可逆后果警示卡
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: tokens.isDark
                              ? const [Color(0x28FB7185), Color(0x181E1418)]
                              : const [Color(0xD6FFFFFF), Color(0xB8FFF1F2)],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: tokens.deleteSoftBorder,
                          width: 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          _ConsequenceRow(
                            index: '1',
                            child: Text.rich(
                              TextSpan(
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.5,
                                  color: tokens.textPrimary,
                                ),
                                children: [
                                  const TextSpan(text: '云端账号与个人同步数据将被'),
                                  TextSpan(
                                    text: '永久清除且无法恢复',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: tokens.deleteSoftText,
                                    ),
                                  ),
                                  const TextSpan(text: '，所有已登录设备立即失效。'),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _ConsequenceRow(
                            index: '2',
                            child: Text.rich(
                              TextSpan(
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.5,
                                  color: tokens.textPrimary,
                                ),
                                children: [
                                  const TextSpan(
                                    text: '你在共享账本中的历史记账保留，展示名自动脱敏为 ',
                                  ),
                                  TextSpan(
                                    text: '已注销用户#XXXX',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: tokens.deleteSoftText,
                                    ),
                                  ),
                                  const TextSpan(text: '。'),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _ConsequenceRow(
                            index: '3',
                            child: Text(
                              '若名下仍有作为所有者的共享账本，需先转让所有者或解散后再执行注销。',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. 绑定邮箱验证卡
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '验证绑定邮箱',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textSecondary,
                                ),
                              ),
                              TabularText(
                                session.maskedEmail,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Container(
                            height: 48,
                            padding: const EdgeInsets.only(left: 14, right: 8),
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
                                Icon(
                                  FLucideIcons.shieldCheck,
                                  size: 17,
                                  color: tokens.textTertiary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _codeCtrl,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                      LengthLimitingTextInputFormatter(6),
                                    ],
                                    onChanged: (_) =>
                                        setState(() => _errorText = null),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 2,
                                      color: tokens.textPrimary,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '输入 6 位邮箱验证码',
                                      hintStyle: TextStyle(
                                        fontSize: 14,
                                        letterSpacing: 0,
                                        color: tokens.textTertiary,
                                      ),
                                      border: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: _cooldownSec > 0 ? null : _sendCode,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _cooldownSec > 0
                                          ? tokens.divider.withValues(
                                              alpha: 0.45,
                                            )
                                          : tokens.accentSoft,
                                      borderRadius: BorderRadius.circular(999),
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
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 4. 显式勾选确认
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _acknowledged = !_acknowledged),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: _acknowledged
                                    ? tokens.dangerColor
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: _acknowledged
                                      ? tokens.dangerColor
                                      : tokens.textTertiary.withValues(
                                          alpha: 0.65,
                                        ),
                                  width: 1.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: _acknowledged
                                  ? const Icon(
                                      FLucideIcons.check,
                                      size: 13,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '我已知晓注销账号不可逆，且所有云端数据将永久清除',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (_errorText != null) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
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
                    const SizedBox(height: 18),

                    // 5. 全宽珊瑚玫红「确认永久注销」按钮
                    Opacity(
                      opacity: canSubmit ? 1.0 : 0.45,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: canSubmit ? _submitDelete : null,
                          child: Container(
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: tokens.budgetOverrunGradientColors,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: canSubmit
                                  ? [
                                      BoxShadow(
                                        color: tokens.dangerColor.withValues(
                                          alpha: 0.28,
                                        ),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ]
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              '确认永久注销',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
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

class _ConsequenceRow extends StatelessWidget {
  const _ConsequenceRow({required this.index, required this.child});

  final String index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: tokens.deleteSoftBg,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: TabularText(
            index,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: tokens.deleteSoftText,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: child),
      ],
    );
  }
}
