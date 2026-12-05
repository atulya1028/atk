import '../../admin/admin_service.dart';
import '../../doctor/doctor_service.dart';
import '../../patient/services/api_client.dart';

/// Portal domain associated with a URL slug.
enum PortalScope { patient, doctor, admin }

class SessionStartupDestination {
  const SessionStartupDestination({required this.route, this.email = ''});

  final String route;
  final String email;
}

/// Resolves startup and slug destinations with strict portal isolation so each
/// portal slug (`/patient`, `/doctor`, `/admin`) evaluates only its own session.
class SessionRouter {
  SessionRouter._();

  static const Set<String> _patientEntryPaths = <String>{
    '/intro',
    '/patient',
    '/patient/login',
  };

  static const Set<String> _patientPaths = <String>{
    '/intro',
    '/patient',
    '/patient/login',
    '/home',
    '/patient/home',
    '/patient/dashboard',
    '/profile-setup',
    '/path_selection',
    '/mental_health',
    '/emotional_wellbeing',
    '/anxiety_worry',
    '/stress_management',
    '/sleep_relaxation',
    '/addiction',
    '/anxiety_worry_next',
    '/emotional_wellbeing_next',
    '/stress_management_next',
    '/sleep_relaxation_next',
  };

  static const Set<String> _patientHomeAliases = <String>{
    '/home',
    '/patient/home',
    '/patient/dashboard',
  };

