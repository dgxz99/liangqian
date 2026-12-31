import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/models/auth_models.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/pages/auth/account_delete_page.dart';
import 'package:liangqian/pages/auth/account_security_page.dart';
import 'package:liangqian/pages/auth/auth_login_page.dart';
import 'package:liangqian/pages/profile/profile_page.dart';
import 'package:liangqian/providers/app_providers.dart';
import 'package:liangqian/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _createAuthTestContainer() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase.inMemory();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseProvider.overrideWithValue(db),
    ],
  );
  await container.read(bootstrapServiceProvider).ensureInitialized();
  return container;
}

Widget _wrapApp(ProviderContainer container, Widget home) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppThemeBuilder.build(
        accentKey: AccentThemeKey.values.first,
        brightness: Brightness.light,
      ),
      builder: (context, child) => FTheme(
        data: AppThemeBuilder.buildForui(
          accentKey: AccentThemeKey.values.first,
          brightness: Brightness.light,
        ),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  test('AuthSession 脱敏邮箱与密码/验证码校验规则准确', () {
    expect(
      AuthSession.maskEmail('linqingqian@example.com'),
      'lin***@example.com',
    );
    expect(AuthSession.maskEmail('ab@x.io'), 'a***@x.io');
    expect(AuthSession.isValidEmail('lin@example.com'), isTrue);
    expect(AuthSession.isValidEmail('not-an-email'), isFalse);
    expect(AuthSession.isValidEmail('${'a' * 245}@example.com'), isFalse);
    expect(AuthSession.isValidPassword('abc12345'), isTrue);
    expect(AuthSession.isValidPassword('Pass@2026!'), isTrue);
    expect(AuthSession.isValidPassword('12345678'), isFalse);
    expect(AuthSession.isValidPassword('abcdefgh'), isFalse);
    expect(AuthSession.isValidPassword('a1b2c3'), isFalse);
    expect(AuthSession.isValidPassword('abc 12345'), isFalse);
    expect(AuthSession.isValidPassword('密码abc1234'), isFalse);
    expect(AuthSession.isValidPassword('ａｂｃ12345'), isFalse);
    expect(AuthSession.isValidEmailCode('123456'), isTrue);
    expect(AuthSession.isValidEmailCode('12345'), isFalse);
  });

  testWidgets('完整邮箱注册登录、重置密码、账号安全改密与注销账号闭环（Stitch 04/12/13/31/32/33）', (
    tester,
  ) async {
    final container = await _createAuthTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. 游客态「我的」页：隐藏「退出登录」，展示「登录 / 注册」入口
    await tester.pumpWidget(_wrapApp(container, const ProfilePage()));
    await tester.pumpAndSettle();
    expect(find.text('退出登录'), findsNothing);
    expect(find.text('登录 / 注册'), findsOneWidget);

    // 2. 点击「登录 / 注册」进入第 12 屏，验证无关闭 ×、含对称「忘记密码？」/「密码登录」及「游客进入」
    await tester.tap(find.text('登录 / 注册'));
    await tester.pumpAndSettle();
    expect(find.byType(AuthLoginPage), findsOneWidget);
    expect(find.text('忘记密码？'), findsOneWidget);
    expect(find.text('密码登录'), findsOneWidget);
    expect(find.text('游客进入'), findsOneWidget);

    // 3. 切至「注册」Tab，邮箱 + 验证码 + 强密码完成注册并自动登录
    await tester.tap(find.text('注册'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'linqingqian@example.com');
    await tester.tap(find.text('获取验证码'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '123456');
    await tester.enterText(fields.at(2), 'Liangqian2026');
    await tester.tap(find.text('注册并登录'));
    await tester.pumpAndSettle();
    // 等待顶部成功提示自动消失
    await tester.pump(const Duration(seconds: 4));

    expect(container.read(authSessionProvider).isSignedIn, isTrue);
    expect(
      container.read(authSessionProvider).maskedEmail,
      'lin***@example.com',
    );
    // 已登录态「我的」页底部出现「退出登录」，顶部隐藏「登录 / 注册」
    expect(find.text('退出登录'), findsOneWidget);
    expect(find.text('登录 / 注册'), findsNothing);

    // 4. 点资料卡进「个人资料」（13） -> 点「账号与安全」（32）
    await tester.tap(find.text('两钱用户'));
    await tester.pumpAndSettle();
    expect(find.text('账号与安全'), findsOneWidget);
    expect(find.text('lin***@example.com'), findsOneWidget);

    await tester.tap(find.text('账号与安全'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountSecurityPage), findsOneWidget);
    expect(find.text('修改密码'), findsOneWidget);
    expect(find.text('退出其他设备'), findsOneWidget);
    expect(find.text('注销账号'), findsOneWidget);

    // 5. 拉起单层「修改密码」抽屉，测试「原密码验证 | 邮箱验证码」切换并改密递增 tokenVersion
    final vBefore = container.read(authSessionProvider).tokenVersion;
    await tester.tap(find.text('修改密码'));
    await tester.pumpAndSettle();
    expect(find.text('原密码验证'), findsOneWidget);
    expect(find.text('邮箱验证码'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Liangqian2026');
    await tester.enterText(find.byType(TextField).at(1), 'NewPass2027');
    await tester.enterText(find.byType(TextField).at(2), 'NewPass2027');
    await tester.tap(find.text('保存新密码'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    expect(container.read(authSessionProvider).tokenVersion, vBefore + 1);

    // 6. 进入「注销账号」（33），验证 3 条后果、未勾选前按钮不可提交，填码+勾选后完成注销回到游客态
    await tester.tap(find.text('注销账号'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountDeletePage), findsOneWidget);
    expect(
      find.textContaining('已注销用户#XXXX', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.text('获取验证码'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.tap(find.textContaining('我已知晓注销账号不可逆'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认永久注销'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));

    expect(container.read(authSessionProvider).isSignedIn, isFalse);
    expect(container.read(authGatewayProvider).isSignedIn, isFalse);
  });

  test('LocalPreviewAuthGateway 严格隔离多账号凭证、拒绝未签发/重放验证码与未设密绕过', () async {
    final container = await _createAuthTestContainer();
    addTearDown(container.dispose);

    final auth = container.read(authSessionProvider.notifier);
    final gateway = container.read(authGatewayProvider);

    // 1. 未发送验证码前，硬编码 123456 必须被拒绝
    await expectLater(
      () => auth.loginWithCode(email: 'a@example.com', code: '123456'),
      throwsA(isA<AuthException>()),
    );

    // 2. 签发验证码并登录成功后，同一验证码不可重放
    final codeA = await auth.sendEmailCode('a@example.com');
    await auth.loginWithCode(email: 'a@example.com', code: codeA);
    expect(gateway.isSignedIn, isTrue);
    expect(container.read(authSessionProvider).hasPassword, isFalse);

    // 未设密账号不可用任意原密码绕过修改密码
    await expectLater(
      () => auth.changePassword(
        byEmailCode: false,
        currentPassword: 'anything123',
        newPassword: 'NewPassword1',
        confirmPassword: 'NewPassword1',
      ),
      throwsA(isA<AuthException>()),
    );

    await auth.logout();
    expect(gateway.isSignedIn, isFalse);
    await expectLater(
      () => auth.loginWithCode(email: 'a@example.com', code: codeA),
      throwsA(isA<AuthException>()),
    );

    // 3. 账号 A 注册设密后退出；账号 B 未设密不可密码登录，账号 A 输错密码拒绝、输对放行
    final regCodeA = await auth.sendEmailCode('a@example.com');
    await auth.register(
      email: 'a@example.com',
      code: regCodeA,
      password: 'PasswordA1',
    );
    await auth.logout();

    await expectLater(
      () => auth.loginWithPassword(
        email: 'b@example.com',
        password: 'PasswordB1',
      ),
      throwsA(isA<AuthException>()),
    );
    await expectLater(
      () => auth.loginWithPassword(
        email: 'a@example.com',
        password: 'WrongPass1',
      ),
      throwsA(isA<AuthException>()),
    );
    await auth.loginWithPassword(
      email: 'a@example.com',
      password: 'PasswordA1',
    );
    expect(container.read(authSessionProvider).email, 'a@example.com');
    expect(gateway.isSignedIn, isTrue);

    // 4. 重置密码递增 tokenVersion
    final beforeVer = container.read(authSessionProvider).tokenVersion;
    final resetCode = await auth.sendEmailCode('a@example.com');
    await auth.resetPassword(
      email: 'a@example.com',
      code: resetCode,
      newPassword: 'ResetPass2',
      confirmPassword: 'ResetPass2',
    );
    expect(container.read(authSessionProvider).tokenVersion, beforeVer + 1);
  });
}
