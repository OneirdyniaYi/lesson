import 'package:dio/dio.dart';
import '../models/lesson_plan.dart';
import 'api_client.dart';

class LessonPlanService {
  final Dio _dio;

  LessonPlanService(this._dio);

  Future<LessonPlanListResponse> getLessonPlans({
    int page = 1,
    int size = 20,
    String? search,
  }) async {
    try {
      final resp = await _dio.get(
        '/lesson-plans',
        queryParameters: {
          'page': page,
          'size': size,
          if (search != null && search.isNotEmpty) 'search': search,
        },
      );
      return LessonPlanListResponse.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<LessonPlan> getLessonPlan(int id) async {
    try {
      final resp = await _dio.get('/lesson-plans/$id');
      return LessonPlan.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<LessonPlan> createLessonPlan(LessonPlanCreateRequest request) async {
    try {
      final resp = await _dio.post('/lesson-plans', data: request.toJson());
      return LessonPlan.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<LessonPlan> updateLessonPlan(
      int id, LessonPlanUpdateRequest request) async {
    try {
      final resp = await _dio.put('/lesson-plans/$id', data: request.toJson());
      return LessonPlan.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> deleteLessonPlan(int id) async {
    try {
      await _dio.delete('/lesson-plans/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// 导出教案（返回文件字节）
  Future<List<int>> exportLessonPlan(int id, String format) async {
    try {
      final resp = await _dio.get(
        '/lesson-plans/$id/export',
        queryParameters: {'format': format},
        options: Options(responseType: ResponseType.bytes),
      );
      return resp.data as List<int>;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// AI 流式生成（返回 SSE Stream）
  Stream<String> generateWithAi(LessonPlanCreateRequest request) async* {
    try {
      final resp = await _dio.post(
        '/lesson-plans/generate-stream',
        data: request.toJson(),
        options: Options(responseType: ResponseType.stream),
      );

      final stream = resp.data.stream as Stream<List<int>>;
      String buffer = '';

      await for (final chunk in stream) {
        buffer += String.fromCharCodes(chunk);
        final lines = buffer.split('\n');
        buffer = lines.removeLast(); // 保留未完整的行

        for (final line in lines) {
          if (line.startsWith('data: ')) {
            final data = line.substring(6).trim();
            if (data == '[DONE]') return;
            if (data.isNotEmpty) yield data;
          }
        }
      }
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
