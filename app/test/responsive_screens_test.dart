import 'dart:async';
import 'dart:convert';

import 'package:atk/admin/admin_dashboard_page.dart';
import 'package:atk/admin/admin_service.dart';
import 'package:atk/doctor/doctor_dashboard_page.dart';
import 'package:atk/main.dart';
import 'package:atk/patient/bloc/survey_question_cubit.dart';
import 'package:atk/patient/models/survey_args.dart';
import 'package:atk/patient/pages/survey_question_page.dart';
import 'package:atk/patient/pages/survey_questions.dart';
import 'package:atk/patient/pages/survey_result_page.dart';
import 'package:atk/patient/services/app_storage.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _patientToken = 'header.eyJyb2xlIjoidXNlciJ9.signature';
const _doctorToken = 'header.eyJyb2xlIjoiZG9jdG9yIn0.signature';

void main() {
  testWidgets('doctor dashboard renders data updates after refresh', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'atk_doctor_token': 'test'});
    var requests = 0;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: DoctorDashboardPage()));
        await tester.pumpAndSettle();
        expect(find.text('Doctor 1'), findsWidgets);
        await tester.tap(find.byTooltip('Refresh'));
        await tester.pumpAndSettle();
        expect(find.text('Doctor 2'), findsWidgets);
      },
      () => MockClient((request) async {
        expect(request.url.path, '/doctor/patients');
        requests++;
        return http.Response('{"doctor":{"fullName":"Doctor $requests"}}', 200);
      }),
    );
  });

  testWidgets('doctor filters include patients outside service pincodes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1200);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({'atk_doctor_token': _doctorToken});

    const localPatient = {'name': 'Area Patient', 'pinCode': '302017'};
    const areaCriticalPatient = {
      'name': 'Area Critical Patient',
      'pinCode': '302017',
      'isCriticalRisk': true,
      'assessmentCount': 1,
      'maxScore': 42,
      'latestAssessmentCompletedAt': '2026-12-02T14:30:00',
    };
    const criticalPatient = {
      'name': 'Outside Critical Patient',
      'pinCode': '302099',
      'isCriticalRisk': true,
      'assessmentCount': 1,
      'maxScore': 42,
      'latestAssessmentCompletedAt': '2026-12-02T14:30:00',
    };
    const noPincodePatient = {
      'name': 'Patient Without Pincode',
      'registeredAt': '2026-12-01T09:15:00',
    };

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: DoctorDashboardPage()));
        await tester.pumpAndSettle();
        expect(find.text('All Patients (4)'), findsOneWidget);
        final outsideCriticalRow = find.text('Outside Critical Patient');
        final areaRow = find.text('Area Patient');
        expect(
          tester.getTopLeft(outsideCriticalRow).dy,
          lessThan(tester.getTopLeft(areaRow).dy),
        );

        await tester.tap(find.text('Area Patients'));
        await tester.pumpAndSettle();
        expect(find.text('Area (2)'), findsOneWidget);
        expect(find.text('Area Patient'), findsOneWidget);
        expect(find.text('Area Critical Patient'), findsOneWidget);
        expect(find.text('Outside Critical Patient'), findsNothing);
        final areaCriticalRow = find.text('Area Critical Patient');
        expect(
          tester.getTopLeft(areaCriticalRow).dy,
          lessThan(tester.getTopLeft(areaRow).dy),
        );

        await tester.tap(find.text('Critical Risk'));
        await tester.pumpAndSettle();
        expect(find.text('Critical (2)'), findsOneWidget);
        expect(find.text('Outside Critical Patient'), findsOneWidget);
        expect(find.text('Area Critical Patient'), findsOneWidget);
        expect(find.text('Area Patient'), findsNothing);
        expect(find.textContaining('1 submission(s)'), findsNWidgets(2));
        expect(
          find.text('Latest assessment • Wednesday, December 2, 2026 • 2:30 PM'),
          findsNWidgets(2),
        );

        await tester.tap(find.text('All Patients'));
        await tester.pumpAndSettle();
        expect(find.text('All (4)'), findsOneWidget);
        expect(
          find.text('Registered • Tuesday, December 1, 2026 • 9:15 AM'),
          findsOneWidget,
        );
        final criticalRow = find.text('Outside Critical Patient');
        final allAreaRow = find.text('Area Patient');
        final noPincodeRow = find.text('Patient Without Pincode');
        expect(
          tester.getTopLeft(criticalRow).dy,
          lessThan(tester.getTopLeft(allAreaRow).dy),
        );
        expect(
          tester.getTopLeft(allAreaRow).dy,
          lessThan(tester.getTopLeft(noPincodeRow).dy),
        );
      },
      () => MockClient((request) async {
        expect(request.url.path, '/doctor/patients');
        return http.Response(jsonEncode({
          'doctor': {'name': 'Doctor Tester', 'servicePincode': '302017'},
          'doctorPincodes': ['302017'],
          'patients': [localPatient, areaCriticalPatient],
          'allPatients': [
            localPatient,
            criticalPatient,
            areaCriticalPatient,
            noPincodePatient,
          ],
        }), 200);
      }),
    );
  });

  testWidgets('admin dashboard stream shows an error and recovers on retry', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    addTearDown(AdminService.signOut);
    FlutterSecureStorage.setMockInitialValues({'atk_admin_token': 'test'});
    var statsRequests = 0;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MaterialApp(home: AdminDashboardPage()));
        await tester.pumpAndSettle();
        expect(find.text('Statistics unavailable'), findsOneWidget);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Statistics unavailable'), findsNothing);
        expect(find.text('Admin Tester (Super Admin)'), findsOneWidget);
        expect(find.text('Doctors (0)'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/admin/stats' && ++statsRequests == 1) {
          return http.Response('{"error":"Statistics unavailable"}', 500);
        }
        if (request.url.path == '/admin/profile') {
          return http.Response('{"admin":{"fullName":"Admin Tester"}}', 200);
        }
        return http.Response('{}', 200);
      }),
    );
  });

  testWidgets('admin dashboard moves navigation choices into responsive sidebar', (
    tester,
  ) async {
    Future<void> verifyAtSize(Size size) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      addTearDown(AdminService.signOut);
      FlutterSecureStorage.setMockInitialValues({'atk_admin_token': 'test'});

      await http.runWithClient(
        () async {
          await tester.pumpWidget(const MaterialApp(home: AdminDashboardPage()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Admin $size');

          if (size.width < 1000) {
            expect(find.text('Doctors (0)'), findsNothing);
            await tester.tap(find.byTooltip('Open navigation menu'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'Drawer $size');
          } else {
            await tester.tap(find.byTooltip('Collapse sidebar'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'Collapsed $size');
            await tester.tap(find.byTooltip('Expand sidebar'));
            await tester.pumpAndSettle();
          }

          expect(find.text('Doctors (0)'), findsOneWidget);
          await tester.tap(find.text('Doctors (0)'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Doctors tab $size');
          expect(find.text('CLINICIANS & DOCTORS'), findsOneWidget);
        },
        () => MockClient((request) async {
          if (request.url.path == '/admin/profile') {
            return http.Response('{"admin":{"fullName":"Admin Tester"}}', 200);
          }
          return http.Response('{}', 200);
        }),
      );
    }

    for (final size in const [Size(320, 568), Size(568, 320), Size(768, 1024), Size(1440, 900)]) {
      await verifyAtSize(size);
    }
  });

  testWidgets('patient dashboard hides back button and path selection resets stack', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    addTearDown(AppStorage.deleteAll);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final firstStatus = Completer<void>();
    var statusRequests = 0;

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();
        await AppStorage.write(key: 'atk_access_token', value: _patientToken);
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.pushNamed('/path_selection');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Loading assessment options…'), findsOneWidget);
        expect(find.text('Addiction Assessment'), findsNothing);
        firstStatus.complete();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Addiction Assessment'));
        await tester.pumpAndSettle();
        expect(find.byType(BackButton), findsNothing);
        expect(navigator.canPop(), isFalse);

        // Switch path to Mental Health -> still a single clean root dashboard
        await tester.tap(find.text('Addiction Assessment').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mental Health Evaluation'));
        await tester.pumpAndSettle();
        expect(find.byType(BackButton), findsNothing);
        expect(navigator.canPop(), isFalse);
      },
      () => MockClient((request) async {
        if (request.url.path == '/v1/surveys/status' && statusRequests++ == 0) {
          await firstStatus.future;
        }
        final json = switch (request.url.path) {
          '/user/profile' =>
            '{"email":"test@example.invalid","profile":{"fullName":"Test User"}}',
          '/v1/surveys/status' =>
            '{"stats":{"completedSurveys":1,"totalAnswers":5,"surveyDays":1},"detailed":{"unlocked":false},"initial":{"status":"NOT_STARTED"},"mental":{"status":"NOT_STARTED"}}',
          _ => '{}',
        };
        return http.Response(json, 200);
      }),
    );
  });

  const viewports = {
    'small phone': (Size(320, 568), 1.0),
    'landscape phone': (Size(568, 320), 1.0),
    'tablet': (Size(768, 1024), 1.0),
    'desktop': (Size(1440, 900), 1.0),
    'phone with large text': (Size(360, 640), 1.6),
  };

  for (final entry in viewports.entries) {
    testWidgets('populated doctor and admin portals fit a ${entry.key}', (
      tester,
    ) async {
      final (size, textScale) = entry.value;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(AdminService.signOut);
      FlutterSecureStorage.setMockInitialValues({
        'atk_access_token': 'test',
        'atk_doctor_token': 'test',
        'atk_admin_token': 'test',
      });

      await http.runWithClient(
        () async {
          // Doctor Dashboard with populated patient list & segmented tabs
          await tester.pumpWidget(const MaterialApp(home: DoctorDashboardPage()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Doctor populated');
          for (final seg in ['Critical', 'All', 'Area']) {
            await tester.ensureVisible(find.textContaining(seg).first);
            await tester.tap(find.textContaining(seg).first);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'Doctor seg $seg');
          }

          // Admin Dashboard across all 7 tabs + AWS Cloud Diagnostics dialog
          await tester.pumpWidget(const MaterialApp(home: AdminDashboardPage()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Admin overview');

          final tabs = [
            'Submissions (1)',
            'Doctors (1)',
            'Participants (1)',
            'Analytics & Trends',
            'Survey Editor',
            'Audit Logs (1)',
            'AWS & Cloud Health',
          ];
          for (final label in tabs) {
            if (size.width < 1000) {
              await tester.tap(find.byTooltip('Open navigation menu'));
              await tester.pumpAndSettle();
            }
            final target = find.text(label);
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'Admin tab $label');
          }
          final closeDiag = find.text('Close Diagnostics');
          await tester.ensureVisible(closeDiag);
          await tester.tap(closeDiag);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Admin close diag');
        },
        () => MockClient((request) async {
          final json = switch (request.url.path) {
            '/doctor/patients' =>
              '{"doctor":{"fullName":"Clinician One","specialization":"Psychiatry","email":"doc@clinic.org","phoneNumber":"+447700900123","servicePincode":"302017, SW1A1AA"},"patients":[{"fullName":"Patient Alpha","email":"alpha@test.invalid","postcode":"302017","ageGroup":"26-35","gender":"Male","surveyCategory":"Addiction","submissions":[{"score":55,"type":"DETAILED"}]}]}',
            '/admin/profile' =>
              '{"admin":{"fullName":"Admin Tester","email":"admin@test.invalid"}}',
            '/admin/stats' =>
              '{"stats":{"totalUsers":12,"initialSurveyCompleted":8,"detailedSurveyCompleted":4,"active7d":5,"active30d":10,"maleCount":7,"femaleCount":5}}',
            '/admin/submissions' =>
              '{"submissions":[{"id":"s1","patientName":"Patient Alpha","email":"alpha@test.invalid","postcode":"302017","type":"DETAILED","score":55,"createdAt":"2026-12-01","answers":{"Q1":"Often"}}]}',
            '/admin/doctors' =>
              '{"doctors":[{"id":"d1","fullName":"Clinician One","email":"doc@clinic.org","specialization":"Psychiatry","servicePincode":"302017, 302018","assignedPatientsCount":3}]}',
            '/admin/patients' =>
              '{"patients":[{"userId":"p1","fullName":"Patient Alpha","email":"alpha@test.invalid","postcode":"302017","gender":"Male"}]}',
            '/admin/logs' =>
              '{"logs":[{"action":"LOGIN","createdAt":"2026-12-01 10:00","details":"Admin signed in from web console"}]}',
            '/admin/analytics' =>
              '{"totalCompletedSubmissions":10,"criticalAlertsCount":2,"funnel":[{"stage":"Registered","count":12,"pct":100}],"riskDistribution":[{"count":6},{"count":2},{"count":2}],"topPincodes":[{"pincode":"302017","totalSubmissions":5,"criticalCount":2,"criticalRate":40}]}',
            '/admin/survey-editor' =>
              '{"settings":{"threshold":30,"criticalValue":50},"sections":[{"id":1,"title":"Substance Use","questions":[{"text":"How often did you experience cravings?","type":"select"}]}]}',
            _ => '{}',
          };
          return http.Response(json, 200);
        }),
      );
    });
  }

  for (final entry in viewports.entries) {
    testWidgets('screens fit a ${entry.key}', (tester) async {
      final (size, textScale) = entry.value;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(AppStorage.deleteAll);
      FlutterSecureStorage.setMockInitialValues({});

      await http.runWithClient(
        () async {
          await tester.pumpWidget(const MyApp(initialRoute: '/intro'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Welcome');
          expect(
            tester.getSize(find.widgetWithText(FilledButton, 'Next')).width,
            size.width >= 768 ? 320 : (size.width - 64).clamp(0, 520),
          );
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: 'Welcome second slide',
          );
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Welcome third slide');
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator),
          );
          for (final route in [
            '/patient/login',
            '/doctor',
            '/doctor-setup',
            '/admin',
            '/profile-setup',
            '/path_selection',
            '/mental_health',
            '/emotional_wellbeing',
            '/anxiety_worry',
            '/stress_management',
            '/sleep_relaxation',
            '/emotional_wellbeing_next',
            '/anxiety_worry_next',
            '/stress_management_next',
            '/sleep_relaxation_next',
            '/home',
            '/addiction',
          ]) {
            if (route == '/doctor-setup') {
              await AppStorage.write(key: 'atk_doctor_token', value: _doctorToken);
            }
            if (route == '/profile-setup') {
              await AppStorage.write(key: 'atk_access_token', value: _patientToken);
            }
            navigator.pushNamed(
              route,
              arguments: route.endsWith('_next')
                  ? {'response': 'A selected answer'}
                  : null,
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: route);
            if (route == '/patient/login') {
              await tester.enterText(
                find.byKey(const ValueKey('patient_email_field')),
                'test@example.invalid',
              );
              await tester.enterText(
                find.byKey(const ValueKey('patient_password_field')),
                'StrongPass123',
              );
              expect(
                tester
                    .getSize(find.widgetWithText(FilledButton, 'Sign in'))
                    .width,
                size.width >= 768 ? 320 : size.width - 48,
              );
              final toggleToRegister = find.byKey(
                const ValueKey('patient_toggle_auth_mode_button'),
              );
              await tester.ensureVisible(toggleToRegister);
              await tester.tap(toggleToRegister);
              await tester.pumpAndSettle();

              final sendCode = find.byKey(
                const ValueKey('patient_send_otp_button'),
              );
              await tester.ensureVisible(sendCode);
              await tester.tap(sendCode);
              await tester.pumpAndSettle();
              expect(
                find.text('Verification code sent. Valid for 10 minutes.'),
                findsOneWidget,
              );
              expect(
                tester.takeException(),
                isNull,
                reason: 'Verification code',
              );
              tester.view.viewInsets = const FakeViewPadding(bottom: 210);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'Keyboard open');
              final registerBtn = find.widgetWithText(FilledButton, 'Register');
              await tester.ensureVisible(registerBtn);
              expect(registerBtn.hitTestable(), findsOneWidget);
              tester.view.resetViewInsets();
              await tester.pumpAndSettle();
            }
            if (route == '/doctor') {
              await tester.enterText(
                find.byKey(const ValueKey('doctor_email_field')),
                'doctor@example.invalid',
              );
              await tester.enterText(
                find.byKey(const ValueKey('doctor_password_field')),
                'StrongPass123',
              );
              final toggleToRegister = find.byKey(
                const ValueKey('doctor_toggle_auth_mode_button'),
              );
              await tester.ensureVisible(toggleToRegister);
              await tester.tap(toggleToRegister);
              await tester.pumpAndSettle();

              final sendOtpBtn = find.byKey(
                const ValueKey('doctor_send_otp_button'),
              );
              await tester.ensureVisible(sendOtpBtn);
              await tester.tap(sendOtpBtn);
              await tester.pumpAndSettle();

              await tester.pump(const Duration(seconds: 4));
              await tester.pumpAndSettle();
              tester.view.viewInsets = const FakeViewPadding(bottom: 210);
              await tester.pumpAndSettle();
              final registerBtn = find.widgetWithText(FilledButton, 'Register');
              await tester.ensureVisible(registerBtn);
              expect(registerBtn.hitTestable(), findsOneWidget);
              expect(tester.takeException(), isNull, reason: 'Doctor keyboard');

              tester.view.resetViewInsets();
              await tester.pump(const Duration(seconds: 46));
              await tester.pumpAndSettle();
              await tester.ensureVisible(sendOtpBtn);
              await tester.tap(sendOtpBtn);
              await tester.pumpAndSettle();
              expect(find.textContaining('Resend ('), findsOneWidget);
            }
            if (route == '/admin') {
              await tester.pump(const Duration(seconds: 4));
              await tester.pumpAndSettle();
              expect(find.text('EMAIL OR USERNAME'), findsOneWidget);
              expect(find.text('Authenticate Securely'), findsOneWidget);
              expect(find.byKey(const ValueKey('admin_toggle_auth_mode_button')), findsNothing);
              await tester.enterText(
                find.byKey(const ValueKey('admin_email_field')),
                'admin',
              );
              await tester.enterText(
                find.byKey(const ValueKey('admin_password_field')),
                'StrongPass123',
              );
              tester.view.viewInsets = const FakeViewPadding(bottom: 210);
              await tester.pumpAndSettle();
              final authBtn = find.byKey(
                const ValueKey('admin_auth_submit_button'),
              );
              await tester.ensureVisible(authBtn);
              expect(authBtn.hitTestable(), findsOneWidget);
              expect(tester.takeException(), isNull, reason: 'Admin keyboard');
              tester.view.resetViewInsets();
              await tester.pumpAndSettle();
            }
            if (route == '/home' || route == '/addiction') {
              for (final tab in ['View Progress', 'Account']) {
                if (size.width < 760) {
                  await tester.tap(find.byTooltip('Open navigation menu'));
                  await tester.pumpAndSettle();
                }
                await tester.tap(find.text(tab).last);
                await tester.pumpAndSettle();
                expect(tester.takeException(), isNull, reason: '$route $tab');
              }
              final editProfile = find.text('Edit Profile');
              await tester.ensureVisible(editProfile);
              await tester.tap(editProfile);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'Edit Profile');
              expect(find.text('Save Changes'), findsOneWidget);
              final saveButtonFinder = find.ancestor(
                of: find.text('Save Changes'),
                matching: find.byType(FilledButton),
              );
              expect(tester.getSize(saveButtonFinder).height, 40);
              final saveButton = tester.widget<FilledButton>(saveButtonFinder);
              expect(
                saveButton.style?.shape?.resolve({}),
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              );
              navigator.pop();
              await tester.pumpAndSettle();
            }
            navigator.pop();
            await tester.pumpAndSettle();
          }

          for (final item in [
            const SurveyItem(
              id: 'q1',
              text: 'How have you been feeling this week?',
              options: ['Very good', 'Somewhat worried', 'Overwhelmed'],
            ),
            const SurveyItem(
              id: 'q2',
              text: 'How many hours did you sleep?',
              kind: AnswerKind.number,
              min: 0,
              max: 24,
            ),
          ]) {
            final args = SurveyArgs(
              id: 'draft',
              type: 'MENTAL',
              questions: [item],
            );
            navigator.push(
              MaterialPageRoute<void>(
                builder: (_) => BlocProvider(
                  create: (_) => SurveyQuestionCubit(args),
                  child: SurveyQuestionPage(args: args),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Survey ${item.kind}',
            );
            navigator.pop();
            await tester.pumpAndSettle();
          }
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => const SurveyResultPage(
                args: ResultArgs(
                  score: 0,
                  unlockScore: 30,
                  isInitial: false,
                  isMental: true,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Survey result');
        },
        () => MockClient((request) async {
          final json = switch (request.url.path) {
            '/auth/patient/send-otp' => '{"isRegistered":true}',
            '/user/profile' => '{"email":"test@example.invalid","profile":{"fullName":"Test User","ageGroup":"26-35","gender":"Prefer not to say","occupation":"Test","maritalStatus":"Single","postcode":"012345"}}',
            '/v1/surveys/status' => '{"stats":{"completedSurveys":3,"totalAnswers":23,"surveyDays":2},"detailed":{"unlocked":true},"initial":{"status":"COMPLETED"},"mental":{"status":"COMPLETED"},"standaloneMentalStatus":"COMPLETED"}',
            _ => '{}',
          };
          return http.Response(json, 200);
        }),
      );
    });
  }
}
