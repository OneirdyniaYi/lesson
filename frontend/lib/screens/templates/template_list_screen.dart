import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/template.dart';
import '../../providers/template_provider.dart';

class TemplateListScreen extends ConsumerStatefulWidget {
  const TemplateListScreen({super.key});

  @override
  ConsumerState<TemplateListScreen> createState() => _TemplateListScreenState();
}

class _TemplateListScreenState extends ConsumerState<TemplateListScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        ref.read(templateFilterProvider.notifier).state =
            ref.read(templateFilterProvider).copyWith(
                  myOnly: _tabController.index == 1,
                );
      }
    });
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 200) {
      ref.read(templateListProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(templateListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('模板'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: '全部模板'),
            Tab(text: '我的模板'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/templates/create'),
        icon: const Icon(Icons.add),
        label: const Text('新建模板'),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _TemplateListView(
            templatesAsync: templatesAsync,
            scrollCtrl: _scrollCtrl,
            onRetry: () => ref.read(templateListProvider.notifier).refresh(),
            hasMore: ref.watch(
                templateListProvider.notifier.select((n) => n.hasMore)),
          ),
          _TemplateListView(
            templatesAsync: templatesAsync,
            scrollCtrl: _scrollCtrl,
            onRetry: () => ref.read(templateListProvider.notifier).refresh(),
            hasMore: ref.watch(
                templateListProvider.notifier.select((n) => n.hasMore)),
          ),
        ],
      ),
    );
  }
}

class _TemplateListView extends StatelessWidget {
  final AsyncValue<List<LessonTemplate>> templatesAsync;
  final ScrollController scrollCtrl;
  final VoidCallback onRetry;
  final bool hasMore;

  const _TemplateListView({
    required this.templatesAsync,
    required this.scrollCtrl,
    required this.onRetry,
    required this.hasMore,
  });

  @override
  Widget build(BuildContext context) {
    return templatesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(err.toString()),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
      data: (templates) {
        if (templates.isEmpty) {
          return const Center(child: Text('暂无模板'));
        }
        return RefreshIndicator(
          onRefresh: () async => onRetry(),
          child: ListView.builder(
            controller: scrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: templates.length + 1,
            itemBuilder: (context, index) {
              if (index == templates.length) {
                return hasMore
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : const SizedBox.shrink();
              }
              return _TemplateCard(template: templates[index]);
            },
          ),
        );
      },
    );
  }
}

class _TemplateCard extends StatelessWidget {
  final LessonTemplate template;

  const _TemplateCard({required this.template});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/templates/${template.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      template.title,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (template.isPublic)
                    const Chip(label: Text('公开'), visualDensity: VisualDensity.compact)
                  else
                    Chip(
                      label: const Text('私有'),
                      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (template.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  template.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (template.variables.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: template.variables.take(5).map((v) {
                    return Chip(
                      label: Text('{{$v}}'),
                      visualDensity: VisualDensity.compact,
                      backgroundColor:
                          Theme.of(context).colorScheme.secondaryContainer,
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.person_outline,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text(
                    template.ownerName ?? '未知',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    onPressed: () =>
                        context.push('/templates/${template.id}/edit'),
                    tooltip: '编辑',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
