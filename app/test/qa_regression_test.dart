import 'dart:async';
import 'dart:convert';

import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/admin/admin_dashboard_page.dart';
import 'package:atk/admin/admin_login_page.dart';
import 'package:atk/admin/admin_service.dart';
import 'package:atk/common/services/http_helpers.dart';
import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/widgets/lottie_progress_widgets.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:atk/doctor/doctor_dashboard_page.dart';
import 'package:atk/doctor/doctor_login_page.dart';
import 'package:atk/doctor/doctor_profile_setup_page.dart';
import 'package:atk/doctor/doctor_service.dart';
import 'package:atk/main.dart';
import 'package:atk/patient/bloc/addiction_dashboard_cubit.dart';
import 'package:atk/patient/bloc/home_cubit.dart';
import 'package:atk/patient/bloc/login_cubit.dart';
import 'package:atk/patient/bloc/survey_question_cubit.dart';
import 'package:atk/patient/models/survey_args.dart';
import 'package:atk/patient/pages/addiction_assignment_page.dart';
import 'package:atk/patient/pages/home_page.dart';
import 'package:atk/patient/pages/login_page.dart';
import 'package:atk/patient/pages/mental_health_page.dart';
import 'package:atk/patient/pages/path_selection_page.dart';
import 'package:atk/patient/pages/survey_question_page.dart';
import 'package:atk/patient/pages/survey_questions.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/services/app_storage.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('doctor dashboard keeps cached patients on refresh error and signs out to /doctor', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    addTearDown(DoctorService.signOut);
    FlutterSecureStorage.setMockInitialValues({'atk_doctor_token': 'test'});
    var calls = 0;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            routes: {
              '/': (_) => const DoctorDashboardPage(),
              '/doctor': (_) => const Scaffold(body: Text('Doctor Sign In Route')),
              '/patient/login': (_) => const Scaffold(body: Text('Patient Sign In Route')),
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Patient Alpha'), findsOneWidget);

        await tester.tap(find.byTooltip('Refresh'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Refresh failed (showing cached data):'), findsOneWidget);
        expect(find.text('Patient Alpha'), findsOneWidget);

        final menuTheme = Theme.of(
          tester.element(find.byType(PopupMenuButton<String>)),
        );
        expect(menuTheme.hoverColor, Colors.transparent);
        expect(menuTheme.splashColor, Colors.transparent);
        expect(menuTheme.highlightColor, Colors.transparent);
        expect(menuTheme.focusColor, Colors.transparent);
        expect(menuTheme.splashFactory, NoSplash.splashFactory);

        await tester.tap(find.byTooltip('Profile menu'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Profile'), findsNothing);
        await tester.tap(find.text('Log out'));
        await tester.pump();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('signout_progress_banner')),
            matching: find.byType(LottieLoadingIndicator),
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Signing out securely…'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('Logged out successfully'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();

        expect(find.text('Doctor Sign In Route'), findsOneWidget);
        expect(find.text('Patient Sign In Route'), findsNothing);
      },
      () => MockClient((request) async {
        if (request.url.path == '/doctor/patients') {
          calls++;
          if (calls == 2) {
            return http.Response('{"error":"Temporary upstream failure"}', 503);
          }
          return http.Response(
            jsonEncode({
              'doctor': {
                'fullName': 'Clinician One',
                'servicePincode': '302017',
              },
              'doctorPincodes': ['302017'],
              'patients': [
                {
                  'id': 'p1',
                  'name': 'Patient Alpha',
                  'email': 'alpha@test.invalid',
                  'pinCode': '302017',
                  'maxScore': 42,
                  'isCriticalRisk': true,
                  'surveyCategory': 'ADDICTION',
                  'submissions': [],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('admin handles empty participant name without RangeError and switches survey editor sections/categories', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    addTearDown(AdminService.signOut);
    FlutterSecureStorage.setMockInitialValues({'atk_admin_token': 'test'});
    String? requestedCategory;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: AdminDashboardPage()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Participants (1)'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Participant'), findsOneWidget);

        await tester.tap(find.text('Survey Editor'));
        await tester.pumpAndSettle();
        expect(find.text('Question One'), findsOneWidget);

        await tester.tap(find.text('Section Two'));
        await tester.pumpAndSettle();
        expect(find.text('Question Two'), findsOneWidget);

        await tester.tap(find.text('Mental Health Path'));
        await tester.pumpAndSettle();
        expect(requestedCategory, 'MENTAL');
        expect(find.text('Mental Question'), findsOneWidget);
      },
      () => MockClient((request) async {
        switch (request.url.path) {
          case '/admin/profile':
            return http.Response('{"admin":{"fullName":"Admin Tester"}}', 200);
          case '/admin/patients':
            return http.Response(
              '{"patients":[{"userId":"p1","fullName":"","email":"empty@test.invalid","postcode":"","gender":"Female"}]}',
              200,
            );
          case '/admin/survey-editor':
            requestedCategory = request.url.queryParameters['category'];
            if (requestedCategory == 'MENTAL') {
              return http.Response(
                jsonEncode({
                  'settings': {'threshold': 30, 'criticalValue': 50},
                  'sections': [
                    {
                      'name': 'Mental Section',
                      'slug': 'mental_section',
                      'stage': 'STAGE 2',
                      'questions': [
                        {'text': 'Mental Question', 'kind': 'choice'},
                      ],
                    },
                  ],
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode({
                'settings': {'threshold': 30, 'criticalValue': 50},
                'sections': [
                  {
                    'name': 'Section One',
                    'slug': 'section_one',
                    'stage': 'STAGE 2',
                    'questions': [
                      {'text': 'Question One', 'kind': 'choice'},
                    ],
                  },
                  {
                    'name': 'Section Two',
                    'slug': 'section_two',
                    'stage': 'STAGE 2',
                    'questions': [
                      {'text': 'Question Two', 'kind': 'choice'},
                    ],
                  },
                ],
              }),
              200,
            );
          default:
            return http.Response('{}', 200);
        }
      }),
    );
  });

  testWidgets('survey PageView stays synced on rapid Previous -> Next transition', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'atk_access_token': 'test'});
    final args = SurveyArgs(
      id: 'draft-1',
      type: 'MENTAL_STANDALONE',
      answers: const {'q1': '0', 'q2': '1'},
      questions: const [
        SurveyItem(id: 'q1', text: 'First Prompt', options: ['Yes', 'No']),
        SurveyItem(id: 'q2', text: 'Second Prompt', options: ['Rarely', 'Often']),
      ],
    );

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => SurveyQuestionCubit(args),
              child: SurveyQuestionPage(args: args),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Second Prompt'), findsOneWidget);

        await tester.tap(find.byTooltip('Previous question'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();

        expect(find.text('Second Prompt'), findsOneWidget);
      },
      () => MockClient((request) async => http.Response('{}', 200)),
    );
  });

  testWidgets('patient login toggles cleanly between password sign-in and OTP registration', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider(
          create: (_) => LoginCubit(),
          child: const LoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('patient_email_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('patient_password_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('patient_confirm_password_field')), findsNothing);
    expect(find.byKey(const ValueKey('patient_otp_field')), findsNothing);
    expect(find.byKey(const ValueKey('patient_send_otp_button')), findsNothing);
    expect(find.textContaining("Don't have an account? Register"), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('patient_toggle_auth_mode_button')));
    await tester.tap(find.byKey(const ValueKey('patient_toggle_auth_mode_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('patient_email_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('patient_password_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('patient_confirm_password_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('patient_otp_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('patient_send_otp_button')), findsOneWidget);
    expect(find.textContaining('Already a user? Sign in'), findsOneWidget);

    final emailY = tester.getTopLeft(find.byKey(const ValueKey('patient_email_field'))).dy;
    final passY = tester.getTopLeft(find.byKey(const ValueKey('patient_password_field'))).dy;
    final confirmY = tester.getTopLeft(find.byKey(const ValueKey('patient_confirm_password_field'))).dy;
    final otpY = tester.getTopLeft(find.byKey(const ValueKey('patient_otp_field'))).dy;
    expect(emailY < passY, isTrue);
    expect(passY < confirmY, isTrue);
    expect(confirmY < otpY, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('patient_toggle_auth_mode_button')));
    await tester.tap(find.byKey(const ValueKey('patient_toggle_auth_mode_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('patient_otp_field')), findsNothing);
    expect(find.byKey(const ValueKey('patient_send_otp_button')), findsNothing);
  });

  testWidgets('doctor login toggles cleanly between password sign-in and OTP registration', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: DoctorLoginPage()));
    await tester.pumpAndSettle();

    expect(find.text('Doctor Login'), findsOneWidget);
    expect(find.byKey(const ValueKey('doctor_email_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('doctor_password_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('doctor_confirm_password_field')), findsNothing);
    expect(find.byKey(const ValueKey('doctor_otp_field')), findsNothing);
    expect(find.byKey(const ValueKey('doctor_send_otp_button')), findsNothing);
    expect(find.text("Don't have an account? Register"), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('doctor_toggle_auth_mode_button')));
    await tester.tap(find.byKey(const ValueKey('doctor_toggle_auth_mode_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('doctor_email_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('doctor_password_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('doctor_confirm_password_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('doctor_otp_field')), findsOneWidget);
    expect(find.byKey(const ValueKey('doctor_send_otp_button')), findsOneWidget);
    expect(find.text('Already a user? Sign in'), findsOneWidget);

    final emailY = tester.getTopLeft(find.byKey(const ValueKey('doctor_email_field'))).dy;
    final passY = tester.getTopLeft(find.byKey(const ValueKey('doctor_password_field'))).dy;
    final confirmY = tester.getTopLeft(find.byKey(const ValueKey('doctor_confirm_password_field'))).dy;
    final otpY = tester.getTopLeft(find.byKey(const ValueKey('doctor_otp_field'))).dy;
    expect(emailY < passY, isTrue);
    expect(passY < confirmY, isTrue);
    expect(confirmY < otpY, isTrue);
  });

  testWidgets('persisted patient and doctor tokens stay logged in without timeout until logout', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    addTearDown(AppStorage.deleteAll);

    String makeJwt(Map<String, dynamic> claims) {
      final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}')).replaceAll('=', '');
      final payload = base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '');
      return '$header.$payload.sig';
    }

    final noExpJwt = makeJwt({'sub': 'p-1', 'role': 'user'});
    final oldExpJwt = makeJwt({'sub': 'p-1', 'role': 'user', 'exp': 1});
    expect(AtkHttpHelpers.isJwtExpired(noExpJwt), isFalse);
    expect(AtkHttpHelpers.isJwtExpired(oldExpJwt), isFalse);

    FlutterSecureStorage.setMockInitialValues({});
    await AppStorage.deleteAll();

    await AppStorage.write(key: 'atk_access_token', value: noExpJwt);
    await AppStorage.write(key: 'atk_patient_profile_complete', value: 'true');
    await AppStorage.write(key: 'atk_patient_email', value: 'patient@test.invalid');
    expect(await AppStorage.read(key: 'atk_access_token'), noExpJwt);

    await http.runWithClient(
      () async {
        final startup = await SessionRouter.resolveStartupDestination();
        expect(startup.route, '/intro');
        await tester.pumpWidget(MyApp(initialRoute: startup.route));
        await tester.pumpAndSettle();
        expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
        expect(find.byType(HomePage), findsNothing);

        final patient = await SessionRouter.resolveStartupDestination(
          requestedRoute: '/patient/home',
        );
        await tester.pumpWidget(MyApp(
          key: UniqueKey(),
          initialRoute: patient.route,
          initialEmail: patient.email,
        ));
        await tester.pumpAndSettle();
        expect(find.text('Welcome to NovTek ATK'), findsNothing);
        expect(find.text('View Progress'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/v1/surveys/status') {
          return http.Response(
            '{"stats":{"completedSurveys":0,"totalAnswers":0,"surveyDays":0}}',
            200,
          );
        }
        if (request.url.path == '/user/profile') {
          return http.Response(
            '{"email":"patient@test.invalid","profile":{"fullName":"Patient One","postcode":"302017"}}',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );

    await ApiClient.logout();
    expect(await AppStorage.read(key: 'atk_access_token'), isNull);
    expect(await ApiClient.isLoggedIn(), isFalse);

    final doctorJwt = makeJwt({'sub': 'd-1', 'role': 'doctor'});
    await AppStorage.write(key: 'atk_doctor_token', value: doctorJwt);
    await AppStorage.write(key: 'atk_doctor_profile_complete', value: 'true');
    await AppStorage.write(key: 'atk_doctor_email', value: 'doc@test.invalid');
    // The root opens the intro when only Doctor is signed in.
    // The Doctor sign-in page opens even with a saved Doctor session.
    expect((await SessionRouter.resolveStartupDestination()).route, '/intro');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor')).route, '/doctor');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/login')).route, '/doctor');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/dashboard')).route, '/doctor-dashboard');

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            routes: {
              '/': (_) => const DoctorLoginPage(),
              '/doctor-dashboard': (_) => const Scaffold(body: Text('Doctor Dashboard Restored')),
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DoctorLoginPage), findsOneWidget);
        expect(find.text('Doctor Dashboard Restored'), findsNothing);
      },
      () => MockClient((_) async => http.Response('{}', 200)),
    );

    await http.runWithClient(
      () async {
        await tester.pumpWidget(MyApp(key: UniqueKey(), initialRoute: '/doctor/dashboard'));
        await tester.pumpAndSettle();
        expect(find.text('Welcome to NovTek ATK'), findsNothing);
        expect(find.byType(DoctorDashboardPage), findsOneWidget);
        expect(find.text('CLINICAL DOCTOR'), findsOneWidget);
      },
      () => MockClient((_) async => http.Response('{"doctor":{"fullName":"Clinician One","servicePincode":"302017"},"patients":[]}', 200)),
    );

    await DoctorService.signOut();
    final adminJwt = makeJwt({'sub': 'a-1', 'role': 'admin'});
    await AppStorage.write(key: 'atk_admin_token', value: adminJwt);
    // The root opens the intro when only Admin is signed in.
    // The explicit sign-in page stays available with a saved Admin session.
    expect((await SessionRouter.resolveStartupDestination()).route, '/intro');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin')).route, '/admin');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin/dashboard')).route, '/admin-dashboard');

    await http.runWithClient(
      () async {
        await tester.pumpWidget(MyApp(key: UniqueKey(), initialRoute: '/admin'));
        await tester.pumpAndSettle();
        expect(find.byType(AdminLoginPage), findsOneWidget);
        expect(find.byType(AdminDashboardPage), findsNothing);

        await tester.pumpWidget(MyApp(key: UniqueKey(), initialRoute: '/admin/dashboard'));
        await tester.pumpAndSettle();
        expect(find.byType(AdminDashboardPage), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/admin/profile') {
          return http.Response('{"admin":{"fullName":"Administrator"}}', 200);
        }
        return http.Response('{}', 200);
      }),
    );

    await AdminService.signOut();
    expect((await SessionRouter.resolveStartupDestination()).route, '/intro');
  });

  test('each portal clears its session before the logout server responds', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await AppStorage.deleteAll();
    addTearDown(AppStorage.deleteAll);
    final pendingResponse = Completer<http.Response>();
    final requests = <String>[];
    const sessions = [
      (portal: 'patient', key: 'atk_access_token', refresh: 'atk_refresh_token',
       jwt: 'header.eyJyb2xlIjoidXNlciJ9.signature', signOut: ApiClient.logout),
      (portal: 'doctor', key: 'atk_doctor_token', refresh: 'atk_doctor_refresh_token',
       jwt: 'header.eyJyb2xlIjoiZG9jdG9yIn0.signature', signOut: DoctorService.signOut),
      (portal: 'admin', key: 'atk_admin_token', refresh: 'atk_admin_refresh_token',
       jwt: 'header.eyJyb2xlIjoiYWRtaW4ifQ.signature', signOut: AdminService.signOut),
    ];

    for (final session in sessions) {
      await AppStorage.write(key: session.key, value: session.jwt);
      await AppStorage.write(key: session.refresh, value: '${session.portal}-refresh');
    }

    try {
      await http.runWithClient(
        () async {
          for (final session in sessions) {
            await session.signOut();
            expect(await AppStorage.read(key: session.key), isNull);
            expect(await AppStorage.read(key: session.refresh), isNull);
            final result = await SessionRouter.resolveStartupDestination(
              requestedRoute: '/${session.portal}/dashboard',
            );
            expect(result.route, session.portal == 'patient' ? '/patient/login' : '/${session.portal}');
          }
          expect(requests, [
            '/auth/patient/logout',
            '/auth/doctor/logout',
            '/auth/admin/logout',
          ]);
        },
        () => MockClient((request) {
          requests.add(request.url.path);
          return pendingResponse.future;
        }),
      );
    } finally {
      pendingResponse.complete(http.Response('', 204));
    }
  });

  testWidgets('completing initial assessment returns directly to dashboard without auto-opening mental assessment', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    addTearDown(AppStorage.deleteAll);
    FlutterSecureStorage.setMockInitialValues({'atk_access_token': 'test'});

    final startedTypes = <String>[];
    var initialCompleted = false;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => AddictionDashboardCubit()..loadSurveyStatus(),
              child: const AddictionAssignmentPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Start Initial Assessment'));
        await tester.pumpAndSettle();

        expect(find.text('Sample Initial Question'), findsOneWidget);
        await tester.tap(find.text('Choice A'));
        await tester.pumpAndSettle();

        expect(startedTypes, ['INITIAL']);
        expect(find.byType(AddictionAssignmentPage), findsOneWidget);
        expect(find.byType(SurveyQuestionPage), findsNothing);
      },
      () => MockClient((request) async {
        if (request.url.path == '/v1/surveys/status') {
          return http.Response(
            jsonEncode({
              'stats': {
                'completedSurveys': initialCompleted ? 1 : 0,
                'totalAnswers': initialCompleted ? 1 : 0,
                'surveyDays': initialCompleted ? 1 : 0,
              },
              'surveys': initialCompleted
                  ? {
                      'INITIAL': {'status': 'COMPLETED', 'score': 45},
                    }
                  : {},
            }),
            200,
          );
        }
        if (request.url.path == '/user/profile') {
          return http.Response(
            '{"email":"patient@test.invalid","profile":{"fullName":"Patient One","postcode":"302017"}}',
            200,
          );
        }
        if (request.url.path == '/v1/surveys/start') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          startedTypes.add(body['type'] as String);
          return http.Response(
            jsonEncode({
              'id': 's-init-1',
              'type': body['type'],
              'answers': {},
              'questions': [
                {
                  'id': 'q1',
                  'text': 'Sample Initial Question',
                  'kind': 'choice',
                  'options': [
                    {'label': 'Choice A'},
                    {'label': 'Choice B'},
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/complete')) {
          initialCompleted = true;
          return http.Response('{"score":45}', 200);
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('addiction and mental dashboards show only their respective assessment cards', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    addTearDown(AppStorage.deleteAll);
    FlutterSecureStorage.setMockInitialValues({'atk_access_token': 'test'});

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => AddictionDashboardCubit()..loadSurveyStatus(),
              child: const AddictionAssignmentPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Resume Initial Assessment'), findsOneWidget);
        expect(find.text('Retake Mental Assessment'), findsNothing);
        expect(find.text('Start Mental Assessment'), findsNothing);

        await tester.tap(find.byTooltip('Profile menu'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(PopupMenuItem<String>, 'Log out'), findsOneWidget);
        expect(find.widgetWithText(PopupMenuItem<String>, 'Edit Profile'), findsNothing);
        expect(find.widgetWithText(PopupMenuItem<String>, 'Account'), findsNothing);
        await tester.tapAt(Offset.zero);
        await tester.pumpAndSettle();

        await tester.tap(find.text('View Progress'));
        await tester.pumpAndSettle();
        expect(find.text('Initial Assessment'), findsOneWidget);
        expect(find.text('Mental Assessment'), findsOneWidget);
        expect(find.text('Detailed Assessment'), findsOneWidget);
        expect(find.text('38 pts'), findsOneWidget);
        expect(find.text('13 pts'), findsOneWidget);

        await tester.pumpWidget(const MaterialApp(home: MentalHealthPage()));
        await tester.pumpAndSettle();

        expect(find.text('Retake Mental Assessment'), findsOneWidget);
        expect(find.text('Resume Initial Assessment'), findsNothing);
        expect(find.text('Start Initial Assessment'), findsNothing);

        await tester.tap(find.text('View Progress'));
        await tester.pumpAndSettle();
        expect(find.text('Initial Assessment'), findsOneWidget);
        expect(find.text('Mental Assessment'), findsOneWidget);
        expect(find.text('Detailed Assessment'), findsOneWidget);
        expect(find.text('38 pts'), findsOneWidget);
        expect(find.text('13 pts'), findsOneWidget);
        expect(find.text('52 pts'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/v1/surveys/status') {
          return http.Response(
            jsonEncode({
              'stats': {'completedSurveys': 3, 'totalAnswers': 30, 'surveyDays': 2},
              'initial': {'status': 'IN_PROGRESS', 'hasCompleted': true, 'score': 38},
              'mental': {'status': 'COMPLETED', 'hasCompleted': true, 'score': 13},
              'detailed': {
                'unlocked': true,
                'latest': {'status': 'COMPLETED', 'hasCompleted': true, 'score': 52},
              },
              'standaloneMentalStatus': 'COMPLETED',
            }),
            200,
          );
        }
        if (request.url.path == '/user/profile') {
          return http.Response(
            '{"email":"patient@test.invalid","profile":{"fullName":"Atulya","postcode":"302017"}}',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('initial < 30 keeps mental locked while >= 30 unlocks and routes with separate scores', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'atk_access_token': 'test'});

    var completedScore = 29;
    var mentalScore = 0;
    var initialCompleted = false;
    var mentalCompleted = false;
    var startedMental = false;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            routes: {
              '/': (_) => const PathSelectionPage(),
              '/addiction': (_) => BlocProvider(
                create: (_) => AddictionDashboardCubit()..loadSurveyStatus(),
                child: const AddictionAssignmentPage(),
              ),
              '/mental_health': (_) => const MentalHealthPage(),
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Locked • Score 30+ in Initial Assessment required'),
          findsOneWidget,
        );

        await tester.tap(find.text('Mental Health Evaluation'));
        await tester.pumpAndSettle();
        expect(find.text('Complete Initial Assessment First'), findsOneWidget);
        expect(find.text('Start Mental Assessment'), findsNothing);
        expect(startedMental, isFalse);

        await tester.tap(find.text('Complete Initial Assessment First'));
        await tester.pumpAndSettle();
        expect(find.text('Start Initial Assessment'), findsOneWidget);

        // First complete Initial with score 29 (< 30): stays on Addiction dashboard
        completedScore = 29;
        await tester.tap(find.text('Start Initial Assessment'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Low'));
        await tester.tap(find.text('Low'));
        await tester.pumpAndSettle();

        expect(find.text('Retake Initial Assessment'), findsOneWidget);
        expect(find.text('Start Mental Assessment'), findsNothing);
        await tester.tap(find.text('View Progress'));
        await tester.pumpAndSettle();
        expect(find.text('29 pts'), findsOneWidget);
        expect(find.text('Locked (Score 30+ in Initial)'), findsNWidgets(2));

        // Now complete Initial with threshold score 30: passes directly to Mental Health
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        completedScore = 30;
        await tester.tap(find.text('Retake Initial Assessment'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Low'));
        await tester.tap(find.text('Low'));
        await tester.pumpAndSettle();

        expect(find.text('Start Mental Assessment'), findsOneWidget);
        await tester.tap(find.text('Start Mental Assessment'));
        await tester.pumpAndSettle();
        expect(startedMental, isTrue);
        await tester.ensureVisible(find.text('Calm'));
        await tester.tap(find.text('Calm'));
        await tester.pumpAndSettle();

        expect(find.text('30 pts'), findsOneWidget);
        expect(find.text('14 pts'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/v1/surveys/status') {
          final unlocked = initialCompleted && completedScore >= 30;
          return http.Response(
            jsonEncode({
              'unlockScore': 30,
              'mentalUnlocked': unlocked,
              'stats': {
                'completedSurveys':
                    (initialCompleted ? 1 : 0) + (mentalCompleted ? 1 : 0),
                'totalAnswers':
                    (initialCompleted ? 1 : 0) + (mentalCompleted ? 1 : 0),
                'surveyDays': initialCompleted ? 1 : 0,
              },
              'initial': initialCompleted
                  ? {
                      'status': 'COMPLETED',
                      'hasCompleted': true,
                      'score': completedScore,
                    }
                  : null,
              'mental': mentalCompleted
                  ? {
                      'status': 'COMPLETED',
                      'hasCompleted': true,
                      'unlocked': unlocked,
                      'score': mentalScore,
                    }
                  : null,
              'standaloneMentalStatus': mentalCompleted ? 'COMPLETED' : null,
              'detailed': {'unlocked': unlocked, 'latest': null},
            }),
            200,
          );
        }
        if (request.url.path == '/v1/surveys/start') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final isMental =
              body['type'] == 'MENTAL_STANDALONE' || body['type'] == 'MENTAL';
          if (isMental) {
            startedMental = true;
          }
          return http.Response(
            jsonEncode({
              'id': isMental ? 'sub-mental' : 'sub-init',
              'type': body['type'],
              'answers': {},
              'questions': [
                {
                  'id': isMental ? 'm1' : 'q1',
                  'text': isMental ? 'Mental question' : 'Check-in question',
                  'kind': 'choice',
                  'options': [
                    {'label': isMental ? 'Calm' : 'Low'},
                    {'label': isMental ? 'Anxious' : 'High'},
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/answers')) {
          return http.Response('{}', 200);
        }
        if (request.url.path == '/v1/surveys/sub-init/complete') {
          initialCompleted = true;
          return http.Response(
            jsonEncode({
              'score': completedScore,
              'unlockScore': 30,
              'hasSubstanceUse': false,
            }),
            200,
          );
        }
        if (request.url.path == '/v1/surveys/sub-mental/complete') {
          mentalCompleted = true;
          mentalScore = 14;
          return http.Response(
            jsonEncode({
              'score': mentalScore,
              'unlockScore': 30,
              'hasSubstanceUse': false,
            }),
            200,
          );
        }
        if (request.url.path == '/user/profile') {
          return http.Response(
            '{"email":"patient@test.invalid","profile":{"fullName":"Atulya","postcode":"302017"}}',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('changing name in edit profile automatically displays on account page and dashboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'atk_access_token': 'test'});

    var savedProfile = <String, dynamic>{
      'fullName': 'Batty J',
      'ageGroup': '18-25',
      'phoneNumber': '7655667887',
      'postcode': 'EM576578',
      'gender': 'Male',
      'occupation': 'Sports Coach',
      'maritalStatus': 'Single',
    };

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            routes: {
              '/patient/login': (_) => const Scaffold(body: Text('Patient Login Route')),
            },
            home: BlocProvider(
              create: (_) => HomeCubit()..loadSurveyStats(),
              child: const HomePage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Welcome, Batty'), findsOneWidget);

        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(find.text('Batty J'), findsOneWidget);

        expect(
          find.ancestor(
            of: find.text('Edit Profile'),
            matching: find.byType(NoSplashInkWell),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(
            of: find.text('Edit Profile'),
            matching: find.byType(InkWell),
          ),
          findsNothing,
        );

        await tester.tap(find.text('Edit Profile'));
        await tester.pumpAndSettle();

        final nameField = find.widgetWithText(TextFormField, 'Batty J');
        expect(nameField, findsOneWidget);
        await tester.enterText(nameField, 'Rahul Sharma');
        await tester.ensureVisible(find.text('Save Changes'));
        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();

        expect(find.text('Rahul Sharma'), findsOneWidget);
        expect(find.text('Batty J'), findsNothing);

        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(find.text('Welcome, Rahul'), findsOneWidget);

        // Account logout shows circular loading feedback without a dialog.
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(find.byType(LottieLinearProgressBar), findsNothing);
        await tester.ensureVisible(find.text('Logout'));
        await tester.tap(find.text('Logout'));
        await tester.pump();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(LottieLinearProgressBar), findsNothing);
        expect(find.text('Logging out…'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('signout_progress_banner')),
            matching: find.byType(LottieBuilder),
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Signing out securely…'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('Logged out successfully'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(find.text('Patient Login Route'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/user/profile' && request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'email': 'vafehen725@dcodesign.com',
              'profile': savedProfile,
            }),
            200,
          );
        }
        if (request.url.path == '/user/profile' && request.method == 'PUT') {
          final updated = jsonDecode(request.body) as Map<String, dynamic>;
          savedProfile = Map<String, dynamic>.from(updated);
          return http.Response(
            jsonEncode({'message': 'Profile saved.', 'patient': savedProfile}),
            200,
          );
        }
        if (request.url.path == '/v1/surveys/status') {
          return http.Response(
            jsonEncode({
              'unlockScore': 30,
              'mentalUnlocked': false,
              'stats': {'completedSurveys': 0, 'totalAnswers': 0, 'surveyDays': 0},
              'initial': null,
              'mental': null,
              'detailed': {'unlocked': false, 'latest': null},
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('doctor profile saves multi-choice specializations array and omits auto Dr. prefix', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 960);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'atk_doctor_token': 'test'});

    Map<String, dynamic>? savedBody;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(
            home: DoctorProfileSetupPage(
              email: 'clinician@test.invalid',
              doctorId: 'doc-1',
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Rohan Mehta',
        );
        await tester.tap(find.text('Psychiatrist'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Neurologist'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).at(1),
          '9876543210',
        );
        await tester.enterText(
          find.byWidgetPredicate(
            (w) => w is TextField && w.decoration?.hintText?.contains('302017') == true,
          ),
          '302017',
        );
        await tester.tap(find.text('Add').last);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Complete Doctor Registration'));
        await tester.tap(find.text('Complete Doctor Registration'));
        await tester.pumpAndSettle();

        expect(savedBody?['name'], 'Rohan Mehta');
        expect(savedBody?['specializations'], [
          'General Practitioner',
          'Psychiatrist',
          'Neurologist',
        ]);
        expect(find.text('Rohan Mehta'), findsWidgets);
        expect(find.text('Dr. Rohan Mehta'), findsNothing);
      },
      () => MockClient((request) async {
        if (request.url.path == '/doctor/profile' && request.method == 'PUT') {
          savedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'success': true,
              'doctor': {
                'id': 'doc-1',
                'email': 'clinician@test.invalid',
                'name': savedBody?['name'],
                'fullName': savedBody?['name'],
                'specializations': savedBody?['specializations'],
                'specialization': savedBody?['specialization'],
                'servicePincode': savedBody?['servicePincode'],
                'phoneNumber': savedBody?['phoneNumber'],
              },
            }),
            200,
          );
        }
        if (request.url.path == '/doctor/patients') {
          return http.Response(
            jsonEncode({
              'doctor': {
                'id': 'doc-1',
                'email': 'clinician@test.invalid',
                'fullName': 'Rohan Mehta',
                'specializations': ['General Practitioner', 'Psychiatrist', 'Neurologist'],
                'specialization': 'General Practitioner, Psychiatrist, Neurologist',
                'servicePincode': '302017',
                'phoneNumber': '9876543210',
              },
              'doctorPincodes': ['302017'],
              'patients': [],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('admin hides pending submissions, replaces initial survey with view details, and shows registered patients on 3rd card', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 960);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'atk_admin_token': 'test'});
    int savedThreshold = 30;
    int savedCritical = 50;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            routes: {
              '/admin': (_) => const Scaffold(body: Text('Admin Sign In Route')),
            },
            home: AdminDashboardPage(
              initialAdmin: const {
                'fullName': 'Admin User',
                'email': 'admin@test.invalid',
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('INITIAL SURVEY'), findsNothing);
        expect(find.text('VIEW DETAILS'), findsOneWidget);
        expect(find.text('REGISTERED PATIENTS'), findsOneWidget);
        expect(find.text('REGISTERED DOCTORS'), findsOneWidget);
        expect(find.text('REGISTERED ADMINS'), findsOneWidget);
        expect(find.text('2 PAT • 1 DOC • 2 ADM'), findsOneWidget);
        expect(find.text('Pending Patient'), findsNothing);
        expect(find.text('Completed Patient'), findsOneWidget);

        await tester.tap(find.text('REGISTERED ADMINS'));
        await tester.pumpAndSettle();
        expect(find.text('Registered Admins (2)'), findsOneWidget);
        expect(find.text('admin2@test.invalid'), findsOneWidget);
        await tester.tap(find.byIcon(LucideIcons.x));
        await tester.pumpAndSettle();

        // Open View Details modal and check Name, Pincode, Stage, Score
        await tester.tap(find.text('View Details').first);
        await tester.pumpAndSettle();
        expect(find.text('View Details'), findsWidgets);
        expect(find.text('Completed Patient'), findsWidgets);
        expect(find.text('302017'), findsOneWidget);
        expect(find.text('INITIAL'), findsOneWidget);
        expect(find.text('42 pts'), findsOneWidget);

        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // Dashboard choice buttons (ALL PATHS / ADDICTION / MENTAL HEALTH) and Score Threshold title are removed;
        // Addiction Users, Mental Users, and Score cards complete the 2x5 KPI grid.
        expect(find.text('ALL PATHS'), findsNothing);
        expect(find.text('ADDICTION'), findsNothing);
        expect(find.text('MENTAL HEALTH'), findsNothing);
        expect(find.text('ADDICTION USERS'), findsOneWidget);
        expect(find.text('MENTAL USERS'), findsOneWidget);
        expect(find.text('SCORE THRESHOLD'), findsNothing);
        expect(find.text('SCORE'), findsOneWidget);

        // Tap 3rd card -> opens Participant Directory showing all registered patients (without Reset Survey)
        await tester.tap(find.text('REGISTERED PATIENTS'));
        await tester.pumpAndSettle();
        expect(find.text('PARTICIPANT DIRECTORY'), findsOneWidget);
        expect(find.text('Registered Two'), findsOneWidget);
        expect(find.text('Reset Survey'), findsNothing);

        // Switch to Doctors tab -> no Dr. prefix & multi-specializations shown
        await tester.tap(find.text('Doctors (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Vikram Rao'), findsOneWidget);
        expect(find.text('Dr. Vikram Rao'), findsNothing);
        expect(find.text('Psychiatrist'), findsOneWidget);
        expect(find.text('Neurologist'), findsOneWidget);

        // Open Participants tab -> View User details & assessment history -> View Q&A
        await tester.tap(find.text('Participants (2)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View User').first);
        await tester.pumpAndSettle();
        expect(find.text('Assessment History (1)'), findsOneWidget);
        expect(find.text('Sports Coach'), findsOneWidget);
        expect(find.text('View Q&A'), findsOneWidget);
        await tester.tap(find.text('View Q&A'));
        await tester.pumpAndSettle();
        expect(find.text('Have you experienced cravings?'), findsOneWidget);
        expect(find.text('Nearly always'), findsOneWidget);
        await tester.tap(find.text('Close').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Close').last);
        await tester.pumpAndSettle();

        // Check Analytics Top Risk Area with counts, removed choice pills & threshold number dialog
        await tester.tap(find.text('Analytics & Trends'));
        await tester.pumpAndSettle();
        expect(find.text('All Categories'), findsNothing);
        expect(find.text('Addiction'), findsNothing);
        expect(find.text('Mental Health'), findsNothing);
        expect(find.text('302017 (4)'), findsOneWidget);
        expect(find.text('4 CRITICAL • 6 TOTAL'), findsOneWidget);
        await tester.tap(find.text('SCORE >= 50 • TAP TO SET THRESHOLD'));
        await tester.pumpAndSettle();
        expect(find.text('Critical Value Threshold'), findsOneWidget);
        await tester.enterText(
          find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)),
          '55',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save Changes'));
        await tester.pumpAndSettle();
        expect(find.text('Threshold setting updated successfully.'), findsOneWidget);
        expect(find.text('SCORE >= 55 • TAP TO SET THRESHOLD'), findsOneWidget);

        // Admin logout shows circular feedback before routing to its sign-in page.
        await tester.tap(find.byTooltip('Profile menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Log out'));
        await tester.pump();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(Dialog), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const Key('signout_progress_banner')),
            matching: find.byType(LottieLoadingIndicator),
          ),
          findsOneWidget,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Signing out securely…'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.text('Logged out successfully'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(find.text('Admin Sign In Route'), findsOneWidget);
      },
      () => MockClient((request) async {
        switch (request.url.path) {
          case '/admin/profile':
            return http.Response('{"admin":{"fullName":"Admin User"}}', 200);
          case '/admin/stats':
            return http.Response(
              jsonEncode({
                'stats': {
                  'totalUsers': 5,
                  'threshold': savedThreshold,
                  'criticalValue': savedCritical,
                  'topRiskArea': '302017',
                  'topRiskAreaCount': 4,
                  'registeredPatientsCount': 2,
                  'registeredDoctorsCount': 1,
                  'registeredAdminsCount': 2,
                  'admins': [
                    {'id': 'a1', 'fullName': 'Admin User', 'email': 'admin@test.invalid'},
                    {'id': 'a2', 'fullName': 'Co Admin', 'email': 'admin2@test.invalid'},
                  ],
                  'initialSurveyCompleted': 1,
                  'totalStage3Unlocked': 0,
                  'active7d': 1,
                  'active30d': 1,
                },
              }),
              200,
            );
          case '/admin/submissions':
            return http.Response(
              jsonEncode({
                'submissions': [
                  {
                    'id': 'sub-done',
                    'userId': 'u1',
                    'patientName': 'Completed Patient',
                    'email': 'done@test.invalid',
                    'postcode': '302017',
                    'type': 'INITIAL',
                    'score': 42,
                    'status': 'COMPLETED',
                    'completedAt': '2026-12-01T10:00:00Z',
                    'answers': {'q1': 2},
                    'questionAnswers': [
                      {
                        'questionId': 'q1',
                        'question': 'Have you experienced cravings?',
                        'answer': 'Nearly always',
                        'section': 'Substance Screening',
                      },
                    ],
                  },
                  {
                    'id': 'sub-pending',
                    'userId': 'u2',
                    'patientName': 'Pending Patient',
                    'email': 'pending@test.invalid',
                    'postcode': '302018',
                    'type': 'INITIAL',
                    'score': 0,
                    'status': 'IN_PROGRESS',
                    'completedAt': null,
                    'answers': {'q1': 0},
                  },
                ],
              }),
              200,
            );
          case '/admin/patients':
            return http.Response(
              jsonEncode({
                'patients': [
                  {
                    'userId': 'u1',
                    'fullName': 'Completed Patient',
                    'email': 'done@test.invalid',
                    'phoneNumber': '9876543210',
                    'ageGroup': '26-35',
                    'occupation': 'Sports Coach',
                    'maritalStatus': 'Single',
                    'postcode': '302017',
                    'gender': 'Male',
                    'maxScore': 42,
                    'submissionsCount': 1,
                    'assessmentHistory': [
                      {
                        'id': 'sub-done',
                        'type': 'INITIAL',
                        'score': 42,
                        'status': 'COMPLETED',
                        'completedAt': '2026-12-01T10:00:00Z',
                        'questionAnswers': [
                          {
                            'questionId': 'q1',
                            'question': 'Have you experienced cravings?',
                            'answer': 'Nearly always',
                            'section': 'Substance Screening',
                          },
                        ],
                      },
                    ],
                  },
                  {
                    'userId': 'u2',
                    'fullName': 'Registered Two',
                    'email': 'two@test.invalid',
                    'postcode': '302019',
                    'gender': 'Female',
                    'assessmentHistory': [],
                  },
                ],
              }),
              200,
            );
          case '/admin/analytics':
            return http.Response(
              jsonEncode({
                'threshold': savedThreshold,
                'criticalValue': savedCritical,
                'totalCompletedSubmissions': 6,
                'criticalAlertsCount': 4,
                'topRiskArea': '302017',
                'topRiskAreaCount': 4,
                'topRiskAreaTotal': 6,
                'topPincodes': [
                  {
                    'pincode': '302017',
                    'totalSubmissions': 6,
                    'criticalCount': 4,
                    'criticalRate': 67,
                  },
                ],
              }),
              200,
            );
          case '/admin/doctors':
            return http.Response(
              jsonEncode({
                'doctors': [
                  {
                    'id': 'd1',
                    'fullName': 'Vikram Rao',
                    'email': 'doc@test.invalid',
                    'specializations': ['Psychiatrist', 'Neurologist'],
                    'specialization': 'Psychiatrist, Neurologist',
                    'servicePincode': '302017',
                  },
                ],
              }),
              200,
            );
          case '/admin/survey-editor/settings':
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (body['threshold'] is num) {
              savedThreshold = (body['threshold'] as num).toInt();
            }
            if (body['criticalValue'] is num) {
              savedCritical = (body['criticalValue'] as num).toInt();
            }
            return http.Response(
              jsonEncode({
                'success': true,
                'settings': {
                  'threshold': savedThreshold,
                  'criticalValue': savedCritical,
                },
              }),
              200,
            );
          case '/admin/survey-editor':
            return http.Response(
              jsonEncode({
                'settings': {
                  'threshold': savedThreshold,
                  'criticalValue': savedCritical,
                },
                'sections': [],
              }),
              200,
            );
          default:
            return http.Response('{}', 200);
        }
      }),
    );
  });

  testWidgets('patient View Progress displays completed count, recent history, past 10 history, In progress/Pending/Completed statuses, and right-side View Q&A modal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 960);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'atk_access_token': 'test'});

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider(
              create: (_) => HomeCubit()..loadSurveyStats(),
              child: const HomePage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('View Progress'));
        await tester.pumpAndSettle();

        expect(find.text('2 Completed'), findsOneWidget);
        expect(find.text('Recent History'), findsOneWidget);
        expect(find.text('Past 10 History'), findsOneWidget);
        expect(find.text('(3 recorded)'), findsOneWidget);
        expect(find.text('Completed'), findsWidgets);
        expect(find.text('In progress'), findsWidgets);
        expect(find.text('Pending'), findsWidgets);
        expect(find.text('36 pts'), findsWidgets);
        expect(find.text('12 pts'), findsWidgets);
        expect(find.text('0 pts'), findsWidgets);

        final viewButtons = find.widgetWithText(OutlinedButton, 'View');
        expect(viewButtons, findsNWidgets(4)); // 1 Recent History + 3 Past 10 History
        await tester.ensureVisible(viewButtons.first);
        await tester.pumpAndSettle();
        await tester.tap(viewButtons.first);
        await tester.pumpAndSettle();

        expect(find.text('Questions & Answers'), findsOneWidget);
        expect(find.text('Q1. Have you felt overwhelmed recently?'), findsOneWidget);
        expect(find.text('Nearly every day'), findsOneWidget);

        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      },
      () => MockClient((request) async {
        if (request.url.path == '/v1/surveys/status') {
          return http.Response(
            jsonEncode({
              'unlockScore': 30,
              'mentalUnlocked': true,
              'stats': {'completedSurveys': 2, 'totalAnswers': 18, 'surveyDays': 2},
              'recentHistory': {
                'id': 'sub-recent',
                'type': 'MENTAL_STANDALONE',
                'title': 'Mental Health Assessment',
                'status': 'Completed',
                'score': 36,
                'answeredCount': 2,
                'completedAt': '2026-12-03T06:00:00Z',
                'questionAnswers': [
                  {
                    'questionId': 'm1',
                    'section': 'Emotional',
                    'question': 'Have you felt overwhelmed recently?',
                    'answer': 'Nearly every day',
                  },
                ],
              },
              'history': [
                {
                  'id': 'sub-recent',
                  'type': 'MENTAL_STANDALONE',
                  'title': 'Mental Health Assessment',
                  'status': 'Completed',
                  'score': 36,
                  'answeredCount': 2,
                  'completedAt': '2026-12-03T06:00:00Z',
                  'questionAnswers': [
                    {
                      'questionId': 'm1',
                      'section': 'Emotional',
                      'question': 'Have you felt overwhelmed recently?',
                      'answer': 'Nearly every day',
                    },
                  ],
                },
                {
                  'id': 'sub-draft',
                  'type': 'DETAILED',
                  'title': 'Detailed Assessment',
                  'status': 'In progress',
                  'score': 12,
                  'answeredCount': 1,
                  'updatedAt': '2026-12-03T05:30:00Z',
                  'questionAnswers': [
                    {
                      'questionId': 'd1',
                      'section': 'Follow-up',
                      'question': 'Daily cravings frequency?',
                      'answer': 'Moderate',
                    },
                  ],
                },
                {
                  'id': 'sub-pend',
                  'type': 'INITIAL',
                  'title': 'Initial Assessment',
                  'status': 'Pending',
                  'score': 0,
                  'answeredCount': 0,
                  'updatedAt': '2026-12-03T05:00:00Z',
                  'questionAnswers': [],
                },
              ],
              'initial': {
                'status': 'COMPLETED',
                'hasCompleted': true,
                'score': 34,
              },
              'mental': {
                'unlocked': true,
                'status': 'COMPLETED',
                'hasCompleted': true,
                'score': 36,
              },
              'detailed': {
                'unlocked': true,
                'latest': {
                  'status': 'IN_PROGRESS',
                  'hasCompleted': false,
                  'score': 12,
                },
              },
            }),
            200,
          );
        }
        if (request.url.path == '/user/profile') {
          return http.Response(
            '{"email":"patient@test.invalid","profile":{"fullName":"Atulya"}}',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('global MyApp theme removes hover overlays and hover elevation everywhere', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(Navigator).first);
    final theme = Theme.of(context);
    const hovered = <WidgetState>{WidgetState.hovered};

    expect(theme.hoverColor, Colors.transparent);
    expect(theme.splashColor, Colors.transparent);
    expect(theme.highlightColor, Colors.transparent);
    expect(theme.focusColor, Colors.transparent);
    expect(theme.splashFactory, NoSplash.splashFactory);
    expect(theme.inputDecorationTheme.hoverColor, Colors.transparent);
    expect(theme.navigationBarTheme.overlayColor?.resolve(hovered), Colors.transparent);
    expect(theme.checkboxTheme.overlayColor?.resolve(hovered), Colors.transparent);
    expect(theme.radioTheme.overlayColor?.resolve(hovered), Colors.transparent);
    expect(theme.switchTheme.overlayColor?.resolve(hovered), Colors.transparent);
    expect(theme.tabBarTheme.overlayColor?.resolve(hovered), Colors.transparent);
    expect(theme.chipTheme.surfaceTintColor, Colors.transparent);
    expect(theme.chipTheme.elevation, 0);
    expect(theme.dataTableTheme.dataRowColor?.resolve(hovered), Colors.transparent);

    for (final style in [
      theme.elevatedButtonTheme.style,
      theme.filledButtonTheme.style,
      theme.textButtonTheme.style,
      theme.outlinedButtonTheme.style,
      theme.iconButtonTheme.style,
    ]) {
      expect(style?.overlayColor?.resolve(hovered), Colors.transparent);
      expect(style?.elevation?.resolve(hovered), 0);
    }
  });

  testWidgets('portal URL slugs open strictly their respective Patient, Doctor, or Admin portal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    addTearDown(AppStorage.deleteAll);

    String makeToken(String role) {
      final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}')).replaceAll('=', '');
      final payload = base64Url.encode(utf8.encode('{"sub":"u-1","role":"$role"}')).replaceAll('=', '');
      return '$header.$payload.sig';
    }

    FlutterSecureStorage.setMockInitialValues({});
    await AppStorage.deleteAll();

    // 1. Only Patient logged in: /admin and /doctor must open their own login pages, never Patient home.
    await AppStorage.write(key: 'atk_access_token', value: makeToken('user'));
    await AppStorage.write(key: 'atk_patient_profile_complete', value: 'true');
    await AppStorage.write(key: 'atk_patient_email', value: 'patient@test.invalid');

    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin')).route, '/admin');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin/login')).route, '/admin');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin-dashboard')).route, '/admin');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor')).route, '/doctor');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/dashboard')).route, '/doctor');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/patient')).route, '/patient/login');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/patient/login')).route, '/patient/login');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/home')).route, '/home');

    await tester.pumpWidget(
      MyApp(key: UniqueKey(), initialRoute: '/patient'),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);

    final adminFromPatient = await SessionRouter.resolveStartupDestination(requestedRoute: '/admin');
    await tester.pumpWidget(
      MyApp(
        key: UniqueKey(),
        initialRoute: adminFromPatient.route,
        initialEmail: adminFromPatient.email,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdminLoginPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);

    // 2. Only Admin logged in: /patient, /login, /home, /intro, /doctor must never jump to Admin.
    await ApiClient.logout();
    await AppStorage.write(key: 'atk_admin_token', value: makeToken('admin'));

    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/')).route, '/intro');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/patient')).route, '/patient/login');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/login')).route, '/login');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/home')).route, '/patient/login');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/intro')).route, '/intro');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor')).route, '/doctor');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin')).route, '/admin');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin/dashboard')).route, '/admin-dashboard');

    final patientFromAdmin = await SessionRouter.resolveStartupDestination(requestedRoute: '/patient');
    await tester.pumpWidget(
      MyApp(
        key: UniqueKey(),
        initialRoute: patientFromAdmin.route,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byType(AdminDashboardPage), findsNothing);

    // 3. All three sessions active simultaneously: each slug routes strictly to its own portal.
    await AppStorage.write(key: 'atk_access_token', value: makeToken('user'));
    await AppStorage.write(key: 'atk_patient_profile_complete', value: 'true');
    await AppStorage.write(key: 'atk_patient_email', value: 'patient@test.invalid');
    await AppStorage.write(key: 'atk_doctor_token', value: makeToken('doctor'));
    await AppStorage.write(key: 'atk_doctor_profile_complete', value: 'true');

    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin')).route, '/admin');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin/dashboard')).route, '/admin-dashboard');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor')).route, '/doctor');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/login')).route, '/doctor');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/dashboard')).route, '/doctor-dashboard');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/patient')).route, '/patient/login');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/patient/login')).route, '/patient/login');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/login')).route, '/login');

    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/')).route, '/intro');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/intro')).route, '/intro');
    expect((await SessionRouter.resolveStartupDestination(requestedRoute: '/admin/login')).route, '/admin');

    // 4. Web URI path / fragment helper normalization.
    expect(
      SessionRouter.normalizePath('https://novtekatk.51.20.4.247.nip.io'),
      '/',
    );
    expect(
      SessionRouter.selectInitialBrowserRoute(
        isWeb: true,
        platformRoute: '/patient/home',
        webUri: Uri.parse('https://novtekatk.51.20.4.247.nip.io/'),
      ),
      '/',
    );
    const fallbackRoutes = {
      '/patient/missing': '/patient/login',
      '/doctor/missing': '/doctor',
      '/admin/missing': '/admin',
      '/missing': '/login',
    };
    for (final entry in fallbackRoutes.entries) {
      expect(SessionRouter.navigationPath(entry.key), entry.value);
    }
    expect(
      SessionRouter.selectInitialBrowserRoute(
        isWeb: true,
        platformRoute: '/',
        webUri: Uri.parse('https://novtekatk.51.20.4.247.nip.io/admin/'),
      ),
      '/admin',
    );
    expect(
      SessionRouter.selectInitialBrowserRoute(
        isWeb: true,
        platformRoute: '/',
        webUri: Uri.parse('https://novtekatk.51.20.4.247.nip.io/#/doctor'),
      ),
      '/doctor',
    );
  });

  testWidgets('ApiClient targets single EC2 URL and admin panel refreshes account counts downward on resume', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 960);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'atk_admin_token': 'test'});

    await AppStorage.write(key: 'custom_api_url', value: 'http://localhost:8080');
    await ApiClient.loadSavedBaseUrl();
    expect(ApiClient.baseUrl, 'https://novtekatk.51.20.4.247.nip.io');
    expect(DoctorService.baseUrl, 'https://novtekatk.51.20.4.247.nip.io');
    expect(AdminService.baseUrl, 'https://novtekatk.51.20.4.247.nip.io');

    var doctorsCount = 6;
    var patientsCount = 9;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(
            home: AdminDashboardPage(
              initialAdmin: {
                'fullName': 'Admin User',
                'email': 'admin@test.invalid',
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('9 PAT • 6 DOC • 1 ADM'), findsOneWidget);
        expect(find.text('Doctors (6)'), findsOneWidget);
        expect(find.text('Participants (9)'), findsOneWidget);

        // Simulate direct DB deletion in Postgres, then switching back to Admin tab.
        doctorsCount = 5;
        patientsCount = 8;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.text('8 PAT • 5 DOC • 1 ADM'), findsOneWidget);
        expect(find.text('Doctors (5)'), findsOneWidget);
        expect(find.text('Participants (8)'), findsOneWidget);
      },
      () => MockClient((request) async {
        switch (request.url.path) {
          case '/admin/profile':
            return http.Response('{"admin":{"fullName":"Admin User"}}', 200);
          case '/admin/stats':
            return http.Response(
              jsonEncode({
                'stats': {
                  'totalRegistered': patientsCount + doctorsCount + 1,
                  'totalUsers': patientsCount + doctorsCount + 1,
                  'totalPatients': patientsCount,
                  'registeredPatientsCount': patientsCount,
                  'totalDoctors': doctorsCount,
                  'registeredDoctorsCount': doctorsCount,
                  'totalAdmins': 1,
                  'registeredAdminsCount': 1,
                  'admins': [
                    {'id': 'a1', 'fullName': 'Admin User', 'email': 'admin@test.invalid'},
                  ],
                },
                'segmentation': {'age': [], 'gender': [], 'marital': []},
              }),
              200,
            );
          case '/admin/doctors':
            return http.Response(
              jsonEncode({
                'doctors': List.generate(
                  doctorsCount,
                  (i) => {
                    'id': 'd-$i',
                    'fullName': 'Doctor $i',
                    'email': 'd$i@test.invalid',
                    'specialization': 'Psychiatry',
                    'servicePincode': '302017',
                    'assignedPatientsCount': 1,
                  },
                ),
              }),
              200,
            );
          case '/admin/patients':
            return http.Response(
              jsonEncode({
                'patients': List.generate(
                  patientsCount,
                  (i) => {
                    'id': 'p-$i',
                    'fullName': 'Patient $i',
                    'email': 'p$i@test.invalid',
                    'postcode': '302017',
                  },
                ),
              }),
              200,
            );
          case '/admin/submissions':
            return http.Response('{"submissions":[]}', 200);
          case '/admin/logs':
            return http.Response('{"logs":[]}', 200);
          case '/admin/analytics':
            return http.Response('{"funnel":[],"completionByCategory":[]}', 200);
          case '/admin/survey-editor':
            return http.Response('{"sections":[],"questions":[]}', 200);
          default:
            return http.Response('{}', 200);
        }
      }),
    );
  });

  testWidgets('admin KPI cards place 5 per row on large screens, wrap responsively on smaller screens, and doctor edit dialog keeps constant width', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({
      'atk_admin_token': 'test',
      'atk_doctor_token': 'test',
    });

    Future<http.Response> mockHandler(http.Request request) async {
      switch (request.url.path) {
        case '/admin/profile':
          return http.Response('{"admin":{"fullName":"Admin User"}}', 200);
        case '/admin/stats':
          return http.Response(
            '{"stats":{"totalRegistered":3,"totalPatients":1,"registeredPatientsCount":1,"totalDoctors":1,"registeredDoctorsCount":1,"totalAdmins":1,"registeredAdminsCount":1,"addictionUsersCount":1,"mentalHealthUsersCount":1,"admins":[{"id":"a1","fullName":"Admin User","email":"admin@test.invalid"}]}}',
            200,
          );
        case '/admin/doctors':
          return http.Response('{"doctors":[{"id":"d1","fullName":"Doctor One","email":"d1@test.invalid","specialization":"Psychiatry","servicePincode":"302017"}]}', 200);
        case '/admin/patients':
          return http.Response('{"patients":[{"id":"p1","fullName":"Patient One","email":"p1@test.invalid","postcode":"302017"}]}', 200);
        case '/admin/submissions':
          return http.Response('{"submissions":[]}', 200);
        case '/admin/logs':
          return http.Response('{"logs":[]}', 200);
        case '/admin/analytics':
          return http.Response(
            '{"funnel":[{"stage":"1. Registered Users","count":3,"pct":100},{"stage":"2. Profile Completed","count":2,"pct":67}],"completionByCategory":[]}',
            200,
          );
        case '/admin/survey-editor':
          return http.Response('{"sections":[],"questions":[]}', 200);
        case '/doctor/patients':
          return http.Response(
            '{"doctor":{"fullName":"Clinician One","specialization":"Psychiatry","specializations":["Psychiatry"],"phoneNumber":"9876543210","servicePincode":"302017"},"patients":[]}',
            200,
          );
        default:
          return http.Response('{}', 200);
      }
    }

    await http.runWithClient(
      () async {
        // Large screen: 5 KPI cards on the first row, remaining 5 wrap to second row.
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1440, 960);
        await tester.pumpWidget(
          const MaterialApp(
            home: AdminDashboardPage(
              initialAdmin: {'fullName': 'Admin User', 'email': 'admin@test.invalid'},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ALL PATHS'), findsNothing);
        expect(find.text('ADDICTION'), findsNothing);
        expect(find.text('MENTAL HEALTH'), findsNothing);
        expect(find.text('ADDICTION USERS'), findsOneWidget);
        expect(find.text('MENTAL USERS'), findsOneWidget);
        expect(find.text('UNIQUE PATIENTS'), findsNWidgets(2));
        expect(find.textContaining('ADDICTION SUBMISSIONS'), findsNothing);
        expect(find.textContaining('MENTAL SUBMISSIONS'), findsNothing);
        expect(find.text('SCORE THRESHOLD'), findsNothing);
        expect(find.text('SCORE'), findsOneWidget);

        await tester.tap(find.byTooltip('About addiction users'));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 to Addiction Users and 2 to Total Submissions'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('About mental users'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Each patient counts once'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        final row1Card5Y = tester.getTopLeft(find.text('REGISTERED ADMINS')).dy;
        final row1Card1Y = tester.getTopLeft(find.text('REGISTERED USERS')).dy;
        final row2Card6Y = tester.getTopLeft(find.text('TOTAL SUBMISSIONS')).dy;
        final row2Card10Y = tester.getTopLeft(find.text('SCORE')).dy;
        expect(row1Card5Y, row1Card1Y);
        expect(row2Card6Y, greaterThan(row1Card1Y));
        expect(row2Card10Y, row2Card6Y);

        final desktopAddictionWidth = tester.getSize(
          find.ancestor(of: find.text('ADDICTION USERS'), matching: find.byType(SizedBox)).first,
        ).width;
        final desktopScoreWidth = tester.getSize(
          find.ancestor(of: find.text('SCORE'), matching: find.byType(SizedBox)).first,
        ).width;
        expect(desktopAddictionWidth, desktopScoreWidth);
        expect(desktopAddictionWidth, greaterThanOrEqualTo(200.0));

        // Analytics & Trends funnel stages should not duplicate leading numbering.
        await tester.tap(find.text('Analytics & Trends'));
        await tester.pumpAndSettle();
        expect(find.text('1. Registered Users'), findsOneWidget);
        expect(find.text('1. 1. Registered Users'), findsNothing);
        await tester.tap(find.text('Dashboard'));
        await tester.pumpAndSettle();

        // Tablet screen: 3 uniform cards per row.
        tester.view.physicalSize = const Size(768, 1024);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('REGISTERED PATIENTS')).dy,
          tester.getTopLeft(find.text('REGISTERED USERS')).dy,
        );
        expect(
          tester.getTopLeft(find.text('REGISTERED DOCTORS')).dy,
          greaterThan(tester.getTopLeft(find.text('REGISTERED USERS')).dy),
        );

        // Standard mobile phone (390px): 2 uniform cards per row.
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        final mobileAddictionWidth = tester.getSize(
          find.ancestor(of: find.text('ADDICTION USERS'), matching: find.byType(SizedBox)).first,
        ).width;
        final mobileScoreWidth = tester.getSize(
          find.ancestor(of: find.text('SCORE'), matching: find.byType(SizedBox)).first,
        ).width;
        expect(mobileAddictionWidth, mobileScoreWidth);
        expect(
          tester.getTopLeft(find.text('STAGE 2 COMPLETED')).dy,
          tester.getTopLeft(find.text('REGISTERED USERS')).dy,
        );
        expect(
          tester.getTopLeft(find.text('REGISTERED PATIENTS')).dy,
          greaterThan(tester.getTopLeft(find.text('REGISTERED USERS')).dy),
        );

        // Small phone (320px): 1 full-width card per row.
        tester.view.physicalSize = const Size(320, 568);
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('STAGE 2 COMPLETED')).dy,
          greaterThan(tester.getTopLeft(find.text('REGISTERED USERS')).dy),
        );

        // Doctor Edit Profile Dialog keeps constant width after adding choices downward.
        tester.view.physicalSize = const Size(1280, 900);
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            home: const DoctorDashboardPage(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Edit Profile'));
        await tester.pumpAndSettle();

        final bodyFinder = find.byKey(const ValueKey('doctor_edit_profile_dialog_body'));
        expect(bodyFinder, findsOneWidget);
        final widthBefore = tester.getSize(bodyFinder).width;

        await tester.enterText(
          find.widgetWithText(TextField, 'Add another specialization (optional)'),
          'Trauma Recovery Specialist Long Title',
        );
        await tester.tap(find.widgetWithText(OutlinedButton, 'Add'));
        await tester.pumpAndSettle();

        final widthAfter = tester.getSize(bodyFinder).width;
        expect(widthAfter, widthBefore);
        expect(widthAfter, 440.0);
        expect(find.text('Trauma Recovery Specialist Long Title'), findsOneWidget);
      },
      () => MockClient(mockHandler),
    );
  });

  testWidgets('only single EC2 URL is allowed and Patient/Doctor portals reflect live DB updates & 401 deletes on resume', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    addTearDown(AppStorage.deleteAll);

    expect(AtkHttpHelpers.isLocalOrAllowedHttpHost(Uri.parse('https://novtekatk.51.20.4.247.nip.io')), isTrue);
    expect(AtkHttpHelpers.isLocalOrAllowedHttpHost(Uri.parse('http://localhost:8080')), isFalse);
    expect(AtkHttpHelpers.isLocalOrAllowedHttpHost(Uri.parse('https://novtekatk.com')), isFalse);
    expect(AtkHttpHelpers.isLocalOrAllowedHttpHost(Uri.parse('http://51.20.4.247')), isFalse);

    FlutterSecureStorage.setMockInitialValues({
      'atk_doctor_token': 'test',
      'atk_access_token': 'test',
    });

    // 1. Doctor dashboard reflects direct DB updates/deletes on resume.
    var doctorPatientName = 'Alice Initial';
    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: DoctorDashboardPage()));
        await tester.pumpAndSettle();
        expect(find.text('Alice Initial'), findsOneWidget);

        doctorPatientName = 'Alice UpdatedInDB';
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(find.text('Alice UpdatedInDB'), findsOneWidget);
        expect(find.text('Alice Initial'), findsNothing);
      },
      () => MockClient((request) async {
        if (request.url.path == '/doctor/patients') {
          return http.Response(
            jsonEncode({
              'doctor': {
                'fullName': 'Clinician One',
                'specialization': 'Psychiatry',
                'servicePincode': '302017',
              },
              'doctorPincodes': ['302017'],
              'patients': [
                {
                  'id': 'p1',
                  'name': doctorPatientName,
                  'fullName': doctorPatientName,
                  'email': 'alice@test.invalid',
                  'postcode': '302017',
                  'submissions': [],
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );

    // 2. Patient portal reflects DB profile edit on resume, then signs out immediately on 401 when deleted from DB.
    var patientName = 'Patient BeforeDB';
    var deletedInDb = false;
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            routes: {
              '/patient/login': (_) => const Scaffold(body: Text('Deleted Patient Login')),
            },
            home: BlocProvider(
              create: (_) => HomeCubit()..loadSurveyStats(),
              child: const HomePage(email: 'patient@test.invalid'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Welcome, Patient'), findsOneWidget);

        patientName = 'Zara UpdatedDB';
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(find.text('Welcome, Zara'), findsOneWidget);

        deletedInDb = true;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(find.text('Deleted Patient Login'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (deletedInDb) {
          return http.Response('{"error":"Your session is no longer valid."}', 401);
        }
        if (request.url.path == '/v1/surveys/status') {
          return http.Response(
            '{"stats":{"completedSurveys":0,"totalAnswers":0,"surveyDays":0}}',
            200,
          );
        }
        if (request.url.path == '/user/profile') {
          return http.Response(
            jsonEncode({
              'email': 'patient@test.invalid',
              'profile': {'fullName': patientName, 'postcode': '302017'},
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('admin login restores original UI with email/username, password, Authenticate Securely and no public registration', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    addTearDown(AdminService.signOut);
    FlutterSecureStorage.setMockInitialValues({});
    await AdminService.signOut();

    Map<String, dynamic>? lastLoginBody;

    await http.runWithClient(
      () async {
        // /admin-register redirects cleanly to /admin login (no public admin registration).
        expect(
          (await SessionRouter.resolveStartupDestination(
            requestedRoute: '/admin-register',
          )).route,
          '/admin',
        );

        await tester.pumpWidget(
          MaterialApp(
            routes: {
              '/admin-dashboard': (_) =>
                  const Scaffold(body: Text('Admin Dashboard Home')),
            },
            home: const AdminLoginPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Admin Portal'), findsOneWidget);
        expect(find.text('EMAIL OR USERNAME'), findsOneWidget);
        expect(find.text('PASSWORD'), findsOneWidget);
        expect(find.text('Authenticate Securely'), findsOneWidget);
        expect(find.byKey(const ValueKey('admin_email_field')), findsOneWidget);
        expect(find.byKey(const ValueKey('admin_password_field')), findsOneWidget);
        expect(find.byKey(const ValueKey('admin_toggle_auth_mode_button')), findsNothing);
        expect(find.byKey(const ValueKey('admin_confirm_password_field')), findsNothing);
        expect(find.byKey(const ValueKey('admin_otp_field')), findsNothing);
        expect(find.byKey(const ValueKey('admin_send_otp_button')), findsNothing);
        expect(find.text('Admin Registration'), findsNothing);

        // Sign in using username (without @).
        await tester.enterText(
          find.byKey(const ValueKey('admin_email_field')),
          'admin',
        );
        await tester.enterText(
          find.byKey(const ValueKey('admin_password_field')),
          'AdminPass123!',
        );
        await tester.tap(find.byKey(const ValueKey('admin_auth_submit_button')));
        await tester.pumpAndSettle();

        expect(lastLoginBody?['email'], 'admin');
        expect(lastLoginBody?['username'], 'admin');
        expect(lastLoginBody?['password'], 'AdminPass123!');
        expect(lastLoginBody?['role'], 'admin');
        expect(find.text('Admin Dashboard Home'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/auth/admin/login') {
          lastLoginBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            '{"accessToken":"header.eyJyb2xlIjoiYWRtaW4ifQ.signature","refreshToken":"admin-ref-1","user":{"id":"adm-1","email":"admin@novtek.com","role":"admin"}}',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('admin dashboard Add New Admin creates a new administrator and refreshes counts and directory', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    addTearDown(AdminService.signOut);
    FlutterSecureStorage.setMockInitialValues({'atk_admin_token': 'test'});

    final admins = <Map<String, dynamic>>[
      {
        'id': 'adm-1',
        'fullName': 'Administrator',
        'email': 'admin@novtek.com',
        'username': 'admin',
        'isCurrentUser': true,
      },
    ];
    Map<String, dynamic>? createdPayload;
    String? otpEmail;
    final otpResponse = Completer<http.Response>();

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: AdminDashboardPage()));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('admin_add_new_admin_button')), findsOneWidget);
        expect(find.text('Add New Admin'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('admin_add_new_admin_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('new_admin_name_field')), findsOneWidget);
        expect(find.byKey(const ValueKey('new_admin_email_field')), findsOneWidget);
        expect(find.byKey(const ValueKey('new_admin_password_field')), findsOneWidget);
        expect(find.byKey(const ValueKey('new_admin_confirm_password_field')), findsOneWidget);

        // Mismatched passwords show inline error without submitting.
        await tester.enterText(
          find.byKey(const ValueKey('new_admin_name_field')),
          'Priya Sharma',
        );
        await tester.enterText(
          find.byKey(const ValueKey('new_admin_email_field')),
          'priya@novtek.com',
        );
        await tester.enterText(
          find.byKey(const ValueKey('new_admin_password_field')),
          'StrongAdmin123',
        );
        await tester.enterText(
          find.byKey(const ValueKey('new_admin_confirm_password_field')),
          'Different123',
        );
        final submit = find.byKey(const ValueKey('new_admin_submit_button'));
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text('Passwords do not match.'), findsOneWidget);
        expect(createdPayload, isNull);

        // An emailed OTP is required even when the passwords match.
        await tester.enterText(
          find.byKey(const ValueKey('new_admin_confirm_password_field')),
          'StrongAdmin123',
        );
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text('Send an OTP to this email first.'), findsOneWidget);
        expect(createdPayload, isNull);

        final sendOtp = find.text('Send OTP');
        await tester.ensureVisible(sendOtp);
        await tester.tap(sendOtp);
        await tester.pump();
        expect(
          find.descendant(
            of: find.byWidgetPredicate((widget) => widget is OutlinedButton && widget.onPressed == null),
            matching: find.byType(LottieLoadingIndicator),
          ),
          findsOneWidget,
        );
        otpResponse.complete(http.Response('{"message":"Email code sent."}', 200));
        await tester.pumpAndSettle();
        expect(otpEmail, 'priya@novtek.com');
        expect(find.text('Code sent. It expires in 10 minutes.'), findsOneWidget);

        final otpField = find.byKey(const ValueKey('new_admin_otp_field'));
        await tester.enterText(otpField, '123456');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text('That code is invalid or expired.'), findsOneWidget);
        expect(createdPayload, isNull);

        await tester.ensureVisible(otpField);
        await tester.enterText(otpField, '654321');
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(otpField).controller?.text, '654321');
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(createdPayload?['otp'], '654321');
        expect(createdPayload?['fullName'], 'Priya Sharma');
        expect(createdPayload?['email'], 'priya@novtek.com');
        expect(createdPayload?['password'], 'StrongAdmin123');
        expect(
          find.textContaining('Admin account created for priya@novtek.com'),
          findsOneWidget,
        );

        // Open Registered Admins card dialog -> both admins listed with username hints.
        await tester.tap(find.text('REGISTERED ADMINS'));
        await tester.pumpAndSettle();
        expect(find.text('Registered Admins (2)'), findsOneWidget);
        expect(find.text('Priya Sharma'), findsOneWidget);
        expect(find.text('priya@novtek.com'), findsOneWidget);
        expect(find.text('Username: priya'), findsOneWidget);
        expect(find.byKey(const ValueKey('admin_dialog_add_new_admin_button')), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/admin/profile') {
          return http.Response(
            '{"admin":{"fullName":"Administrator","email":"admin@novtek.com"}}',
            200,
          );
        }
        if (request.url.path == '/admin/admins/send-otp' && request.method == 'POST') {
          otpEmail = (jsonDecode(request.body) as Map<String, dynamic>)['email'] as String?;
          return otpResponse.future;
        }
        if (request.url.path == '/admin/admins' && request.method == 'POST') {
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          if (payload['otp'] != '654321' || payload['email'] != otpEmail) {
            return http.Response('{"error":"That code is invalid or expired."}', 400);
          }
          createdPayload = payload;
          admins.add({
            'id': 'adm-2',
            'fullName': createdPayload!['fullName'],
            'email': createdPayload!['email'],
            'username': (createdPayload!['email'] as String).split('@').first,
            'isCurrentUser': false,
          });
          return http.Response(
            jsonEncode({'success': true, 'admin': admins.last}),
            201,
          );
        }
        if (request.url.path == '/admin/stats') {
          return http.Response(
            jsonEncode({
              'stats': {
                'registeredPatientsCount': 5,
                'registeredDoctorsCount': 2,
                'registeredAdminsCount': admins.length,
                'totalAdmins': admins.length,
                'admins': admins,
                'threshold': 31,
                'criticalValue': 50,
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('doctor, patient, and admin routes operate completely independently without cross-portal leaks', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.reset);
    addTearDown(() async {
      await ApiClient.logout();
      await DoctorService.signOut();
      await AdminService.signOut();
    });

    String makeJwt(String role) =>
        'eyJhbGciOiJIUzI1NiJ9.${base64Url.encode(utf8.encode('{"sub":"$role-1","role":"$role"}'))}.sig';

    // Wrong-role JWTs are rejected by each portal's role validator.
    expect(AtkHttpHelpers.isJwtValidForRole(makeJwt('user'), 'user'), isTrue);
    expect(AtkHttpHelpers.isJwtValidForRole(makeJwt('doctor'), 'user'), isFalse);
    expect(AtkHttpHelpers.isJwtValidForRole(makeJwt('admin'), 'doctor'), isFalse);
    expect(AtkHttpHelpers.isJwtValidForRole(makeJwt('user'), 'admin'), isFalse);

    // Sign in all 3 portals independently with separate tokens via AppStorage
    // (works identically across Chrome web localStorage and mobile secure storage).
    await AppStorage.write(key: 'atk_access_token', value: makeJwt('user'));
    await AppStorage.write(key: 'atk_patient_email', value: 'patient@novtek.com');
    await AppStorage.write(key: 'atk_patient_profile_complete', value: 'true');
    await AppStorage.write(key: 'atk_doctor_token', value: makeJwt('doctor'));
    await AppStorage.write(key: 'atk_doctor_email', value: 'doctor@novtek.com');
    await AppStorage.write(key: 'atk_doctor_profile_complete', value: 'true');
    await AppStorage.write(key: 'atk_admin_token', value: makeJwt('admin'));
    await AppStorage.write(key: 'atk_admin_email', value: 'admin@novtek.com');

    // Each portal resolves its own independent routes simultaneously.
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/dashboard')).route,
      '/doctor-dashboard',
    );
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/setup')).route,
      '/doctor-setup',
    );
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/addiction')).route,
      '/addiction',
    );
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/mental_health')).route,
      '/mental_health',
    );
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/admin/dashboard')).route,
      '/admin-dashboard',
    );

    // Signing out Doctor ONLY signs out Doctor; Patient & Admin remain active!
    await DoctorService.signOut();
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor')).route,
      '/doctor',
    );
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/doctor/dashboard')).route,
      '/doctor',
    );
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/addiction')).route,
      '/addiction',
    );
    expect(
      (await SessionRouter.resolveStartupDestination(requestedRoute: '/admin/dashboard')).route,
      '/admin-dashboard',
    );

    // Doctor login navigates via named /doctor-dashboard route and keeps no patient cross-link.
    await http.runWithClient(
      () async {
        String? pushedRouteName;
        await tester.pumpWidget(
          MaterialApp(
            initialRoute: '/doctor',
            onGenerateRoute: (settings) {
              pushedRouteName = settings.name;
              if (settings.name == '/doctor-dashboard') {
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('Doctor Dashboard Named Route')),
                );
              }
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => const DoctorLoginPage(),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Back'), findsOneWidget);
        expect(find.textContaining('Sign in as a patient'), findsNothing);

        await tester.enterText(
          find.byKey(const ValueKey('doctor_email_field')),
          'doctor@novtek.com',
        );
        await tester.enterText(
          find.byKey(const ValueKey('doctor_password_field')),
          'DoctorPass123!',
        );
        await tester.tap(find.byKey(const ValueKey('doctor_auth_submit_button')));
        await tester.pumpAndSettle();

        expect(pushedRouteName, '/doctor-dashboard');
        expect(find.text('Doctor Dashboard Named Route'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/auth/doctor/login') {
          return http.Response(
            '{"accessToken":"doc-jwt-2","refreshToken":"doc-ref-2","isProfileComplete":true,"user":{"id":"d1","email":"doctor@novtek.com","role":"doctor"}}',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
  });
}
