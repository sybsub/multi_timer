import 'package:flutter/material.dart';

import '../models/routine.dart';
import '../models/routine_group.dart';
import '../services/storage_service.dart';
import '../utils.dart';
import '../widgets/app_theme.dart';

class RoutineEditorScreen extends StatefulWidget {
  final Routine? routine;
  final String? groupId;

  const RoutineEditorScreen({super.key, this.routine, this.groupId});

  @override
  State<RoutineEditorScreen> createState() => _RoutineEditorScreenState();
}

class _RoutineEditorScreenState extends State<RoutineEditorScreen> {
  final StorageService _storage = StorageService();
  late final TextEditingController _nameController;
  late List<Segment> _segments;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    final existing = widget.routine;
    _nameController = TextEditingController(text: existing?.name ?? '新方案');
    _segments = existing != null
        ? existing.segments.map((s) => Segment.fromJson(s.toJson())).toList()
        : <Segment>[
            Segment(
              name: '第1段',
              durationSeconds: 60,
              startSpeech: '第1段开始',
              endSpeech: '第1段结束',
            ),
          ];
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_segments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少保留一个计时段')),
      );
      return;
    }
    final name = _nameController.text.trim().isEmpty
        ? '未命名方案'
        : _nameController.text.trim();
    final existing = widget.routine;
    final routine = Routine(
      id: existing?.id,
      name: name,
      segments: _segments,
      updatedAt: DateTime.now(),
    );
    final groups = await _storage.loadGroups();
    if (groups.isEmpty) {
      groups.add(RoutineGroup(name: '我的方案'));
    }
    // 优先保存到传入的分组；找不到就放到第一个分组
    var target = groups.firstWhere(
      (g) => g.id == widget.groupId,
      orElse: () => groups.first,
    );
    // 编辑已存在方案时，确保更新它当前所在的分组，而不是另存一份
    if (existing != null) {
      for (final group in groups) {
        if (group.routines.any((e) => e.id == existing.id)) {
          target = group;
          break;
        }
      }
    }
    final index = target.routines.indexWhere((e) => e.id == routine.id);
    if (index >= 0) {
      target.routines[index] = routine;
    } else {
      target.routines.add(routine);
    }
    target.updatedAt = DateTime.now();
    await _storage.saveGroups(groups);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  void _addSegment() {
    setState(() {
      final number = _segments.length + 1;
      _segments.add(
        Segment(
          name: '第$number段',
          durationSeconds: 60,
          startSpeech: '第$number段开始',
          endSpeech: '第$number段结束',
          gapSeconds: 10,
        ),
      );
      _selectedIndex = _segments.length - 1;
    });
  }

  void _removeSegment(int index) {
    setState(() {
      _segments.removeAt(index);
      if (_segments.isEmpty) {
        _selectedIndex = 0;
      } else if (_selectedIndex >= _segments.length) {
        _selectedIndex = _segments.length - 1;
      }
    });
  }

  void _moveSegment(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _segments.length) return;
    setState(() {
      final segment = _segments.removeAt(index);
      _segments.insert(target, segment);
      _selectedIndex = target;
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return PageBackdrop(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(widget.routine == null ? '新建方案' : '编辑方案'),
        actions: [
          IconButton(
            onPressed: _save,
            tooltip: '保存',
            icon: const Icon(Icons.save_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _save,
        icon: const Icon(Icons.save_outlined),
        label: const Text('保存方案'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final landscape =
              MediaQuery.of(context).orientation == Orientation.landscape;
          final wide = landscape || constraints.maxWidth >= 900;
          // 横屏：左侧段列表占固定但足够的宽度，右侧表单限宽居中，避免被拉得过宽。
          // 竖屏：两栏共用一张卡片风格，不再额外套一层带背景的大框。
          final listPane = Padding(
            padding: const EdgeInsets.all(16),
            child: _buildListPane(compactList: wide),
          );
          final formContent = _buildFormPane();
          if (wide) {
            final listWidth = constraints.maxWidth >= 1200
                ? 380.0
                : (constraints.maxWidth >= 900 ? 340.0 : 300.0);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: listWidth, child: SingleChildScrollView(child: listPane)),
                VerticalDivider(width: 1, color: color.outlineVariant),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: formContent,
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              listPane,
              // 与段选择列表保持相同的左右内边距，让两个卡片同宽
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: formContent,
              ),
            ],
          );
        },
      ),
      ),
    );
  }

  Widget _buildListPane({bool compactList = false}) {
    final color = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _nameController,
          decoration: const InputDecoration(
            labelText: '方案名称',
            prefixIcon: Icon(Icons.label_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Text(
              '计时段（${_segments.length}）',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _addSegment,
              icon: const Icon(Icons.add),
              label: const Text('添加'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_segments.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              border: Border.all(color: color.outlineVariant),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '还没有计时段，点「添加」开始配置。',
              textAlign: TextAlign.center,
              style: TextStyle(color: color.onSurfaceVariant),
            ),
          )
        else
          ...List.generate(_segments.length, (index) {
            final segment = _segments[index];
            final active = index == _selectedIndex;
            final subtitle = '${formatClockShort(segment.durationSeconds)}'
                ' · 段后等待 ${segment.gapSeconds} 秒'
                '${segment.reminderIntervalSeconds > 0 ? ' · 每 ${segment.reminderIntervalSeconds} 秒报时' : ''}';
            final textColor = active ? color.primary : color.onSurface;
            // 选中态用主色边框标识，不用不透明底色，保证与段设置框同为半透明、能透出背景图
            final selectedShape = active
                ? RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: color.primary, width: 1.5),
                  )
                : null;
            if (compactList) {
              // 横屏/窄栏：头像 + 文字(Expanded) + 单个菜单，保证文字有足够横向空间
              return Card(
                shape: selectedShape,
                child: InkWell(
                  onTap: () => setState(() => _selectedIndex = index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: active ? color.primary : color.secondaryContainer,
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(
                              color: active ? color.onPrimary : color.onSecondaryContainer,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                segment.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: textColor),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: active
                                      ? color.primary.withValues(alpha: 0.8)
                                      : color.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: '段操作',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onSelected: (value) {
                            if (value == 'up') {
                              _moveSegment(index, -1);
                            } else if (value == 'down') {
                              _moveSegment(index, 1);
                            } else if (value == 'delete') {
                              _removeSegment(index);
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'up',
                              enabled: index > 0,
                              child: const Text('上移'),
                            ),
                            PopupMenuItem(
                              value: 'down',
                              enabled: index < _segments.length - 1,
                              child: const Text('下移'),
                            ),
                            const PopupMenuItem(value: 'delete', child: Text('删除')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
            return Card(
              shape: selectedShape,
              child: ListTile(
                selected: false,
                leading: CircleAvatar(
                  backgroundColor: active ? color.primary : color.secondaryContainer,
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: active ? color.onPrimary : color.onSecondaryContainer,
                      fontSize: 13,
                    ),
                  ),
                ),
                title: Text(
                  segment.name,
                  style: TextStyle(color: active ? color.primary : null),
                ),
                subtitle: Text(
                  subtitle,
                  style: TextStyle(
                    color: active
                        ? color.primary.withValues(alpha: 0.8)
                        : color.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                onTap: () => setState(() => _selectedIndex = index),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '上移',
                      icon: const Icon(Icons.arrow_upward, size: 18),
                      onPressed: index == 0
                          ? null
                          : () => _moveSegment(index, -1),
                    ),
                    IconButton(
                      tooltip: '下移',
                      icon: const Icon(Icons.arrow_downward, size: 18),
                      onPressed: index == _segments.length - 1
                          ? null
                          : () => _moveSegment(index, 1),
                    ),
                    IconButton(
                      tooltip: '删除',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () => _removeSegment(index),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildFormPane() {
    if (_segments.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Text(
            '添加一个计时段后，在这里设置它的时长和语音提示。',
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    final index = _selectedIndex.clamp(0, _segments.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '第 ${index + 1} 段设置',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        _SegmentForm(
          key: ValueKey(_segments[index].id),
          segment: _segments[index],
          index: index,
          onChanged: () => setState(() {}),
          onDelete: () => _removeSegment(index),
        ),
      ],
    );
  }
}

class _SegmentForm extends StatefulWidget {
  final Segment segment;
  final int index;
  final VoidCallback onChanged;
  final VoidCallback onDelete;

  const _SegmentForm({
    super.key,
    required this.segment,
    required this.index,
    required this.onChanged,
    required this.onDelete,
  });

  @override
  State<_SegmentForm> createState() => _SegmentFormState();
}

class _SegmentFormState extends State<_SegmentForm> {
  late final TextEditingController _name;
  late final TextEditingController _minutes;
  late final TextEditingController _seconds;
  late final TextEditingController _speech;
  late final TextEditingController _endSpeech;
  late final TextEditingController _interval;
  late final TextEditingController _gap;

  @override
  void initState() {
    super.initState();
    final segment = widget.segment;
    _name = TextEditingController(text: segment.name);
    _minutes =
        TextEditingController(text: (segment.durationSeconds ~/ 60).toString());
    _seconds =
        TextEditingController(text: (segment.durationSeconds % 60).toString());
    _speech = TextEditingController(text: segment.startSpeech);
    _endSpeech = TextEditingController(text: segment.endSpeech);
    _interval = TextEditingController(
      text: segment.reminderIntervalSeconds.toString(),
    );
    _gap = TextEditingController(text: segment.gapSeconds.toString());
  }

  @override
  void dispose() {
    _name.dispose();
    _minutes.dispose();
    _seconds.dispose();
    _speech.dispose();
    _endSpeech.dispose();
    _interval.dispose();
    _gap.dispose();
    super.dispose();
  }

  int _parse(TextEditingController controller, {int fallback = 0, int min = 0}) {
    final value = int.tryParse(controller.text.trim()) ?? fallback;
    return value < min ? min : value;
  }

  void _apply() {
    final segment = widget.segment;
    final name = _name.text.trim();
    segment.name = name.isEmpty ? '第${widget.index + 1}段' : name;
    final minutes = _parse(_minutes);
    final seconds = _parse(_seconds, min: 0) % 60;
    final duration = minutes * 60 + seconds;
    segment.durationSeconds = duration > 0 ? duration : 1;
    segment.startSpeech = _speech.text;
    segment.endSpeech = _endSpeech.text;
    segment.reminderIntervalSeconds = _parse(_interval);
    segment.gapSeconds = _parse(_gap);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    // 跟随全局主题：有背景图时半透明透出图片，无图时用默认表面色，与段选择框风格一致
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              onChanged: (_) => _apply(),
              decoration: const InputDecoration(
                labelText: '段名称',
                prefixIcon: Icon(Icons.label_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _minutes,
                    onChanged: (_) => _apply(),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '时长 · 分',
                      border: OutlineInputBorder(),
                      suffixText: '分',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _seconds,
                    onChanged: (_) => _apply(),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '时长 · 秒',
                      border: OutlineInputBorder(),
                      suffixText: '秒',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _speech,
              onChanged: (_) => _apply(),
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '本段开始时语音播报',
                hintText: '例如：现在开始热身',
                prefixIcon: Icon(Icons.record_voice_over_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _endSpeech,
              onChanged: (_) => _apply(),
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '本段结束时语音播报',
                hintText: '例如：本段结束，稍作休息（留空则播报默认提示）',
                prefixIcon: Icon(Icons.record_voice_over_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _interval,
              onChanged: (_) => _apply(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '段内报时间隔',
                hintText: '每隔多少秒播报一次剩余时间',
                border: OutlineInputBorder(),
                suffixText: '秒',
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '填 0 表示本段不进行周期性报时。',
              style: TextStyle(fontSize: 12, color: color.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _gap,
              onChanged: (_) => _apply(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '本段结束后的等待时间',
                hintText: '默认 10 秒，填 0 则立即开始下一段',
                border: OutlineInputBorder(),
                suffixText: '秒',
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: widget.onDelete,
              icon: const Icon(Icons.delete_outline),
              label: const Text('删除本段'),
              style: OutlinedButton.styleFrom(
                foregroundColor: color.error,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
