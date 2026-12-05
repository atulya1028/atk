import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:atk/admin/admin_service.dart';
import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'package:atk/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('welcome opens the portal picker and patient login can return', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
    expect(find.text('Choose your portal'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Sign in'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Take Surveys'), findsOneWidget);

    expect(find.byTooltip('Previous slide'), findsNothing);
    await tester.drag(find.byType(PageView), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);

    await tester.tap(find.byTooltip('Slide 3 of 3'));
    await tester.pumpAndSettle();
    expect(find.text('Get support when you need it'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your portal'), findsOneWidget);
    await tester.tap(find.text('Patient'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Continue your journey to wellness'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(BackNavigationButton)),
      const Offset(20, 20),
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your portal'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('the explicit login route opens the common login', (tester) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/login'));
    await tester.pumpAndSettle();

    expect(find.text('Choose your portal'), findsOneWidget);
    expect(find.text('Patient'), findsOneWidget);
    expect(find.text('Doctor'), findsOneWidget);
    final portalArtwork = tester.widgetList<Image>(find.byType(Image));
    expect(
      portalArtwork.map((widget) => widget.image),
      containsAll(const [
        AssetImage('assets/icons/patient.png'),
        AssetImage('assets/icons/doctor.png'),
      ]),
    );
    expect(find.byKey(const ValueKey('patient_email_field')), findsNothing);
  });

  testWidgets('select all and copy work for page text and focused form fields', (
    tester,
  ) async {
    String? copied;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    Future<void> selectAllAndCopy() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    await tester.pumpWidget(const MyApp(initialRoute: '/login'));
    await tester.pumpAndSettle();
    // Works immediately on page load without clicking text first.
    await selectAllAndCopy();
    expect(copied, contains('Choose your portal'));
    expect(copied, contains('Patient'));
    expect(copied, contains('Doctor'));

    // Also works after clicking page text and after focusing a non-text button.
    copied = null;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await selectAllAndCopy();
    expect(copied, contains('Choose your portal'));

    copied = null;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final title = tester.getCenter(find.text('Choose your portal'));
    await mouse.down(title);
    await mouse.up();
    await tester.pump();
    await selectAllAndCopy();
    expect(copied, contains('Choose your portal'));
    expect(copied, contains('Patient'));
    expect(copied, contains('Doctor'));

    await tester.tap(find.text('Patient'));
    await tester.pumpAndSettle();
    final email = find.byKey(const ValueKey('patient_email_field'));
    await tester.enterText(email, 'patient@example.com');
    await selectAllAndCopy();
    expect(copied, 'patient@example.com');

    // Works inside modal dialogs independently from the underlying route.
    copied = null;
    final ctx = tester.element(find.byType(Scaffold).first);
    showSelectableDialog<void>(
      context: ctx,
      builder: (_) => const AlertDialog(
        title: Text('Dialog Copy Heading'),
        content: Text('Scoped modal text'),
      ),
    );
    await tester.pumpAndSettle();
    await selectAllAndCopy();
    expect(copied, contains('Dialog Copy Heading'));
    expect(copied, contains('Scoped modal text'));
    expect(copied, isNot(contains('Continue your journey to wellness')));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('macOS Cmd+A and Cmd+C work immediately across routes', (
    tester,
  ) async {
    String? copied;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const MyApp(initialRoute: '/admin'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.pump();
    expect(copied, contains('Admin Portal'));
    expect(copied, contains('EMAIL OR USERNAME'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('admin panel supports select all and copy across tabs, search, and modals', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.reset);
    addTearDown(AdminService.signOut);
    FlutterSecureStorage.setMockInitialValues({
      'atk_admin_token': 'header.eyJyb2xlIjoiYWRtaW4ifQ.signature',
    });

    String? copied;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    Future<void> selectAllAndCopy() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const MyApp(initialRoute: '/admin-dashboard'));
        await tester.pumpAndSettle();

        // 1. Overview tab immediate Select All + Copy
        await selectAllAndCopy();
        expect(copied, contains('Clinical Command Dashboard'));
        expect(copied, contains('REGISTERED USERS'));

        // 2. Switch to Submissions tab & focus search input -> copies ONLY search text
        await tester.tap(find.text('Submissions (1)'));
        await tester.pumpAndSettle();
        copied = null;
        await tester.enterText(find.byType(TextField).first, 'Patient Alpha');
        await selectAllAndCopy();
        expect(copied, 'Patient Alpha');

        // 3. Switch from focused search box to Doctors tab -> immediate Select All + Copy still works!
        await tester.tap(find.text('Doctors (1)'));
        await tester.pumpAndSettle();
        copied = null;
        await selectAllAndCopy();
        expect(copied, contains('CLINICIANS & DOCTORS'));
        expect(copied, contains('Clinician One'));

        // 4. Open AWS & Cloud Health modal -> copies modal content, then close -> page copy resumes!
        await tester.tap(find.text('AWS & Cloud Health'));
        await tester.pumpAndSettle();
        copied = null;
        await selectAllAndCopy();
        expect(copied, contains('Close Diagnostics'));

        await tester.tap(find.text('Close Diagnostics'));
        await tester.pumpAndSettle();
        copied = null;
        await selectAllAndCopy();
        expect(copied, contains('Clinician One'));
      },
      () => MockClient((request) async {
        final json = switch (request.url.path) {
          '/admin/profile' => '{"admin":{"fullName":"Admin Tester","email":"admin@test.invalid"}}',
          '/admin/stats' => '{"stats":{"totalUsers":12,"registeredPatientsCount":10,"registeredDoctorsCount":1,"registeredAdminsCount":1}}',
          '/admin/submissions' => '{"submissions":[{"id":"s1","patientName":"Patient Alpha","email":"alpha@test.invalid","postcode":"302017","type":"INITIAL","score":42,"completedAt":"2026-12-01","answers":{"Q1":"Often"}}]}',
          '/admin/doctors' => '{"doctors":[{"id":"d1","fullName":"Clinician One","email":"doc@clinic.org","specialization":"Psychiatry","servicePincode":"302017","assignedPatientsCount":3}]}',
          '/admin/patients' => '{"patients":[{"userId":"p1","fullName":"Patient Alpha","email":"alpha@test.invalid","postcode":"302017"}]}',
          '/admin/logs' => '{"logs":[{"action":"LOGIN","createdAt":"2026-12-01","details":"Signed in"}]}',
          _ => '{}',
        };
        return http.Response(json, 200);
      }),
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('direct patient login links to the shared chooser', (tester) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/patient/login'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Sign in as a doctor'), findsNothing);
    expect(find.text('Choose a portal'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    final title = find.text('Choose your portal');
    expect(title, findsOneWidget);
    expect(ModalRoute.of(tester.element(title))?.settings.name, '/login');
  });

  testWidgets('each portal requests a reset email and opens its link as a page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 900);
    addTearDown(tester.view.reset);
    for (final portal in ['patient', 'doctor', 'admin']) {
      final requests = <http.Request>[];
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MyApp(key: UniqueKey(), initialRoute: '/$portal/login'),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Forgot password?'));
          await tester.pumpAndSettle();

          expect(find.byType(AlertDialog), findsNothing);
          Finder field(String label) => find.widgetWithText(TextFormField, label);
          await tester.enterText(field('Account email'), 'account@example.test');
          await tester.tap(find.widgetWithText(FilledButton, 'Email reset link'));
          await tester.pumpAndSettle();
          expect(find.text('Check your email'), findsOneWidget);
          expect(find.byType(TextFormField), findsNothing);

          final link = Uri.parse(
            'https://novtekatk.51.20.4.247.nip.io/$portal/reset-password#token=example-token',
          );
          final startup = await SessionRouter.resolveStartupDestination(
            requestedRoute: link.path,
          );
          expect(startup.route, link.path);
          await tester.pumpWidget(MyApp(
            key: UniqueKey(),
            initialRoute: startup.route,
            initialResetToken: SessionRouter.passwordResetToken(link),
          ));
          await tester.pumpAndSettle();
          expect(find.text('Set a new password'), findsOneWidget);
          expect(find.byType(AlertDialog), findsNothing);
          expect(find.text('Reset code'), findsNothing);
          await tester.enterText(field('New password'), 'new-safe-password');
          await tester.enterText(field('Confirm new password'), 'new-safe-password');
          await tester.tap(find.widgetWithText(FilledButton, 'Reset password'));
          await tester.pumpAndSettle();
          expect(find.text('Password updated'), findsOneWidget);
          await tester.tap(find.text('Back to sign in'));
          await tester.pumpAndSettle();
          expect(find.text('Forgot password?'), findsOneWidget);
        },
        () => MockClient((request) async {
          requests.add(request);
          return request.url.path.endsWith('/request-password-reset')
              ? http.Response('{}', 200)
              : http.Response('', 204);
        }),
      );
      expect(requests.map((request) => request.url.path), [
        '/auth/$portal/request-password-reset',
        '/auth/$portal/reset-password',
      ]);
      expect(jsonDecode(requests.last.body), {
        'token': 'example-token',
        'password': 'new-safe-password',
      });
    }
  });

  testWidgets('system Back returns from login to welcome', (tester) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/intro'));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/login');
    await tester.pumpAndSettle();
    expect(find.text('Choose your portal'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
  });

  testWidgets('portal cards stack on mobile and Doctor opens its own sign-in', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 420);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MyApp(initialRoute: '/login'));
    await tester.pumpAndSettle();

    final patient = find.text('Patient');
    final doctor = find.text('Doctor');
    expect(tester.getTopLeft(patient).dy, lessThan(tester.getTopLeft(doctor).dy));
    final header = find.text('SIGN IN');
    final headerPosition = tester.getTopLeft(header);
    final doctorCard = find.ancestor(of: doctor, matching: find.byType(InkWell));
    await tester.ensureVisible(doctorCard.first);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(header), headerPosition);
    await tester.tap(doctor);
    await tester.pumpAndSettle();

    final doctorLogin = find.text('Doctor Login');
    expect(doctorLogin, findsOneWidget);
    expect(ModalRoute.of(tester.element(doctorLogin))?.settings.name, '/doctor/login');
  });

  testWidgets('desktop cards align and can be selected with the keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MyApp(initialRoute: '/login'));
    await tester.pumpAndSettle();

    final patient = tester.getTopLeft(find.text('Patient'));
    final doctor = tester.getTopLeft(find.text('Doctor'));
    expect(patient.dy, doctor.dy);
    expect(patient.dx, lessThan(doctor.dx));

    final header = find.text('SIGN IN');
    expect(
      tester.getTopLeft(find.byType(BackNavigationButton)),
      const Offset(20, 20),
    );
    final heading = find.text('Choose your portal');
    final headerPosition = tester.getTopLeft(header);
    final headingPosition = tester.getTopLeft(heading);
    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(header), headerPosition);
    expect(tester.getTopLeft(heading).dy, closeTo(headingPosition.dy + 70, 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Continue your journey to wellness'), findsOneWidget);
  });

  testWidgets('Doctor Login offers a responsive Back button to the chooser', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in const [Size(320, 568), Size(568, 320), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MyApp(key: UniqueKey(), initialRoute: '/doctor/login'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Doctor Login'), findsOneWidget);
      expect(find.text('Back'), findsNothing);
      final back = find.byTooltip('Back');
      expect(back, findsOneWidget);
      expect(back.hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(BackNavigationButton)),
        const Offset(20, 20),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Choose your portal'), findsOneWidget);
    }
  });

  testWidgets('protected navigation requires the owning portal session', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'atk_access_token': 'header.eyJyb2xlIjoidXNlciJ9.signature',
    });
    addTearDown(() => FlutterSecureStorage.setMockInitialValues({}));

    await tester.pumpWidget(const MyApp(initialRoute: '/doctor/login'));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/doctor/dashboard');
    await tester.pumpAndSettle();
    final doctorLogin = find.text('Doctor Login');
    expect(doctorLogin, findsOneWidget);
    expect(ModalRoute.of(tester.element(doctorLogin))?.settings.name,
        '/doctor/login');

    navigator.pushNamed('/admin/dashboard');
    await tester.pumpAndSettle();
    final adminLogin = find.text('Admin Portal');
    expect(adminLogin, findsOneWidget);
    expect(ModalRoute.of(tester.element(adminLogin))?.settings.name,
        '/admin/login');
  });

  testWidgets('unknown doctor and admin sub-routes remain inside their own portal', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/doctor/unknown-page'));
    await tester.pumpAndSettle();
    expect(find.text('Doctor Login'), findsOneWidget);
    expect(find.text('Welcome to NovTek ATK'), findsNothing);

    await tester.pumpWidget(
      MyApp(key: UniqueKey(), initialRoute: '/admin/unknown-page'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Admin Portal'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
    expect(find.text('Welcome to NovTek ATK'), findsNothing);
  });
}
