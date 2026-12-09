import 'dart:convert';
import 'dart:typed_data';

import 'package:chino/features/gallery/data/media_api_service.dart';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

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
          '"created_at":"2026-12-09T00:00:00"}',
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
    },
  );
}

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
