import 'package:flutter/material.dart';

import '../models/routine.dart';
import '../models/routine_group.dart';
import '../services/import_export_service.dart';
import '../services/service_locator.dart';
import '../services/storage_service.dart';
import '../widgets/app_theme.dart';
import 'routine_editor_screen.dart';
import 'theme_settings_screen.dart';
import 'timer_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final StorageService _storage = StorageService();
  final ImportExportService _importExport = ImportExportService();
  List<RoutineGroup> _groups = <RoutineGroup>[];
  String? _currentGroupId;
  bool _loading = true;

  RoutineGroup? get _currentGroup {
    if (_groups.isEmpty) return null;
    for (final group in _groups) {
      if (group.id == _currentGroupId) return group;
    }
    return _groups.first;
  }

  List<Routine> get _routines => _currentGroup?.routines ?? <Routine>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final groups = await _storage.loadGroups();
    if (!mounted) return;
    setState(() {
      _groups = groups;
      if (_currentGroupId == null ||
          !groups.any((g) => g.id == _currentGroupId)) {
        _currentGroupId = groups.isNotEmpty ? groups.first.id : null;
      }
      _loading = false;
    });
  }

  Future<void> _persist() async {
    await _storage.saveGroups(_groups);
  }

  Future<String?> _askName({
    required String title,
    String initial = '',
    String label = '名称',
  }) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    final trimmed = result?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _createGroup() async {
    final name = await _askName(title: '新建分组', label: '分组名称');
    if (name == null) return;
    final group = RoutineGroup(name: name);
    setState(() {
      _groups.add(group);
      _currentGroupId = group.id;
    });
    await _persist();
  }

  Future<void> _renameGroup(RoutineGroup group) async {
    final name = await _askName(
      title: '重命名分组',
      initial: group.name,
      label: '分组名称',
    );
    if (name == null) return;
    setState(() {
      group.name = name;
      group.updatedAt = DateTime.now();
    });
    await _persist();
  }

  Future<void> _deleteGroup(RoutineGroup group) async {
    final count = group.routines.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除分组'),
        content: Text(
          count == 0
              ? '确定要删除空分组「${group.name}」吗？'
              : '确定要删除分组「${group.name}」及其中的 $count 个方案吗？'
                  '此操作不可恢复。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _groups.removeWhere((g) => g.id == group.id);
      if (_currentGroupId == group.id) {
        _currentGroupId = _groups.isNotEmpty ? _groups.first.id : null;
      }
    });
    await _persist();
  }

  Future<void> _edit(Routine? routine) async {
    final group = _currentGroup;
    if (group == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RoutineEditorScreen(
          routine: routine,
          groupId: group.id,
        ),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _start(Routine routine) async {
    if (routine.segments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('这个方案还没有计时段，请先编辑')),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TimerScreen(routine: routine)),
    );
  }

  Future<void> _duplicate(Routine routine) async {
    final group = _currentGroup;
    if (group == null) return;
    setState(() {
      group.routines.add(routine.copy());
      group.updatedAt = DateTime.now();
    });
    await _persist();
  }

  Future<void> _delete(Routine routine) async {
    final group = _currentGroup;
    if (group == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除方案'),
        content: Text('确定要删除「${routine.name}」吗？此操作不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      group.routines.removeWhere((e) => e.id == routine.id);
      group.updatedAt = DateTime.now();
    });
    await _persist();
  }

  Future<void> _copyOrMove(Routine routine, {required bool move}) async {
    final from = _currentGroup;
    if (from == null) return;
    final others = _groups.where((g) => g.id != from.id).toList();
    if (others.isEmpty) {
      _showMessage('还没有其他分组，请先新建一个分组');
      return;
    }
    final targetId = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(move ? '移动到分组' : '复制到分组'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final group in others)
              ListTile(
                title: Text(group.name),
                subtitle: Text('${group.routines.length} 个方案'),
                onTap: () => Navigator.of(context).pop(group.id),
              ),
          ],
        ),
      ),
    );
    if (targetId == null) return;
    final target = _groups.firstWhere((g) => g.id == targetId);
    setState(() {
      if (move) {
        from.routines.removeWhere((e) => e.id == routine.id);
        from.updatedAt = DateTime.now();
        target.routines.add(routine);
      } else {
        target.routines.add(routine.copy());
      }
      target.updatedAt = DateTime.now();
    });
    await _persist();
    _showMessage(
      move ? '已移动到「${target.name}」' : '已复制到「${target.name}」',
    );
  }

  Future<void> _exportConfig() async {
    if (_groups.isEmpty) {
      _showMessage('还没有方案可以导出，请先新建');
      return;
    }
    try {
      await _importExport.exportFile(_groups);
    } catch (e) {
      if (!mounted) return;
      _showMessage('导出失败：$e');
    }
  }

  Future<void> _importConfig() async {
    List<RoutineGroup> incoming;
    try {
      incoming = await _importExport.pickAndParse();
    } on ImportException catch (e) {
      if (e.message == '已取消选择文件') return;
      if (!mounted) return;
      _showMessage('导入失败：${e.message}');
      return;
    } catch (e) {
      if (!mounted) return;
      _showMessage('导入失败：$e');
      return;
    }
    if (!mounted) return;

    final groupCount = incoming.length;
    final routineCount =
        incoming.fold<int>(0, (sum, group) => sum + group.routines.length);
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入配置'),
        content: Text(
          '文件中共有 $groupCount 个分组、$routineCount 个方案。\n\n'
          '「合并」保留现有内容，同名分组/方案更新、其余追加；\n'
          '「覆盖」清空现有内容，只保留导入的数据。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'replace'),
            child: const Text('覆盖'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'merge'),
            child: const Text('合并'),
          ),
        ],
      ),
    );
    if (choice == null) return;

    final next = choice == 'merge'
        ? _importExport.mergeGroups(_groups, incoming)
        : incoming;
    await _storage.saveGroups(next);
    await _load();
    if (!mounted) return;
    _showMessage(
      choice == 'merge'
          ? '已合并导入，现有 ${next.length} 个分组'
          : '已覆盖导入，共 ${next.length} 个分组',
    );
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openSettings() async {
    await ttsService.initialize();
    if (!mounted) return;
    double rate = ttsService.speechRate.clamp(0.05, 5.0).toDouble();
    final storage = StorageService();

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('语音设置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('播报语速', style: TextStyle(fontSize: 15)),
              const SizedBox(height: 4),
              Text(
                '当前 ${rate.toStringAsFixed(2)} 倍 · 数字越小越慢',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              Slider(
                value: rate,
                min: 0.05,
                max: 5.0,
                divisions: 99,
                label: rate.toStringAsFixed(2),
                onChanged: (value) {
                  setDialogState(() => rate = value);
                  ttsService.setSpeechRate(value);
                  storage.saveSpeechRate(value);
                },
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await ttsService.setSpeechRate(rate);
                    await storage.saveSpeechRate(rate);
                    await ttsService.speak('第一段开始，还剩三十秒，全部完成');
                  },
                  icon: const Icon(Icons.volume_up_outlined),
                  label: const Text('试听当前语速'),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '提示：部分 TTS 引擎不响应系统语速设置，'
                '若试听无变化，请到当前所用语音引擎的应用内调节语速。',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _testVoice() async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: SizedBox(
          height: 90,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('正在检测语音引擎并试播...'),
            ],
          ),
        ),
      ),
    );
    final result = await ttsService.testVoice();
    if (!mounted) return;
    Navigator.of(context).pop();
    final ready = ttsService.chineseReady;
    final advice = ready
        ? '如果没听到声音，请检查手机媒体音量，并确认系统文字转语音引擎没有被静音。'
        : '排查建议：\n'
            '1. 打开 设置 → 更多设置 → 语言和输入法 → 文字转语音(TTS)输出\n'
            '2. 选择一个 TTS 引擎作为首选引擎\n'
            '3. 确认「中文（简体）」语音数据已下载\n'
            '4. 把媒体音量调高后重新测试';
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('语音检测结果'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(result, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              Text(advice),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    return PageBackdrop(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('多段计时器'),
        toolbarHeight: landscape ? 52 : null,
        actions: [
          IconButton(
            tooltip: '主题设置',
            icon: const Icon(Icons.palette_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ThemeSettingsScreen(),
                ),
              );
            },
          ),
          IconButton(
            tooltip: '语速设置',
            icon: const Icon(Icons.speed_outlined),
            onPressed: _openSettings,
          ),
          IconButton(
            tooltip: '语音测试',
            icon: const Icon(Icons.volume_up_outlined),
            onPressed: _testVoice,
          ),
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (value) {
              if (value == 'export') {
                _exportConfig();
              } else if (value == 'import') {
                _importConfig();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'export', child: Text('导出配置')),
              PopupMenuItem(value: 'import', child: Text('导入配置')),
            ],
          ),
        ],
      ),
      floatingActionButton: _groups.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(null),
              icon: const Icon(Icons.add),
              label: const Text('新建方案'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildGroupBar(),
                Expanded(child: _buildBody()),
              ],
            ),
      ),
    );
  }

  Widget _buildGroupBar() {
    final color = Theme.of(context).colorScheme;
    final landscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    return Container(
      decoration: BoxDecoration(
        color: surfaceColorOf(themeService.settings),
        border: Border(bottom: BorderSide(color: color.outlineVariant, width: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(12, landscape ? 6 : 10, 4, landscape ? 6 : 10),
              child: Row(
                children: [
                  for (final group in _groups)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _buildGroupChip(
                        label: group.name,
                        selected: group.id == _currentGroup?.id,
                        onTap: () => setState(() => _currentGroupId = group.id),
                      ),
                    ),
                  Tooltip(
                    message: '新建分组',
                    child: Material(
                      color: color.surfaceContainerHighest.withValues(alpha: 0.6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: color.outlineVariant),
                      ),
                      child: InkWell(
                        onTap: _createGroup,
                        borderRadius: BorderRadius.circular(8),
                        child: const SizedBox(
                          width: 40,
                          height: 32,
                          child: Icon(Icons.add, size: 18),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_currentGroup != null)
            PopupMenuButton<String>(
              tooltip: '分组管理',
              icon: const Icon(Icons.more_vert),
              onSelected: (value) {
                final group = _currentGroup;
                if (group == null) return;
                if (value == 'rename') {
                  _renameGroup(group);
                } else if (value == 'delete') {
                  _deleteGroup(group);
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'rename', child: Text('重命名分组')),
                PopupMenuItem(value: 'delete', child: Text('删除分组')),
              ],
            ),
        ],
      ),
    );
  }

  /// 分组标签：未选中态与「+ 新建分组」按钮使用相同的卡片背景与边框，
  /// 选中态改用主色容器 + 主色边框 + 加粗文字，便于一眼区分。
  Widget _buildGroupChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final color = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? color.primaryContainer.withValues(alpha: 0.92)
          : color.surfaceContainerHighest.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: selected ? color.primary : color.outlineVariant,
          width: selected ? 1.2 : 0.8,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? color.onPrimaryContainer : color.onSurface,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_groups.isEmpty) {
      return _emptyView(
        icon: Icons.folder_off_outlined,
        title: '还没有分组',
        description: '先创建一个分组，再往里面添加计时方案。',
        buttonLabel: '新建分组',
        onButton: _createGroup,
      );
    }
    final routines = _routines;
    if (routines.isEmpty) {
      return _emptyView(
        icon: Icons.timer_outlined,
        title: '这个分组还没有方案',
        description: '点下方按钮创建一组计时方案，\n设置任意段数与每段的时长、语音提示。',
        buttonLabel: '新建方案',
        onButton: () => _edit(null),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape =
            MediaQuery.of(context).orientation == Orientation.landscape;
        final maxWidth = constraints.maxWidth;
        // 横屏或宽屏时用多列网格，充分利用横向空间
        int columns;
        if (landscape) {
          columns = maxWidth >= 1200 ? 3 : (maxWidth >= 700 ? 2 : 2);
        } else {
          columns = maxWidth >= 900 ? 2 : 1;
        }
        if (columns > 1) {
          // 用自适应高度的 Wrap：卡片高度由内容撑开，按钮不会画到卡片外
          const gap = 12.0;
          const side = 16.0;
          final cardWidth =
              (maxWidth - side * 2 - gap * (columns - 1)) / columns;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
            child: Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final routine in routines)
                  SizedBox(
                    width: cardWidth,
                    child: _card(routine, compact: landscape),
                  ),
              ],
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
          itemCount: routines.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _card(routines[index]),
        );
      },
    );
  }

  Widget _emptyView({
    required IconData icon,
    required String title,
    required String description,
    required String buttonLabel,
    required VoidCallback onButton,
  }) {
    final color = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 72, color: color.primary),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(color: color.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onButton,
              icon: const Icon(Icons.add),
              label: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(Routine routine, {bool compact = false}) {
    final color = Theme.of(context).colorScheme;
    if (compact) return _compactCard(routine);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    routine.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'edit') {
                      _edit(routine);
                    } else if (value == 'duplicate') {
                      _duplicate(routine);
                    } else if (value == 'copy') {
                      _copyOrMove(routine, move: false);
                    } else if (value == 'move') {
                      _copyOrMove(routine, move: true);
                    } else if (value == 'delete') {
                      _delete(routine);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('编辑')),
                    PopupMenuItem(value: 'duplicate', child: Text('在本组复制')),
                    PopupMenuItem(value: 'copy', child: Text('复制到其他分组')),
                    PopupMenuItem(value: 'move', child: Text('移动到其他分组')),
                    PopupMenuItem(value: 'delete', child: Text('删除')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${routine.segments.length} 段 · 总时长 '
              '${Routine.formatDuration(routine.totalSeconds)}',
              style: TextStyle(color: color.onSurfaceVariant, fontSize: 13),
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _edit(routine),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('编辑'),
                ),
                const SizedBox(width: 4),
                FilledButton.icon(
                  onPressed: () => _start(routine),
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('开始'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 横屏紧凑卡片：纵向分三段（标题 / 信息 / 按钮），按钮行独立占高不被裁切。
  Widget _compactCard(Routine routine) {
    final color = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    routine.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: '方案操作',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onSelected: (value) {
                    if (value == 'edit') {
                      _edit(routine);
                    } else if (value == 'duplicate') {
                      _duplicate(routine);
                    } else if (value == 'copy') {
                      _copyOrMove(routine, move: false);
                    } else if (value == 'move') {
                      _copyOrMove(routine, move: true);
                    } else if (value == 'delete') {
                      _delete(routine);
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('编辑')),
                    PopupMenuItem(value: 'duplicate', child: Text('在本组复制')),
                    PopupMenuItem(value: 'copy', child: Text('复制到其他分组')),
                    PopupMenuItem(value: 'move', child: Text('移动到其他分组')),
                    PopupMenuItem(value: 'delete', child: Text('删除')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '${routine.segments.length} 段 · ${Routine.formatDuration(routine.totalSeconds)}',
              style: TextStyle(color: color.onSurfaceVariant, fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(
                  height: 34,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => _edit(routine),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('编辑', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 2),
                SizedBox(
                  height: 34,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () => _start(routine),
                    icon: const Icon(Icons.play_arrow, size: 15),
                    label: const Text('开始', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
