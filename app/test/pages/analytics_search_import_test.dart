import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:liangqian/app.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/models/enums.dart';
import 'package:liangqian/pages/import_bills/import_bills_page.dart';
import 'package:liangqian/providers/app_providers.dart';
import 'package:liangqian/theme/app_theme.dart';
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

  testWidgets('统计页周期切换、柱体点击、分类下钻删除后返回实时刷新 + 多条件搜索汇总', (tester) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bookId = container.read(activeBookIdProvider)!;
    final db = container.read(databaseProvider);
    final cats = await (db.select(
      db.categories,
    )..where((t) => t.accountBookId.equals(bookId))).get();
    final food = cats.firstWhere((c) => c.name == '餐饮');
    final transport = cats.firstWhere((c) => c.name == '交通');

    final pms = await (db.select(
      db.paymentMethods,
    )..where((t) => t.accountBookId.equals(bookId))).get();
    final wechat = pms.firstWhere((p) => p.name == '微信');
    final alipay = pms.firstWhere((p) => p.name == '支付宝');

    final now = container.read(clockProvider).nowUtc().toLocal();
    await container
        .read(billRepositoryProvider)
        .createBill(
          accountBookId: bookId,
          transactionType: TransactionType.expense,
          amountCents: 6000,
          occurredAtUtcMs: DateTime(
            now.year,
            now.month,
            5,
            12,
            0,
          ).toUtc().millisecondsSinceEpoch,
          categoryId: food.id,
          paymentMethodId: wechat.id,
          merchant: '瑞幸咖啡',
          remark: '团队咖啡',
        );
    await container
        .read(billRepositoryProvider)
        .createBill(
          accountBookId: bookId,
          transactionType: TransactionType.expense,
          amountCents: 4000,
          occurredAtUtcMs: DateTime(
            now.year,
            now.month,
            12,
            9,
            0,
          ).toUtc().millisecondsSinceEpoch,
          categoryId: transport.id,
          paymentMethodId: alipay.id,
          remark: '地铁月卡',
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LiangqianApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 切换到底栏「统计」Tab，验证 KPI、可交互环形图与排行榜
    await tester.tap(find.text('统计'));
    await tester.pumpAndSettle();
    expect(find.text('每日趋势'), findsOneWidget);
    expect(find.text('¥100.00'), findsWidgets);
    expect(find.text('2 笔'), findsOneWidget);
    expect(find.text('餐饮'), findsOneWidget);
    expect(find.text('交通'), findsOneWidget);

    // 验证分类环形图点击扇区交互：滚动露出环形图后点击 3 点钟方向（餐饮占 60%，覆盖 12 点→7 点）
    final donutCenterFinder = find.text('总支出').last;
    await tester.ensureVisible(donutCenterFinder);
    await tester.pumpAndSettle();
    final donutCenter = tester.getCenter(donutCenterFinder);
    await tester.tapAt(donutCenter + const Offset(76, 0));
    await tester.pumpAndSettle();
    // 选中后圆心从「总支出」切换为选中分类的金额与占比（KPI 卡仍保留 1 个「总支出」）
    expect(find.text('总支出'), findsOneWidget);
    expect(find.text('60.0%'), findsNWidgets(2));
    // 再点圆心恢复为「总支出」（KPI 卡 + 圆心 = 2 个）
    await tester.tapAt(donutCenter);
    await tester.pumpAndSettle();
    expect(find.text('总支出'), findsNWidgets(2));

    // 2. 切换至「按年」，验证月度趋势与 12 月标签
    await tester.tap(find.text('按年'));
    await tester.pumpAndSettle();
    expect(find.text('月度趋势'), findsOneWidget);
    expect(find.text('月均'), findsOneWidget);

    // 切回「按月」，点击「餐饮」分类下钻进入明细页
    await tester.tap(find.text('按月'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('餐饮').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('餐饮').last);
    await tester.pumpAndSettle();
    expect(find.text('餐饮 · 瑞幸咖啡'), findsOneWidget);

    // 在下钻页打开详情并删除该笔餐饮账单，返回统计页验证总额实时刷新为 ¥40.00
    await tester.tap(find.text('餐饮 · 瑞幸咖啡'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    // 确认弹窗中点击「删除」
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();

    // 返回统计页
    Navigator.of(tester.element(find.text('该分类下暂无记录'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('¥40.00'), findsWidgets);
    expect(find.text('1 笔'), findsOneWidget);

    // 3. 点击顶栏搜索按钮进入多条件本地搜索页（等待 220ms 防抖生效）
    await tester.tap(find.bySemanticsLabel('搜索'));
    await tester.pumpAndSettle();
    expect(find.text('命中 1 笔'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '地铁');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.text('命中 1 笔'), findsOneWidget);
    expect(find.text('支 ¥40.00'), findsOneWidget);

    // 叠加「微信」渠道筛选应过滤掉支付宝的地铁账单，变为命中 0 笔
    await tester.tap(find.text('微信'));
    await tester.pumpAndSettle();
    expect(find.text('命中 0 笔'), findsOneWidget);
  });

  testWidgets('导入与导出页：快捷切账本、两阶段映射预览导入、导出 Excel 与历史批次撤销', (tester) async {
    final container = await _createTestContainer();
    addTearDown(container.dispose);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const sampleCsv =
        '账单日期,记账分类,分类子类,收支类型,备注,金额\n'
        '2026-12-18 12:00:00,零食烟酒,超市,支出,薯片,15.00\n';

    String? exportedFileName;
    Uint8List? exportedBytes;

    final fTheme = AppThemeBuilder.buildForui(
      brightness: Brightness.light,
      accentKey: AccentThemeKey.teal,
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppThemeBuilder.build(
            brightness: Brightness.light,
            accentKey: AccentThemeKey.teal,
          ),
          builder: (_, child) => FTheme(data: fTheme, child: child!),
          home: ImportBillsPage(
            onPickImportFile: () async => (
              fileName: 'xiaomi_test.csv',
              bytes: Uint8List.fromList(utf8.encode(sampleCsv)),
            ),
            onSaveExportFile: ({required fileName, required bytes}) async {
              exportedFileName = fileName;
              exportedBytes = bytes;
              return '/mock/$fileName';
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 验证第 27 屏：对称 2 段「导入 | 导出」（无第 3 个历史 Tab）、右上角「导入记录」按钮、无 CSV 后缀来源卡
    expect(find.text('导入/导出'), findsOneWidget);
    expect(find.text('历史'), findsNothing);
    expect(find.bySemanticsLabel('导入记录'), findsOneWidget);
    expect(find.text('小米钱包'), findsOneWidget);
    expect(find.text('鲨鱼记账'), findsOneWidget);
    expect(find.text('Excel / CSV'), findsNWidgets(2));
    expect(find.text('目标账本'), findsOneWidget);

    // 1. 选择账单文件进入阶段一映射预览（含无支付列时的默认支付方式入口）
    await tester.tap(find.text('选择账单文件'));
    await tester.pumpAndSettle();
    expect(find.text('xiaomi_test.csv'), findsOneWidget);
    expect(find.text('1 笔'), findsOneWidget);
    expect(find.text('零食烟酒'), findsOneWidget);
    expect(find.text('新建「零食烟酒」'), findsOneWidget);
    expect(find.text('默认支付方式'), findsOneWidget);

    // 2. 点击确认导入 -> 自动跳转第 29 屏「导入记录」独立全屏页（按月分组）
    await tester.tap(find.text('确认导入'));
    await tester.pumpAndSettle();
    expect(find.text('导入记录'), findsOneWidget);
    expect(find.text('小米钱包 · 日常账本'), findsOneWidget);
    expect(find.text('共 1 次'), findsOneWidget);

    // 3. 返回第 28 屏「导出」Tab：测试自定义起止日期展开与 Excel 导出
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出'));
    await tester.pumpAndSettle();
    expect(find.text('所选范围内共 1 笔账单'), findsOneWidget);
    await tester.tap(find.text('自定义'));
    await tester.pumpAndSettle();
    expect(find.text('开始日期'), findsOneWidget);
    expect(find.text('结束日期'), findsOneWidget);
    await tester.tap(find.text('全部').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出账单'));
    await tester.pumpAndSettle();
    expect(exportedFileName, endsWith('.xlsx'));
    expect(exportedBytes, isNotNull);
    expect(exportedBytes!.length, greaterThan(100));

    // 4. 等待导出完成浮岛提示自动消失后，点右上角「导入记录」圆钮进入第 29 屏，点击「撤销」并二次确认
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('导入记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('确认撤销'), findsOneWidget);
    await tester.tap(find.text('确认撤销'));
    await tester.pumpAndSettle();

    expect(find.text('已撤销'), findsOneWidget);
  });
}
