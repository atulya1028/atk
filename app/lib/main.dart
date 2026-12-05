import 'package:atk/common/theme/atk_palette.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show BrowserContextMenu;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:atk/patient/pages/profile_setup_page.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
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
import 'common/pages/password_recovery_page.dart';
import 'common/pages/portal_sign_in_page.dart';
import 'common/services/session_router.dart';
import 'common/widgets/lottie_progress_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final browserUri = kIsWeb ? Uri.base : null;
  usePathUrlStrategy();
  if (kIsWeb) await BrowserContextMenu.disableContextMenu();
  final requestedRoute = SessionRouter.selectInitialBrowserRoute(
    isWeb: kIsWeb,
    platformRoute: WidgetsBinding.instance.platformDispatcher.defaultRouteName,
    webUri: browserUri,
  );
  final startup = await SessionRouter.resolveStartupDestination(
    requestedRoute: requestedRoute,
  );
  runApp(
    MyApp(
      initialRoute: startup.route,
      initialEmail: startup.email,
      initialResetToken: SessionRouter.passwordResetToken(browserUri),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    this.initialRoute = '/',
    this.initialEmail = '',
    this.initialResetToken,
  });

  final String initialRoute;
  final String initialEmail;
  final String? initialResetToken;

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
        iconTheme: const IconThemeData(size: 22, color: AtkPalette.ink),
        textTheme: const TextTheme(
          displaySmall: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.9,
            height: 1.12,
            color: AtkPalette.ink,
          ),
          headlineMedium: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.55,
            height: 1.18,
            color: AtkPalette.ink,
          ),
          headlineSmall: TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            height: 1.24,
            color: AtkPalette.ink,
          ),
          titleLarge: TextStyle(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: AtkPalette.ink,
          ),
          titleMedium: TextStyle(
            fontWeight: FontWeight.w600,
            color: AtkPalette.ink,
          ),
          bodyLarge: TextStyle(
            color: AtkPalette.inkSecondary,
            height: 1.5,
          ),
          bodyMedium: TextStyle(
            color: AtkPalette.muted,
            height: 1.5,
          ),
        ),
        colorScheme: ColorScheme.fromSeed(
          seedColor: AtkPalette.brand,
          primary: AtkPalette.brand,
          secondary: AtkPalette.clinical,
          tertiary: AtkPalette.cyan,
          surface: AtkPalette.surface,
          error: AtkPalette.critical,
        ),
        scaffoldBackgroundColor: AtkPalette.canvas,
        dividerColor: AtkPalette.outline,
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: AtkPalette.brand,
          selectionColor: AtkPalette.brand.withValues(alpha: 0.24),
          selectionHandleColor: AtkPalette.brand,
        ),
        appBarTheme: const AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: Colors.transparent,
          centerTitle: true,
          titleTextStyle: TextStyle(
            fontFamily: 'Inter',
            color: AtkPalette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          iconTheme: IconThemeData(color: AtkPalette.ink),
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          shadowColor: AtkPalette.ink.withValues(alpha: 0.06),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AtkPalette.outline),
          ),
          color: AtkPalette.surface,
          margin: EdgeInsets.zero,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AtkPalette.field,
          hoverColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AtkPalette.fieldOutline),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AtkPalette.fieldOutline),
          ),
          focusedBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide(color: AtkPalette.brand, width: 1.8),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AtkPalette.critical, width: 1.2),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AtkPalette.critical, width: 1.8),
          ),
          labelStyle: const TextStyle(
            color: AtkPalette.muted,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w500,
          ),
          hintStyle: const TextStyle(
            color: AtkPalette.subtle,
            fontFamily: 'Inter',
          ),
          floatingLabelStyle: const TextStyle(
            color: AtkPalette.brand,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style:
              ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: AtkPalette.brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
              ).copyWith(
                overlayColor: noOverlay,
                elevation: const WidgetStatePropertyAll<double?>(0),
                splashFactory: NoSplash.splashFactory,
              ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style:
              FilledButton.styleFrom(
                elevation: 0,
                backgroundColor: AtkPalette.brand,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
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
          style: OutlinedButton.styleFrom(
            foregroundColor: AtkPalette.ink,
            side: const BorderSide(color: AtkPalette.fieldOutline),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ).copyWith(
            overlayColor: noOverlay,
            elevation: const WidgetStatePropertyAll<double?>(0),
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
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: AtkPalette.surface,
          indicatorColor: AtkPalette.brandTint,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          height: 68,
          overlayColor: noOverlay,
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: states.contains(WidgetState.selected)
                  ? AtkPalette.brand
                  : AtkPalette.muted,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              size: 21,
              color: states.contains(WidgetState.selected)
                  ? AtkPalette.brand
                  : AtkPalette.muted,
            ),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AtkPalette.ink,
          contentTextStyle: const TextStyle(
            fontFamily: 'Inter',
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AtkPalette.outline),
          ),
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
        dialogTheme: DialogThemeData(
          backgroundColor: AtkPalette.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
        ),
        listTileTheme: const ListTileThemeData(tileColor: Colors.transparent),
        dataTableTheme: const DataTableThemeData(
          dataRowColor: noOverlay,
          headingRowColor: noOverlay,
        ),
        scrollbarTheme: const ScrollbarThemeData(
          thickness: WidgetStatePropertyAll<double?>(6),
          thumbColor: WidgetStatePropertyAll<Color?>(AtkPalette.fieldOutline),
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
        _buildRoute(
          RouteSettings(name: routeName, arguments: initialResetToken),
        ),
      ],
      onGenerateRoute: _buildRoute,
    );
  }

  Route<dynamic> _buildRoute(RouteSettings settings) {
    final path = SessionRouter.navigationPath(settings.name);
    final emailArg = settings.arguments is String
        ? settings.arguments! as String
        : initialEmail;
    final mapArg = settings.arguments is Map
        ? Map<String, dynamic>.from(settings.arguments! as Map)
        : null;

    Widget pageBuilder(BuildContext context) {
      final recoveryPortal = SessionRouter.passwordRecoveryPortal(path);
      if (recoveryPortal != null) {
        final isReset = path.endsWith('/reset-password');
        return PasswordRecoveryPage(
          portal: recoveryPortal,
          isReset: isReset,
          email: isReset ? '' : emailArg,
          token: isReset && settings.arguments is String ? emailArg : null,
        );
      }
      switch (path) {
        case '/':
        case '/intro':
          return BlocProvider(
            create: (_) => IntroCubit(),
            child: const IntroSliderPage(),
          );
        case '/login':
          return const PortalSignInPage();
        case '/patient/login':
          return BlocProvider(
            create: (_) => LoginCubit(),
            child: const LoginPage(),
          );
        case '/profile-setup':
          return const ProfileSetupPage();
        case '/path_selection':
          return const PathSelectionPage();
        case '/mental_health':
          return const MentalHealthPage();
        case '/emotional_wellbeing':
          return BlocProvider(
            create: (_) => WellbeingCubit(),
            child: const EmotionalWellbeingPage(),
          );
        case '/anxiety_worry':
          return BlocProvider(
            create: (_) => WellbeingCubit(),
            child: const AnxietyWorryPage(),
          );
        case '/stress_management':
          return BlocProvider(
            create: (_) => WellbeingCubit(),
            child: const StressManagementPage(),
          );
        case '/sleep_relaxation':
          return BlocProvider(
            create: (_) => WellbeingCubit(),
            child: const SleepRelaxationPage(),
          );
        case '/addiction':
          return BlocProvider(
            create: (_) => AddictionDashboardCubit()..loadSurveyStatus(),
            child: const AddictionAssignmentPage(),
          );
        case '/anxiety_worry_next':
          return _checkinSummary(context, 'Anxiety and Worry');
        case '/emotional_wellbeing_next':
          return _checkinSummary(context, 'Emotional Wellbeing');
        case '/stress_management_next':
          return _checkinSummary(context, 'Stress Management');
        case '/sleep_relaxation_next':
          return _checkinSummary(context, 'Sleep and Relaxation');
        case '/home':
          return BlocProvider(
            create: (_) => HomeCubit()..loadSurveyStats(),
            child: HomePage(email: emailArg),
          );
        case '/doctor':
          return const DoctorLoginPage();
        case '/doctor-setup':
          return DoctorProfileSetupPage(
            email: mapArg?['email']?.toString(),
            doctorId: mapArg?['doctorId']?.toString(),
          );
        case '/doctor-dashboard':
          return DoctorDashboardPage(initialDoctor: mapArg);
        case '/admin':
          return const AdminLoginPage();
        case '/admin-dashboard':
          return const AdminDashboardPage();
        default:
          throw StateError('No page registered for $path');
      }
    }

    return SelectablePageRoute<void>(
      settings: RouteSettings(
        name: SessionRouter.browserPath(path),
        arguments: settings.arguments,
      ),
      builder: (context) {
        final login = SessionRouter.loginForProtectedRoute(path);
        if (login == null) return pageBuilder(context);
        return _PortalSessionGate(login: login, pageBuilder: pageBuilder);
      },
    );
  }
}

class _PortalSessionGate extends StatefulWidget {
  const _PortalSessionGate({required this.login, required this.pageBuilder});

  final String login;
  final WidgetBuilder pageBuilder;

  @override
  State<_PortalSessionGate> createState() => _PortalSessionGateState();
}

class _PortalSessionGateState extends State<_PortalSessionGate> {
  late final Future<bool> _authorized = _checkSession();

  Future<bool> _checkSession() async {
    try {
      return await SessionRouter.hasPortalSession(widget.login);
    } catch (_) {
      // A failed session lookup goes through the portal's sign-in flow.
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _authorized,
    builder: (context, snapshot) {
      if (snapshot.data == true) return widget.pageBuilder(context);
      if (snapshot.data == false && ModalRoute.isCurrentOf(context) == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ModalRoute.isCurrentOf(context) == true) {
            Navigator.of(context).pushReplacementNamed(widget.login);
          }
        });
      }
      return const Scaffold(
        body: Center(
          child: LottieLoadingIndicator(semanticsLabel: 'Checking sign-in'),
        ),
      );
    },
  );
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
