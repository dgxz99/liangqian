import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:liangqian/app.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/pages/books/books_page.dart';
import 'package:liangqian/pages/config/category_manage_page.dart';
import 'package:liangqian/pages/config/payment_method_manage_page.dart';
import 'package:liangqian/pages/profile/profile_page.dart';
import 'package:liangqian/providers/app_providers.dart';
import 'package:liangqian/theme/app_theme.dart';
import 'package:liangqian/widgets/frosted_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _createTestContainer() async {
  SharedPreferences.setMockInitialValues({});
  final sp = await SharedPreferences.getInstance();
  final db = AppDatabase.inMemory();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(sp),
      databaseProvider.overrideWithValue(db),
    ],
  );
  final bookId = await container
      .read(bootstrapServiceProvider)
      .ensureInitialized();
  await container.read(activeBookIdProvider.notifier).selectBook(bookId);
  return container;
}

Widget _wrapForuiTestApp(ProviderContainer container, Widget home) {
  return UncontrolledProviderScope(
    container: container,
    child: Consumer(
      builder: (context, ref, _) {
        final themePref = ref.watch(themeModeProvider);
        final accentKey = ref.watch(accentThemeProvider);
        return MaterialApp(
          themeMode: AppThemeBuilder.toThemeMode(themePref),
          theme: AppThemeBuilder.build(
            brightness: Brightness.light,
            accentKey: accentKey,
          ),
          darkTheme: AppThemeBuilder.build(
            brightness: Brightness.dark,
            accentKey: accentKey,
          ),
          builder: (ctx, child) {
            final fTheme = AppThemeBuilder.buildForui(
              brightness: Theme.of(ctx).brightness,
              accentKey: accentKey,
            );
            return FTheme(
              data: fTheme,
              child: FToaster(child: child!),
            );
          },
          home: home,
        );
      },
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('主导航壳遵守 BackdropFilter 护栏、内嵌月份汇总卡、右上角对齐且 360dp 无溢出', (
    tester,
  ) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LiangqianApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 验证性能护栏：列表/内容卡片 FrostedSurfaceCard 内绝不包含 BackdropFilter
    expect(
      find.descendant(
        of: find.byType(FrostedSurfaceCard),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
    // 底部悬浮毛玻璃胶囊 FrostedChromeContainer 包含唯一常驻 BackdropFilter
    expect(
      find.descendant(
        of: find.byType(FrostedChromeContainer),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );

    // 验证搜索与个人头像稳稳贴齐右上角
    final searchBox = tester.getTopRight(find.byIcon(FLucideIcons.search));
    final avatarBox = tester.getTopRight(find.text('两'));
    expect(searchBox.dx, greaterThan(220));
    expect(avatarBox.dx, greaterThan(300));

    // 内嵌于汇总卡的年月标题点击弹出双列滚轮选择器并确认
    final currentMonthText = container.read(selectedMonthProvider);
    final parsed = currentMonthText.split('-');
    final initialLabel = '${parsed[0]}年${int.parse(parsed[1])}月';
    await tester.tap(find.text(initialLabel));
    await tester.pumpAndSettle();
    expect(find.byType(FPicker), findsOneWidget);
    expect(find.text('回到本月'), findsOneWidget);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    // 验证无同步噪点文案，并可切换至统计标签
    expect(find.textContaining('同步失败'), findsNothing);
    expect(find.text('明细'), findsOneWidget);
    expect(find.text('统计'), findsOneWidget);

    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();
    expect(find.text('本地统计'), findsOneWidget);
  });

  testWidgets('「我的」页面极简无冗余说明，支持外观与主题抽屉切换及独立个人资料编辑页', (tester) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrapForuiTestApp(container, const ProfilePage()));
    await tester.pumpAndSettle();

    // 确认已去除冗长解释性文案，且右侧辅助文案（日常账本 / v1.0.0）紧贴右侧对齐而非居中漂浮
    expect(find.textContaining('本地记账模式'), findsNothing);
    final trailingBookRight = tester.getTopRight(find.text('日常账本')).dx;
    final trailingVersionRight = tester.getTopRight(find.text('v1.0.0')).dx;
    expect(trailingBookRight, greaterThan(330));
    expect(trailingVersionRight, greaterThan(330));

    // 点击「外观与主题」弹出极简真毛玻璃抽屉（无冗余预算条），切换深色模式与清爽蓝
    await tester.tap(find.text('外观与主题'));
    await tester.pumpAndSettle();
    expect(find.text('外观模式'), findsOneWidget);
    expect(find.text('主题强调色'), findsOneWidget);
    expect(find.text('预算预览'), findsNothing);

    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), AppThemePreference.dark);

    await tester.tap(find.text('清爽蓝'));
    await tester.pumpAndSettle();
    expect(container.read(accentThemeProvider), AccentThemeKey.blue);

    // 关闭外观抽屉
    await tester.tap(find.byIcon(FLucideIcons.x));
    await tester.pumpAndSettle();

    // 点击顶部资料卡进入独立个人资料编辑页并修改昵称
    await tester.tap(find.text('两钱用户'));
    await tester.pumpAndSettle();
    expect(find.text('个人资料'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, '阿林');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('阿林'), findsOneWidget);
    expect(container.read(userProfileProvider).nickname, '阿林');
  });

  testWidgets('预算设置抽屉保存后一体化汇总卡实时刷新生效预算', (tester) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LiangqianApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 点击汇总卡右上角预算徽章打开设置抽屉并保存 ¥3,500.00 默认预算
    await tester.tap(find.text('月度预算'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '3500');
    await tester.tap(find.text('保存预算'));
    await tester.pumpAndSettle();

    expect(find.textContaining('默认月预算 ¥3,500.00'), findsOneWidget);
    expect(find.text('预算已用 0%'), findsOneWidget);
  });

  testWidgets('账本、分类与支付方式页支持新建账本、停用分类及设为默认支付方式', (tester) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. 账本管理页通过 v6 单抽屉验证原地切页选封面（严禁叠开第 2 层抽屉）并新建共享空白账本
    await tester.pumpWidget(_wrapForuiTestApp(container, const BooksPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('新建账本'));
    await tester.pumpAndSettle();
    expect(find.text('个人账本'), findsOneWidget);
    expect(find.text('共享账本'), findsOneWidget);
    expect(find.byType(FrostedChromeContainer), findsOneWidget);

    // 点击 48×48 封面预览：在同一个底部抽屉内原地切至「选择封面」子视图，且 FrostedChromeContainer 仍只有 1 层
    await tester.tap(find.bySemanticsLabel('编辑账本封面'));
    await tester.pumpAndSettle();
    expect(find.text('选择封面'), findsOneWidget);
    expect(find.text('相册选择'), findsOneWidget);
    expect(find.text('拍照'), findsOneWidget);
    expect(find.byType(FrostedChromeContainer), findsOneWidget);

    // 点击「返回」平滑切回主表单
    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(find.text('新建账本'), findsWidgets);

    await tester.enterText(find.byType(EditableText).first, '周末账本');
    await tester.tap(find.text('共享账本'));
    await tester.tap(find.text('空白账本'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('创建账本'));
    await tester.pumpAndSettle();

    expect(find.text('周末账本'), findsOneWidget);
    expect(find.text('共享'), findsOneWidget);
    expect(container.read(activeBookProvider)?.name, '周末账本');

    // 2. 分类管理页测试默认账本分类停用与重新启用
    final books = await container.read(bookRepositoryProvider).getActiveBooks();
    final dailyBook = books.firstWhere((b) => b.name == '日常账本');

    await tester.pumpWidget(
      _wrapForuiTestApp(container, CategoryManagePage(bookId: dailyBook.id)),
    );
    await tester.pumpAndSettle();

    expect(find.text('餐饮'), findsOneWidget);
    await tester.tap(find.byTooltip('停用').first);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('重新启用'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('重新启用'), findsOneWidget);

    await tester.tap(find.text('重新启用'));
    await tester.pumpAndSettle();
    expect(find.text('重新启用'), findsNothing);

    // 3. 支付方式管理页测试新增并设为默认支付方式
    await tester.pumpWidget(
      _wrapForuiTestApp(
        container,
        PaymentMethodManagePage(bookId: dailyBook.id),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('新增支付方式'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '招商信用卡');
    await tester.tap(find.byType(FSwitch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();

    expect(find.text('招商信用卡'), findsOneWidget);
    final savedDefaultId = container.read(
      defaultPaymentMethodIdProvider(dailyBook.id),
    );
    expect(savedDefaultId, isNotNull);
  });
}
