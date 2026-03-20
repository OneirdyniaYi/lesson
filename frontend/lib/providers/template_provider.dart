import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants.dart';
import '../core/di.dart';
import '../models/template.dart';
import '../services/api_client.dart';

// ── 筛选 ─────────────────────────────────────────────────────────

class TemplateFilter {
  final String search;
  final bool myOnly;

  const TemplateFilter({this.search = '', this.myOnly = false});

  TemplateFilter copyWith({String? search, bool? myOnly}) => TemplateFilter(
        search: search ?? this.search,
        myOnly: myOnly ?? this.myOnly,
      );
}

final templateFilterProvider =
    StateProvider<TemplateFilter>((ref) => const TemplateFilter());

// ── 列表 Notifier ─────────────────────────────────────────────

class TemplateListNotifier
    extends AutoDisposeAsyncNotifier<List<LessonTemplate>> {
  int _currentPage = 1;
  bool _hasMore = true;

  @override
  Future<List<LessonTemplate>> build() async {
    _currentPage = 1;
    _hasMore = true;
    final filter = ref.watch(templateFilterProvider);
    return _fetchPage(1, filter, replace: true);
  }

  Future<List<LessonTemplate>> _fetchPage(
    int page,
    TemplateFilter filter, {
    bool replace = false,
  }) async {
    final service = ref.read(templateServiceProvider);
    final resp = await service.getTemplates(
      page: page,
      size: AppConstants.kPageSize,
      myOnly: filter.myOnly,
      search: filter.search,
    );

    _hasMore = resp.hasMore;
    _currentPage = page;

    if (replace) return resp.items;
    final current = state.valueOrNull ?? [];
    return [...current, ...resp.items];
  }

  Future<void> loadMore() async {
    if (!_hasMore) return;
    final filter = ref.read(templateFilterProvider);
    final items = await _fetchPage(_currentPage + 1, filter);
    state = AsyncValue.data(items);
  }

  Future<void> refresh() async => ref.invalidateSelf();
  bool get hasMore => _hasMore;
}

final templateListProvider =
    AutoDisposeAsyncNotifierProvider<TemplateListNotifier, List<LessonTemplate>>(
        TemplateListNotifier.new);

// ── 单个模板 Provider ─────────────────────────────────────────

final templateDetailProvider =
    FutureProvider.autoDispose.family<LessonTemplate, int>((ref, id) async {
  final service = ref.read(templateServiceProvider);
  return service.getTemplate(id);
});

// ── 创建/更新操作 ─────────────────────────────────────────────

class TemplateEditorNotifier
    extends AutoDisposeAsyncNotifier<LessonTemplate?> {
  @override
  Future<LessonTemplate?> build() async => null;

  Future<LessonTemplate> save({
    int? templateId,
    required String title,
    required String content,
    required String description,
    required bool isPublic,
  }) async {
    state = const AsyncValue.loading();
    try {
      final service = ref.read(templateServiceProvider);
      final request = TemplateCreateRequest(
        title: title,
        content: content,
        description: description,
        isPublic: isPublic,
      );

      final result = templateId == null
          ? await service.createTemplate(request)
          : await service.updateTemplate(templateId, request);

      state = AsyncValue.data(result);
      return result;
    } on ApiException catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
      rethrow;
    }
  }
}

final templateEditorProvider =
    AutoDisposeAsyncNotifierProvider<TemplateEditorNotifier, LessonTemplate?>(
        TemplateEditorNotifier.new);
