import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../models/lesson_plan.dart';
import '../../providers/lesson_plan_provider.dart';

class LessonPlanListScreen extends ConsumerStatefulWidget {
  const LessonPlanListScreen({super.key});

  @override
  ConsumerState<LessonPlanListScreen> createState() =>
      _LessonPlanListScreenState();
}

class _LessonPlanListScreenState
    extends ConsumerState<LessonPlanListScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 200) {
      ref.read(lessonPlanListProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final plansAsync = ref.watch(lessonPlanListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的教案'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/lesson-plans/create'),
        icon: const Icon(Icons.add),
        label: const Text('新建教案'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              controller: _searchCtrl,
              hintText: '搜索教案...',
              leading: const Icon(Icons.search),
              trailing: [
                if (_searchCtrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchCtrl.clear();
                      ref
                          .read(lessonPlanListProvider.notifier)
                          .setSearch('');
                    },
                  ),
              ],
              onSubmitted: (v) =>
                  ref.read(lessonPlanListProvider.notifier).setSearch(v),
            ),
          ),
          Expanded(
            child: plansAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline,
                        size: 64, color: Colors.red),
                    const SizedBox(height: 16),
                    Text(err.toString()),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () =>
                          ref.read(lessonPlanListProvider.notifier).refresh(),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
              data: (plans) {
                if (plans.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.description_outlined,
                            size: 64,
                            color: Theme.of(context).colorScheme.outline),
                        const SizedBox(height: 16),
                        const Text('还没有教案，点击右下角开始创建'),
                      ],
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(lessonPlanListProvider.notifier).refresh(),
                  child: ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    itemCount: plans.length + 1,
                    itemBuilder: (context, index) {
                      if (index == plans.length) {
                        return ref
                                .read(lessonPlanListProvider.notifier)
                                .hasMore
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child:
                                    Center(child: CircularProgressIndicator()),
                              )
                            : const SizedBox.shrink();
                      }
                      return _LessonPlanCard(plan: plans[index]);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LessonPlanCard extends StatelessWidget {
  final LessonPlan plan;

  const _LessonPlanCard({required this.plan});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/lesson-plans/${plan.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      plan.title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Chip(
                    label: Text(plan.status == 'completed' ? '已完成' : '草稿'),
                    backgroundColor: plan.status == 'completed'
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surfaceContainerHighest,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (plan.templateTitle != null) ...[
                    const Icon(Icons.dashboard_customize_outlined, size: 14),
                    const SizedBox(width: 4),
                    Text(plan.templateTitle!,
                        style: theme.textTheme.labelSmall),
                    const SizedBox(width: 12),
                  ],
                  if (plan.materialTitle != null) ...[
                    const Icon(Icons.library_books_outlined, size: 14),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        plan.materialTitle!,
                        style: theme.textTheme.labelSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '更新于 ${_formatDate(plan.updatedAt)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}
