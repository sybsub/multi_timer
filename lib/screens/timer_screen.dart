import 'package:flutter/material.dart';

import '../controllers/timer_controller.dart';
import '../models/routine.dart';
import '../services/service_locator.dart';
import '../utils.dart';
import '../widgets/app_theme.dart';

class TimerScreen extends StatefulWidget {
  final Routine routine;

  const TimerScreen({super.key, required this.routine});

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  late final TimerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TimerController(ttsService, feedbackService);
    _controller.addListener(_onControllerChanged);
    _controller.start(widget.routine);
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    ttsService.stop();
    super.dispose();
  }

  Future<void> _confirmExit() async {
    if (_controller.isFinished) {
      await _controller.stop();
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('结束计时？'),
        content: const Text('当前进度将丢失，确定要退出吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('继续计时'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('结束并退出'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _controller.stop();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmRestart() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重新开始？'),
        content: const Text('将从第一段重新计时。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('重新开始'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _controller.restart();
  }

  @override
  Widget build(BuildContext context) {
    return PageBackdrop(
      child: PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            _controller.currentSegment == null
                ? '计时中'
                : '第 ${_controller.currentIndex + 1} / ${_controller.segmentCount} 段 · '
                    '${_controller.currentSegment!.name}',
          ),
          leading: IconButton(
            tooltip: '退出',
            icon: const Icon(Icons.close),
            onPressed: _confirmExit,
          ),
          actions: [
            IconButton(
              tooltip: '重新开始',
              icon: const Icon(Icons.restart_alt),
              onPressed: _controller.isFinished ? null : _confirmRestart,
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final landscape =
                MediaQuery.of(context).orientation == Orientation.landscape;
            final wide = landscape || constraints.maxWidth >= 900;
            final clockPane = _buildClockPane(wide, landscape: landscape);
            final controlPane = _buildControlPane();
            if (wide) {
              final controlWidth = landscape && constraints.maxWidth < 1000
                  ? 260.0
                  : 340.0;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: Center(child: SingleChildScrollView(child: clockPane)),
                  ),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: controlWidth,
                    child: SingleChildScrollView(child: controlPane),
                  ),
                ],
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  clockPane,
                  const SizedBox(height: 12),
                  controlPane,
                ],
              ),
            );
          },
        ),
      ),
      ),
    );
  }

  Widget _buildClockPane(bool wide, {bool landscape = false}) {
    final controller = _controller;
    final color = Theme.of(context).colorScheme;
    final segment = controller.currentSegment;
    final displaySeconds = controller.isGap
        ? controller.gapRemainingSeconds
        : controller.remainingSeconds;
    final double clockSize = landscape
        ? (wide ? 96 : 84)
        : (wide ? 132 : 92);

    return Padding(
      padding: EdgeInsets.all(landscape ? 12 : 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: color.secondaryContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              controller.statusText,
              style: TextStyle(
                color: color.onSecondaryContainer,
                fontSize: 13,
              ),
            ),
          ),
          SizedBox(height: landscape ? 10 : 18),
          if (segment != null)
            Text(
              segment.name,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          if (controller.isGap && controller.nextSegment != null) ...[
            const SizedBox(height: 6),
            Text(
              '即将开始：${controller.nextSegment!.name}',
              style: TextStyle(color: color.onSurfaceVariant),
            ),
          ],
          SizedBox(height: landscape ? 6 : 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatClock(displaySeconds),
              style: TextStyle(
                fontSize: clockSize,
                fontWeight: FontWeight.w300,
                color: color.primary,
              ),
            ),
          ),
          SizedBox(height: landscape ? 14 : 28),
          _progress('本段进度', controller.segmentProgress),
          SizedBox(height: landscape ? 10 : 18),
          _progress(
            '总进度 · 第 ${controller.currentIndex + 1} / '
            '${controller.segmentCount} 段',
            controller.totalProgress,
          ),
        ],
      ),
    );
  }

  Widget _progress(String label, double value) {
    final color = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, style: TextStyle(color: color.onSurfaceVariant, fontSize: 13)),
            const Spacer(),
            Text('${(value * 100).round()}%',
                style: TextStyle(color: color.onSurfaceVariant, fontSize: 13)),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: value,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }

  Widget _buildControlPane() {
    final controller = _controller;
    final color = Theme.of(context).colorScheme;
    final canControl = controller.isRunning ||
        controller.isPaused ||
        controller.isGap;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '控制',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: controller.isRunning
                    ? controller.pause
                    : (controller.isPaused ? controller.resume : null),
                icon: Icon(controller.isPaused ? Icons.play_arrow : Icons.pause),
                label: Text(controller.isPaused ? '继续' : '暂停'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: canControl ? controller.skip : null,
                icon: const Icon(Icons.skip_next),
                label: const Text('跳过本段'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: controller.isFinished ? null : _confirmRestart,
                icon: const Icon(Icons.restart_alt),
                label: const Text('重新开始'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _confirmExit,
                icon: const Icon(Icons.close),
                label: const Text('退出'),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                '全部 ${controller.segmentCount} 段',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(controller.segmentCount, (index) {
                  final done = index < controller.currentIndex ||
                      controller.isFinished;
                  final active = index == controller.currentIndex &&
                      !controller.isFinished;
                  final background = active
                      ? color.primaryContainer
                      : (done ? color.surfaceContainerHighest : color.surface);
                  final foreground = active
                      ? color.onPrimaryContainer
                      : color.onSurfaceVariant;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: background,
                      border: Border.all(
                        color: active ? color.primary : color.outlineVariant,
                        width: active ? 1.5 : 0.5,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (done)
                          Icon(Icons.check, size: 14, color: color.primary)
                        else
                          Text('${index + 1}',
                              style: TextStyle(fontSize: 12, color: foreground)),
                        const SizedBox(width: 5),
                        Text(
                          widget.routine.segments[index].name,
                          style: TextStyle(fontSize: 12, color: foreground),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
