import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 应用入口：初始化 Flutter 绑定并挂载 Riverpod 全局容器。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: LiangqianBootstrapApp()));
}

/// 第 1 批工程基线占位启动壳（第 2 批将替换为完整轻磨砂主应用）。
class LiangqianBootstrapApp extends StatelessWidget {
  const LiangqianBootstrapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: '两钱',
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: Center(child: Text('两钱 · 初始化中'))),
    );
  }
}
