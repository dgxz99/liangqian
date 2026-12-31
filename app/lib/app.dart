import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'pages/shell/main_shell_page.dart';
import 'providers/app_providers.dart';
import 'theme/app_theme.dart';

/// 两钱根应用组件：协同装配 `forui` 现代组件主题、海盐青瓷轻磨砂 Token 与中文本地化。
class LiangqianApp extends ConsumerWidget {
  const LiangqianApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themePref = ref.watch(themeModeProvider);
    final accentKey = ref.watch(accentThemeProvider);

    return MaterialApp(
      title: '两钱',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: const [
        FLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: AppThemeBuilder.toThemeMode(themePref),
      theme: AppThemeBuilder.build(
        brightness: Brightness.light,
        accentKey: accentKey,
      ),
      darkTheme: AppThemeBuilder.build(
        brightness: Brightness.dark,
        accentKey: accentKey,
      ),
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        final fTheme = AppThemeBuilder.buildForui(
          brightness: brightness,
          accentKey: accentKey,
        );
        return FTheme(
          data: fTheme,
          child: FToaster(child: child ?? const SizedBox.shrink()),
        );
      },
      home: const MainShellPage(),
    );
  }
}

/// 移动端系统栏（edge-to-edge）安全区适配初始化。
///
/// Android 高刷新率（90Hz/120Hz）已由原生 `MainActivity.kt` 直接按当前分辨率启用。
Future<void> configurePlatformDisplay() async {
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );
}
