import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Thrown when an API request fails with an HTTP status code or network error.
class SessionExpiredException implements Exception {
  const SessionExpiredException([
    this.message = 'Your session has expired. Please sign in again.',
  ]);
  final String message;
  @override
  String toString() => message;
}

/// Shared HTTP, JSON parsing, token refresh, and host-policy helpers used by app API services.
class AtkHttpHelpers {
  AtkHttpHelpers._();

  static final Map<String, Future<bool>> _refreshInFlight = {};

  /// Allows only the single canonical AWS EC2 host. Legacy/local hosts are commented out.
  static bool isLocalOrAllowedHttpHost(Uri? uri) {
    final host = uri?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
    return host == 'novtekatk.51.20.4.247.nip.io';
    // Legacy non-EC2 hosts disabled:
    // host == 'localhost' ||
    // host == '127.0.0.1' ||
    // host == '::1' ||
    // host == 'novtekatk.com' ||
    // host == 'www.novtekatk.com' ||
    // RegExp(r'^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$').hasMatch(host) ||
    // host.endsWith('.nip.io') ||
    // host.endsWith('.duckdns.org');
  }

  /// Ensures release builds communicate over HTTPS or an explicitly allowed HTTP host.
  static void requireSecureTransport(String baseUrl) {
    final parsed = Uri.tryParse(baseUrl);
    if (kReleaseMode &&
        !isLocalOrAllowedHttpHost(parsed) &&
        parsed?.scheme != 'https') {
      throw Exception('The production API must use HTTPS.');
    }
  }

  /// Returns `true` only if [token] is malformed (not a valid 3-part JWT payload).
  /// Session timeout is disabled, so tokens remain valid until explicit logout.
  static bool isJwtExpired(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return true;
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      return payload is! Map;
    } catch (_) {
      return true;
    }
  }

  /// Returns `true` when [token] is a well-formed JWT whose `role` claim (when
  /// present) strictly matches [expectedRole] (`user`, `doctor`, or `admin`).
  static bool isJwtValidForRole(String token, String expectedRole) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return false;
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is! Map) return false;
      final role = payload['role'] as String?;
      if (role != null && role.isNotEmpty && role != expectedRole) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Deduplicates concurrent token refresh attempts per refresh token key.
  static Future<bool> refreshSession({
    required String baseUrl,
    required Future<String?> Function() readRefreshToken,
    required Future<void> Function(String accessToken, String? refreshToken) writeTokens,
    required Future<void> Function() clearTokens,
    String lockKey = 'default',
    String? expectedRole,
  }) {
    final existing = _refreshInFlight[lockKey];
    if (existing != null) return existing;

    final future = () async {
      final refreshToken = await readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) return false;
      try {
        requireSecureTransport(baseUrl);
        final portal = expectedRole == 'user' ? 'patient' : expectedRole;
        final authPath = portal == null ? '/auth' : '/auth/$portal';
        final uri = Uri.parse('$baseUrl$authPath/refresh');
        final response = await sendSafe(() => http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'refreshToken': refreshToken,
                if (expectedRole != null && expectedRole.isNotEmpty)
                  'role': expectedRole,
              }),
            )
            .timeout(const Duration(seconds: 30)));
        if (response.statusCode == 401 || response.statusCode == 403) {
          if (await readRefreshToken() == refreshToken) {
            await clearTokens();
          }
          return false;
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return false;
        }
        final decoded = safeJsonDecode(response.body);
        final newAccess = decoded['accessToken'] as String?;
        final newRefresh = decoded['refreshToken'] as String?;
        if (newAccess == null || newAccess.isEmpty) {
          return false;
        }
        if (await readRefreshToken() != refreshToken) {
          revokeSession(
            baseUrl: baseUrl,
            portal: portal,
            accessToken: newAccess,
            refreshToken: newRefresh,
          );
          return false;
        }
        await writeTokens(
          newAccess,
          (newRefresh != null && newRefresh.isNotEmpty) ? newRefresh : null,
        );
        return true;
      } catch (_) {
        // Keep stored tokens on transient network/offline failures so user stays signed in.
        return false;
      }
    }();

    _refreshInFlight[lockKey] = future;
    future.whenComplete(() => _refreshInFlight.remove(lockKey));
    return future;
  }

  /// Revokes the refresh token in the background after local sign-out.
  static void revokeSession({
    required String baseUrl,
    required String? portal,
    required String? accessToken,
    required String? refreshToken,
  }) {
    if (accessToken == null || accessToken.isEmpty ||
        refreshToken == null || refreshToken.isEmpty) {
      return;
    }
    unawaited(() async {
      try {
        requireSecureTransport(baseUrl);
        final authPath = portal == null ? '/auth' : '/auth/$portal';
        await http.post(
          Uri.parse('$baseUrl$authPath/logout'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $accessToken',
          },
          body: jsonEncode({'refreshToken': refreshToken}),
        ).timeout(const Duration(seconds: 15));
      } catch (_) {
        // Local sign-out is already complete.
      }
    }());
  }

  /// Safely decodes a JSON object response body, returning `{}` on empty or
  /// non-object payloads.
  static Map<String, dynamic> safeJsonDecode(String body) {
    if (body.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  /// Executes an HTTP call and normalizes timeouts/network errors into readable
  /// [Exception] messages.
  static Future<http.Response> sendSafe(
    Future<http.Response> Function() action,
  ) async {
    try {
      return await action();
    } on TimeoutException {
      throw Exception(
        'Request timed out. Please check your network connection.',
      );
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      if (e is Exception) {
        throw Exception(e.toString().replaceFirst('Exception: ', ''));
      }
      throw Exception('Network connection error: $e');
    }
  }

  /// Builds JSON headers with an authenticated Bearer token.
  static Future<Map<String, String>> authHeaders(
    Future<String?> Function() readToken, {
    bool requireToken = false,
  }) async {
    final token = await readToken();
    if (requireToken && (token == null || token.isEmpty)) {
      throw const SessionExpiredException('Please sign in again.');
    }
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Sends an authenticated request, performing single-flight token refresh on 401.
  static Future<http.Response> sendAuthenticated({
    required Future<http.Response> Function(Map<String, String> headers) action,
    required Future<String?> Function() readAccessToken,
    required Future<bool> Function() onUnauthorizedRefresh,
  }) async {
    final headers = await authHeaders(readAccessToken, requireToken: true);
    var response = await sendSafe(() => action(headers));
    if (response.statusCode == 401) {
      final refreshed = await onUnauthorizedRefresh();
      if (refreshed) {
        final retryHeaders = await authHeaders(readAccessToken, requireToken: true);
        response = await sendSafe(() => action(retryHeaders));
      } else {
        throw const SessionExpiredException();
      }
    }
    return response;
  }

  /// Decodes the response body and throws an [Exception] with the server's
  /// `error` field (or [fallbackError]) when the status code is not 2xx.
  static Map<String, dynamic> decodeOrThrow(
    http.Response response, {
    required String fallbackError,
  }) {
    final decoded = safeJsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded['error'] as String? ?? fallbackError);
    }
    return decoded;
  }
}
