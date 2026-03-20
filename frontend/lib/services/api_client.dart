import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/constants.dart';

/// 统一错误处理
class ApiException implements Exception {
  final int statusCode;
  final String message;
  final dynamic data;

  const ApiException({
    required this.statusCode,
    required this.message,
    this.data,
  });

  @override
  String toString() => 'ApiException($statusCode): $message';

  factory ApiException.fromDioError(DioException e) {
    final statusCode = e.response?.statusCode ?? 0;
    final data = e.response?.data;
    String message;

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      message = '网络请求超时，请检查网络连接';
    } else if (e.type == DioExceptionType.connectionError) {
      message = '无法连接到服务器，请检查网络或服务器状态';
    } else if (statusCode == 401) {
      message = '登录已过期，请重新登录';
    } else if (statusCode == 403) {
      message = '权限不足';
    } else if (statusCode == 404) {
      message = '资源不存在';
    } else if (statusCode >= 500) {
      message = '服务器内部错误';
    } else if (data is Map && data['detail'] != null) {
      message = data['detail'].toString();
    } else {
      message = e.message ?? '未知错误';
    }

    return ApiException(statusCode: statusCode, message: message, data: data);
  }
}

/// Dio 实例封装，含自动 Token 刷新拦截器
class ApiClient {
  final FlutterSecureStorage _storage;
  final Ref _ref;
  late final Dio dio;

  // 防止多个请求同时刷新 token 的锁
  bool _isRefreshing = false;
  final List<_PendingRequest> _pendingRequests = [];

  ApiClient(this._storage, this._ref) {
    dio = Dio(
      BaseOptions(
        baseUrl: AppConstants.kApiBaseUrl,
        connectTimeout:
            const Duration(milliseconds: AppConstants.kConnectTimeout),
        receiveTimeout:
            const Duration(milliseconds: AppConstants.kReceiveTimeout),
        headers: {'Content-Type': 'application/json'},
      ),
    );

    dio.interceptors.add(_AuthInterceptor(this));
    dio.interceptors.add(LogInterceptor(
      requestBody: false,
      responseBody: false,
    ));
  }

  Future<String?> getAccessToken() =>
      _storage.read(key: AppConstants.kAccessTokenKey);

  Future<String?> getRefreshToken() =>
      _storage.read(key: AppConstants.kRefreshTokenKey);

  Future<void> saveTokens(String accessToken, String refreshToken) async {
    await Future.wait([
      _storage.write(key: AppConstants.kAccessTokenKey, value: accessToken),
      _storage.write(key: AppConstants.kRefreshTokenKey, value: refreshToken),
    ]);
  }

  Future<void> clearTokens() async {
    await Future.wait([
      _storage.delete(key: AppConstants.kAccessTokenKey),
      _storage.delete(key: AppConstants.kRefreshTokenKey),
      _storage.delete(key: AppConstants.kUserIdKey),
      _storage.delete(key: AppConstants.kUserRoleKey),
    ]);
  }

  /// 刷新 token，处理并发刷新问题
  Future<bool> refreshTokenSafely() async {
    if (_isRefreshing) {
      final completer = Completer<bool>();
      _pendingRequests.add(_PendingRequest(completer));
      return completer.future;
    }

    _isRefreshing = true;
    try {
      final refreshToken = await getRefreshToken();
      if (refreshToken == null) return false;

      final resp = await Dio().post(
        '${AppConstants.kApiBaseUrl}/auth/refresh',
        data: {'refresh_token': refreshToken},
      );

      final newAccess = resp.data['access_token'] as String;
      final newRefresh = resp.data['refresh_token'] as String;
      await saveTokens(newAccess, newRefresh);

      for (final pending in _pendingRequests) {
        pending.completer.complete(true);
      }
      _pendingRequests.clear();
      return true;
    } catch (_) {
      await clearTokens();
      for (final pending in _pendingRequests) {
        pending.completer.complete(false);
      }
      _pendingRequests.clear();
      return false;
    } finally {
      _isRefreshing = false;
    }
  }
}

class _PendingRequest {
  final Completer<bool> completer;
  _PendingRequest(this.completer);
}

class _AuthInterceptor extends Interceptor {
  final ApiClient _client;

  _AuthInterceptor(this._client);

  @override
  void onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await _client.getAccessToken();
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401) {
      final refreshed = await _client.refreshTokenSafely();
      if (refreshed) {
        // 重试原始请求
        try {
          final token = await _client.getAccessToken();
          final opts = err.requestOptions;
          opts.headers['Authorization'] = 'Bearer $token';
          final resp = await _client.dio.fetch(opts);
          return handler.resolve(resp);
        } catch (e) {
          return handler.next(err);
        }
      }
    }
    handler.next(err);
  }
}
