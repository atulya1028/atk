import 'dart:async';
import 'dart:convert';

import 'package:atk/common/services/http_helpers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'app_storage.dart';

/// Set with `--dart-define=ATK_API_URL=https://your-api.example.com`.
/// Android emulator users should use `http://10.0.2.2:8080`.
class ApiClient {
  ApiClient._();

  static const _configuredBaseUrl = String.fromEnvironment('ATK_API_URL');
  static String? _customBaseUrl;
  static String? _cachedDisplayName;
  static final _profileUpdates =
      StreamController<Map<String, dynamic>>.broadcast();

  static String? get cachedDisplayName => _cachedDisplayName;
  static Stream<Map<String, dynamic>> get profileUpdates =>
      _profileUpdates.stream;

  static String get baseUrl => _baseUrl;

  static void setBaseUrl(String url) {
    _customBaseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    AppStorage.write(key: 'custom_api_url', value: _customBaseUrl!);
  }

  static Future<void> loadSavedBaseUrl() async {
    try {
      final saved = await AppStorage.read(key: 'custom_api_url');
      if (saved != null && saved.isNotEmpty) {
        _customBaseUrl = saved.trim().replaceAll(RegExp(r'/+$'), '');
      }
    } catch (_) {}
  }

  static String get _baseUrl {
    if (_customBaseUrl != null && _customBaseUrl!.isNotEmpty) return _customBaseUrl!;
    if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.isNotEmpty && !origin.startsWith('null') && !origin.startsWith('file://')) {
        final uri = Uri.tryParse(origin);
        if (uri != null && (uri.host == 'localhost' || uri.host == '127.0.0.1')) {
          if (uri.port != 8080) {
            return 'http://${uri.host}:8080';
          }
        }
        return origin;
      }
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // Default to live AWS Cloud server for physical devices & emulators
      return 'http://novtekatk.51.20.4.247.nip.io';
    }
    return 'http://localhost:8080';
  }

  static void _requireSecureTransport() {
    final parsed = Uri.tryParse(_baseUrl);
    if (kReleaseMode &&
        !AtkHttpHelpers.isLocalOrAllowedHttpHost(parsed) &&
        parsed?.scheme != 'https') {
      throw const ApiException('The production API must use HTTPS.');
    }
  }

  static Future<Map<String, dynamic>> _request(
    String path, {
    String method = 'POST',
    Map<String, dynamic>? body,
    bool authenticated = false,
  }) async {
    _requireSecureTransport();
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (authenticated) {
      final token = await AppStorage.read(key: 'atk_access_token');
      if (token == null) throw const ApiException('Please sign in again.');
      headers['Authorization'] = 'Bearer $token';
    }

    final uri = Uri.parse('$_baseUrl$path');
    Future<http.Response> send() => (switch (method) {
      'GET' => http.get(uri, headers: headers),
      'PUT' => http.put(uri, headers: headers, body: jsonEncode(body)),
      // A bodyless POST must be sent with no body. Encoding a nullable body
      // here sends the JSON literal `null`, which Express's strict JSON parser
      // rejects before routes such as survey completion can run.
      _ => http.post(
        uri,
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      ),
    }).timeout(const Duration(seconds: 60));
    http.Response response;
    try {
      response = await send();
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('Unable to connect to ATK server: ${e.toString().replaceFirst('Exception: ', '')}');
    }
    if (authenticated &&
        response.statusCode == 401 &&
        path != '/auth/refresh') {
      final refreshed = await _refreshSession();
      if (refreshed) {
        final newToken = await AppStorage.read(key: 'atk_access_token');
        if (newToken != null) {
          headers['Authorization'] = 'Bearer $newToken';
          try {
            response = await send();
          } catch (e) {
            if (e is ApiException) rethrow;
            throw ApiException('Unable to connect to ATK server: ${e.toString().replaceFirst('Exception: ', '')}');
          }
        }
      }
    }
    Map<String, dynamic> decoded = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final parsed = jsonDecode(response.body);
        if (parsed is Map<String, dynamic>) {
          decoded = parsed;
        } else if (parsed is Map) {
          decoded = Map<String, dynamic>.from(parsed);
        }
      } catch (_) {
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw ApiException(
            'Server error (${response.statusCode}): ${response.reasonPhrase ?? "Please try again."}',
          );
        }
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        decoded['error'] as String? ??
            'Request failed (${response.statusCode}). Please try again.',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  static Future<void> sendOtp(
    String email, {
    String role = 'user',
    String? purpose,
  }) async {
    await _request(
      '/auth/send-otp',
      body: {
        'email': email,
        'role': role,
        'purpose': ?purpose,
      },
    );
  }

  static Future<bool> loginWithPassword(
    String email,
    String password, {
    String role = 'user',
  }) async {
    final result = await _request(
      '/auth/login',
      body: {'email': email, 'password': password, 'role': role},
    );
    return _saveAuthSession(result, email);
  }

  static Future<bool> registerWithOtp({
    required String email,
    required String password,
    required String otp,
    String role = 'user',
  }) async {
    final result = await _request(
      '/auth/register',
      body: {'email': email, 'password': password, 'otp': otp, 'role': role},
    );
    return _saveAuthSession(result, email);
  }

  static Future<bool> verifyOtp(String email, String otp, {String role = 'user'}) async {
    final result = await _request(
      '/auth/verify-otp',
      body: {'email': email, 'otp': otp, 'role': role},
    );
    return _saveAuthSession(result, email);
  }

  static Future<bool> isLoggedIn() async {
    final token = await AppStorage.read(key: 'atk_access_token');
    if (token != null &&
        token.isNotEmpty &&
        !AtkHttpHelpers.isJwtExpired(token)) {
      return true;
    }
    return false;
  }

  static Future<bool> isSavedProfileComplete() async {
    final flag = await AppStorage.read(key: 'atk_patient_profile_complete');
    return flag == 'true';
  }

  static Future<String> savedEmail() async {
    return (await AppStorage.read(key: 'atk_patient_email')) ?? '';
  }

  /// Returns the target dashboard/setup route when a patient token is persisted,
  /// or `null` when signed out.
  static Future<String?> resolveAuthenticatedRoute() async {
    if (!await isLoggedIn()) return null;
    final savedFlag = await AppStorage.read(key: 'atk_patient_profile_complete');
    if (savedFlag == 'true') return '/home';
    if (savedFlag == 'false') return '/profile-setup';
    try {
      final profile = await getProfile();
      final fullName = (profile?['fullName'] as String?)?.trim() ?? '';
      final postcode = (profile?['postcode'] as String?)?.trim() ?? '';
      final complete = fullName.length >= 2 && postcode.length >= 2;
      await AppStorage.write(
        key: 'atk_patient_profile_complete',
        value: complete ? 'true' : 'false',
      );
      return complete ? '/home' : '/profile-setup';
    } catch (_) {
      return '/home';
    }
  }

  static Future<bool> _saveAuthSession(
    Map<String, dynamic> result,
    String email,
  ) async {
    final accessToken = (result['accessToken'] ?? result['token']) as String?;
    if (accessToken == null || accessToken.isEmpty) {
      throw const ApiException('Sign-in did not return a session. Please try again.');
    }
    final refreshToken = result['refreshToken'] as String?;
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await AppStorage.write(key: 'atk_refresh_token', value: refreshToken);
    } else {
      await AppStorage.delete(key: 'atk_refresh_token');
    }
    final normalizedEmail = email.trim().toLowerCase();
    final user = result['user'] as Map<String, dynamic>?;
    final fullName = user?['fullName'] as String?;
    final resolvedName = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : normalizedEmail;
    final profileComplete =
        (result['isProfileComplete'] ?? user?['isProfileComplete']) as bool? ??
        false;
    _cachedDisplayName = resolvedName;
    await AppStorage.write(key: 'atk_access_token', value: accessToken);
    await AppStorage.write(key: 'atk_patient_email', value: normalizedEmail);
    await AppStorage.write(key: 'atk_patient_name', value: resolvedName);
    await AppStorage.write(
      key: 'atk_patient_profile_complete',
      value: profileComplete ? 'true' : 'false',
    );
    return profileComplete;
  }

  static Future<bool> _refreshSession() => AtkHttpHelpers.refreshSession(
    baseUrl: _baseUrl,
    lockKey: 'atk_refresh_token',
    readRefreshToken: () => AppStorage.read(key: 'atk_refresh_token'),
    writeTokens: (accessToken, refreshToken) async {
      await AppStorage.write(key: 'atk_access_token', value: accessToken);
      if (refreshToken != null) {
        await AppStorage.write(key: 'atk_refresh_token', value: refreshToken);
      }
    },
    clearTokens: () async {
      await AppStorage.delete(key: 'atk_access_token');
      await AppStorage.delete(key: 'atk_refresh_token');
    },
  );

  static Future<Map<String, dynamic>> getAccountProfile() async {
    final data = await _request('/user/profile', method: 'GET', authenticated: true);
    final profile = data['profile'] as Map<String, dynamic>?;
    final fullName = profile?['fullName'] as String?;
    final email = data['email'] as String?;
    final resolved = (fullName != null && fullName.trim().isNotEmpty)
        ? fullName.trim()
        : (email != null && email.trim().isNotEmpty ? email.trim() : null);
    if (resolved != null) {
      _cachedDisplayName = resolved;
    }
    return data;
  }

  static Future<Map<String, dynamic>?> getProfile() async =>
      (await getAccountProfile())['profile'] as Map<String, dynamic>?;

  static Future<void> saveProfile(Map<String, dynamic> profile) async {
    await _request(
      '/user/profile',
      method: 'PUT',
      body: profile,
      authenticated: true,
    );
    await AppStorage.write(
      key: 'atk_patient_profile_complete',
      value: 'true',
    );
    final fullName = profile['fullName'] as String?;
    if (fullName != null && fullName.trim().isNotEmpty) {
      _cachedDisplayName = fullName.trim();
      await AppStorage.write(
        key: 'atk_patient_name',
        value: _cachedDisplayName!,
      );
    }
    _profileUpdates.add(Map<String, dynamic>.from(profile));
  }

  static Future<Map<String, dynamic>> surveyStatus() =>
      _request('/v1/surveys/status', method: 'GET', authenticated: true);

  static Future<Map<String, dynamic>> startSurvey(String type) =>
      _request('/v1/surveys/start', body: {'type': type}, authenticated: true);

  static Future<void> saveSurveyAnswers(
    String id,
    Map<String, int> answers,
  ) async {
    await _request(
      '/v1/surveys/$id/answers',
      method: 'PUT',
      body: {'answers': answers},
      authenticated: true,
    );
  }

  static Future<int> completeSurvey(String id) async {
    final result = await _request(
      '/v1/surveys/$id/complete',
      authenticated: true,
    );
    return result['score'] as int? ?? 0;
  }

  static Future<void> saveWellbeingCheckIn(
    String topic,
    Map<String, String> responses,
  ) async {
    await _request(
      '/v1/wellbeing/$topic',
      method: 'PUT',
      body: {'responses': responses},
      authenticated: true,
    );
  }

  static Future<void> logout() async {
    try {
      // Refresh first so logout can revoke the current refresh token even if
      // the access token expired while the app was open.
      if (await _refreshSession()) {
        final refreshToken = await AppStorage.read(key: 'atk_refresh_token');
        if (refreshToken != null) {
          await _request(
            '/auth/logout',
            body: {'refreshToken': refreshToken},
            authenticated: true,
          );
        }
      }
    } catch (_) {
      // Always clear the local session, even if the API is unavailable.
    } finally {
      _cachedDisplayName = null;
      await AppStorage.delete(key: 'atk_access_token');
      await AppStorage.delete(key: 'atk_refresh_token');
      await AppStorage.delete(key: 'atk_patient_email');
      await AppStorage.delete(key: 'atk_patient_name');
      await AppStorage.delete(key: 'atk_patient_profile_complete');
    }
  }
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  bool get isUnauthorized => statusCode == 401 || message == 'Please sign in again.';
  @override
  String toString() => message;
}
