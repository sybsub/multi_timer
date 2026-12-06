String formatClock(int seconds) {
  if (seconds < 0) seconds = 0;
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  final ss = secs.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:$ss';
  }
  return '${minutes.toString().padLeft(2, '0')}:$ss';
}

String formatClockShort(int seconds) {
  if (seconds < 0) seconds = 0;
  final minutes = seconds ~/ 60;
  final secs = seconds % 60;
  return '$minutes:${secs.toString().padLeft(2, '0')}';
}
