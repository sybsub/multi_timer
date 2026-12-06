import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/routine.dart';
import '../models/routine_group.dart';

class StorageService {
  static const String _key = 'routines_v1';
  static const String _groupsKey = 'groups_v1';
  static const String _speechRateKey = 'speech_rate_v1';
  static const double defaultSpeechRate = 0.7;

  Future<double> loadSpeechRate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_speechRateKey) ?? defaultSpeechRate;
  }

  Future<void> saveSpeechRate(double rate) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_speechRateKey, rate);
  }

  /// 读取全部分组。首次使用时把旧版本的扁平方案列表迁移到「我的方案」分组。
  Future<List<RoutineGroup>> loadGroups() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_groupsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded
            .whereType<Map<String, dynamic>>()
            .map((e) => RoutineGroup.fromJson(e))
            .toList();
      } catch (_) {
        // 数据损坏时回退到旧格式迁移，避免直接丢数据
      }
    }

    // 迁移旧版扁平方案
    final legacy = prefs.getString(_key);
    if (legacy != null && legacy.isNotEmpty) {
      try {
        final decoded = jsonDecode(legacy) as List<dynamic>;
        final routines = decoded
            .whereType<Map<String, dynamic>>()
            .map((e) => Routine.fromJson(e))
            .toList();
        final groups = <RoutineGroup>[
          RoutineGroup(name: '我的方案', routines: routines),
        ];
        await saveGroups(groups);
        return groups;
      } catch (_) {}
    }
    return <RoutineGroup>[];
  }

  Future<void> saveGroups(List<RoutineGroup> groups) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _groupsKey,
      jsonEncode(groups.map((e) => e.toJson()).toList()),
    );
  }
}
