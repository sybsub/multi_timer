import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/routine.dart';
import '../services/feedback_service.dart';
import '../services/tts_service.dart';

enum TimerPhase { idle, announcing, running, paused, gap, finished }

class TimerController extends ChangeNotifier {
  final TTSService _tts;
  final FeedbackService _feedback;

  TimerController(this._tts, this._feedback);

  Routine? routine;
  TimerPhase phase = TimerPhase.idle;
  int currentIndex = 0;
  int remainingSeconds = 0;
  int gapRemainingSeconds = 0;

  Timer? _ticker;
  DateTime? _segmentStart;
  DateTime? _gapStart;
  Duration _pausedAccum = Duration.zero;
  DateTime? _pauseStarted;
  int _lastReminderElapsed = 0;
  int _session = 0;
  bool _busy = false;

  Segment? get currentSegment {
    final list = routine?.segments;
    if (list == null || currentIndex >= list.length) return null;
    return list[currentIndex];
  }

  Segment? get nextSegment {
    final list = routine?.segments;
    if (list == null || currentIndex + 1 >= list.length) return null;
    return list[currentIndex + 1];
  }

  int get segmentCount => routine?.segments.length ?? 0;

  bool get isRunning => phase == TimerPhase.running;
  bool get isPaused => phase == TimerPhase.paused;
  bool get isGap => phase == TimerPhase.gap;
  bool get isFinished => phase == TimerPhase.finished;

  String get statusText {
    switch (phase) {
      case TimerPhase.announcing:
        return '语音提示中';
      case TimerPhase.running:
        return '计时中';
      case TimerPhase.paused:
        return '已暂停';
      case TimerPhase.gap:
        return '段间等待';
      case TimerPhase.finished:
        return '全部完成';
      case TimerPhase.idle:
        return '准备开始';
    }
  }

  double get segmentProgress {
    final seg = currentSegment;
    if (seg == null || seg.durationSeconds <= 0 || phase == TimerPhase.idle) {
      return 0;
    }
    final done = seg.durationSeconds - remainingSeconds;
    return (done / seg.durationSeconds).clamp(0.0, 1.0);
  }

  double get totalProgress {
    final list = routine?.segments;
    if (list == null || list.isEmpty) return 0;
    final total = routine!.totalSeconds;
    if (total <= 0) return 0;
    var before = 0;
    for (var i = 0; i < currentIndex && i < list.length; i++) {
      before += list[i].durationSeconds + list[i].gapSeconds;
    }
    var doneInSegment = 0;
    if (phase != TimerPhase.idle && currentIndex < list.length) {
      doneInSegment = list[currentIndex].durationSeconds - remainingSeconds;
    }
    return ((before + doneInSegment) / total).clamp(0.0, 1.0);
  }

  Future<void> start(Routine target) async {
    final token = ++_session;
    await _cleanupRuntime();
    routine = target;
    currentIndex = 0;
    remainingSeconds = target.segments.isNotEmpty
        ? target.segments.first.durationSeconds
        : 0;
    gapRemainingSeconds = 0;
    notifyListeners();
    await _safeWakelock(true);
    await _announceAndBegin(token);
  }

  Future<void> _announceAndBegin(int token) async {
    final seg = currentSegment;
    if (seg == null || token != _session || _busy) return;
    _busy = true;
    phase = TimerPhase.announcing;
    notifyListeners();
    try {
      final text = seg.startSpeech.trim().isEmpty
          ? '第${currentIndex + 1}段开始'
          : seg.startSpeech;
      await _tts.speak(text);
      if (token != _session) return;
      await _feedback.tap();
    } finally {
      _busy = false;
    }
    if (token != _session) return;
    _beginSegment();
  }

