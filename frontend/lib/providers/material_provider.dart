import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/constants.dart';
import '../core/di.dart';
import '../models/material.dart';
import '../services/api_client.dart';

// ── 筛选条件 ─────────────────────────────────────────────────────

class MaterialFilter {
  final String search;
  final String subject;
  final String grade;

  const MaterialFilter({
    this.search = '',
    this.subject = '',
    this.grade = '',
  });

  MaterialFilter copyWith({String? search, String? subject, String? grade}) =>
      MaterialFilter(
        search: search ?? this.search,
        subject: subject ?? this.subject,
        grade: grade ?? this.grade,
      );
}

final materialFilterProvider =
    StateProvider<MaterialFilter>((ref) => const MaterialFilter());

// ── 列表 Provider（分页） ─────────────────────────────────────

class MaterialListNotifier
    extends AutoDisposeAsyncNotifier<List<TeachingMaterial>> {
  int _currentPage = 1;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  @override
  Future<List<TeachingMaterial>> build() async {
    _currentPage = 1;
    _hasMore = true;
    final filter = ref.watch(materialFilterProvider);
    return _fetchPage(1, filter, replace: true);
  }

  Future<List<TeachingMaterial>> _fetchPage(
    int page,
    MaterialFilter filter, {
    bool replace = false,
  }) async {
    final service = ref.read(materialServiceProvider);
    final resp = await service.getMaterials(
      page: page,
      size: AppConstants.kPageSize,
      search: filter.search,
      subject: filter.subject,
      grade: filter.grade,
    );

    _hasMore = resp.hasMore;
    _currentPage = page;

    if (replace) return resp.items;

    final current = state.valueOrNull ?? [];
    return [...current, ...resp.items];
  }

  Future<void> loadMore() async {
    if (!_hasMore || _isLoadingMore) return;
    _isLoadingMore = true;
    try {
      final filter = ref.read(materialFilterProvider);
      final items = await _fetchPage(_currentPage + 1, filter);
      state = AsyncValue.data(items);
    } on ApiException catch (e) {
      // loadMore 失败不覆盖列表状态，仅记录
    } finally {
      _isLoadingMore = false;
    }
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
  }

  bool get hasMore => _hasMore;
}

final materialListProvider =
    AutoDisposeAsyncNotifierProvider<MaterialListNotifier, List<TeachingMaterial>>(
        MaterialListNotifier.new);

// ── 单个教材 Provider ─────────────────────────────────────────

final materialDetailProvider =
    FutureProvider.autoDispose.family<TeachingMaterial, int>((ref, id) async {
  final service = ref.read(materialServiceProvider);
  return service.getMaterial(id);
});
