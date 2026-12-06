import 'routine.dart';

/// 方案分组：一组方案归到一个分组下，分组可自由增删改名。
class RoutineGroup {
  final String id;
  String name;
  List<Routine> routines;
  DateTime updatedAt;

  RoutineGroup({
    String? id,
    this.name = '新分组',
    List<Routine>? routines,
    DateTime? updatedAt,
  })  : id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        routines = routines ?? <Routine>[],
        updatedAt = updatedAt ?? DateTime.now();

  factory RoutineGroup.fromJson(Map<String, dynamic> json) {
    final rawRoutines = json['routines'] as List<dynamic>? ?? <dynamic>[];
    return RoutineGroup(
      id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: json['name'] as String? ?? '未命名分组',
      routines: rawRoutines
          .whereType<Map<String, dynamic>>()
          .map((e) => Routine.fromJson(e))
          .toList(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'routines': routines.map((e) => e.toJson()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };
}
