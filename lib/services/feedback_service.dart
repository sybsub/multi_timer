import 'package:vibration/vibration.dart';

class FeedbackService {
  Future<void> tap() => _vibrate(60);

  Future<void> segmentEnd() => _vibrate(220);

  Future<void> allDone() async {
    await _vibrate(180);
    await Future<void>.delayed(const Duration(milliseconds: 160));
    await _vibrate(320);
  }

  Future<void> _vibrate(int duration) async {
    try {
      final hasVibrator = await Vibration.hasVibrator();
      if (hasVibrator) {
        await Vibration.vibrate(duration: duration);
      }
    } catch (_) {
      // 无振动 hardware 的设备静默降级
    }
  }
}
