import 'package:flutter/material.dart';

import '../models/theme_settings.dart';
import '../services/service_locator.dart';

/// 根据主题设置计算「表面色」：无图片时直接用背景色；有图片时用带透明度的背景色叠在图片上，
/// 保证标题与分组栏文字始终清晰。
Color surfaceColorOf(ThemeSettings settings) {
  final base = Color(settings.backgroundColor);
  if (!settings.hasImage) return base;
  return base.withValues(alpha: 0.82);
}

/// 卡片/输入框等「表面」的透明度：有背景图时半透明让图片透出，否则完全不透明。
Color cardSurfaceOf(ThemeSettings settings, Color baseSurface) {
  if (!settings.hasImage) return baseSurface;
  return baseSurface.withValues(alpha: 0.72);
}

/// 页面背景：纯色 + 用 RawImage 同步绘制的常驻解码图片。
///
/// 作为 StatefulWidget 自己监听 ThemeService：
/// 即使页面被 Navigator 复用未重建，图片解码完成/换图时也能触发自身刷新。
class PageBackdrop extends StatefulWidget {
  final Widget? child;

  const PageBackdrop({super.key, this.child});

  @override
  State<PageBackdrop> createState() => _PageBackdropState();
}

class _PageBackdropState extends State<PageBackdrop> {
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
    final image = themeService.decodedBackground;
    final background = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Color(settings.backgroundColor)),
        if (image != null)
          Opacity(
            opacity: settings.imageOpacity,
            child: RawImage(
              image: image,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
            ),
          ),
      ],
    );
    if (widget.child == null) return background;
    return Stack(
      fit: StackFit.expand,
      children: [background, widget.child!],
    );
  }
}

/// 全局兜底背景：只画纯色，保证页面转场动画期间不会露出系统默认底色。
/// 图片由各页面的 PageBackdrop 负责绘制。
class AppBackdrop extends StatelessWidget {
  final ThemeSettings settings;
  final Widget child;

  const AppBackdrop({
    super.key,
    required this.settings,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Color(settings.backgroundColor),
      child: child,
    );
  }
}
