import 'dart:io';

import 'package:flutter/material.dart';

import '../models/theme_settings.dart';
import '../services/service_locator.dart';
import '../services/theme_service.dart' show ImageImportMode;
import '../widgets/app_theme.dart';

/// 主题设置：背景色（取色 / 色码 / 预设）、背景图片、图片不透明度。
class ThemeSettingsScreen extends StatefulWidget {
  const ThemeSettingsScreen({super.key});

  @override
  State<ThemeSettingsScreen> createState() => _ThemeSettingsScreenState();
}

class _ThemeSettingsScreenState extends State<ThemeSettingsScreen> {
  final TextEditingController _hexController = TextEditingController();
  String? _hexError;
  bool _picking = false;
  // 本地透明度状态：拖动时立即更新滑块，不受全局重建节流影响
  late double _opacity = themeService.settings.imageOpacity;

  static const List<Color> _presets = <Color>[
    Color(0xFFEAF4F1),
    Color(0xFFFFFFFF),
    Color(0xFFF5F5F5),
    Color(0xFFE8F0FE),
    Color(0xFFFFF4E0),
    Color(0xFFFDECEC),
    Color(0xFFEDE7F6),
    Color(0xFFE0F7FA),
    Color(0xFF263238),
    Color(0xFF1B3A4B),
    Color(0xFF3E2723),
    Color(0xFF212121),
  ];

  @override
  void initState() {
    super.initState();
    _syncHex();
  }

