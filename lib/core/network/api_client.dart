import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'token_storage.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Centralized Dio HTTP client with automatic Bearer token injection
/// and single-flight 401 refresh-token rotation.
class ShiyiApiClient {
  ShiyiApiClient({
    required this.storage,
    this.onSessionExpired,
  }) : dio = Dio(
          BaseOptions(
            // On Flutter Web (XMLHttpRequest), dio_web_adapter's connectTimeoutTimer
            // aborts body-less POST/GET requests if response headers aren't received
            // within connectTimeout — which prematurely kills slow AI endpoints!
            // Leaving connectTimeout null on Web lets xhr.timeout strictly follow
            // each request's receiveTimeout (30s default, 90-240s for AI/uploads).
            connectTimeout: kIsWeb ? null : const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 30),
            headers: const {'Accept': 'application/json'},
          ),
        ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final baseUrl = await storage.getServerUrl();
          options.baseUrl = '$baseUrl/api/v1';

          if (options.extra['skipAuth'] != true) {
            final token = await storage.getAccessToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (err, handler) async {
          final status = err.response?.statusCode;
          final isAuthEndpoint = err.requestOptions.path.startsWith('/auth/login') ||
              err.requestOptions.path.startsWith('/auth/refresh') ||
              err.requestOptions.path.startsWith('/auth/register');
          final alreadyRetried = err.requestOptions.extra['_retried'] == true;

          if (status == 401 && !isAuthEndpoint && !alreadyRetried) {
            final refreshed = await _tryRefreshToken();
            if (refreshed) {
              final newToken = await storage.getAccessToken();
              final retryOpts = err.requestOptions;
              retryOpts.extra['_retried'] = true;
              if (newToken != null) {
                retryOpts.headers['Authorization'] = 'Bearer $newToken';
              }
              try {
                final response = await dio.fetch<dynamic>(retryOpts);
                handler.resolve(response);
                return;
              } on DioException catch (retryErr) {
                handler.next(retryErr);
                return;
              }
            } else {
              await storage.clearTokens();
              onSessionExpired?.call();
            }
          }
          handler.next(err);
        },
      ),
    );
  }

  final LocalStorageService storage;
  final void Function()? onSessionExpired;
  final Dio dio;

  Completer<bool>? _refreshCompleter;

  Future<bool> _tryRefreshToken() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    _refreshCompleter = Completer<bool>();
    try {
      final rt = await storage.getRefreshToken();
      if (rt == null || rt.isEmpty) {
        _refreshCompleter!.complete(false);
        return false;
      }
      final baseUrl = await storage.getServerUrl();
      final refreshDio = Dio(
        BaseOptions(
          baseUrl: '$baseUrl/api/v1',
          connectTimeout: kIsWeb ? null : const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      final resp = await refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': rt},
      );
      final data = resp.data;
      if (data != null &&
          data['access_token'] is String &&
          data['refresh_token'] is String &&
          data['session_id'] is String) {
        await storage.saveTokens(
          accessToken: data['access_token'] as String,
          refreshToken: data['refresh_token'] as String,
          sessionId: data['session_id'] as String,
        );
        _refreshCompleter!.complete(true);
        return true;
      }
      _refreshCompleter!.complete(false);
      return false;
    } catch (_) {
      _refreshCompleter!.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  static ApiException mapDioError(Object err) {
    if (err is ApiException) return err;
    if (err is DioException) {
      final status = err.response?.statusCode;
      final data = err.response?.data;
      if (data is Map<String, dynamic>) {
        final detail = data['detail'];
        if (detail is String && detail.isNotEmpty) {
          return ApiException(detail, statusCode: status);
        }
        if (detail is List && detail.isNotEmpty) {
          final first = detail.first;
          if (first is Map && first['msg'] is String) {
            return ApiException(first['msg'] as String, statusCode: status);
          }
        }
      }
      switch (err.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
          return const ApiException('连接服务器超时，请检查网络或服务器地址');
        case DioExceptionType.receiveTimeout:
          return const ApiException(
            '服务器处理超时（可能是所选 AI 模型响应较慢或文件较大），请稍后重试或切换更快的模型',
          );
        case DioExceptionType.connectionError:
          return const ApiException('无法连接到服务器，请确认服务器地址与 HTTPS 反代配置');
        default:
          if (status == 301 || status == 302 || status == 307 || status == 308) {
            return ApiException(
              '服务器返回重定向（HTTP $status），请确认服务器地址以 https:// 开头',
              statusCode: status,
            );
          }
          return ApiException('请求失败（HTTP ${status ?? '-'}）', statusCode: status);
      }
    }
    return ApiException('发生未知错误：$err');
  }
}
