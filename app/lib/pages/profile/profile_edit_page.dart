import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/input_limits.dart';
import '../../widgets/frosted_widgets.dart';
import '../auth/account_security_page.dart';
import '../auth/auth_login_page.dart';

/// 个人资料编辑页（1:1 对齐 Stitch 第 `13` 屏 `ProfileEdit.html`）：
/// - 顶栏左圆返回 `<` | 中 `个人资料` | 右海盐青瓷轻玻璃 `保存` 胶囊；
/// - 居中 `80×80` 头像预览（带右下相机微标）；
/// - 镜面玻璃分组表单卡（昵称 / 性别胶囊 / 个人简介 + 实时字数）；
/// - 底部独立镜面玻璃入口 `账号与安全（脱敏邮箱 >）`（已登录进第 `32` 屏，游客态进第 `12` 屏登录/注册）。
class ProfileEditPage extends ConsumerStatefulWidget {
  const ProfileEditPage({super.key});

  @override
  ConsumerState<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends ConsumerState<ProfileEditPage> {
  late final TextEditingController _nicknameCtrl;
  late final TextEditingController _bioCtrl;
  late UserGender _selectedGender;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(userProfileProvider);
    _nicknameCtrl = TextEditingController(text: initial.nickname);
    _bioCtrl = TextEditingController(text: initial.bio);
    _selectedGender = initial.gender;
  }

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final name = InputLimits.sanitizeSingleLine(
        _nicknameCtrl.text,
        maxLength: InputLimits.nicknameUiMax,
      );
      final bio = InputLimits.sanitizeMultiline(
        _bioCtrl.text,
        maxLength: InputLimits.bioUiMax,
      );
      await ref
          .read(userProfileProvider.notifier)
          .updateProfile(
            LocalUserProfile(
              nickname: name.isEmpty ? '两钱用户' : name,
              bio: bio,
              gender: _selectedGender,
            ),
          );
      if (!mounted) return;
      showGlassToast(context, message: '资料已保存', icon: FLucideIcons.check);
      Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    final session = ref.watch(authSessionProvider);
    final previewInitial = _nicknameCtrl.text.trim().isEmpty
        ? '两'
        : String.fromCharCode(_nicknameCtrl.text.trim().runes.first);

    return FrostedMeshBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              GlassPageHeader(
                title: '个人资料',
                trailing: GestureDetector(
                  onTap: _save,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accentSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tokens.accent.withValues(alpha: 0.30),
                        width: 0.9,
                      ),
                    ),
                    child: Text(
                      '保存',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.accent,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                  children: [
                    // 1. 顶部居中 80×80 头像预览 + 相机徽标
                    Center(
                      child: GestureDetector(
                        onTap: () => showGlassToast(
                          context,
                          message: '自定义头像上传将在云同步阶段开放',
                          icon: FLucideIcons.camera,
                        ),
                        child: SizedBox(
                          width: 84,
                          height: 84,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              FrostedSurfaceCard(
                                borderRadius: 999,
                                padding: const EdgeInsets.all(4),
                                child: Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        tokens.accentSoft,
                                        tokens.accent.withValues(alpha: 0.28),
                                      ],
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    previewInitial,
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      color: tokens.accent,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: tokens.orbGradientColors,
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.5,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    FLucideIcons.camera,
                                    size: 13.5,
                                    color: tokens.orbIconColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),

                    // 2. 镜面玻璃资料分组卡（昵称 / 性别 / 个人简介）
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '昵称',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: TextField(
                                    controller: _nicknameCtrl,
                                    maxLength: InputLimits.nicknameUiMax,
                                    inputFormatters:
                                        InputLimits.singleLineFormatters(
                                          InputLimits.nicknameUiMax,
                                        ),
                                    textAlign: TextAlign.right,
                                    onChanged: (_) => setState(() {}),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: tokens.textPrimary,
                                    ),
                                    decoration: InputDecoration(
                                      counterText: '',
                                      hintText: '输入昵称',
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
                              ],
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 0.6,
                            indent: 16,
                            endIndent: 16,
                            color: tokens.divider,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '性别',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: BoxDecoration(
                                    color: tokens.isDark
                                        ? const Color(0x40FFFFFF)
                                        : const Color(0x66FFFFFF),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: tokens.cardBorder,
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (final g in UserGender.values)
                                        GestureDetector(
                                          onTap: () => setState(
                                            () => _selectedGender = g,
                                          ),
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 160,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _selectedGender == g
                                                  ? (tokens.isDark
                                                        ? tokens.accentSoft
                                                        : Colors.white
                                                              .withValues(
                                                                alpha: 0.94,
                                                              ))
                                                  : Colors.transparent,
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              g.label,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: _selectedGender == g
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: _selectedGender == g
                                                    ? tokens.accent
                                                    : tokens.textSecondary,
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
                          Divider(
                            height: 1,
                            thickness: 0.6,
                            indent: 16,
                            endIndent: 16,
                            color: tokens.divider,
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '个人简介',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w500,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                    const Spacer(),
                                    TabularText(
                                      '${_bioCtrl.text.runes.length}/${InputLimits.bioUiMax}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: tokens.textTertiary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.isDark
                                        ? const Color(0x52161C26)
                                        : const Color(0x99FFFFFF),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: tokens.isDark
                                          ? const Color(0x1EFFFFFF)
                                          : const Color(0xE0FFFFFF),
                                      width: 0.9,
                                    ),
                                  ),
                                  child: TextField(
                                    controller: _bioCtrl,
                                    maxLength: InputLimits.bioUiMax,
                                    maxLines: 2,
                                    minLines: 1,
                                    onChanged: (_) => setState(() {}),
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      color: tokens.textPrimary,
                                    ),
                                    decoration: InputDecoration(
                                      counterText: '',
                                      hintText: '写一句记录生活的签名',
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
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. 账号与安全入口卡（已登录展示脱敏邮箱进 32 屏；游客态提示未登录进 12 屏）
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      child: GlassTileRow(
                        title: '账号与安全',
                        trailingText: session.isSignedIn
                            ? session.maskedEmail
                            : '未登录 · 去登录',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => session.isSignedIn
                                  ? const AccountSecurityPage()
                                  : const AuthLoginPage(),
                            ),
                          );
                        },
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
