import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import 'backend_health.dart';

class HomeApiException implements Exception {
  const HomeApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class HomeApiService {
  HomeApiService({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  Future<BackendHealth> getHealth() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/health');
      final data = response.data;
      if (data == null) {
        throw const FormatException(
          'Backend returned an empty health response.',
        );
      }
      return BackendHealth.fromJson(data);
    } on DioException catch (error) {
      throw HomeApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const HomeApiException(
        'The server returned invalid health information.',
      );
    }
  }

  String _messageFor(DioException error) {
    final statusCode = error.response?.statusCode;
    if (statusCode == 401) {
      return 'Your sign-in has expired. Please sign in again.';
    }
    if (statusCode != null && statusCode >= 500) {
      return 'The TogetherCloud server is temporarily unavailable.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return 'The TogetherCloud server did not respond in time.';
    }
    if (error.type == DioExceptionType.connectionError) {
      return 'Cannot connect to the TogetherCloud server.';
    }
    if (statusCode != null) {
      return 'The server rejected the request (HTTP $statusCode).';
    }
    return 'Unable to load TogetherCloud server status.';
  }
}
