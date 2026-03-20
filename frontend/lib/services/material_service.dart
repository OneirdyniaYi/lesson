import 'package:dio/dio.dart';
import '../models/material.dart';
import 'api_client.dart';

class MaterialService {
  final Dio _dio;

  MaterialService(this._dio);

  Future<MaterialListResponse> getMaterials({
    int page = 1,
    int size = 20,
    String? search,
    String? subject,
    String? grade,
  }) async {
    try {
      final resp = await _dio.get(
        '/materials',
        queryParameters: {
          'page': page,
          'size': size,
          if (search != null && search.isNotEmpty) 'search': search,
          if (subject != null && subject.isNotEmpty) 'subject': subject,
          if (grade != null && grade.isNotEmpty) 'grade': grade,
        },
      );
      return MaterialListResponse.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<TeachingMaterial> getMaterial(int id) async {
    try {
      final resp = await _dio.get('/materials/$id');
      return TeachingMaterial.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
