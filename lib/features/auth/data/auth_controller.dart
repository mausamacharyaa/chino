import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/network/api_client.dart';
import 'auth_api_service.dart';

abstract interface class AuthController extends Listenable {
  Dio get dio;
  bool get isAuthenticated;
  String? get email;

  Future<void> initialize();
  Future<void> register(String email, String password);
  Future<void> login(String email, String password);
  Future<void> logout();
}

class AuthSessionController extends ChangeNotifier implements AuthController {
  AuthSessionController({
    Dio? dio,
    FlutterSecureStorage? secureStorage,
  }) : dio = dio ?? ApiClient().dio,
       _secureStorage = secureStorage ?? const FlutterSecureStorage() {
    _authApiService = AuthApiService(dio: this.dio);
  }

  static const _sessionStorageKey = 'togethercloud.auth.session';

  @override
  final Dio dio;

  final FlutterSecureStorage _secureStorage;
  late final AuthApiService _authApiService;
  bool _isAuthenticated = false;
  String? _email;

  @override
  bool get isAuthenticated => _isAuthenticated;

  @override
  String? get email => _email;

  @override
  Future<void> initialize() async {
    final savedSession = await _secureStorage.read(key: _sessionStorageKey);
    if (savedSession != null) {
      final decoded = jsonDecode(savedSession);
      if (decoded is! Map<String, dynamic> ||
          decoded['access_token'] is! String ||
          decoded['email'] is! String) {
        await _secureStorage.delete(key: _sessionStorageKey);
        throw const AuthApiException(
          'Saved sign-in information is invalid. Please sign in again.',
        );
      }
      _setAuthenticated(
        decoded['access_token'] as String,
        decoded['email'] as String,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> register(String email, String password) async {
    final token = await _authApiService.register(email, password);
    await _saveSession(token);
  }

  @override
  Future<void> login(String email, String password) async {
    final token = await _authApiService.login(email, password);
    await _saveSession(token);
  }

  @override
  Future<void> logout() async {
    try {
      await _secureStorage.delete(key: _sessionStorageKey);
    } on PlatformException catch (error) {
      throw AuthApiException(
        'Could not securely remove sign-in information: ${error.message}',
      );
    }
    dio.options.headers.remove('Authorization');
    _isAuthenticated = false;
    _email = null;
    notifyListeners();
  }

  Future<void> _saveSession(AuthToken token) async {
    final session = jsonEncode({
      'access_token': token.accessToken,
      'email': token.user.email,
    });
    try {
      await _secureStorage.write(key: _sessionStorageKey, value: session);
    } on PlatformException catch (error) {
      throw AuthApiException(
        'Could not securely save sign-in information: ${error.message}',
      );
    }
    _setAuthenticated(token.accessToken, token.user.email);
    notifyListeners();
  }

  void _setAuthenticated(String token, String email) {
    dio.options.headers['Authorization'] = 'Bearer $token';
    _isAuthenticated = true;
    _email = email;
  }
}