  void _syncHex() {
    _hexError = null;
    _hexController.text =
        '#${themeService.settings.backgroundColor.toRadixString(16).padLeft(8, '0').toUpperCase().substring(2)}';
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  Future<void> _applyHex(String value) async {
    final parsed = parseHexColor(value);
    if (parsed == null) {
      setState(() => _hexError = '请输入 6 位十六进制颜色，如 #EAF4F1');
      return;
    }
    setState(() => _hexError = null);
    await themeService.setBackgroundColor(parsed);
  }

  static int? parseHexColor(String input) {
    var s = input.trim();
    if (s.startsWith('#')) s = s.substring(1);
    if (s.length == 6) {
      final value = int.tryParse(s, radix: 16);
      return value == null ? null : 0xFF000000 | value;
    }
    if (s.length == 8) {
      return int.tryParse(s, radix: 16);
    }
    return null;
  }

  Future<void> _openColorPicker() async {
    final picked = await showModalBottomSheet<Color>(
      context: context,
      isScrollControlled: true,
      builder: (context) => ColorPickerSheet(
        initial: Color(themeService.settings.backgroundColor),
      ),
    );
    if (picked == null) return;
    await themeService.setBackgroundColor(picked.toARGB32());
    if (mounted) _syncHex();
  }

  Future<void> _pickImage() async {
    // 先让用户选择导入方式
    final mode = await showModalBottomSheet<ImageImportMode>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Text(
                '选择图片导入方式',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_size_select_actual_outlined),
              title: const Text('按原图导入'),
              subtitle: const Text('保留原始分辨率和画质，占用空间较大'),
              onTap: () => Navigator.of(context).pop(ImageImportMode.original),
            ),
            ListTile(
              leading: const Icon(Icons.crop_rotate_outlined),
              title: const Text('按屏幕分辨率裁剪压缩后导入'),
              subtitle: const Text('适配当前屏幕并压缩，加载更快、更省空间'),
              onTap: () => Navigator.of(context).pop(ImageImportMode.screenFit),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (mode == null || !mounted) return;

    setState(() => _picking = true);
    final ok = await themeService.pickImage(mode: mode);
    if (mounted) setState(() => _picking = false);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('背景图片已设置')),
      );
    } else if (themeService.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('选择图片失败：${themeService.error}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = themeService.settings;
    final color = Theme.of(context).colorScheme;
    return PageBackdrop(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('主题设置'),
        actions: [
          IconButton(
            tooltip: '恢复默认',
            icon: const Icon(Icons.restore_outlined),
            onPressed: () async {
              await themeService.setBackgroundColor(
                ThemeSettings.defaultBackgroundColor,
              );
              await themeService.clearImage();
              if (mounted) _syncHex();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Text('背景颜色', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Color(settings.backgroundColor),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: color.outlineVariant),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _hexController,
                  decoration: InputDecoration(
                    labelText: '十六进制颜色代码',
                    hintText: '#EAF4F1',
                    errorText: _hexError,
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: _applyHex,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: '应用色码',
                icon: const Icon(Icons.check),
                onPressed: () => _applyHex(_hexController.text),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _openColorPicker,
            icon: const Icon(Icons.colorize_outlined),
            label: const Text('打开调色盘取色'),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final preset in _presets)
                GestureDetector(
                  onTap: () async {
                    await themeService.setBackgroundColor(preset.toARGB32());
                    if (mounted) _syncHex();
                  },
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: preset,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: preset.toARGB32() == settings.backgroundColor
                            ? color.primary
                            : color.outlineVariant,
                        width: preset.toARGB32() == settings.backgroundColor ? 2.5 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text('背景图片', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          if (settings.hasImage) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(settings.imagePath!),
                height: 140,
                width: double.infinity,
                fit: BoxFit.cover,
                cacheWidth: 600,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => Container(
                  height: 140,
                  color: color.surfaceContainerHighest,
                  child: const Center(child: Text('图片无法读取')),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _picking ? null : _pickImage,
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('更换图片'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => themeService.clearImage(),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('移除图片'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Text('图片不透明度'),
                const Spacer(),
                Text(
                  '${(_opacity * 100).round()}%',
                  style: TextStyle(color: color.onSurfaceVariant),
                ),
              ],
            ),
            Slider(
              value: _opacity,
              min: 0.05,
              max: 1.0,
              divisions: 19,
              label: '${(_opacity * 100).round()}%',
              onChanged: (value) {
                setState(() => _opacity = value);
                themeService.setImageOpacity(value);
              },
            ),
            Text(
              '数值越低图片越淡，文字越清晰；数值越高图片越鲜明。',
              style: TextStyle(fontSize: 12, color: color.onSurfaceVariant),
            ),
          ] else
            OutlinedButton.icon(
              onPressed: _picking ? null : _pickImage,
              icon: _picking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_picking ? '正在读取图片...' : '从相册选择背景图片'),
            ),
          const SizedBox(height: 24),
          Text(
            '说明：背景色会应用到标题栏、分组栏和所有页面；设置图片后，'
            '可调低不透明度让文字更清晰。',
            style: TextStyle(fontSize: 12, color: color.onSurfaceVariant),
          ),
        ],
      ),
      ),
    );
  }
}

/// 简易调色盘： Hue 滑块 + 饱和度/明度面板 + 色码显示。
class ColorPickerSheet extends StatefulWidget {
  final Color initial;

  const ColorPickerSheet({super.key, required this.initial});

  @override
  State<ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<ColorPickerSheet> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    final hex = '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase().substring(2)}';
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('调色盘', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(hex, style: const TextStyle(fontFamily: 'monospace')),
            ],
          ),
          const SizedBox(height: 20),
          // Hue 色相条
          SizedBox(
            height: 26,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [
                  Color(0xFFFF0000),
                  Color(0xFFFFFF00),
                  Color(0xFF00FF00),
                  Color(0xFF00FFFF),
                  Color(0xFF0000FF),
                  Color(0xFFFF00FF),
                  Color(0xFFFF0000),
                ]),
                borderRadius: BorderRadius.all(Radius.circular(13)),
              ),
              child: Slider(
                value: _hsv.hue,
                min: 0,
                max: 360,
                divisions: 360,
                activeColor: Colors.transparent,
                inactiveColor: Colors.transparent,
                onChanged: (value) {
                  setState(() => _hsv = _hsv.withHue(value));
                },
              ),
            ),
          ),
          const SizedBox(height: 18),
          // 饱和度 / 明度面板
          LayoutBuilder(
            builder: (context, constraints) {
              const panelHeight = 180.0;
              return GestureDetector(
                onPanDown: (details) =>
                    _updateSV(details.localPosition, constraints.biggest),
                onPanUpdate: (details) =>
                    _updateSV(details.localPosition, constraints.biggest),
                child: Container(
                  height: panelHeight,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.white, Color(0x00FFFFFF)],
                            ),
                            borderRadius:
                                BorderRadius.all(Radius.circular(12)),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x00000000), Colors.black],
                            ),
                            borderRadius:
                                BorderRadius.all(Radius.circular(12)),
                          ),
                        ),
                      ),
                      Positioned(
                        left: _hsv.saturation * constraints.maxWidth - 10,
                        top: (1 - _hsv.value) * panelHeight - 10,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                            boxShadow: const [
                              BoxShadow(color: Colors.black45, blurRadius: 3),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(color),
            child: const Text('使用此颜色'),
          ),
        ],
      ),
    );
  }

  void _updateSV(Offset position, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final saturation = (position.dx / size.width).clamp(0.0, 1.0).toDouble();
    final value = (1 - position.dy / size.height).clamp(0.0, 1.0).toDouble();
    setState(() {
      _hsv = _hsv.withSaturation(saturation).withValue(value);
    });
  }
}
