import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'services/service_locator.dart';
import 'widgets/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await themeService.load();
  // 在首帧渲染前完成图片解码，保证主页第一帧就能画出背景图，
  // 不依赖页面切换才触发刷新。
  await themeService.prepareBackground();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  runApp(const MultiTimerApp());
}

class MultiTimerApp extends StatefulWidget {
  const MultiTimerApp({super.key});

  @override
  State<MultiTimerApp> createState() => _MultiTimerAppState();
}

class _MultiTimerAppState extends State<MultiTimerApp> {
  @override
  void initState() {
    super.initState();
    themeService.addListener(_onThemeChanged);
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    themeService.removeListener(_onThemeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = themeService.settings;
    final brightness = ThemeData.estimateBrightnessForColor(
      Color(settings.backgroundColor),
    );
    final surface = surfaceColorOf(settings);
    final scheme = ColorScheme.fromSeed(
      seedColor: Color(settings.backgroundColor),
      brightness: brightness,
    );

    return MaterialApp(
      title: '多段计时器',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: Colors.transparent,
        cardTheme: CardThemeData(
          color: cardSurfaceOf(settings, scheme.surfaceContainerLow),
          elevation: settings.hasImage ? 0 : 1,
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          // 无图片时用与卡片相同的表面色，避免框内偏灰；有图片时保持半透明
          fillColor: settings.hasImage
              ? cardSurfaceOf(settings, scheme.surfaceContainerHighest)
                  .withValues(alpha: 0.55)
              : scheme.surfaceContainerLow,
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: cardSurfaceOf(settings, scheme.surface),
          surfaceTintColor: Colors.transparent,
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: cardSurfaceOf(settings, scheme.surface),
          surfaceTintColor: Colors.transparent,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: surface,
          surfaceTintColor: Colors.transparent,
          foregroundColor: scheme.onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
      ),
      home: const HomeScreen(),
      builder: (context, child) {
        return AppBackdrop(
          settings: settings,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
