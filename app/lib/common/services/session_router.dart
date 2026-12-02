import '../../admin/admin_service.dart';
import '../../doctor/doctor_service.dart';
import '../../patient/services/api_client.dart';

class SessionStartupDestination {
  const SessionStartupDestination({required this.route, this.email = ''});

  final String route;
  final String email;
}

/// Resolves the initial dashboard/setup route across patient, doctor, and admin
/// sessions so logged-in users bypass the intro slider and login forms.
class SessionRouter {
  SessionRouter._();

  static Future<SessionStartupDestination> resolveStartupDestination() async {
    try {
      final patientRoute = await ApiClient.resolveAuthenticatedRoute();
      if (patientRoute != null) {
        final email = await ApiClient.savedEmail();
        return SessionStartupDestination(route: patientRoute, email: email);
      }
      final doctorRoute = await DoctorService.resolveAuthenticatedRoute();
      if (doctorRoute != null) {
        return SessionStartupDestination(route: doctorRoute);
      }
      if (await AdminService.isLoggedIn()) {
        return const SessionStartupDestination(route: '/admin-dashboard');
      }
    } catch (_) {}
    return const SessionStartupDestination(route: '/');
  }
}
