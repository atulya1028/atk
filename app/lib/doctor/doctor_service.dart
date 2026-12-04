import 'dart:async';
import 'dart:convert';
import 'package:atk/common/services/http_helpers.dart';
import 'package:http/http.dart' as http;
import '../patient/services/api_client.dart';
import '../patient/services/app_storage.dart';

class DoctorService {
  DoctorService._();

  static const _tokenKey = 'atk_doctor_token';
  static const _refreshKey = 'atk_doctor_refresh_token';

  static String get baseUrl => ApiClient.baseUrl;

  static Future<String?> getToken() async {
    return AppStorage.read(key: _tokenKey);
  }

  static Future<bool> isSavedProfileComplete() async {
    final flag = await AppStorage.read(key: 'atk_doctor_profile_complete');
    return flag == 'true';
  }

  static Future<String> savedEmail() async {
    return (await AppStorage.read(key: 'atk_doctor_email')) ?? '';
  }

  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    if (token != null &&
        token.isNotEmpty &&
        AtkHttpHelpers.isJwtValidForRole(token, 'doctor')) {
      return true;
    }
    return false;
  }

  /// Returns `/doctor-dashboard` or `/doctor-setup` when a doctor token is
  /// persisted, or `null` when signed out.
  static Future<String?> resolveAuthenticatedRoute() async {
    if (!await isLoggedIn()) return null;
    final savedFlag = await AppStorage.read(key: 'atk_doctor_profile_complete');
    if (savedFlag == 'true') return '/doctor-dashboard';
    if (savedFlag == 'false') return '/doctor-setup';
    try {
      final doc = await getProfile();
      final fullName = (doc['fullName'] as String?)?.trim() ?? '';
      final pin = (doc['servicePincode'] as String?)?.trim() ?? '';
      final complete =
          fullName.length >= 2 && fullName != 'Doctor' && pin.length >= 2;
      await AppStorage.write(
        key: 'atk_doctor_profile_complete',
        value: complete ? 'true' : 'false',
      );
      return complete ? '/doctor-dashboard' : '/doctor-setup';
    } catch (_) {
      return '/doctor-dashboard';
    }
  }

  static Future<bool> _refreshSession() => AtkHttpHelpers.refreshSession(
    baseUrl: baseUrl,
    lockKey: _refreshKey,
    expectedRole: 'doctor',
    readRefreshToken: () => AppStorage.read(key: _refreshKey),
    writeTokens: (accessToken, refreshToken) async {
      await AppStorage.write(key: _tokenKey, value: accessToken);
      if (refreshToken != null) {
        await AppStorage.write(key: _refreshKey, value: refreshToken);
      }
    },
    clearTokens: () async {
      await AppStorage.delete(key: _tokenKey);
      await AppStorage.delete(key: _refreshKey);
    },
  );

  static Future<void> signOut() async {
    try {
      AtkHttpHelpers.requireSecureTransport(baseUrl);
      final refreshToken = await AppStorage.read(key: _refreshKey);
      var accessToken = await getToken();
      if ((accessToken == null || AtkHttpHelpers.isJwtExpired(accessToken)) &&
          refreshToken != null) {
        if (await _refreshSession()) {
          accessToken = await getToken();
        }
      }
      final currentRefresh = await AppStorage.read(key: _refreshKey);
      if (accessToken != null &&
          accessToken.isNotEmpty &&
          currentRefresh != null &&
          currentRefresh.isNotEmpty) {
        await http
            .post(
              Uri.parse('$baseUrl/auth/doctor/logout'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $accessToken',
              },
              body: jsonEncode({'refreshToken': currentRefresh}),
            )
            .timeout(const Duration(seconds: 15));
      }
    } catch (_) {
      // Always clear local session even if network revoke fails.
    } finally {
      await AppStorage.delete(key: _tokenKey);
      await AppStorage.delete(key: _refreshKey);
      await AppStorage.delete(key: 'atk_doctor_email');
      await AppStorage.delete(key: 'atk_doctor_name');
      await AppStorage.delete(key: 'atk_doctor_profile_complete');
    }
  }

  static Future<http.Response> _sendAuthed(
    Future<http.Response> Function(Map<String, String> headers) action,
  ) {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    return AtkHttpHelpers.sendAuthenticated(
      action: action,
      readAccessToken: getToken,
      onUnauthorizedRefresh: _refreshSession,
    );
  }

  static Future<http.Response> _sendSafe(
    Future<http.Response> Function() action,
  ) => AtkHttpHelpers.sendSafe(action);

  static Map<String, dynamic> _safeJsonDecode(String body) =>
      AtkHttpHelpers.safeJsonDecode(body);

  static Future<Map<String, dynamic>> sendOtp(
    String email, {
    String? purpose,
  }) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final uri = Uri.parse('$baseUrl/auth/doctor/send-otp');
    final response = await _sendSafe(() => http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'role': 'doctor',
            'purpose': ?purpose,
          }),
        )
        .timeout(const Duration(seconds: 60)));

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Failed to send doctor verification code (${response.statusCode}).',
      );
    }

    return decoded;
  }

  static Future<Map<String, dynamic>> loginWithPassword(
    String email,
    String password,
  ) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final uri = Uri.parse('$baseUrl/auth/doctor/login');
    final response = await _sendSafe(() => http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'password': password,
            'role': 'doctor',
          }),
        )
        .timeout(const Duration(seconds: 60)));

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Invalid email or password (${response.statusCode}).',
      );
    }

    return _saveDoctorSession(decoded, email);
  }

  static Future<Map<String, dynamic>> registerWithOtp({
    required String email,
    required String password,
    required String otp,
  }) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final uri = Uri.parse('$baseUrl/auth/doctor/register');
    final response = await _sendSafe(() => http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'password': password,
            'otp': otp.trim(),
            'role': 'doctor',
          }),
        )
        .timeout(const Duration(seconds: 60)));

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Registration failed (${response.statusCode}).',
      );
    }

    return _saveDoctorSession(decoded, email);
  }

  static Future<Map<String, dynamic>> verifyOtp(String email, String otp) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final uri = Uri.parse('$baseUrl/auth/doctor/verify-otp');
    final response = await _sendSafe(() => http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'otp': otp.trim(),
            'role': 'doctor',
          }),
        )
        .timeout(const Duration(seconds: 60)));

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Invalid or expired verification code (${response.statusCode}).',
      );
    }

    return _saveDoctorSession(decoded, email);
  }

  static Future<Map<String, dynamic>> _saveDoctorSession(
    Map<String, dynamic> decoded,
    String email,
  ) async {
    final accessToken = decoded['accessToken'] as String?;
    final refreshToken = decoded['refreshToken'] as String?;
    final user = decoded['user'];
    final returnedRole = user is Map ? user['role'] as String? : null;
    if (returnedRole != null &&
        returnedRole.isNotEmpty &&
        returnedRole != 'doctor') {
      throw Exception(
        'This account belongs to the $returnedRole portal. Please use the $returnedRole sign-in.',
      );
    }
    if (accessToken == null || accessToken.isEmpty) {
      throw Exception('Sign-in did not return an active session. Please try again.');
    }
    await AppStorage.write(key: _tokenKey, value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await AppStorage.write(key: _refreshKey, value: refreshToken);
    } else {
      await AppStorage.delete(key: _refreshKey);
    }
    await AppStorage.write(key: 'atk_doctor_email', value: email.trim().toLowerCase());
    final profileComplete = decoded['isProfileComplete'] as bool? ?? false;
    await AppStorage.write(
      key: 'atk_doctor_profile_complete',
      value: profileComplete ? 'true' : 'false',
    );

    return decoded;
  }

  static Future<Map<String, dynamic>> getProfile() async {
    final uri = Uri.parse('$baseUrl/doctor/profile');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Failed to load doctor profile (${response.statusCode}).',
      );
    }

    return _extractDoctorMap(decoded);
  }

  static Map<String, dynamic> _extractDoctorMap(Map<String, dynamic> decoded) {
    final doc = decoded['doctor'];
    if (doc is Map<String, dynamic>) return doc;
    if (doc is Map) return Map<String, dynamic>.from(doc);
    return <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> updateProfile({
    String? name,
    String? specialization,
    List<String>? specializations,
    String? servicePincode,
    String? phoneNumber,
  }) async {
    final uri = Uri.parse('$baseUrl/doctor/profile');
    final specList = specializations
        ?.map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final response = await _sendAuthed(
      (headers) => http
          .put(
            uri,
            headers: headers,
            body: jsonEncode({
              if (name != null) 'name': name.trim(),
              if (specList != null) ...{
                'specializations': specList,
                'specialization': specList.join(', '),
              } else if (specialization != null)
                'specialization': specialization.trim(),
              if (servicePincode != null) 'servicePincode': servicePincode.trim(),
              if (phoneNumber != null) 'phoneNumber': phoneNumber.trim(),
            }),
          )
          .timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Failed to update doctor profile (${response.statusCode}).',
      );
    }

    await AppStorage.write(key: 'atk_doctor_profile_complete', value: 'true');
    return _extractDoctorMap(decoded);
  }

  static Future<Map<String, dynamic>> getPatients({bool forceRefresh = false}) async {
    final baseUri = Uri.parse('$baseUrl/doctor/patients');
    final uri = forceRefresh
        ? baseUri.replace(
            queryParameters: {
              ...baseUri.queryParameters,
              '_ts': DateTime.now().millisecondsSinceEpoch.toString(),
            },
          )
        : baseUri;
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Failed to load patients list (${response.statusCode}).',
      );
    }

    return decoded;
  }
}
