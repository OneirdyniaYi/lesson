import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants.dart';
import '../../core/router.dart';
import '../../models/material.dart';
import '../../providers/material_provider.dart';

class MaterialListScreen extends ConsumerStatefulWidget {
  const MaterialListScreen({super.key});

  @override
  ConsumerState<MaterialListScreen> createState() => _MaterialListScreenState();
}

class _MaterialListScreenState extends ConsumerState<MaterialListScreen> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  String _selectedSubject = '';
  String _selectedGrade = '';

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
      ref.read(materialListProvider.notifier).loadMore();
    }
  }

  void _applyFilter() {
    ref.read(materialFilterProvider.notifier).state = MaterialFilter(
      search: _searchCtrl.text.trim(),
      subject: _selectedSubject,
      grade: _selectedGrade,
    );
  }

  @override
  Widget build(BuildContext context) {
    final materialsAsync = ref.watch(materialListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('教材库'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showFilterSheet(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              controller: _searchCtrl,
              hintText: '搜索教材标题、科目...',
              leading: const Icon(Icons.search),
              trailing: [
                if (_searchCtrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _searchCtrl.clear();
                      _applyFilter();
                    },
                  ),
              ],
              onSubmitted: (_) => _applyFilter(),
              onChanged: (v) {
                if (v.isEmpty) _applyFilter();
              },
            ),
          ),
          if (_selectedSubject.isNotEmpty || _selectedGrade.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  if (_selectedSubject.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Chip(
                        label: Text(_selectedSubject),
                        deleteIcon: const Icon(Icons.close, size: 16),
                        onDeleted: () {
                          _selectedSubject = '';
                          _applyFilter();
                        },
                      ),
                    ),
                  if (_selectedGrade.isNotEmpty)
                    Chip(
                      label: Text(_selectedGrade),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () {
                        _selectedGrade = '';
                        _applyFilter();
                      },
                    ),
                ],
              ),
            ),
          Expanded(
            child: materialsAsync.when(
              loading: () => const _MaterialListSkeleton(),
              error: (err, _) => _ErrorView(
                message: err.toString(),
                onRetry: () =>
                    ref.read(materialListProvider.notifier).refresh(),
              ),
              data: (materials) {
                if (materials.isEmpty) {
                  return const _EmptyView(message: '暂无教材，请先让管理员添加教材');
                }
                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(materialListProvider.notifier).refresh(),
                  child: ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    itemCount: materials.length + 1,
                    itemBuilder: (context, index) {
                      if (index == materials.length) {
                        return ref
                                    .read(materialListProvider.notifier)
                                    .hasMore
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(
                                    child: CircularProgressIndicator()),
                              )
                            : const SizedBox.shrink();
                      }
                      return _MaterialCard(material: materials[index]);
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

  void _showFilterSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => _FilterSheet(
        selectedSubject: _selectedSubject,
        selectedGrade: _selectedGrade,
        onApply: (subject, grade) {
          setState(() {
            _selectedSubject = subject;
            _selectedGrade = grade;
          });
          _applyFilter();
          Navigator.pop(ctx);
        },
      ),
    );
  }
}

class _MaterialCard extends StatelessWidget {
  final TeachingMaterial material;

  const _MaterialCard({required this.material});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push(
          '/materials/${material.id}',
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      material.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Chip(
                    label: Text(material.subject),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.school_outlined, size: 16),
                  const SizedBox(width: 4),
                  Text(material.grade),
                  const SizedBox(width: 16),
                  if (material.description != null) ...[
                    const Icon(Icons.info_outline, size: 16),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        material.description!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  final String selectedSubject;
  final String selectedGrade;
  final void Function(String subject, String grade) onApply;

  const _FilterSheet({
    required this.selectedSubject,
    required this.selectedGrade,
    required this.onApply,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String _subject;
  late String _grade;

  @override
  void initState() {
    super.initState();
    _subject = widget.selectedSubject;
    _grade = widget.selectedGrade;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('筛选', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Text('科目', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AppConstants.kSubjects.map((s) {
              return FilterChip(
                label: Text(s),
                selected: _subject == s,
                onSelected: (v) => setState(() => _subject = v ? s : ''),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Text('年级', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: AppConstants.kGrades.map((g) {
              return FilterChip(
                label: Text(g),
                selected: _grade == g,
                onSelected: (v) => setState(() => _grade = v ? g : ''),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => widget.onApply('', ''),
                  child: const Text('清除筛选'),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FilledButton(
                  onPressed: () => widget.onApply(_subject, _grade),
                  child: const Text('应用'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── 通用 Widget ──────────────────────────────────────────────

class _MaterialListSkeleton extends StatelessWidget {
  const _MaterialListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: 6,
      itemBuilder: (_, __) => const _SkeletonCard(),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(height: 20, width: 200, color: color),
            const SizedBox(height: 12),
            Container(height: 16, width: 120, color: color),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  final String message;
  const _EmptyView({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined,
              size: 64, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 16),
          Text(message,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline,
                size: 64, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}
