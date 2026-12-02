import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const _configuredBackendUrl = String.fromEnvironment('BACKEND_URL');

String get backendChatEndpoint {
  if (_configuredBackendUrl.isNotEmpty) {
    return _configuredBackendUrl;
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:3000/api/chat';
  }
  return 'http://localhost:3000/api/chat';
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.status,
    required this.points,
  });

  final int id;
  final String name;
  final String email;
  final String role;
  final String status;
  final int points;

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
        id: json['id'] as int,
        name: json['name'] as String,
        email: json['email'] as String,
        role: json['role'] as String,
        status: json['status'] as String,
        points: json['points'] as int? ?? 0,
      );
}

class AuthSession {
  const AuthSession({required this.user, required this.token});

  final AuthUser user;
  final String token;
}

class AuthApi {
  static Uri endpoint(String path) {
    final base = Uri.parse(backendChatEndpoint);
    final route = Uri.parse('/api/$path');
    return base.replace(
      path: route.path,
      query: route.hasQuery ? route.query : null,
      fragment: null,
    );
  }

  static Future<Map<String, dynamic>> get(
    String path, {
    String? token,
  }) async {
    final response = await http
        .get(endpoint(path), headers: _headers(token))
        .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  static Future<Map<String, dynamic>> post(
    String path, {
    Object? body,
    String? token,
  }) async {
    final response = await http
        .post(
          endpoint(path),
          headers: _headers(token),
          body: body == null ? null : jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  static Future<Map<String, dynamic>> patch(
    String path, {
    required Object body,
    required String token,
  }) async {
    final response = await http
        .patch(
          endpoint(path),
          headers: _headers(token),
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  static Future<void> delete(String path, {required String token}) async {
    final response = await http
        .delete(endpoint(path), headers: _headers(token))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final data = _decode(response);
      throw AuthApiException(data['error'] as String? ?? 'Permintaan gagal.');
    }
  }

  static Future<AuthSession> login(String email, String password) async {
    final data = await post(
      'auth/login',
      body: {'email': email, 'password': password},
    );
    return _sessionFrom(data);
  }

  static Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    required String role,
  }) =>
      post(
        'auth/register',
        body: {
          'name': name,
          'email': email,
          'password': password,
          'role': role,
        },
      );

  static AuthSession _sessionFrom(Map<String, dynamic> data) {
    final userData = data['user'];
    final token = data['token'];
    if (userData is! Map<String, dynamic> ||
        token is! String ||
        token.isEmpty) {
      throw const AuthApiException('Data sesi dari server tidak valid.');
    }
    return AuthSession(user: AuthUser.fromJson(userData), token: token);
  }

  static Map<String, String> _headers(String? token) => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  static Map<String, dynamic> _decode(http.Response response) {
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const AuthApiException(
        'Respons server tidak valid. Pastikan backend JemputPilah berjalan.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const AuthApiException('Respons server tidak valid.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthApiException(
        decoded['error'] as String? ??
            'Server membalas dengan status ${response.statusCode}.',
      );
    }
    return decoded;
  }
}

class AuthApiException implements Exception {
  const AuthApiException(this.message);

  final String message;

  @override
  String toString() => message;
}
