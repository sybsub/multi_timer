import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/routine.dart';
import '../models/routine_group.dart';

/// 配置备份文件的格式标识与版本，便于以后兼容升级。
class _BackupFile {
  static const String appKey = 'app';
  static const String appValue = 'multi_timer';
  static const String versionKey = 'version';
  static const int version = 2;
  static const String exportedAtKey = 'exportedAt';
  static const String groupsKey = 'groups';
  static const String routinesKey = 'routines';
}

class ImportException implements Exception {
  final String message;
  const ImportException(this.message);

  @override
  String toString() => message;
}

class ImportExportService {
  /// 把分组列表打包成带版本信息的 JSON 文本。
  String encode(List<RoutineGroup> groups) {
    final payload = <String, dynamic>{
      _BackupFile.appKey: _BackupFile.appValue,
      _BackupFile.versionKey: _BackupFile.version,
      _BackupFile.exportedAtKey: DateTime.now().toIso8601String(),
      _BackupFile.groupsKey:
          groups.map((e) => e.toJson()).toList(growable: false),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// 调系统分享面板导出配置文件。
  Future<void> exportFile(List<RoutineGroup> groups) async {
    final json = encode(groups);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final fileName = '多段计时器配置_$stamp.json';
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsString(json, flush: true);
    final routineCount =
        groups.fold<int>(0, (sum, group) => sum + group.routines.length);
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'application/json')],
        subject: '多段计时器配置',
        text: '多段计时器配置备份，共 ${groups.length} 个分组、$routineCount 个方案',
      ),
    );
  }

  /// 打开文件选择器读取配置，返回解析出的分组列表。
  /// 抛出的异常信息可直接展示给用户。
  Future<List<RoutineGroup>> pickAndParse() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: '选择配置文件',
      type: FileType.custom,
      allowedExtensions: <String>['json', 'txt'],
    );
    if (picked == null) {
      throw const ImportException('已取消选择文件');
    }
    Uint8List bytes;
    try {
      bytes = await picked.readAsBytes();
    } catch (_) {
      throw const ImportException('无法读取所选文件，请换一个文件重试');
    }
    String text;
    try {
      text = utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      throw const ImportException('文件编码无法识别');
    }
    return parse(text);
  }

  /// 解析配置文本。
  /// 支持本 App 的版本 2 备份（含分组）、旧版纯方案数组（迁移到一个分组）。
  List<RoutineGroup> parse(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      throw const ImportException('文件是空的');
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      throw const ImportException('文件内容不是有效的 JSON，请确认选对了备份文件');
    }

    List<RoutineGroup> groups;
    if (decoded is Map<String, dynamic>) {
      final app = decoded[_BackupFile.appKey]?.toString();
      if (app != null && app.isNotEmpty && app != _BackupFile.appValue) {
        throw const ImportException('这不是多段计时器的配置文件');
      }
      final version = (decoded[_BackupFile.versionKey] as num?)?.toInt() ?? 1;
      if (version > _BackupFile.version) {
        throw const ImportException('配置文件版本较新，请升级 App 后再导入');
      }

      final rawGroups = decoded[_BackupFile.groupsKey];
      if (rawGroups is List) {
        groups = rawGroups
            .whereType<Map<String, dynamic>>()
            .map((e) => RoutineGroup.fromJson(e))
            .where((g) => g.routines.isNotEmpty)
            .toList();
      } else {
        // 旧版本：顶层 routines 数组，迁移到单个分组
        final rawRoutines = decoded[_BackupFile.routinesKey];
        if (rawRoutines is! List) {
          throw const ImportException('配置文件里没有找到分组或方案列表');
        }
        groups = <RoutineGroup>[
          RoutineGroup(
            name: '导入的方案',
            routines: _parseRoutines(rawRoutines),
          ),
        ];
      }
    } else if (decoded is List) {
      // 更早的版本：纯方案数组
      groups = <RoutineGroup>[
        RoutineGroup(name: '导入的方案', routines: _parseRoutines(decoded)),
      ];
    } else {
      throw const ImportException('配置文件格式不正确');
    }

    final total = groups.fold<int>(0, (sum, g) => sum + g.routines.length);
    if (groups.isEmpty || total == 0) {
      throw const ImportException('文件里没有可导入的有效方案');
    }
    return groups;
  }

  List<Routine> _parseRoutines(List<dynamic> raw) {
    final routines = <Routine>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) continue;
      try {
        routines.add(Routine.fromJson(item));
      } catch (_) {
        // 跳过损坏的单条方案，尽量恢复其余内容
      }
    }
    return routines;
  }

  /// 合并策略：同 id 的分组与方案更新，其余追加。
  List<RoutineGroup> mergeGroups(
    List<RoutineGroup> existing,
    List<RoutineGroup> incoming,
  ) {
    final result = List<RoutineGroup>.from(existing);
    final groupIndexById = <String, int>{};
    for (var i = 0; i < result.length; i++) {
      groupIndexById[result[i].id] = i;
    }
    for (final group in incoming) {
      final gIndex = groupIndexById[group.id];
      if (gIndex == null) {
        groupIndexById[group.id] = result.length;
        result.add(group);
        continue;
      }
      final target = result[gIndex];
      final routineIndexById = <String, int>{};
      for (var i = 0; i < target.routines.length; i++) {
        routineIndexById[target.routines[i].id] = i;
      }
      for (final routine in group.routines) {
        final rIndex = routineIndexById[routine.id];
        if (rIndex == null) {
          routineIndexById[routine.id] = target.routines.length;
          target.routines.add(routine);
        } else {
          target.routines[rIndex] = routine;
        }
      }
      target.updatedAt = DateTime.now();
    }
    return result;
  }
}
