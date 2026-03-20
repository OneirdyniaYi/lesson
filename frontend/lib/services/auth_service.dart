import 'package:dio/dio.dart';
import '../models/user.dart';
import 'api_client.dart';

class AuthService {
  final Dio _dio;

  AuthService(this._dio);

  Future<AuthTokens> login(String username, String password) async {
    try {
      // FastAPI OAuth2 使用 form 格式
      final resp = await _dio.post(
        '/auth/login',
        data: {'username': username, 'password': password},
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      return AuthTokens.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<User> register(RegisterRequest request) async {
    try {
      final resp = await _dio.post(
        '/auth/register',
        data: request.toJson(),
      );
      return User.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<User> getCurrentUser() async {
    try {
      final resp = await _dio.get('/auth/me');
      return User.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<AuthTokens> refreshToken(String refreshToken) async {
    try {
      final resp = await _dio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      return AuthTokens.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
