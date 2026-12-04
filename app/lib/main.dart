import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:atk/patient/pages/profile_setup_page.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/bloc/addiction_dashboard_cubit.dart';
import 'package:atk/patient/bloc/home_cubit.dart';
import 'package:atk/patient/bloc/intro_cubit.dart';
import 'package:atk/patient/bloc/login_cubit.dart';
import 'package:atk/patient/bloc/wellbeing_cubit.dart';

import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalMaterialLocalizations, GlobalCupertinoLocalizations;

import 'patient/pages/intro_slider_page.dart';
import 'patient/pages/login_page.dart';
import 'patient/pages/mental_health_page.dart';
import 'patient/pages/path_selection_page.dart';
import 'patient/pages/emotional_wellbeing_page.dart';
import 'patient/pages/anxiety_worry_page.dart';
import 'patient/pages/stress_management_page.dart';
import 'patient/pages/sleep_relaxation_page.dart';
import 'patient/pages/home_page.dart';
import 'patient/pages/addiction_assignment_page.dart';
import 'patient/pages/checkin_summary_page.dart';
import 'doctor/doctor_login_page.dart';
import 'doctor/doctor_profile_setup_page.dart';
import 'doctor/doctor_dashboard_page.dart';
import 'admin/admin_login_page.dart';
import 'admin/admin_dashboard_page.dart';
import 'common/services/session_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  final requestedRoute = SessionRouter.selectInitialBrowserRoute(
    isWeb: kIsWeb,
    platformRoute: WidgetsBinding.instance.platformDispatcher.defaultRouteName,
    webUri: kIsWeb ? Uri.base : null,
  );
  final startup = await SessionRouter.resolveStartupDestination(
    requestedRoute: requestedRoute,
  );
  runApp(
    MyApp(
      initialRoute: startup.route,
      initialEmail: startup.email,
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    this.initialRoute = '/',
    this.initialEmail = '',
  });

  final String initialRoute;
  final String initialEmail;

  @override
  Widget build(BuildContext context) {
    // Shared transparent overlay state removes Material 3 hover, focus, and ripple
    // tinting on every button, checkbox, radio, tab, and menu trigger.
    const noOverlay = WidgetStatePropertyAll<Color?>(Colors.transparent);
    // Replace default zoom/slide route animations with instant page switches so
    // browser navigation feels steady like a standard web application.
    const noTransitions = PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _SteadyPageTransitionsBuilder(),
        TargetPlatform.iOS: _SteadyPageTransitionsBuilder(),
        TargetPlatform.linux: _SteadyPageTransitionsBuilder(),
        TargetPlatform.macOS: _SteadyPageTransitionsBuilder(),
        TargetPlatform.windows: _SteadyPageTransitionsBuilder(),
        TargetPlatform.fuchsia: _SteadyPageTransitionsBuilder(),
      },
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Novtek ATK',
      // Disable scroll glow/stretch effects across all scrollable web containers.
      scrollBehavior: const _SteadyScrollBehavior(),

      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],

      supportedLocales: const [Locale('en', '')],

      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Inter',
        // Disable InkWell / Material hover and ripple splash colors app-wide.
        hoverColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        focusColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        pageTransitionsTheme: noTransitions,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5), // Electric Indigo
          primary: const Color(0xFF4F46E5),
          secondary: const Color(0xFF0F172A), // Slate Navy
          tertiary: const Color(0xFF06B6D4), // Cyan Accent
          surface: const Color(0xFFF8FAFC),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        appBarTheme: const AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: Colors.transparent,
          centerTitle: true,
          titleTextStyle: TextStyle(
            fontFamily: 'Inter',
            color: Color(0xFF0F172A),
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          iconTheme: IconThemeData(color: Color(0xFF0F172A)),
        ),
        cardTheme: CardThemeData(
          elevation: 2,
          shadowColor: const Color(0xFF0F172A).withValues(alpha: 0.06),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          color: Colors.white,
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          hoverColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 16,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: Color(0xFF4F46E5), width: 2),
          ),
          labelStyle: const TextStyle(color: Color(0xFF64748B), fontFamily: 'Inter'),
          floatingLabelStyle: const TextStyle(color: Color(0xFF4F46E5), fontFamily: 'Inter', fontWeight: FontWeight.w600),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: const Color(0xFF4F46E5),
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ).copyWith(
            overlayColor: noOverlay,
            elevation: const WidgetStatePropertyAll<double?>(0),
            splashFactory: NoSplash.splashFactory,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            elevation: 0,
            backgroundColor: const Color(0xFF4F46E5),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
            ),
          ).copyWith(
            overlayColor: noOverlay,
            elevation: const WidgetStatePropertyAll<double?>(0),
            splashFactory: NoSplash.splashFactory,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: const ButtonStyle(
            overlayColor: noOverlay,
            elevation: WidgetStatePropertyAll<double?>(0),
            surfaceTintColor: noOverlay,
            splashFactory: NoSplash.splashFactory,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: const ButtonStyle(
            overlayColor: noOverlay,
            elevation: WidgetStatePropertyAll<double?>(0),
            surfaceTintColor: noOverlay,
            splashFactory: NoSplash.splashFactory,
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: const ButtonStyle(
            overlayColor: noOverlay,
            elevation: WidgetStatePropertyAll<double?>(0),
            surfaceTintColor: noOverlay,
            splashFactory: NoSplash.splashFactory,
          ),
        ),
        checkboxTheme: const CheckboxThemeData(overlayColor: noOverlay),
        radioTheme: const RadioThemeData(overlayColor: noOverlay),
        switchTheme: const SwitchThemeData(overlayColor: noOverlay),
        tabBarTheme: const TabBarThemeData(overlayColor: noOverlay),
        navigationBarTheme: const NavigationBarThemeData(overlayColor: noOverlay),
        popupMenuTheme: const PopupMenuThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        chipTheme: const ChipThemeData(
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          pressElevation: 0,
        ),
        drawerTheme: const DrawerThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
        ),
        dialogTheme: const DialogThemeData(
          surfaceTintColor: Colors.transparent,
        ),
        listTileTheme: const ListTileThemeData(tileColor: Colors.transparent),
        dataTableTheme: const DataTableThemeData(
          dataRowColor: noOverlay,
          headingRowColor: noOverlay,
        ),
        scrollbarTheme: const ScrollbarThemeData(
          thickness: WidgetStatePropertyAll<double?>(6),
          thumbColor: WidgetStatePropertyAll<Color?>(Color(0xFFCBD5E1)),
          trackColor: noOverlay,
          trackBorderColor: noOverlay,
        ),
        menuButtonTheme: MenuButtonThemeData(
          style: const ButtonStyle(
            overlayColor: noOverlay,
            splashFactory: NoSplash.splashFactory,
          ),
        ),
      ),

          initialRoute: initialRoute,
          onGenerateInitialRoutes: (routeName) => <Route<dynamic>>[
            _buildRoute(RouteSettings(name: routeName)),
          ],
          onGenerateRoute: _buildRoute,
          onUnknownRoute: _buildRoute,
    );
  }

  Route<dynamic> _buildRoute(RouteSettings settings) {
    final path = SessionRouter.normalizePath(settings.name);
    final emailArg = settings.arguments is String
        ? settings.arguments! as String
        : initialEmail;

    Widget pageBuilder(BuildContext context) => switch (path) {
      '/' || '/intro' => BlocProvider(
        create: (_) => IntroCubit(),
        child: const IntroSliderPage(),
      ),
      '/login' || '/patient' || '/patient/login' => BlocProvider(
        create: (_) => LoginCubit(),
        child: const LoginPage(),
      ),
      '/profile-setup' => const ProfileSetupPage(),
      '/path_selection' => const PathSelectionPage(),
      '/mental_health' => const MentalHealthPage(),
      '/emotional_wellbeing' => BlocProvider(
        create: (_) => WellbeingCubit(),
        child: const EmotionalWellbeingPage(),
      ),
      '/anxiety_worry' => BlocProvider(
        create: (_) => WellbeingCubit(),
        child: const AnxietyWorryPage(),
      ),
      '/stress_management' => BlocProvider(
        create: (_) => WellbeingCubit(),
        child: const StressManagementPage(),
      ),
      '/sleep_relaxation' => BlocProvider(
        create: (_) => WellbeingCubit(),
        child: const SleepRelaxationPage(),
      ),
      '/addiction' => BlocProvider(
        create: (_) => AddictionDashboardCubit()..loadSurveyStatus(),
        child: const AddictionAssignmentPage(),
      ),
      '/anxiety_worry_next' => _checkinSummary(context, 'Anxiety and Worry'),
      '/emotional_wellbeing_next' =>
        _checkinSummary(context, 'Emotional Wellbeing'),
      '/stress_management_next' =>
        _checkinSummary(context, 'Stress Management'),
      '/sleep_relaxation_next' =>
        _checkinSummary(context, 'Sleep and Relaxation'),
      '/home' || '/patient/home' || '/patient/dashboard' => BlocProvider(
        create: (_) => HomeCubit()..loadSurveyStats(),
        child: HomePage(email: emailArg),
      ),
      '/doctor' || '/doctor/login' || '/doctor-login' || '/doctorlogin' =>
        const DoctorLoginPage(),
      '/doctor-setup' || '/doctor/setup' => const DoctorProfileSetupPage(),
      '/doctor-dashboard' || '/doctor/dashboard' => const DoctorDashboardPage(),
      '/admin' || '/admin/login' || '/admin-login' => const AdminLoginPage(),
      '/admin-register' || '/admin/register' => const AdminLoginPage(
        initialRegisterMode: true,
      ),
      '/admin-dashboard' || '/admin/dashboard' => const AdminDashboardPage(),
      _ => BlocProvider(
        create: (_) => IntroCubit(),
        child: const IntroSliderPage(),
      ),
    };

    return MaterialPageRoute<void>(
      settings: settings,
      builder: pageBuilder,
    );
  }
}

/// Removes Material overscroll stretch/glow distortion across web and mobile scrollables.
class _SteadyScrollBehavior extends MaterialScrollBehavior {
  const _SteadyScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

/// Renders instant route switches without zoom or slide motion jitter.
class _SteadyPageTransitionsBuilder extends PageTransitionsBuilder {
  const _SteadyPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return child;
  }
}

Widget _checkinSummary(BuildContext context, String category) {
  final arguments = ModalRoute.of(context)?.settings.arguments;
  final responses = <String, String>{};
  if (arguments is Map) {
    for (final entry in arguments.entries) {
      responses[entry.key.toString()] = entry.value?.toString() ?? '';
    }
  }
  return CheckInSummaryPage(category: category, responses: responses);
}
