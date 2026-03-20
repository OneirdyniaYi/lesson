import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/router.dart';
import '../../models/lesson_plan.dart';
import '../../providers/lesson_plan_provider.dart';
import 'package:intl/intl.dart';

class LessonPlanCreateScreen extends ConsumerStatefulWidget {
  final String? preselectedMaterialId;
  const LessonPlanCreateScreen({super.key, this.preselectedMaterialId});

  @override
  ConsumerState<LessonPlanCreateScreen> createState() =>
      _LessonPlanCreateScreenState();
}

class _LessonPlanCreateScreenState
    extends ConsumerState<LessonPlanCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _promptCtrl = TextEditingController();

  String? _selectedTemplateId;
  String? _selectedMaterialId;
  bool _useAi = false;
  bool _isGenerating = false;
  Map<String, TextEditingController> _varControllers = {};

  @override
  void initState() {
    super.initState();
    _selectedMaterialId = widget.preselectedMaterialId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(lessonPlanNotifierProvider.notifier).loadTemplates();
      ref.read(lessonPlanNotifierProvider.notifier).loadMaterials();
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _promptCtrl.dispose();
    for (final c in _varControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onTemplateSelected(String? templateId) {
    setState(() {
      _selectedTemplateId = templateId;
      _varControllers.clear();
    });
    if (templateId != null) {
      final tpl = ref
          .read(lessonPlanNotifierProvider)
          .templates
          .firstWhere((t) => t.id == templateId, orElse: () => throw Exception());
      for (final v in (tpl.variables ?? [])) {
        _varControllers[v] = TextEditingController();
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedTemplateId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请选择教案模板')));
      return;
    }

    final variablesData = {
      for (final e in _varControllers.entries) e.key: e.value.text,
    };

    setState(() => _isGenerating = true);
    try {
      final newPlan = await ref
          .read(lessonPlanNotifierProvider.notifier)
          .createLessonPlan(
            title: _titleCtrl.text.trim(),
            templateId: _selectedTemplateId!,
            materialId: _selectedMaterialId,
            variablesData: variablesData,
            useAi: _useAi,
            promptHint: _useAi ? _promptCtrl.text.trim() : null,
          );
      if (mounted) {
        context.go('${AppRoutes.lessonPlans}/${newPlan.id}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('生成失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lessonPlanNotifierProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('新建教案')),
      body: state.isLoadingMeta
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // 标题
                  TextFormField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      labelText: '教案标题 *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.title),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? '请输入教案标题' : null,
                  ),
                  const SizedBox(height: 16),

                  // 选择模板
                  DropdownButtonFormField<String>(
                    value: _selectedTemplateId,
                    decoration: const InputDecoration(
                      labelText: '选择教案模板 *',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.description),
                    ),
                    items: state.templates
                        .map((t) => DropdownMenuItem(
                              value: t.id,
                              child: Text(t.name),
                            ))
                        .toList(),
                    onChanged: _onTemplateSelected,
                    validator: (v) => v == null ? '请选择模板' : null,
                  ),
                  const SizedBox(height: 16),

                  // 关联教材（可选）
                  DropdownButtonFormField<String>(
                    value: _selectedMaterialId,
                    decoration: const InputDecoration(
                      labelText: '关联教材（可选）',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.book),
                    ),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('不关联教材')),
                      ...state.materials.map((m) => DropdownMenuItem(
                            value: m.id,
                            child: Text('${m.title}${m.gradeLevel != null ? ' (${m.gradeLevel})' : ''}'),
                          )),
                    ],
                    onChanged: (v) => setState(() => _selectedMaterialId = v),
                  ),
                  const SizedBox(height: 16),

                  // 模板变量填写
                  if (_varControllers.isNotEmpty) ...[
                    Text('填写模板变量',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    ..._varControllers.entries.map((e) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextFormField(
                            controller: e.value,
                            decoration: InputDecoration(
                              labelText: e.key,
                              border: const OutlineInputBorder(),
                              hintText: '请输入 ${e.key}',
                            ),
                          ),
                        )),
                    const SizedBox(height: 8),
                  ],

                  // AI 开关
                  Card(
                    child: SwitchListTile(
                      title: const Text('AI 辅助生成'),
                      subtitle: const Text('使用大模型根据模板和教材智能生成教案内容'),
                      secondary: const Icon(Icons.auto_awesome),
                      value: _useAi,
                      onChanged: (v) => setState(() => _useAi = v),
                    ),
                  ),
                  if (_useAi) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _promptCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: '额外提示（可选）',
                        border: OutlineInputBorder(),
                        hintText: '如：适合初中生，重点讲解实验步骤...',
                        prefixIcon: Icon(Icons.chat_bubble_outline),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // 提交
                  FilledButton.icon(
                    onPressed: _isGenerating ? null : _submit,
                    icon: _isGenerating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : Icon(_useAi ? Icons.auto_awesome : Icons.create),
                    label: Text(_isGenerating
                        ? '生成中...'
                        : _useAi
                            ? 'AI 生成教案'
                            : '生成教案'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
