import 'package:dio/dio.dart';
import '../models/template.dart';
import 'api_client.dart';

class TemplateService {
  final Dio _dio;

  TemplateService(this._dio);

  Future<TemplateListResponse> getTemplates({
    int page = 1,
    int size = 20,
    bool? myOnly,
    String? search,
  }) async {
    try {
      final resp = await _dio.get(
        '/templates',
        queryParameters: {
          'page': page,
          'size': size,
          if (myOnly == true) 'my_only': true,
          if (search != null && search.isNotEmpty) 'search': search,
        },
      );
      return TemplateListResponse.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<LessonTemplate> getTemplate(int id) async {
    try {
      final resp = await _dio.get('/templates/$id');
      return LessonTemplate.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<LessonTemplate> createTemplate(TemplateCreateRequest request) async {
    try {
      final resp = await _dio.post('/templates', data: request.toJson());
      return LessonTemplate.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<LessonTemplate> updateTemplate(
      int id, TemplateCreateRequest request) async {
    try {
      final resp = await _dio.put('/templates/$id', data: request.toJson());
      return LessonTemplate.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> deleteTemplate(int id) async {
    try {
      await _dio.delete('/templates/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// 从 Markdown 内容中解析 {{变量名}} 列表
  static List<String> extractVariables(String content) {
    final regex = RegExp(r'\{\{(\w+)\}\}');
    final matches = regex.allMatches(content);
    final vars = <String>{};
    for (final m in matches) {
      if (m.group(1) != null) vars.add(m.group(1)!);
    }
    return vars.toList();
  }
}
