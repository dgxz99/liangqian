import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/enums.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/frosted_widgets.dart';

/// 个人资料编辑页（对齐 `docs/DESIGN.md` 第 13 屏：头像预览、昵称、性别胶囊与个人简介）。
class ProfileEditPage extends ConsumerStatefulWidget {
  const ProfileEditPage({super.key});

  @override
  ConsumerState<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends ConsumerState<ProfileEditPage> {
  late final TextEditingController _nicknameCtrl;
  late final TextEditingController _bioCtrl;
  late UserGender _selectedGender;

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
    final name = _nicknameCtrl.text.trim();
    await ref
        .read(userProfileProvider.notifier)
        .updateProfile(
          LocalUserProfile(
            nickname: name.isEmpty ? '两钱用户' : name,
            bio: _bioCtrl.text.trim(),
            gender: _selectedGender,
          ),
        );
    if (!mounted) return;
    showGlassToast(context, message: '资料已保存');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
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
              const GlassPageHeader(title: '个人资料'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    // 顶部居中头像预览
                    Center(
                      child: FrostedSurfaceCard(
                        borderRadius: 999,
                        padding: const EdgeInsets.all(6),
                        child: Container(
                          width: 72,
                          height: 72,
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
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: tokens.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // 玻璃表单卡
                    FrostedSurfaceCard(
                      borderRadius: 22,
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FTextField(
                            control: .managed(
                              controller: _nicknameCtrl,
                              onChange: (_) => setState(() {}),
                            ),
                            label: const Text('昵称'),
                            maxLength: 32,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '性别',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          FrostedSegmentedTabs<UserGender>(
                            items: UserGender.values,
                            selected: _selectedGender,
                            labelBuilder: (g) => g.label,
                            onSelected: (g) =>
                                setState(() => _selectedGender = g),
                          ),
                          const SizedBox(height: 16),
                          FTextField(
                            control: .managed(controller: _bioCtrl),
                            label: const Text('个人简介'),
                            maxLength: 80,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    FButton(onPress: _save, child: const Text('保存')),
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
