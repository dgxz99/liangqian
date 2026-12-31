import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'providers/app_providers.dart';

/// 应用冷启动入口（Local-First：零网络阻塞，先初始化本地偏好与默认账本再渲染首页）。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. 配置移动端边到边安全区与 Android 高刷新率
  await configurePlatformDisplay();

  // 2. 读取设备本地偏好并构造全局 Riverpod 容器
  final sharedPreferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(sharedPreferences)],
  );

  // 3. 幂等初始化本地默认账本与分类/支付方式种子，确保首屏即用
  final activeBookId = await container
      .read(bootstrapServiceProvider)
      .ensureInitialized();
  await container.read(activeBookIdProvider.notifier).selectBook(activeBookId);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const LiangqianApp(),
    ),
  );
}
