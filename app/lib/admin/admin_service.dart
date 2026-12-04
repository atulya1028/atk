import 'dart:convert';
import 'package:atk/common/services/http_helpers.dart';
import 'package:http/http.dart' as http;
import '../patient/services/api_client.dart';
import '../patient/services/app_storage.dart';

class AdminService {
  AdminService._();

  static const _tokenKey = 'atk_admin_token';
  static const _refreshKey = 'atk_admin_refresh_token';
  static String? _cachedToken;

  static String get baseUrl => ApiClient.baseUrl;

  static Future<String?> getToken() async {
    if (_cachedToken != null && _cachedToken!.isNotEmpty) return _cachedToken;
    final token = await AppStorage.read(key: _tokenKey);
    if (token != null && token.isNotEmpty) {
      _cachedToken = token;
      return token;
    }
    return _cachedToken;
  }

  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    if (token != null &&
        token.isNotEmpty &&
        AtkHttpHelpers.isJwtValidForRole(token, 'admin')) {
      return true;
    }
    final refreshed = await _refreshSession();
    if (!refreshed && token != null) {
      _cachedToken = null;
      await AppStorage.delete(key: _tokenKey);
    }
    return refreshed;
  }

  static Future<bool> _refreshSession() => AtkHttpHelpers.refreshSession(
    baseUrl: baseUrl,
    lockKey: _refreshKey,
    expectedRole: 'admin',
    readRefreshToken: () => AppStorage.read(key: _refreshKey),
    writeTokens: (accessToken, refreshToken) async {
      _cachedToken = accessToken;
      await AppStorage.write(key: _tokenKey, value: accessToken);
      if (refreshToken != null) {
        await AppStorage.write(key: _refreshKey, value: refreshToken);
      }
    },
    clearTokens: () async {
      _cachedToken = null;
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
              Uri.parse('$baseUrl/auth/logout'),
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
      _cachedToken = null;
      await AppStorage.delete(key: _tokenKey);
      await AppStorage.delete(key: _refreshKey);
      await AppStorage.delete(key: 'atk_admin_email');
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

  static Future<Map<String, dynamic>> _saveAdminSession(
    Map<String, dynamic> decoded,
    String fallbackEmail,
  ) async {
    final accessToken = decoded['accessToken'] as String?;
    final refreshToken = decoded['refreshToken'] as String?;
    final user = decoded['user'];
    if (accessToken == null ||
        accessToken.isEmpty ||
        user is! Map ||
        user['role'] != 'admin') {
      throw Exception(
        decoded['error'] as String? ?? 'Unable to sign in. Please try again.',
      );
    }
    final resolvedEmail =
        (user['email'] as String?)?.trim().toLowerCase() ??
        fallbackEmail.trim().toLowerCase();
    _cachedToken = accessToken;
    await AppStorage.write(key: _tokenKey, value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await AppStorage.write(key: _refreshKey, value: refreshToken);
    } else {
      await AppStorage.delete(key: _refreshKey);
    }
    if (resolvedEmail.isNotEmpty) {
      await AppStorage.write(key: 'atk_admin_email', value: resolvedEmail);
    }
    return decoded;
  }

  static Future<void> signInWithPassword(String password) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final uri = Uri.parse('$baseUrl/auth/admin/password');
    final response = await _sendSafe(
      () => http.post(
        uri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'password': password}),
      ).timeout(const Duration(seconds: 30)),
    );
    final result = _safeJsonDecode(response.body);
    if (response.statusCode != 200) {
      throw Exception(result['error'] ?? 'Unable to sign in. Please try again.');
    }
    await _saveAdminSession(result, '');
  }

  static Future<Map<String, dynamic>> loginWithPassword(
    String identifier,
    String password,
  ) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final normalized = identifier.trim().toLowerCase();
    final uri = Uri.parse('$baseUrl/auth/login');
    final response = await _sendSafe(
      () => http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'email': normalized,
              'username': normalized,
              'password': password,
              'role': 'admin',
            }),
          )
          .timeout(const Duration(seconds: 60)),
    );
    final decoded = _safeJsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ??
            'Invalid email/username or password (${response.statusCode}).',
      );
    }
    return _saveAdminSession(decoded, normalized);
  }

  static Future<Map<String, dynamic>> sendOtp(
    String email, {
    String? purpose,
  }) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final uri = Uri.parse('$baseUrl/auth/send-otp');
    final response = await _sendSafe(() => http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'role': 'admin',
            'purpose': ?purpose,
          }),
        )
        .timeout(const Duration(seconds: 60)));

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Failed to send admin verification code.',
      );
    }

    return decoded;
  }

  static Future<List<dynamic>> getAdmins() async {
    final uri = Uri.parse('$baseUrl/admin/admins');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Failed to load administrators list.',
      );
    }

    return (decoded['admins'] as List?) ?? [];
  }

  static Future<Map<String, dynamic>> createAdmin({
    required String fullName,
    required String email,
    required String password,
    String? phoneNumber,
  }) async {
    final uri = Uri.parse('$baseUrl/admin/admins');
    final cleanPhone = phoneNumber?.trim() ?? '';
    final response = await _sendAuthed(
      (headers) => http
          .post(
            uri,
            headers: headers,
            body: jsonEncode({
              'fullName': fullName.trim(),
              'email': email.trim().toLowerCase(),
              'password': password,
              if (cleanPhone.isNotEmpty) 'phoneNumber': cleanPhone,
            }),
          )
          .timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Failed to create administrator.',
      );
    }

    return decoded;
  }

  static Future<void> deleteAdmin(String id) async {
    final uri = Uri.parse('$baseUrl/admin/admins/$id');
    final response = await _sendAuthed(
      (headers) => http.delete(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(
        decoded['error'] as String? ?? 'Failed to remove administrator.',
      );
    }
  }

  static Future<Map<String, dynamic>> verifyOtp(String email, String otp) async {
    AtkHttpHelpers.requireSecureTransport(baseUrl);
    final uri = Uri.parse('$baseUrl/auth/verify-otp');
    final response = await _sendSafe(() => http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'otp': otp.trim(),
            'role': 'admin',
          }),
        )
        .timeout(const Duration(seconds: 30)));

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        decoded['error'] as String? ?? 'Invalid or expired verification code.',
      );
    }

    final accessToken = decoded['accessToken'] as String?;
    final refreshToken = decoded['refreshToken'] as String?;
    if (accessToken == null || accessToken.isEmpty) {
      throw Exception('Sign-in did not return an active session. Please try again.');
    }
    _cachedToken = accessToken;
    await AppStorage.write(key: _tokenKey, value: accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await AppStorage.write(key: _refreshKey, value: refreshToken);
    } else {
      await AppStorage.delete(key: _refreshKey);
    }
    await AppStorage.write(key: 'atk_admin_email', value: email.trim().toLowerCase());

    return decoded;
  }

  static Future<Map<String, dynamic>> getProfile() async {
    final uri = Uri.parse('$baseUrl/admin/profile');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load admin profile.');
    }

    return (decoded['admin'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> getStats({String? category}) async {
    final q = category != null && category.isNotEmpty
        ? '?category=${Uri.encodeQueryComponent(category)}'
        : '';
    final uri = Uri.parse('$baseUrl/admin/stats$q');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load admin statistics.');
    }

    return decoded;
  }

  static Future<List<dynamic>> getSubmissions({String? stage}) async {
    final q = stage != null && stage.isNotEmpty
        ? '?stage=${Uri.encodeQueryComponent(stage)}'
        : '';
    final uri = Uri.parse('$baseUrl/admin/submissions$q');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load submissions.');
    }

    return (decoded['submissions'] as List?) ?? [];
  }

  static Future<List<dynamic>> getLogs() async {
    final uri = Uri.parse('$baseUrl/admin/logs');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load audit logs.');
    }

    return (decoded['logs'] as List?) ?? [];
  }

  static Future<List<dynamic>> getDoctors() async {
    final uri = Uri.parse('$baseUrl/admin/doctors');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load doctors list.');
    }

    return (decoded['doctors'] as List?) ?? [];
  }

  static Future<Map<String, dynamic>> createDoctor({
    required String email,
    required String fullName,
    String? specialization,
    List<String>? specializations,
    String? phoneNumber,
    String? servicePincode,
  }) async {
    final uri = Uri.parse('$baseUrl/admin/doctors');
    final specList = specializations
        ?.map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final response = await _sendAuthed(
      (headers) => http
          .post(
            uri,
            headers: headers,
            body: jsonEncode({
              'email': email.trim().toLowerCase(),
              'fullName': fullName.trim(),
              'name': fullName.trim(),
              if (specList != null) ...{
                'specializations': specList,
                'specialization': specList.join(', '),
              } else if (specialization != null)
                'specialization': specialization.trim(),
              if (phoneNumber != null) 'phoneNumber': phoneNumber.trim(),
              if (servicePincode != null) 'servicePincode': servicePincode.trim(),
            }),
          )
          .timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to create doctor.');
    }

    return decoded;
  }

  static Future<Map<String, dynamic>> updateDoctor(
    String id, {
    String? fullName,
    String? specialization,
    List<String>? specializations,
    String? phoneNumber,
    String? servicePincode,
  }) async {
    final uri = Uri.parse('$baseUrl/admin/doctors/$id');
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
              if (fullName != null) 'fullName': fullName.trim(),
              if (fullName != null) 'name': fullName.trim(),
              if (specList != null) ...{
                'specializations': specList,
                'specialization': specList.join(', '),
              } else if (specialization != null)
                'specialization': specialization.trim(),
              if (phoneNumber != null) 'phoneNumber': phoneNumber.trim(),
              if (servicePincode != null) 'servicePincode': servicePincode.trim(),
            }),
          )
          .timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to update doctor.');
    }

    return decoded;
  }

  static Future<void> deleteDoctor(String id) async {
    final uri = Uri.parse('$baseUrl/admin/doctors/$id');
    final response = await _sendAuthed(
      (headers) => http.delete(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to delete doctor.');
    }
  }

  static Future<List<dynamic>> getPatients() async {
    final uri = Uri.parse('$baseUrl/admin/patients');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load patients directory.');
    }

    return (decoded['patients'] as List?) ?? [];
  }

  static Future<Map<String, dynamic>> updatePatient(
    String id, {
    String? fullName,
    String? phoneNumber,
    String? ageGroup,
    String? gender,
    String? postcode,
    String? occupation,
    String? maritalStatus,
  }) async {
    final uri = Uri.parse('$baseUrl/admin/patients/$id');
    final response = await _sendAuthed(
      (headers) => http
          .put(
            uri,
            headers: headers,
            body: jsonEncode({
              if (fullName != null) 'fullName': fullName.trim(),
              if (phoneNumber != null) 'phoneNumber': phoneNumber.trim(),
              if (ageGroup != null) 'ageGroup': ageGroup.trim(),
              if (gender != null) 'gender': gender.trim(),
              if (postcode != null) 'postcode': postcode.trim(),
              if (occupation != null) 'occupation': occupation.trim(),
              if (maritalStatus != null) 'maritalStatus': maritalStatus.trim(),
            }),
          )
          .timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to update patient.');
    }

    return decoded;
  }

  static Future<void> deletePatient(String id) async {
    final uri = Uri.parse('$baseUrl/admin/patients/$id');
    final response = await _sendAuthed(
      (headers) => http.delete(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to delete patient.');
    }
  }

  static Future<Map<String, dynamic>> getAnalytics({String? category}) async {
    final q = category != null && category.isNotEmpty && category != 'ALL'
        ? '?category=${Uri.encodeQueryComponent(category)}'
        : '';
    final uri = Uri.parse('$baseUrl/admin/analytics$q');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load analytics.');
    }
    return decoded;
  }

  static Future<Map<String, dynamic>> getDiagnostics() async {
    final uri = Uri.parse('$baseUrl/admin/diagnostics');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load diagnostics.');
    }
    return decoded;
  }

  static Future<Map<String, dynamic>> sendTestEmail() async {
    final uri = Uri.parse('$baseUrl/admin/diagnostics/test-email');
    final response = await _sendAuthed(
      (headers) => http.post(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to send test email.');
    }
    return decoded;
  }

  static Future<void> purgeLogs() async {
    final uri = Uri.parse('$baseUrl/admin/purge-logs');
    final response = await _sendAuthed(
      (headers) => http.post(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to purge logs.');
    }
  }

  static Future<Map<String, dynamic>> getSurveyEditor({String? category}) async {
    final q = category != null && category.isNotEmpty
        ? '?category=${Uri.encodeQueryComponent(category)}'
        : '';
    final uri = Uri.parse('$baseUrl/admin/survey-editor$q');
    final response = await _sendAuthed(
      (headers) => http.get(uri, headers: headers).timeout(const Duration(seconds: 30)),
    );

    final decoded = _safeJsonDecode(response.body);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? 'Failed to load survey editor data.');
    }
    return decoded;
  }

  static Future<void> saveSurveySettings(Map<String, dynamic> settings) async {
    final uri = Uri.parse('$baseUrl/admin/survey-editor/settings');
    final response = await _sendAuthed(
      (headers) => http
          .post(uri, headers: headers, body: jsonEncode(settings))
          .timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to save survey settings.');
    }
  }

  static Future<void> saveQuestion(Map<String, dynamic> question) async {
    final uri = Uri.parse('$baseUrl/admin/survey-editor/question');
    final response = await _sendAuthed(
      (headers) => http
          .post(uri, headers: headers, body: jsonEncode(question))
          .timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to save question.');
    }
  }

  static Future<void> resetPatientSurvey(String userId) async {
    final uri = Uri.parse('$baseUrl/admin/reset-patient-survey');
    final response = await _sendAuthed(
      (headers) => http
          .post(uri, headers: headers, body: jsonEncode({'userId': userId}))
          .timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to reset survey.');
    }
  }

  static Future<void> updateSubmissionTriage(
    String id, {
    String? status,
    String? assignedDoctorId,
    String? clinicalNotes,
  }) async {
    final uri = Uri.parse('$baseUrl/admin/submissions/$id/triage');
    final body = <String, dynamic>{};
    if (status != null) body['triageStatus'] = status;
    if (assignedDoctorId != null) body['assignedDoctorId'] = assignedDoctorId;
    if (clinicalNotes != null) body['clinicalNotes'] = clinicalNotes;
    final response = await _sendAuthed(
      (headers) => http
          .put(uri, headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to update triage.');
    }
  }

  static Future<void> deleteSubmission(String id) async {
    final uri = Uri.parse('$baseUrl/admin/submissions/$id');
    final response = await _sendAuthed(
      (headers) => http.delete(uri, headers: headers).timeout(const Duration(seconds: 25)),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decoded = _safeJsonDecode(response.body);
      throw Exception(decoded['error'] as String? ?? 'Failed to delete submission.');
    }
  }
}
