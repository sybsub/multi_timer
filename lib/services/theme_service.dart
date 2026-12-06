import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/theme_settings.dart';

/// 背景图导入方式：
/// original  - 保留原始分辨率与画质（文件较大）
/// screenFit - 按当前屏幕分辨率缩放并压缩（文件小、加载快）
enum ImageImportMode { original, screenFit }

/// 全局主题服务：设置持久化 + 变更通知 + 背景图导入/解码。
class ThemeService extends ChangeNotifier {
  static const String _key = 'theme_settings_v1';

  ThemeSettings _settings = const ThemeSettings();
  ThemeSettings get settings => _settings;

  String? _error;
  String? get error => _error;

  // 已解码的背景图常驻内存。AppBackdrop 用 RawImage 同步绘制这份对象，
  // 页面切换时无需再走 Image 的异步加载/缓存流程，因此不会再出现空白延迟。
  ui.Image? _decodedBackground;
  ui.Image? get decodedBackground => _decodedBackground;

  /// 读取图片文件并解码为常驻的 ui.Image。启动与换图时各调用一次。
  Future<void> prepareBackground() async {
    final path = _settings.imagePath;
    if (path == null || path.isEmpty) {
      _decodedBackground = null;
      return;
    }
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final old = _decodedBackground;
      _decodedBackground = frame.image;
      // 先让界面指向新图，稍后再释放旧图，避免释放正在绘制的对象
      if (old != null) {
        Future<void>.delayed(const Duration(seconds: 2), () {
          try {
            old.dispose();
          } catch (_) {}
        });
      }
      notifyListeners();
    } catch (_) {
      _decodedBackground = null;
      notifyListeners();
    }
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      _settings = ThemeSettings.decode(raw);
      // 图片文件可能已被系统清理，检查存在性
      if (_settings.hasImage) {
        final file = File(_settings.imagePath!);
        if (!file.existsSync()) {
          _settings = _settings.copyWith(clearImage: true);
        }
      }
      notifyListeners();
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, _settings.encode());
  }

  Future<void> setBackgroundColor(int color) async {
    _settings = _settings.copyWith(backgroundColor: color);
    // 先同步刷新界面，持久化放后面，避免滑块拖动时卡顿/不跟手
    notifyListeners();
    await _persist();
  }

  Future<void> setImageOpacity(double opacity) async {
    _settings = _settings.copyWith(
      imageOpacity: opacity.clamp(0.05, 1.0).toDouble(),
    );
    notifyListeners();
    await _persist();
  }

  Future<void> clearImage() async {
    final old = _settings.imagePath;
    final oldDecoded = _decodedBackground;
    _settings = _settings.copyWith(clearImage: true);
    _decodedBackground = null;
    notifyListeners();
    if (oldDecoded != null) {
      Future<void>.delayed(const Duration(seconds: 2), () {
        try {
          oldDecoded.dispose();
        } catch (_) {}
      });
    }
    await _persist();
    if (old != null) {
      try {
        final file = File(old);
        if (file.existsSync()) await file.delete();
      } catch (_) {}
    }
  }

  /// 从相册选一张图，按指定模式处理后复制到应用私有目录。
  Future<bool> pickImage({ImageImportMode mode = ImageImportMode.original}) async {
    _error = null;
    try {
      final picker = ImagePicker();
      final XFile? picked;
      if (mode == ImageImportMode.screenFit) {
        // 按当前屏幕物理分辨率缩放并压缩，减小体积、加快首次解码
        final view = WidgetsBinding.instance.platformDispatcher.views.first;
        final size = view.physicalSize;
        picked = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: size.width,
          maxHeight: size.height,
          imageQuality: 82,
        );
      } else {
        // 原图导入：不做任何尺寸/质量限制
        picked = await picker.pickImage(source: ImageSource.gallery);
      }
      if (picked == null) return false; // 用户取消

      final dir = await getApplicationDocumentsDirectory();
      final name = picked.name;
      final dot = name.lastIndexOf('.');
      final ext = dot > 0 && dot < name.length - 1 ? name.substring(dot) : '.jpg';
      final target = File(
        '${dir.path}${Platform.pathSeparator}theme_bg_${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      final bytes = await File(picked.path).readAsBytes();
      // 必须 flush 刷盘：否则应用被划掉时文件可能还没真正落盘，重启后丢失
      await target.writeAsBytes(bytes, flush: true);

      final old = _settings.imagePath;
      _settings = _settings.copyWith(imagePath: target.path);
      // 必须先持久化路径：否则应用被划掉后重启读不到图片设置，背景图会丢失
      await _persist();
      // 立即解码新图，保证返回设置页后背景图已就绪
      await prepareBackground();

      if (old != null && old != target.path) {
        try {
          final oldFile = File(old);
          if (oldFile.existsSync()) await oldFile.delete();
        } catch (_) {}
      }
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }
}
