import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants.dart';
import '../core/di.dart';
import '../models/lesson_plan.dart';
import '../services/api_client.dart';

// ── 列表 Notifier ─────────────────────────────────────────────

class LessonPlanListNotifier
    extends AutoDisposeAsyncNotifier<List<LessonPlan>> {
  int _currentPage = 1;
  bool _hasMore = true;
  String _search = '';

  @override
  Future<List<LessonPlan>> build() async {
    _currentPage = 1;
    _hasMore = true;
    return _fetchPage(1, replace: true);
  }

  Future<List<LessonPlan>> _fetchPage(int page, {bool replace = false}) async {
    final service = ref.read(lessonPlanServiceProvider);
    final resp = await service.getLessonPlans(
      page: page,
      size: AppConstants.kPageSize,
      search: _search.isEmpty ? null : _search,
    );

    _hasMore = resp.hasMore;
    _currentPage = page;

    if (replace) return resp.items;
    final current = state.valueOrNull ?? [];
    return [...current, ...resp.items];
  }

  Future<void> loadMore() async {
    if (!_hasMore) return;
    final items = await _fetchPage(_currentPage + 1);
    state = AsyncValue.data(items);
  }

  Future<void> setSearch(String query) async {
    _search = query;
    ref.invalidateSelf();
  }

  Future<void> refresh() async => ref.invalidateSelf();
  bool get hasMore => _hasMore;
}

final lessonPlanListProvider = AutoDisposeAsyncNotifierProvider<
    LessonPlanListNotifier, List<LessonPlan>>(LessonPlanListNotifier.new);

// ── 单个教案 ─────────────────────────────────────────────────

final lessonPlanDetailProvider =
    FutureProvider.autoDispose.family<LessonPlan, int>((ref, id) async {
  final service = ref.read(lessonPlanServiceProvider);
  return service.getLessonPlan(id);
});

// ── AI 生成状态 ───────────────────────────────────────────────

class LessonPlanGenerateState {
  final bool isGenerating;
  final String content;
  final String? error;

  const LessonPlanGenerateState({
    this.isGenerating = false,
    this.content = '',
    this.error,
  });

  LessonPlanGenerateState copyWith({
    bool? isGenerating,
    String? content,
    String? error,
  }) =>
      LessonPlanGenerateState(
        isGenerating: isGenerating ?? this.isGenerating,
        content: content ?? this.content,
        error: error,
      );
}

class LessonPlanCreateNotifier
    extends AutoDisposeNotifier<LessonPlanGenerateState> {
  @override
  LessonPlanGenerateState build() => const LessonPlanGenerateState();

  Future<LessonPlan?> createSimple(LessonPlanCreateRequest request) async {
    state = state.copyWith(isGenerating: true);
    try {
      final service = ref.read(lessonPlanServiceProvider);
      final plan = await service.createLessonPlan(request);
      state = state.copyWith(
        isGenerating: false,
        content: plan.content,
      );
      return plan;
    } on ApiException catch (e) {
      state = state.copyWith(isGenerating: false, error: e.message);
      return null;
    }
  }

  Future<LessonPlan?> createWithAi(LessonPlanCreateRequest request) async {
    state = const LessonPlanGenerateState(isGenerating: true, content: '');
    try {
      final service = ref.read(lessonPlanServiceProvider);
      final buffer = StringBuffer();

      await for (final chunk in service.generateWithAi(request)) {
        buffer.write(chunk);
        state = state.copyWith(content: buffer.toString());
      }

      // 生成完成后保存
      final saved = await service.createLessonPlan(
        LessonPlanCreateRequest(
          title: request.title,
          templateId: request.templateId,
          materialId: request.materialId,
          variables: request.variables,
          useAi: false, // 已生成，直接存储内容
        ),
      );

      state = state.copyWith(isGenerating: false);
      return saved;
    } on ApiException catch (e) {
      state = state.copyWith(isGenerating: false, error: e.message);
      return null;
    }
  }

  void reset() => state = const LessonPlanGenerateState();
}

final lessonPlanCreateProvider =
    AutoDisposeNotifierProvider<LessonPlanCreateNotifier,
        LessonPlanGenerateState>(LessonPlanCreateNotifier.new);

// Re-export unified notifier
export 'lesson_plan_notifier_provider.dart';
