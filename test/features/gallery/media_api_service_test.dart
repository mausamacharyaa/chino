import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chino/features/gallery/data/album.dart';
import 'package:chino/features/gallery/data/media_api_service.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  test(
    'uploads a selected file as multipart data and parses metadata',
    () async {
      final png = Uint8List.fromList(<int>[137, 80, 78, 71, 13, 10, 26, 10]);
      final adapter = _StubAdapter((options, requestStream) async {
        expect(options.method, 'POST');
        expect(options.path, '/media/upload');
        expect(
          options.headers[Headers.contentTypeHeader],
          startsWith('multipart/form-data'),
        );

        final body = BytesBuilder();
        await for (final chunk in requestStream!) {
          body.add(chunk);
        }
        final multipartBody = utf8.decode(
          body.takeBytes(),
          allowMalformed: true,
        );
        expect(multipartBody, contains('filename="sample.png"'));
        expect(multipartBody, contains('name="file"'));

        return ResponseBody.fromString(
          '{"id":"0123456789abcdef0123456789abcdef","filename":"sample.png",'
          '"media_type":"image","content_type":"image/png","size_bytes":8,'
          '"created_at":"2026-12-09T00:00:00",'
          '"uploader_email":"first@example.com"}',
          201,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });
      final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
        ..httpClientAdapter = adapter;

      final uploaded = await MediaApiService(
        dio: dio,
      ).uploadFile(_TestPlatformFile('sample.png', png));

      expect(uploaded.filename, 'sample.png');
      expect(uploaded.mediaType, 'image');
      expect(uploaded.sizeBytes, 8);
      expect(uploaded.uploaderEmail, 'first@example.com');
    },
  );

  test('uploads a camera capture as multipart image data', () async {
    final png = Uint8List.fromList(<int>[
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
    ]);
    final directory = await Directory.systemTemp.createTemp(
      'togethercloud-camera-upload-',
    );
    try {
      final path = '${directory.path}${Platform.pathSeparator}camera.png';
      await File(path).writeAsBytes(png);
      final adapter = _StubAdapter((options, requestStream) async {
        expect(options.method, 'POST');
        expect(options.path, '/media/upload');
        final body = BytesBuilder();
        await for (final chunk in requestStream!) {
          body.add(chunk);
        }
        expect(
          utf8.decode(body.takeBytes(), allowMalformed: true),
          contains('filename="camera.png"'),
        );
        return ResponseBody.fromString(
          _mediaJson(filename: 'camera.png'),
          201,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });
      final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
        ..httpClientAdapter = adapter;

      final uploaded = await MediaApiService(
        dio: dio,
      ).uploadCapturedPhoto(XFile(path));

      expect(uploaded.filename, 'camera.png');
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('loads and updates shared albums and their media', () async {
    final requests = <String>[];
    final adapter = _StubAdapter((options, requestStream) async {
      requests.add('${options.method} ${options.path}');
      final response = switch ('${options.method} ${options.path}') {
        'GET /albums' => '[${_albumJson()}]',
        'POST /albums' || 'PATCH /albums/album-id' => _albumJson(),
        'GET /albums/album-id/media' => '[${_mediaJson()}]',
        'PUT /albums/album-id/media/media-id' ||
        'DELETE /albums/album-id/media/media-id' ||
        'PUT /albums/album-id/order' => '',
        _ => throw StateError(
          'Unexpected request: ${options.method} ${options.path}',
        ),
      };
      final statusCode = response.isEmpty ? 204 : 200;
      return ResponseBody.fromString(
        response,
        statusCode,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
      ..httpClientAdapter = adapter;
    final service = MediaApiService(dio: dio);

    final albums = await service.getAlbums();
    expect(albums.single, isA<Album>());
    expect(albums.single.name, 'Shared');
    expect((await service.createAlbum('Shared')).mediaCount, 1);
    expect((await service.renameAlbum('album-id', 'Shared')).id, 'album-id');
    expect(
      (await service.getAlbumMedia('album-id')).single.uploaderEmail,
      'first@example.com',
    );
    await service.addMediaToAlbum('album-id', 'media-id');
    await service.removeMediaFromAlbum('album-id', 'media-id');
    await service.reorderAlbumMedia('album-id', ['media-id']);

    expect(requests, [
      'GET /albums',
      'POST /albums',
      'PATCH /albums/album-id',
      'GET /albums/album-id/media',
      'PUT /albums/album-id/media/media-id',
      'DELETE /albums/album-id/media/media-id',
      'PUT /albums/album-id/order',
    ]);
  });
}

String _albumJson() =>
    '{"id":"album-id","name":"Shared","media_count":1,'
    '"created_at":"2026-12-09T00:00:00","updated_at":"2026-12-09T00:00:00"}';

String _mediaJson({String filename = 'sample.png'}) =>
    '{"id":"media-id","filename":"$filename","media_type":"image",'
    '"content_type":"image/png","size_bytes":8,'
    '"created_at":"2026-12-09T00:00:00","uploader_email":"first@example.com"}';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._responseFor);

  final Future<ResponseBody> Function(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
  )
  _responseFor;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return _responseFor(options, requestStream);
  }

  @override
  void close({bool force = false}) {}
}

base class _TestPlatformFile extends PlatformFile {
  _TestPlatformFile(this.name, this._bytes);

  @override
  final String name;

  final Uint8List _bytes;

  @override
  Uri get uri => Uri.parse('content://media/$name');

  @override
  Future<int?> length() async => _bytes.length;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
