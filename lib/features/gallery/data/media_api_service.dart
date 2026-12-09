import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import 'album.dart';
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

  Map<String, String> get requestHeaders {
    final authorization = _dio.options.headers['Authorization'];
    if (authorization is String) {
      return {'Authorization': authorization};
    }
    return const {};
  }

  Future<List<MediaItem>> getMedia({int limit = 30, int offset = 0}) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        '/media',
        queryParameters: {'limit': limit, 'offset': offset},
      );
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

  Future<List<Album>> getAlbums() async {
    try {
      final response = await _dio.get<List<dynamic>>('/albums');
      final data = response.data;
      if (data == null) {
        throw const FormatException(
          'Backend returned an empty album response.',
        );
      }
      return data.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException(
            'Backend returned invalid album information.',
          );
        }
        return Album.fromJson(item);
      }).toList();
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const MediaApiException(
        'The server returned invalid album information.',
      );
    }
  }

  Future<Album> createAlbum(String name) =>
      _saveAlbum('/albums', name, create: true);

  Future<Album> renameAlbum(String albumId, String name) =>
      _saveAlbum('/albums/$albumId', name, create: false);

  Future<Album> _saveAlbum(
    String path,
    String name, {
    required bool create,
  }) async {
    try {
      final response = create
          ? await _dio.post<Map<String, dynamic>>(path, data: {'name': name})
          : await _dio.patch<Map<String, dynamic>>(path, data: {'name': name});
      final data = response.data;
      if (data == null) {
        throw const FormatException(
          'Backend returned an empty album response.',
        );
      }
      return Album.fromJson(data);
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const MediaApiException(
        'The server returned invalid album information.',
      );
    }
  }

  Future<List<MediaItem>> getAlbumMedia(String albumId) async {
    try {
      final response = await _dio.get<List<dynamic>>('/albums/$albumId/media');
      final data = response.data;
      if (data == null) {
        throw const FormatException(
          'Backend returned an empty album media response.',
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

  Future<void> addMediaToAlbum(String albumId, String mediaId) =>
      _albumMediaRequest('PUT', '/albums/$albumId/media/$mediaId');

  Future<void> removeMediaFromAlbum(String albumId, String mediaId) =>
      _albumMediaRequest('DELETE', '/albums/$albumId/media/$mediaId');

  Future<void> _albumMediaRequest(String method, String path) async {
    try {
      if (method == 'PUT') {
        await _dio.put<void>(path);
      } else {
        await _dio.delete<void>(path);
      }
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<void> reorderAlbumMedia(String albumId, List<String> mediaIds) async {
    try {
      await _dio.put<void>(
        '/albums/$albumId/order',
        data: {'media_ids': mediaIds},
      );
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<Uri?> downloadMedia(MediaItem item) async {
    if (!FilePicker.supportsSaveFileFromStream) {
      throw const MediaApiException(
        'Downloading files is not supported on this device.',
      );
    }
    try {
      final response = await _dio.get<ResponseBody>(
        '/media/${item.id}/download',
        options: Options(responseType: ResponseType.stream),
      );
      final body = response.data;
      if (body == null) {
        throw const FormatException('The server returned an empty file.');
      }
      return await FilePicker.saveFileFromStream(
        fileName: item.filename,
        data: body.stream,
        mimeType: item.contentType,
      );
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const MediaApiException('The server returned an invalid file.');
    } on PlatformException catch (error) {
      throw MediaApiException('Could not save the file: ${error.message}');
    } on UnsupportedError {
      throw const MediaApiException(
        'Downloading files is not supported on this device.',
      );
    }
  }

  Future<void> deleteMedia(String mediaId) async {
    try {
      await _dio.delete<void>('/media/$mediaId');
    } on DioException catch (error) {
      throw MediaApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    }
  }

  Future<MediaItem> uploadFile(
    PlatformFile file, {
    ProgressCallback? onSendProgress,
  }) => _uploadStream(
    filename: file.name,
    fileLength: file.length,
    openRead: file.readAsByteStream,
    onSendProgress: onSendProgress,
  );

  Future<MediaItem> uploadCapturedPhoto(
    XFile file, {
    ProgressCallback? onSendProgress,
  }) => _uploadStream(
    filename: file.name.trim().isEmpty ? 'captured-photo.jpg' : file.name,
    fileLength: file.length,
    openRead: file.openRead,
    onSendProgress: onSendProgress,
  );

  Future<MediaItem> _uploadStream({
    required String filename,
    required Future<int?> Function() fileLength,
    required Stream<List<int>> Function() openRead,
    ProgressCallback? onSendProgress,
  }) async {
    try {
      final length = await fileLength();
      if (length == null) {
        throw const MediaApiException('Could not read the selected file.');
      }
      final formData = FormData.fromMap({
        'file': MultipartFile.fromStream(
          openRead,
          length,
          filename: filename,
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

  String streamUrl(String mediaId) =>
      Uri.parse(apiBaseUrl).resolve('/media/$mediaId/stream').toString();

  String _messageFor(DioException error) {
    final statusCode = error.response?.statusCode;
    if (statusCode == 413) {
      return 'This file exceeds the server upload size limit.';
    }
    if (statusCode == 415) {
      return 'This file type is not supported.';
    }
    if (statusCode == 401) {
      return 'Your sign-in has expired. Please sign in again.';
    }
    if (statusCode == 404) {
      return 'This media is no longer available.';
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
