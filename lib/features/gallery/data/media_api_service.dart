import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';
import 'media_item.dart';

class MediaApiException implements Exception {
  const MediaApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class MediaApiService {
  MediaApiService({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  Future<List<MediaItem>> getMedia() async {
    try {
      final response = await _dio.get<List<dynamic>>('/media');
      final data = response.data;
      if (data == null) {
        throw const FormatException(
          'Backend returned an empty media response.',
        );
      }
      return data.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException(
            'Backend returned invalid media information.',
          );
        }
        return MediaItem.fromJson(item);
      }).toList();
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const MediaApiException(
        'The server returned invalid media information.',
      );
    }
  }

  Future<MediaItem> uploadFile(
    PlatformFile file, {
    ProgressCallback? onSendProgress,
  }) async {
    try {
      final length = await file.length();
      if (length == null) {
        throw const MediaApiException('Could not read the selected file.');
      }
      final formData = FormData.fromMap({
        'file': MultipartFile.fromStream(
          file.readAsByteStream,
          length,
          filename: file.name,
        ),
      });
      final response = await _dio.post<Map<String, dynamic>>(
        '/media/upload',
        data: formData,
        onSendProgress: onSendProgress,
        options: Options(
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException(
          'Backend returned an empty upload response.',
        );
      }
      return MediaItem.fromJson(data);
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const MediaApiException(
        'The server returned invalid upload information.',
      );
    } on PlatformException catch (error) {
      throw MediaApiException(
        'Could not read the selected file: ${error.message}',
      );
    }
  }

  String downloadUrl(String mediaId) =>
      Uri.parse(apiBaseUrl).resolve('/media/$mediaId/download').toString();

  String _messageFor(DioException error) {
    final statusCode = error.response?.statusCode;
    if (statusCode == 413) {
      return 'This file exceeds the server upload size limit.';
    }
    if (statusCode == 415) {
      return 'This file type is not supported.';
    }
    if (statusCode != null && statusCode >= 500) {
      return 'The TogetherCloud server could not complete the request.';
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
    return 'Unable to complete the media request.';
  }
}
