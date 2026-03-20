import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:go_router/go_router.dart';
import '../../core/router.dart';
import '../../providers/lesson_plan_provider.dart';

class LessonPlanDetailScreen extends ConsumerStatefulWidget {
  final String planId;
  const LessonPlanDetailScreen({super.key, required this.planId});

  @override
  ConsumerState<LessonPlanDetailScreen> createState() =>
      _LessonPlanDetailScreenState();
}

class _LessonPlanDetailScreenState
    extends ConsumerState<LessonPlanDetailScreen> {
  bool _editing = false;
  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController();
    _contentCtrl = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(lessonPlanNotifierProvider.notifier).loadDetail(widget.planId);
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  void _enterEdit(plan) {
    _titleCtrl.text = plan.title;
    _contentCtrl.text = plan.content ?? '';
    setState(() => _editing = true);
  }

  Future<void> _saveEdit() async {
    try {
      await ref.read(lessonPlanNotifierProvider.notifier).updateLessonPlan(
            id: widget.planId,
            title: _titleCtrl.text.trim(),
            content: _contentCtrl.text,
          );
      if (mounted) setState(() => _editing = false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('保存失败：$e')));
      }
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除教案'),
        content: const Text('确定要删除这个教案吗？此操作不可恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(lessonPlanNotifierProvider.notifier)
          .deleteLessonPlan(widget.planId);
      if (mounted) context.go(AppRoutes.lessonPlans);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lessonPlanNotifierProvider);
    final plan = state.currentPlan;

    if (state.isLoadingDetail) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (plan == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('教案不存在或已删除')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? '编辑教案' : plan.title),
        actions: [
          if (!_editing) ...[
            IconButton(
              icon: const Icon(Icons.file_download_outlined),
              tooltip: '导出',
              onPressed: () =>
                  context.go('${AppRoutes.lessonPlans}/${widget.planId}/export'),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: '编辑',
              onPressed: () => _enterEdit(plan),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: '删除',
              onPressed: _delete,
            ),
          ] else ...[
            TextButton(
                onPressed: () => setState(() => _editing = false),
                child: const Text('取消')),
            FilledButton(onPressed: _saveEdit, child: const Text('保存')),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: _editing
          ? _buildEditor()
          : _buildPreview(plan),
    );
  }

  Widget _buildPreview(plan) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (plan.aiGenerated == true)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, size: 16),
                const SizedBox(width: 8),
                Text('由 AI 生成（${plan.aiModel ?? '未知模型'}）',
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        Expanded(
          child: Markdown(
            data: plan.content ?? '（暂无内容）',
            padding: const EdgeInsets.all(16),
          ),
        ),
      ],
    );
  }

  Widget _buildEditor() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: '标题',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TextField(
              controller: _contentCtrl,
              maxLines: null,
              expands: true,
              decoration: const InputDecoration(
                labelText: 'Markdown 内容',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
