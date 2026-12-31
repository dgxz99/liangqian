import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liangqian/app.dart';
import 'package:liangqian/data/database/app_database.dart';
import 'package:liangqian/providers/app_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('两钱应用离线初始化后正常渲染默认账本首页', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final db = AppDatabase.inMemory();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sp),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);

    final bookId = await container
        .read(bootstrapServiceProvider)
        .ensureInitialized();
    await container.read(activeBookIdProvider.notifier).selectBook(bookId);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const LiangqianApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('日常账本'), findsOneWidget);
    expect(find.text('明细'), findsOneWidget);
    expect(find.text('统计'), findsOneWidget);
  });
}
