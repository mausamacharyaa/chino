import 'dart:typed_data';

import 'package:chino/features/home/data/home_api_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('requests health and parses available storage from the backend', () async {
    final adapter = _StubAdapter((options) {
      expect(options.path, '/health');
      expect(options.headers['Authorization'], 'Bearer health-token');
      return ResponseBody.fromString(
        '{"status":"ok","database":"ok","storage":"ok","available_bytes":2048}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });
    final dio = Dio(
      BaseOptions(
        baseUrl: 'http://test.local',
        headers: const {'Authorization': 'Bearer health-token'},
      ),
    )..httpClientAdapter = adapter;

    final health = await HomeApiService(dio: dio).getHealth();

    expect(health.availableBytes, 2048);
    expect(health.databaseStatus, 'ok');
    expect(health.storageStatus, 'ok');
  });

  test('does not expose server details for failed health requests', () async {
    final adapter = _StubAdapter(
      (options) => ResponseBody.fromString(
        '{"detail":"Service temporarily unavailable."}',
        503,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))
      ..httpClientAdapter = adapter;

    await expectLater(
      HomeApiService(dio: dio).getHealth(),
      throwsA(
        isA<HomeApiException>()
            .having((error) => error.statusCode, 'statusCode', 503)
            .having(
              (error) => error.message,
              'message',
              'The TogetherCloud server is temporarily unavailable.',
            ),
      ),
    );
  });
}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this._responseFor);

  final ResponseBody Function(RequestOptions options) _responseFor;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return _responseFor(options);
  }

  @override
  void close({bool force = false}) {}
}
