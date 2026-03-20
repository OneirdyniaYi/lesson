import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/lesson_plan_provider.dart';
import '../../providers/lesson_plan_notifier_provider.dart';

class SiteConfigScreen extends ConsumerStatefulWidget {
  const SiteConfigScreen({super.key});

  @override
  ConsumerState<SiteConfigScreen> createState() => _SiteConfigScreenState();
}

class _SiteConfigScreenState extends ConsumerState<SiteConfigScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(lessonPlanNotifierProvider.notifier).loadSiteConfigs();
    });
  }

  void _showEditDialog([SiteConfigVM? config]) {
    final nameCtrl = TextEditingController(text: config?.name ?? '');
    final urlCtrl = TextEditingController(text: config?.baseUrl ?? '');
    final descCtrl = TextEditingController(text: config?.description ?? '');
    final selectorsCtrl = TextEditingController(
        text: config != null
            ? const JsonEncoder.withIndent('  ').convert(config.selectors)
            : '{\n  "_platform": "pointhouse",\n  "_api_base": "https://www.pointhouse.cn",\n  "_login": {\n    "username": "",\n    "password": "",\n    "wait_after": 4\n  }\n}');

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(config == null ? '添加网站配置' : '编辑网站配置'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '名称 *', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(labelText: '目标URL *', border: OutlineInputBorder(), hintText: 'https://example.com/textbooks'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: '描述', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: selectorsCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: '选择器配置（JSON）',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(context);
              await ref.read(lessonPlanNotifierProvider.notifier).saveSiteConfig(
                    id: config?.id,
                    name: nameCtrl.text.trim(),
                    baseUrl: urlCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    selectorsJson: selectorsCtrl.text,
                  );
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(lessonPlanNotifierProvider);
    final configs = state.siteConfigs;

    return Scaffold(
      appBar: AppBar(
        title: const Text('网站配置'),
        actions: [
          FilledButton.icon(
            onPressed: () => _showEditDialog(),
            icon: const Icon(Icons.add),
            label: const Text('添加'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: state.isLoadingSiteConfigs
          ? const Center(child: CircularProgressIndicator())
          : configs.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.language, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('还没有网站配置，点击右上角添加'),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: configs.length,
                  itemBuilder: (_, i) {
                    final cfg = configs[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: cfg.isActive ? Colors.teal.shade100 : Colors.grey.shade200,
                          child: Icon(Icons.language, color: cfg.isActive ? Colors.teal : Colors.grey),
                        ),
                        title: Text(cfg.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(cfg.baseUrl, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: cfg.isActive,
                              onChanged: (v) => ref.read(lessonPlanNotifierProvider.notifier).toggleSiteConfig(cfg.id, v),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _showEditDialog(cfg),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (_) => AlertDialog(
                                    title: const Text('删除配置'),
                                    content: Text('确定删除「${cfg.name}」？'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
                                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('删除')),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  ref.read(lessonPlanNotifierProvider.notifier).deleteSiteConfig(cfg.id);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