  void _beginSegment() {
    final seg = currentSegment;
    if (seg == null) return;
    phase = TimerPhase.running;
    remainingSeconds = seg.durationSeconds;
    gapRemainingSeconds = 0;
    _segmentStart = DateTime.now();
    _pausedAccum = Duration.zero;
    _pauseStarted = null;
    _lastReminderElapsed = 0;
    _startTicker();
    notifyListeners();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _tick(),
    );
  }

  void _tick() {
    if (phase == TimerPhase.running) {
      _tickSegment();
    } else if (phase == TimerPhase.gap) {
      _tickGap();
    }
  }

  void _tickSegment() {
    final start = _segmentStart;
    final seg = currentSegment;
    if (start == null || seg == null) return;

    final elapsed = DateTime.now().difference(start) - _pausedAccum;
    final elapsedSeconds = elapsed.inSeconds;
    final remaining = seg.durationSeconds - elapsedSeconds;
    if (remaining <= 0) {
      unawaited(_finishSegment());
      return;
    }

    remainingSeconds = remaining;
    final interval = seg.reminderIntervalSeconds;
    if (interval > 0 && elapsedSeconds >= interval) {
      final hit = (elapsedSeconds ~/ interval) * interval;
      if (hit > _lastReminderElapsed) {
        _lastReminderElapsed = hit;
        unawaited(_speakRemaining(remaining));
      }
    }
    notifyListeners();
  }

  void _tickGap() {
    final start = _gapStart;
    final seg = currentSegment;
    if (start == null || seg == null) return;
    final elapsed = DateTime.now().difference(start).inSeconds;
    final remaining = seg.gapSeconds - elapsed;
    if (remaining <= 0) {
      _ticker?.cancel();
      _ticker = null;
      currentIndex++;
      unawaited(_announceAndBegin(_session));
      return;
    }
    if (remaining != gapRemainingSeconds) {
      gapRemainingSeconds = remaining;
      notifyListeners();
    }
  }

  Future<void> _speakRemaining(int seconds) async {
    final token = _session;
    late final String text;
    if (seconds >= 60) {
      final minutes = seconds ~/ 60;
      final rest = seconds % 60;
      text = rest == 0 ? '还剩 $minutes 分钟' : '还剩 $minutes 分 $rest 秒';
    } else {
      text = '还剩 $seconds 秒';
    }
    await _tts.speak(text);
    if (token != _session) return;
  }

  Future<void> _finishSegment() async {
    if (_busy) return;
    final token = _session;
    _ticker?.cancel();
    _ticker = null;
    final seg = currentSegment;
    if (seg == null) return;

    _busy = true;
    remainingSeconds = 0;
    phase = TimerPhase.announcing;
    notifyListeners();
    try {
      await _feedback.segmentEnd();
      if (token != _session) return;
      final endText = seg.endSpeech.trim().isEmpty
          ? '第${currentIndex + 1}段结束'
          : seg.endSpeech;
      await _tts.speak(endText);
      if (token != _session) return;

      final count = routine?.segments.length ?? 0;
      if (currentIndex >= count - 1) {
        await _finishAll(token);
        return;
      }

      final gap = seg.gapSeconds;
      if (gap > 0) {
        phase = TimerPhase.gap;
        gapRemainingSeconds = gap;
        _gapStart = DateTime.now();
        await _tts.speak('$gap 秒后开始第${currentIndex + 2}段');
        if (token != _session) return;
        _startTicker();
        notifyListeners();
      } else {
        currentIndex++;
        notifyListeners();
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      if (token == _session) _busy = false;
    }
    if (token == _session && phase == TimerPhase.announcing) {
      unawaited(_announceAndBegin(token));
    }
  }

  Future<void> _finishAll(int token) async {
    _ticker?.cancel();
    _ticker = null;
    phase = TimerPhase.finished;
    notifyListeners();
    await _tts.speak('全部完成');
    if (token != _session) return;
    await _feedback.allDone();
    await _safeWakelock(false);
  }

  void pause() {
    if (phase != TimerPhase.running) return;
    _pauseStarted = DateTime.now();
    phase = TimerPhase.paused;
    _ticker?.cancel();
    _ticker = null;
    notifyListeners();
  }

  void resume() {
    if (phase != TimerPhase.paused) return;
    if (_pauseStarted != null) {
      _pausedAccum += DateTime.now().difference(_pauseStarted!);
      _pauseStarted = null;
    }
    phase = TimerPhase.running;
    _startTicker();
    notifyListeners();
  }

  void skip() {
    if (_busy) return;
    if (phase == TimerPhase.running || phase == TimerPhase.gap) {
      unawaited(_finishSegment());
    } else if (phase == TimerPhase.paused) {
      if (_pauseStarted != null) {
        _pausedAccum += DateTime.now().difference(_pauseStarted!);
        _pauseStarted = null;
      }
      unawaited(_finishSegment());
    }
  }

  Future<void> restart() async {
    final target = routine;
    if (target != null) await start(target);
  }

  Future<void> stop() async {
    _session++;
    await _cleanupRuntime();
    phase = TimerPhase.idle;
    notifyListeners();
  }

  Future<void> _cleanupRuntime() async {
    _ticker?.cancel();
    _ticker = null;
    _busy = false;
    _segmentStart = null;
    _gapStart = null;
    _pausedAccum = Duration.zero;
    _pauseStarted = null;
    _lastReminderElapsed = 0;
    await _tts.stop();
    await _safeWakelock(false);
  }

  Future<void> _safeWakelock(bool enabled) async {
    try {
      if (enabled) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (_) {
      // 设备不支持时忽略
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _session++;
    unawaited(_safeWakelock(false));
    super.dispose();
  }
}
