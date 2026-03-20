import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../providers/template_provider.dart';

class TemplateDetailScreen extends ConsumerWidget {
  final String templateId;

  const TemplateDetailScreen({super.key, required this.templateId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = int.tryParse(templateId);
    if (id == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('无效的模板 ID')),
      );
    }

    final templateAsync = ref.watch(templateDetailProvider(id));

    return templateAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(err.toString())),
      ),
      data: (template) => Scaffold(
        appBar: AppBar(
          title: Text(template.title),
          actions: [
            IconButton(
              icon: const Icon(Icons.edit),
              onPressed: () => context.push('/templates/$id/edit'),
              tooltip: '编辑模板',
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 基本信息
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            template.isPublic
                                ? Icons.public
                                : Icons.lock_outline,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(template.isPublic ? '公开模板' : '私有模板'),
                          const Spacer(),
                          Text(
                            '作者：${template.ownerName ?? "未知"}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      if (template.description.isNotEmpty) ...[
                        const Divider(height: 16),
                        Text(template.description),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 变量列表
              if (template.variables.isNotEmpty) ...[
                Text(
                  '模板变量',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: template.variables.map((v) {
                    return Chip(
                      label: Text('{{$v}}'),
                      backgroundColor:
                          Theme.of(context).colorScheme.secondaryContainer,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
              ],

              // Markdown 预览
              Text(
                '模板内容',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Markdown(
                  data: template.content,
                  selectable: true,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                ),
              ),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push(
            '/lesson-plans/create?templateId=$id',
          ),
          icon: const Icon(Icons.add),
          label: const Text('使用此模板'),
        ),
      ),
    );
  }
}