  /// Normalizes raw route strings and URLs into a lowercase path without a
  /// trailing slash.
  static String normalizePath(String? rawRoute) {
    final raw = rawRoute?.trim() ?? '';
    if (raw.isEmpty) return '/';
    final parsed = Uri.tryParse(raw);
    var path = (parsed?.path ?? raw).trim().toLowerCase();
    if (!path.startsWith('/')) {
      path = '/$path';
    }
    if (path.length > 1 && path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (path == '/index.html') return '/';
    return path;
  }

  /// Identifies which portal owns [normalizedPath], or `null` for root/unknown.
  static PortalScope? portalForPath(String normalizedPath) {
    if (normalizedPath == '/admin' ||
        normalizedPath.startsWith('/admin/') ||
        normalizedPath.startsWith('/admin-')) {
      return PortalScope.admin;
    }
    if (normalizedPath == '/doctor' ||
        normalizedPath.startsWith('/doctor/') ||
        normalizedPath.startsWith('/doctor-') ||
        normalizedPath == '/doctorlogin') {
      return PortalScope.doctor;
    }
    if (_patientPaths.contains(normalizedPath) ||
        normalizedPath.startsWith('/patient/') ||
        normalizedPath.startsWith('/patient-')) {
      return PortalScope.patient;
    }
    return null;
  }

  /// Maps namespaced URLs to the route names used by existing callers.
  static String internalPath(String path) {
    if (path == '/patient/login') return path;
    if (path.startsWith('/patient/')) {
      final legacy = path.substring('/patient'.length);
      if (legacy == '/dashboard') return '/home';
      if (_patientPaths.contains(legacy)) return legacy;
    }
    return switch (path) {
      '/patient' => '/patient/login',
      '/doctor/login' || '/doctor-login' || '/doctorlogin' => '/doctor',
      '/doctor/setup' => '/doctor-setup',
      '/doctor/dashboard' => '/doctor-dashboard',
      '/admin/login' || '/admin-login' => '/admin',
      '/admin/dashboard' => '/admin-dashboard',
      _ => path,
    };
  }

  static final _passwordRecoveryPaths = {
    for (final portal in PortalScope.values) ...{
      '/${portal.name}/forgot-password': portal,
      '/${portal.name}/reset-password': portal,
    },
  };

  static PortalScope? passwordRecoveryPortal(String path) =>
      _passwordRecoveryPaths[path];

  static String? passwordResetToken(Uri? uri) {
    if (uri == null) return null;
    final path = normalizePath(uri.path);
    if (!path.endsWith('/reset-password') || passwordRecoveryPortal(path) == null) {
      return null;
    }
    try {
      return Uri.splitQueryString(uri.fragment)['token'];
    } on FormatException {
      return null;
    }
  }

  /// Selects the page used for in-app navigation and its browser URL.
  static String navigationPath(String? route) {
    final path = internalPath(normalizePath(route));
    if (_patientPaths.contains(path) || passwordRecoveryPortal(path) != null) return path;

    return switch (path) {
      '/' ||
      '/login' ||
      '/doctor' ||
      '/doctor-setup' ||
      '/doctor-dashboard' ||
      '/admin' ||
      '/admin-dashboard' => path,
      _ => switch (portalForPath(path)) {
        PortalScope.doctor => '/doctor',
        PortalScope.admin => '/admin',
        PortalScope.patient => '/patient/login',
        null => '/login',
      },
    };
  }

  static String browserPath(String route) => switch (route) {
    _ when passwordRecoveryPortal(route) != null => route,
    '/' || '/login' || '/patient/login' => route,
    '/doctor' => '/doctor/login',
    '/doctor-setup' => '/doctor/setup',
    '/doctor-dashboard' => '/doctor/dashboard',
    '/admin' => '/admin/login',
    '/admin-dashboard' => '/admin/dashboard',
    _ => '/patient$route',
  };

  static String? loginForProtectedRoute(String route) {
    if (route == '/admin-dashboard') return '/admin';
    if (route == '/doctor-setup' || route == '/doctor-dashboard') {
      return '/doctor';
    }
    if (_patientPaths.contains(route) && !_patientEntryPaths.contains(route)) {
      return '/patient/login';
    }
    return null;
  }

  static Future<bool> hasPortalSession(String login) => switch (login) {
    '/admin' => AdminService.isLoggedIn(),
    '/doctor' => DoctorService.isLoggedIn(),
    '/patient/login' => ApiClient.isLoggedIn(),
    _ => Future.value(false),
  };

  /// Chooses the web startup route from the platform route and `Uri.base`.
  static String selectInitialBrowserRoute({
    required bool isWeb,
    required String platformRoute,
    Uri? webUri,
  }) {
    if (!isWeb || webUri == null) return normalizePath(platformRoute);
    final webPath = normalizePath(webUri.path);
    if (webPath != '/') return webPath;
    if (webUri.fragment.startsWith('/')) {
      return normalizePath(webUri.fragment);
    }
    return webPath;
  }

  static Future<SessionStartupDestination> resolveStartupDestination({
    String? requestedRoute,
  }) async {
    final path = internalPath(normalizePath(requestedRoute));
    if (passwordRecoveryPortal(path) != null) {
      return SessionStartupDestination(route: path);
    }
    if (path == '/' || path == '/intro') {
      return const SessionStartupDestination(route: '/intro');
    }
    final portal = portalForPath(path);
    try {
      switch (portal) {
        case PortalScope.admin:
          return await _resolveAdminDestination(path);
        case PortalScope.doctor:
          return await _resolveDoctorDestination(path);
        case PortalScope.patient:
          return await _resolvePatientDestination(path);
        case null:
          return const SessionStartupDestination(route: '/login');
      }
    } catch (_) {
      return switch (portal) {
        PortalScope.admin => const SessionStartupDestination(route: '/admin'),
        PortalScope.doctor => const SessionStartupDestination(route: '/doctor'),
        PortalScope.patient => const SessionStartupDestination(route: '/patient/login'),
        null => const SessionStartupDestination(route: '/login'),
      };
    }
  }

  static Future<SessionStartupDestination> _resolveAdminDestination(
    String path,
  ) async {
    if (path != '/admin' && await AdminService.isLoggedIn()) {
      return const SessionStartupDestination(route: '/admin-dashboard');
    }
    return const SessionStartupDestination(route: '/admin');
  }

  static Future<SessionStartupDestination> _resolveDoctorDestination(
    String path,
  ) async {
    if (path == '/doctor') return const SessionStartupDestination(route: '/doctor');
    final doctorRoute = await DoctorService.resolveAuthenticatedRoute();
    if (doctorRoute == null) {
      return const SessionStartupDestination(route: '/doctor');
    }
    if (path == '/doctor-setup' &&
        doctorRoute == '/doctor-dashboard') {
      return const SessionStartupDestination(route: '/doctor-setup');
    }
    return SessionStartupDestination(route: doctorRoute);
  }

  static Future<SessionStartupDestination> _resolvePatientDestination(
    String path,
  ) async {
    if (path == '/patient/login') {
      return const SessionStartupDestination(route: '/patient/login');
    }
    final patientRoute = await ApiClient.resolveAuthenticatedRoute();
    if (patientRoute == null) {
      return const SessionStartupDestination(route: '/patient/login');
    }
    final email = await ApiClient.savedEmail();
    if (!_patientPaths.contains(path)) {
      return SessionStartupDestination(route: patientRoute, email: email);
    }
    if (patientRoute == '/profile-setup') {
      return SessionStartupDestination(route: '/profile-setup', email: email);
    }
    if (patientRoute == '/path_selection' && path != '/profile-setup') {
      return SessionStartupDestination(route: '/path_selection', email: email);
    }
    if (_patientHomeAliases.contains(path) || path.endsWith('_next')) {
      return SessionStartupDestination(route: '/home', email: email);
    }
    return SessionStartupDestination(route: path, email: email);
  }
}
