import 'package:dio/dio.dart';

class AuthApiException implements Exception {
  const AuthApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class AuthUser {
  const AuthUser({required this.id, required this.email});

  final String id;
  final String email;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final email = json['email'];
    if (id is! String || email is! String) {
      throw const FormatException('Invalid account information.');
    }
    return AuthUser(id: id, email: email);
  }
}

class AuthToken {
  const AuthToken({required this.accessToken, required this.user});

  final String accessToken;
  final AuthUser user;

  factory AuthToken.fromJson(Map<String, dynamic> json) {
    final accessToken = json['access_token'];
    final tokenType = json['token_type'];
    final user = json['user'];
    if (accessToken is! String ||
        tokenType != 'bearer' ||
        user is! Map<String, dynamic>) {
      throw const FormatException('Invalid sign-in response.');
    }
    return AuthToken(accessToken: accessToken, user: AuthUser.fromJson(user));
  }
}

class AuthApiService {
  const AuthApiService({required this._dio});

  final Dio _dio;

  Future<AuthToken> login(String email, String password) =>
      _authenticate(email, password);

  Future<AuthUser> getCurrentUser() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/auth/me');
      final data = response.data;
      if (data == null) {
        throw const FormatException('The server returned an empty response.');
      }
      return AuthUser.fromJson(data);
    } on DioException catch (error) {
      throw AuthApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const AuthApiException(
        'The server returned invalid account information.',
      );
    }
  }

  Future<AuthToken> _authenticate(String email, String password) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email.trim(), 'password': password},
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('The server returned an empty response.');
      }
      return AuthToken.fromJson(data);
    } on DioException catch (error) {
      throw AuthApiException(
        _messageFor(error),
        statusCode: error.response?.statusCode,
      );
    } on FormatException {
      throw const AuthApiException(
        'The server returned invalid account information.',
      );
    }
  }

  String _messageFor(DioException error) {
    final statusCode = error.response?.statusCode;
    if (statusCode == 401) return 'Email or password is incorrect.';
    if (statusCode == 503) {
      return 'The two TogetherCloud accounts have not been set up on the server.';
    }
    if (statusCode == 422) {
      return 'Enter a valid email address and password.';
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
    return 'Unable to sign in to TogetherCloud.';
  }
}
