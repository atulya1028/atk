import 'dart:convert';

import 'package:atk/admin/admin_dashboard_page.dart';
import 'package:atk/admin/admin_service.dart';
import 'package:atk/common/services/http_helpers.dart';
import 'package:atk/common/services/session_router.dart';
import 'package:atk/doctor/doctor_dashboard_page.dart';
import 'package:atk/doctor/doctor_login_page.dart';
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
              '/login': (_) => const Scaffold(body: Text('Patient Sign In Route')),
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Patient Alpha'), findsOneWidget);

        await tester.tap(find.byTooltip('Refresh'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Refresh failed (showing cached data):'), findsOneWidget);
        expect(find.text('Patient Alpha'), findsOneWidget);

        await tester.tap(find.byTooltip('Profile menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Log out'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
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

        await tester.tap(find.text('Previous'));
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
        await tester.pumpWidget(const MyApp());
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
    expect((await SessionRouter.resolveStartupDestination()).route, '/doctor-dashboard');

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
        expect(find.text('Doctor Dashboard Restored'), findsOneWidget);
      },
      () => MockClient((_) async => http.Response('{}', 200)),
    );

    await http.runWithClient(
      () async {
        await tester.pumpWidget(MyApp(key: UniqueKey()));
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
    expect((await SessionRouter.resolveStartupDestination()).route, '/admin-dashboard');

    await http.runWithClient(
      () async {
        await tester.pumpWidget(MyApp(key: UniqueKey()));
        await tester.pumpAndSettle();
        expect(find.text('Welcome to NovTek ATK'), findsNothing);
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
    expect((await SessionRouter.resolveStartupDestination()).route, '/');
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
}
