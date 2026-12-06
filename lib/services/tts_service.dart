import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'storage_service.dart';

class TTSService {
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();

  double _speechRate = StorageService.defaultSpeechRate;
  double get speechRate => _speechRate;

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate;
    await _tts.setSpeechRate(rate);
  }

  bool _initialized = false;
  bool _chineseReady = false;
  String _engine = '未知';
  String _language = '未设置';
  List<String> _engines = <String>[];
  List<String> _languages = <String>[];
  int _voiceCount = 0;
  String? _error;

  bool get chineseReady => _chineseReady;
  String get engine => _engine;
  String get language => _language;
  List<String> get languages => _languages;
  List<String> get engines => _engines;
  String? get error => _error;

  String get statusSummary {
    final buffer = StringBuffer();
    if (_chineseReady) {
      buffer.writeln('中文语音可用 · $_language · $_engine');
    } else {
      buffer.writeln('中文语音暂不可用，已自动改用提示音。');
    }
    buffer.writeln('已发现引擎：${_engines.isEmpty ? '无' : _engines.join('、')}');
    buffer.writeln('当前引擎：$_engine');
    buffer.writeln('可用语言：${_languages.isEmpty ? '无' : _languages.take(8).join('、')}');
    buffer.writeln('语音音色数：$_voiceCount');
    if (_error != null) buffer.writeln('错误信息：$_error');
    return buffer.toString();
  }

  Future<void> initialize() async {
    if (_initialized) return;
    // 插件构造后引擎需要一点时间完成绑定，过早查询会拿到空列表
    await Future<void>.delayed(const Duration(milliseconds: 500));
    try {
      // 读取用户保存的语速（默认 0.75，比系统默认慢）
      final savedRate = await StorageService().loadSpeechRate();
      _speechRate = savedRate;
      await _tts.setSpeechRate(savedRate);

      final enginesRaw = await _tts.getEngines;
      _engines = (enginesRaw as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          <String>[];
      final defaultEngine = await _tts.getDefaultEngine;
      _engine = defaultEngine?.toString() ??
          (_engines.isNotEmpty ? _engines.first : '未发现');

      // 先试默认引擎，不行再逐个尝试系统里安装的其他引擎
      final candidates = <String?>[null, ..._engines];
      for (final candidate in candidates) {
        await _tryEngine(candidate);
        if (_chineseReady) break;
      }

      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.awaitSpeakCompletion(true);
    } catch (e) {
      _error = e.toString();
    }
    _initialized = true;
  }

  Future<void> _tryEngine(String? engine) async {
    try {
      if (engine != null && engine.isNotEmpty && engine != _engine) {
        await _tts.setEngine(engine);
        _engine = engine;
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }

      final languagesRaw = await _tts.getLanguages;
      final languages = (languagesRaw as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          <String>[];
      if (languages.isNotEmpty) _languages = languages;

      // 优先从系统音色中找中文，很多国产引擎的 availableLanguages 为空但 voices 有中文
      final voicesRaw = await _tts.getVoices;
      final voices = (voicesRaw as List<dynamic>?) ?? <dynamic>[];
      _voiceCount = voices.length;
      for (final voice in voices) {
        if (voice is! Map) continue;
        final locale = voice['locale']?.toString() ?? '';
        if (!_isChinese(locale)) continue;
        final voiceMap = Map<String, String>.from(
          voice.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ),
        );
        final result = await _tts.setVoice(voiceMap);
        if (result == 1 || result == true) {
          _chineseReady = true;
          _language = locale;
          return;
        }
      }

      const preferred = <String>[
        'zh-CN',
        'zh_CN',
        'cmn-Hans-CN',
        'zh-Hans',
        'zh',
      ];
      for (final lang in preferred) {
        final result = await _tts.setLanguage(lang);
        if (result == 1 || result == true) {
          _chineseReady = true;
          _language = lang;
          return;
        }
      }

      final chinese = languages.firstWhere(_isChinese, orElse: () => '');
      if (chinese.isNotEmpty) {
        final result = await _tts.setLanguage(chinese);
        if (result == 1 || result == true) {
          _chineseReady = true;
          _language = chinese;
        }
      }
    } catch (e) {
      _error = e.toString();
    }
  }

  bool _isChinese(String tag) {
    final lower = tag.toLowerCase();
    return lower.startsWith('zh') ||
        lower.startsWith('cmn') ||
        lower.contains('chinese');
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await initialize();
    if (!_chineseReady) {
      // 探测失败仍最后直接尝试一次，同时响提示音保证有反馈
      await playChime();
      try {
        await _tts.speak(text).timeout(const Duration(seconds: 5));
      } catch (_) {}
      return;
    }
    try {
      await _tts.speak(text).timeout(const Duration(seconds: 8));
    } on TimeoutException {
      // 个别引擎的完成回调不可靠，超时后不影响计时流程
    } catch (_) {
      await playChime();
    }
  }

  Future<void> playChime() async {
    try {
      await _player.play(AssetSource('audio/chime.wav'));
    } catch (_) {}
  }

  Future<void> playDone() async {
    try {
      await _player.play(AssetSource('audio/done.wav'));
    } catch (_) {}
  }

  Future<String> testVoice() async {
    await initialize();
    if (_chineseReady) {
      try {
        await _tts
            .speak('语音测试成功，中文语音已就绪')
            .timeout(const Duration(seconds: 8));
      } on TimeoutException {
        return '$statusSummary\n播报超时，请检查系统媒体音量与 TTS 引擎状态。';
      } catch (_) {
        await playChime();
        return '$statusSummary\n播报失败，已播放提示音。';
      }
    } else {
      await playChime();
    }
    return statusSummary;
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    try {
      await _player.dispose();
    } catch (_) {}
  }
}
