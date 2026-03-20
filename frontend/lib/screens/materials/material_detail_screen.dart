import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/router.dart';
import '../../providers/material_provider.dart';

class MaterialDetailScreen extends ConsumerWidget {
  final String materialId;

  const MaterialDetailScreen({super.key, required this.materialId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = int.tryParse(materialId);
    if (id == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('无效的教材 ID')),
      );
    }

    final materialAsync = ref.watch(materialDetailProvider(id));

    return materialAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(err.toString(), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => ref.invalidate(materialDetailProvider(id)),
                icon: const Icon(Icons.refresh),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      ),
      data: (material) => Scaffold(
        appBar: AppBar(
          title: Text(material.title),
          actions: [
            Chip(
              label: Text(material.subject),
              avatar: const Icon(Icons.subject, size: 16),
            ),
            const SizedBox(width: 8),
            Chip(
              label: Text(material.grade),
              avatar: const Icon(Icons.school, size: 16),
            ),
            const SizedBox(width: 8),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push(
            '${AppRoutes.lessonPlans}/create?materialId=$id',
          ),
          icon: const Icon(Icons.add),
          label: const Text('基于此教材生成教案'),
        ),
        body: Markdown(
          data: material.content,
          selectable: true,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
            h1: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
            h2: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
            p: Theme.of(context).textTheme.bodyLarge,
            blockquoteDecoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest,
              borderRadius: BorderRadius.circular(4),
              border: Border(
                left: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 4,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
