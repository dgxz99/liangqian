import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/app.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/data/repositories/budget_repository.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/providers/app_providers.dart';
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

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('完整记一笔算式求值 + 展开备注/选填商户 -> 明细首页汇总 -> 半屏详情 -> 左滑删除与撤销', (
    tester,
  ) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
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

    // 1. 点击底部中央 `+` 打开极速记一笔页
    await tester.tap(find.bySemanticsLabel('记一笔'));
    await tester.pumpAndSettle();
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);

    // 2. 输入算式 18.5 + 24 后按 `-`，验证立即实时折叠为 `¥42.5-`，再输 2.5 按 `=` 收口为 ¥40
    for (final key in ['1', '8', '.', '5', '+', '2', '4', '−']) {
      await tester.tap(find.text(key));
      await tester.pump();
    }
    expect(find.text('¥42.5-'), findsOneWidget);
    for (final key in ['2', '.', '5']) {
      await tester.tap(find.text(key));
      await tester.pump();
    }
    expect(find.text('¥42.5-2.5'), findsOneWidget);
    expect(find.text('='), findsOneWidget);
    await tester.tap(find.text('='));
    await tester.pumpAndSettle();
    expect(find.text('¥40'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);

    // 3. 点击「备注...」展开备注 + 选填商户轻玻璃浮条并填写
    await tester.tap(find.text('备注...'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), '生椰拿铁少冰');
    await tester.enterText(fields.at(1), '瑞幸咖啡');
    await tester.tap(find.text('收起'));
    await tester.pumpAndSettle();

    // 融合条回显 `瑞幸咖啡 · 生椰拿铁少冰`
    expect(find.text('瑞幸咖啡 · 生椰拿铁少冰'), findsOneWidget);

    // 4. 点击「完成」保存并返回明细首页
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    // 验证明细首页汇总卡与按日分组流水实时更新
    expect(find.text('¥40.00'), findsWidgets);
    expect(find.text('餐饮 · 瑞幸咖啡'), findsOneWidget);
    expect(find.text('生椰拿铁少冰'), findsOneWidget);

    // 5. 点击账单行弹出半屏真毛玻璃详情抽屉，核对 v9 个人分组卡字段后关闭
    await tester.tap(find.text('餐饮 · 瑞幸咖啡'));
    await tester.pumpAndSettle();
    expect(find.text('支出 · 日常账本'), findsOneWidget);
    expect(find.text('支付方式'), findsOneWidget);
    expect(find.text('记账时间'), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);

    // 从详情抽屉点击「编辑」验证回填
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('¥40'), findsOneWidget);
    expect(find.text('瑞幸咖啡 · 生椰拿铁少冰'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // 6. 左滑展开并停留露出右侧「删除」按钮（仅左滑不直接删除），点击「删除」后执行软删除并可点击顶部浮岛「撤销」恢复
    await tester.drag(find.text('餐饮 · 瑞幸咖啡'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    // 仅左滑不会直接删除，账单仍在且右侧删除按钮保持展开可见
    expect(find.text('餐饮 · 瑞幸咖啡'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('已删除账单'), findsNothing);

    // 点击露出的「删除」按钮才真正执行软删除
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('已删除账单'), findsOneWidget);
    expect(find.text('本月暂无账单'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('餐饮 · 瑞幸咖啡'), findsOneWidget);
  });

  testWidgets('一体化日期时间单抽屉原地切页（月历/年月/24h时刻）与预算超支 999%+ 封顶保护', (tester) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bookId = container.read(activeBookIdProvider)!;
    // 设置 1 元默认预算并写入 200 元支出（20000%），验证封顶展示 `已超支 999%+`
    await container
        .read(budgetRepositoryProvider)
        .upsertBudget(
          accountBookId: bookId,
          scopeKey: BudgetRepository.defaultScopeKey,
          amountCents: 100,
        );
    await container
        .read(billRepositoryProvider)
        .createBill(
          accountBookId: bookId,
          transactionType: TransactionType.expense,
          amountCents: 20000,
          occurredAtUtcMs: container
              .read(clockProvider)
              .nowUtc()
              .millisecondsSinceEpoch,
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LiangqianApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 验证首页预算超支 999%+ 封顶徽章
    expect(find.text('已超支 999%+'), findsOneWidget);

    // 2. 打开记一笔 -> 点击「今天」弹出唯一 1 层一体化日期时间抽屉
    await tester.tap(find.bySemanticsLabel('记一笔'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('今天'));
    await tester.pumpAndSettle();

    expect(find.text('选择时间'), findsOneWidget);
    expect(find.text('昨天'), findsOneWidget);
    expect(find.text('前天'), findsOneWidget);
    expect(find.text('时刻（24小时制）'), findsOneWidget);
    expect(find.byType(FrostedChromeContainer), findsOneWidget);

    // 3. 点击底部 24h 时刻胶囊原地切页至双列时/分滚轮（无嵌套抽屉）
    await tester.tap(
      find.byIcon(Icons.access_time).hitTestable().evaluate().isNotEmpty
          ? find.byIcon(Icons.access_time)
          : find.textContaining(':').first,
    );
    await tester.pumpAndSettle();
    expect(find.text('选择时刻'), findsOneWidget);
    expect(find.text('返回月历'), findsOneWidget);
    expect(find.byType(CupertinoPicker), findsNWidgets(2));
    expect(find.byType(FrostedChromeContainer), findsOneWidget);

    // 4. 点「返回月历」回月历，点「昨天」并「确定」
    await tester.tap(find.text('返回月历'));
    await tester.pumpAndSettle();
    expect(find.text('选择时间'), findsOneWidget);
    await tester.tap(find.text('昨天'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    // 键盘日期键不再是「今天」，而是简短月日
    expect(find.text('今天'), findsNothing);
  });

  testWidgets('编辑关联已归档分类与支付方式的历史账单时，保留原分类与原支付方式不静默篡改', (tester) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bookId = container.read(activeBookIdProvider)!;
    final cats = await container
        .read(categoryRepositoryProvider)
        .getCategories(accountBookId: bookId, type: TransactionType.expense);
    final pms = await container
        .read(paymentMethodRepositoryProvider)
        .getPaymentMethods(accountBookId: bookId);
    final targetCat = cats[1]; // 饮品
    final targetPm = pms.last; // 现金

    final created = await container
        .read(billRepositoryProvider)
        .createBill(
          accountBookId: bookId,
          transactionType: TransactionType.expense,
          amountCents: 3500,
          occurredAtUtcMs: container.read(clockProvider).nowUtcMs(),
          categoryId: targetCat.id,
          paymentMethodId: targetPm.id,
          remark: '历史旧账单',
        );

    // 模拟用户在前台删除该分类与支付方式（因有关联账单，后台走归档保护）
    await container
        .read(categoryRepositoryProvider)
        .deleteOrArchiveCategory(targetCat.id);
    await container
        .read(paymentMethodRepositoryProvider)
        .deleteOrArchivePaymentMethod(targetPm.id);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LiangqianApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 点开历史账单详情 -> 进入编辑 -> 直接点击「完成」保存
    await tester.tap(find.text(targetCat.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));

    final after = await container
        .read(billRepositoryProvider)
        .getBillDetail(created.id);
    expect(after?.item.bill.categoryId, targetCat.id);
    expect(after?.item.bill.paymentMethodId, targetPm.id);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
