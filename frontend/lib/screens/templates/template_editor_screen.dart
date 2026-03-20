import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/template_provider.dart';
import '../../services/template_service.dart';
import '../../services/api_client.dart';

class TemplateEditorScreen extends ConsumerStatefulWidget {
  final String? templateId;

  const TemplateEditorScreen({super.key, required this.templateId});

  @override
  ConsumerState<TemplateEditorScreen> createState() =>
      _TemplateEditorScreenState();
}

class _TemplateEditorScreenState extends ConsumerState<TemplateEditorScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  bool _isPublic = false;
  bool _isPreview = false;
  bool _isLoading = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _contentCtrl.addListener(_onContentChanged);
    if (widget.templateId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadTemplate());
    }
  }

  void _onContentChanged() => setState(() {}); // 触发预览重建

  Future<void> _loadTemplate() async {
    if (_loaded) return;
    final id = int.tryParse(widget.templateId!);
    if (id == null) return;

    final templateAsync = ref.read(templateDetailProvider(id));
    templateAsync.whenData((t) {
      _titleCtrl.text = t.title;
      _descCtrl.text = t.description;
      _contentCtrl.text = t.content;
      _isPublic = t.isPublic;
      _loaded = true;
      setState(() {});
    });

    if (templateAsync.isLoading) {
      // 等待加载完成后再填充
      ref.listenManual(templateDetailProvider(id), (_, next) {
        next.whenData((t) {
          if (!_loaded) {
            _titleCtrl.text = t.title;
            _descCtrl.text = t.description;
            _contentCtrl.text = t.content;
            _isPublic = t.isPublic;
            _loaded = true;
            setState(() {});
          }
        });
      });
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  List<String> get _variables =>
      TemplateService.extractVariables(_contentCtrl.text);

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['md', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;

    final bytes = result.files.first.bytes;
    String content;
    if (bytes != null) {
      content = String.fromCharCodes(bytes);
    } else if (result.files.first.path != null) {
      content = await File(result.files.first.path!).readAsString();
    } else {
      return;
    }

    _contentCtrl.text = content;
    setState(() {});
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写模板标题')),
      );
      return;
    }
    if (_contentCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写模板内容')),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final id = widget.templateId != null
          ? int.tryParse(widget.templateId!)
          : null;
      await ref.read(templateEditorProvider.notifier).save(
            templateId: id,
            title: _titleCtrl.text.trim(),
            content: _contentCtrl.text,
            description: _descCtrl.text.trim(),
            isPublic: _isPublic,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('保存成功')),
        );
        context.pop();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 800;
    final title =
        widget.templateId == null ? '新建模板' : '编辑模板';

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (!isWide)
            IconButton(
              icon: Icon(_isPreview
                  ? Icons.edit_outlined
                  : Icons.preview_outlined),
              onPressed: () => setState(() => _isPreview = !_isPreview),
              tooltip: _isPreview ? '切换编辑' : '切换预览',
            ),
          IconButton(
            icon: const Icon(Icons.upload_file),
            onPressed: _pickFile,
            tooltip: '导入 .md 文件',
          ),
          FilledButton.icon(
            onPressed: _isLoading ? null : _save,
            icon: _isLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save),
            label: const Text('保存'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // 标题 + 配置行
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _titleCtrl,
                        decoration: const InputDecoration(
                          labelText: '模板标题',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Row(
                      children: [
                        const Text('公开'),
                        Switch(
                          value: _isPublic,
                          onChanged: (v) => setState(() => _isPublic = v),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _descCtrl,
                  decoration: const InputDecoration(
                    labelText: '描述（可选）',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 1,
                ),
              ],
            ),
          ),

          // 变量预览
          if (_variables.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  const Text('检测到变量：'),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      children: _variables.map((v) {
                        return Chip(
                          label: Text('{{$v}}'),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .secondaryContainer,
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),
          const Divider(height: 1),

          // 编辑 / 预览区域
          Expanded(
            child: isWide
                ? Row(
                    children: [
                      Expanded(
                        child: _Editor(controller: _contentCtrl),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: _Preview(content: _contentCtrl.text),
                      ),
                    ],
                  )
                : _isPreview
                    ? _Preview(content: _contentCtrl.text)
                    : _Editor(controller: _contentCtrl),
          ),
        ],
      ),
    );
  }
}

class _Editor extends StatelessWidget {
  final TextEditingController controller;

  const _Editor({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: TextField(
        controller: controller,
        maxLines: null,
        expands: true,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
        decoration: const InputDecoration(
          hintText: '在此输入 Markdown 内容...\n使用 {{变量名}} 表示需要填写的变量',
          border: InputBorder.none,
          contentPadding: EdgeInsets.all(16),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  final String content;

  const _Preview({required this.content});

  @override
  Widget build(BuildContext context) {
    if (content.isEmpty) {
      return Center(
        child: Text(
          '预览区域',
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      );
    }
    return Markdown(
      data: content,
      selectable: true,
      padding: const EdgeInsets.all(16),
    );
  }
}
