class Segment {
  final String id;
  String name;
  int durationSeconds;
  String startSpeech;
  String endSpeech;
  int reminderIntervalSeconds;
  int gapSeconds;

  Segment({
    String? id,
    this.name = '新段',
    this.durationSeconds = 60,
    this.startSpeech = '',
    this.endSpeech = '',
    this.reminderIntervalSeconds = 0,
    this.gapSeconds = 10,
  }) : id = id ?? DateTime.now().microsecondsSinceEpoch.toString();

  factory Segment.fromJson(Map<String, dynamic> json) {
    return Segment(
      id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: json['name'] as String? ?? '新段',
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 60,
      startSpeech: json['startSpeech'] as String? ?? '',
      endSpeech: json['endSpeech'] as String? ?? '',
      reminderIntervalSeconds:
          (json['reminderIntervalSeconds'] as num?)?.toInt() ?? 0,
      gapSeconds: (json['gapSeconds'] as num?)?.toInt() ?? 10,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'durationSeconds': durationSeconds,
        'startSpeech': startSpeech,
        'endSpeech': endSpeech,
        'reminderIntervalSeconds': reminderIntervalSeconds,
        'gapSeconds': gapSeconds,
      };

  Segment copy() => Segment(
        name: name,
        durationSeconds: durationSeconds,
        startSpeech: startSpeech,
        endSpeech: endSpeech,
        reminderIntervalSeconds: reminderIntervalSeconds,
        gapSeconds: gapSeconds,
      );
}

class Routine {
  final String id;
  String name;
  List<Segment> segments;
  DateTime updatedAt;

  Routine({
    String? id,
    this.name = '新方案',
    List<Segment>? segments,
    DateTime? updatedAt,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        segments = segments ?? <Segment>[],
        updatedAt = updatedAt ?? DateTime.now();

  factory Routine.fromJson(Map<String, dynamic> json) {
    final rawSegments = json['segments'] as List<dynamic>? ?? <dynamic>[];
    return Routine(
      id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: json['name'] as String? ?? '新方案',
      segments: rawSegments
          .map((e) => Segment.fromJson(e as Map<String, dynamic>))
          .toList(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'segments': segments.map((e) => e.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  int get totalSeconds {
    var total = 0;
    for (var i = 0; i < segments.length; i++) {
      total += segments[i].durationSeconds;
      if (i < segments.length - 1) total += segments[i].gapSeconds;
    }
    return total;
  }

  Routine copy() => Routine(
        name: '$name 副本',
        segments: segments.map((e) => e.copy()).toList(),
      );

  static String formatDuration(int seconds) {
    if (seconds < 0) seconds = 0;
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) {
      return '$h小时$m分$s秒';
    }
    if (m > 0) return '$m分$s秒';
    return '$s秒';
  }
}
