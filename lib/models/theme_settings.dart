import 'dart:convert';

/// 全局主题设置：背景色 / 背景图片 / 图片不透明度。
class ThemeSettings {
  static const int defaultBackgroundColor = 0xFFEAF4F1;

  final int backgroundColor;
  final String? imagePath;
  final double imageOpacity;

  const ThemeSettings({
    this.backgroundColor = defaultBackgroundColor,
    this.imagePath,
    this.imageOpacity = 0.5,
  });

  bool get hasImage => imagePath != null && imagePath!.isNotEmpty;
  bool get isDefault =>
      backgroundColor == defaultBackgroundColor && !hasImage;

  ThemeSettings copyWith({
    int? backgroundColor,
    String? imagePath,
    bool clearImage = false,
    double? imageOpacity,
  }) {
    return ThemeSettings(
      backgroundColor: backgroundColor ?? this.backgroundColor,
      imagePath: clearImage ? null : (imagePath ?? this.imagePath),
      imageOpacity: imageOpacity ?? this.imageOpacity,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'backgroundColor': backgroundColor,
        'imagePath': imagePath,
        'imageOpacity': imageOpacity,
      };

  factory ThemeSettings.fromJson(Map<String, dynamic> json) {
    return ThemeSettings(
      backgroundColor: (json['backgroundColor'] as num?)?.toInt() ??
          defaultBackgroundColor,
      imagePath: json['imagePath'] as String?,
      imageOpacity: (json['imageOpacity'] as num?)
              ?.toDouble()
              .clamp(0.05, 1.0)
              .toDouble() ??
          0.5,
    );
  }

  static ThemeSettings decode(String raw) {
    try {
      return ThemeSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const ThemeSettings();
    }
  }

  String encode() => jsonEncode(toJson());
}
