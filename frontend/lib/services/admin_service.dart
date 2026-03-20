import 'dart:convert';
import 'package:dio/dio.dart';
import '../models/user.dart';
import '../models/site_config.dart';
import 'api_client.dart';

class AdminService {
  final Dio _dio;

  AdminService(this._dio);

  // ── 用户管理 ───────────────────────────────────────────────────

  Future<List<User>> getUsers({int page = 1, int size = 50}) async {
    try {
      final resp = await _dio.get(
        '/users',
        queryParameters: {'page': page, 'size': size},
      );
      final data = resp.data as Map<String, dynamic>;
      return (data['items'] as List<dynamic>)
          .map((e) => User.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<User> updateUserRole(int userId, String role) async {
    try {
      final resp = await _dio.patch(
        '/users/$userId',
        data: {'role': role},
      );
      return User.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── 网站配置 ───────────────────────────────────────────────────

  Future<List<SiteConfig>> getSiteConfigs() async {
    try {
      final resp = await _dio.get('/site-configs');
      return (resp.data as List<dynamic>)
          .map((e) => SiteConfig.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<SiteConfig> createSiteConfig({
    required String name,
    required String targetUrl,
    required Map<String, dynamic> cssSelectors,
  }) async {
    try {
      final resp = await _dio.post('/site-configs', data: {
        'name': name,
        'base_url': targetUrl,
        'selectors': cssSelectors,
      });
      return SiteConfig.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<SiteConfig> updateSiteConfig(
      int id, Map<String, dynamic> data) async {
    try {
      final resp = await _dio.put('/site-configs/$id', data: data);
      return SiteConfig.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> deleteSiteConfig(int id) async {
    try {
      await _dio.delete('/site-configs/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── 爬虫任务 ───────────────────────────────────────────────────

  Future<CrawlTask> startCrawl(int configId) async {
    try {
      final resp = await _dio.post('/crawler/start', queryParameters: {'site_config_id': configId});
      return CrawlTask.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<CrawlTask> getCrawlTask(int taskId) async {
    try {
      final resp = await _dio.get('/crawler/jobs/$taskId');
      return CrawlTask.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<List<CrawlTask>> getCrawlHistory({int page = 1, int size = 20}) async {
    try {
      final resp = await _dio.get('/crawler/jobs');
      return (resp.data as List<dynamic>)
          .map((e) => CrawlTask.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── 便捷方法（供 LessonPlanNotifier 使用） ─────────────────────

  Future<void> saveSiteConfig({
    int? id,
    required String name,
    required String baseUrl,
    String? description,
    required String selectorsJson,
  }) async {
    final selectors = jsonDecode(selectorsJson) as Map<String, dynamic>;
    if (id != null) {
      await updateSiteConfig(id, {
        'name': name,
        'base_url': baseUrl,
        'description': description,
        'selectors': selectors,
      });
    } else {
      await createSiteConfig(name: name, targetUrl: baseUrl, cssSelectors: selectors);
    }
  }

  Future<void> toggleSiteConfig(int id, bool active) async {
    await updateSiteConfig(id, {'is_active': active});
  }

  Future<List<Map<String, dynamic>>> getCrawlerJobs() async {
    try {
      final resp = await _dio.get('/crawler/jobs');
      return (resp.data as List<dynamic>).cast<Map<String, dynamic>>();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> startCrawler(int configId) async {
    await startCrawl(configId);
  }
}
