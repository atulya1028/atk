import 'package:atk/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('welcome opens the portal picker and patient login can return', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/intro'));

    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Sign in'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Take Surveys'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous slide'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your portal'), findsOneWidget);
    await tester.tap(find.text('Patient'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Continue your journey to wellness'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your portal'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('the default app route opens the common login', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Choose your portal'), findsOneWidget);
    expect(find.text('Patient'), findsOneWidget);
    expect(find.text('Doctor'), findsOneWidget);
    expect(find.byKey(const ValueKey('patient_email_field')), findsNothing);
  });

  testWidgets('direct patient login links to the shared chooser', (tester) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/patient/login'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Choose a portal'));
    await tester.pumpAndSettle();
    final title = find.text('Choose your portal');
    expect(title, findsOneWidget);
    expect(ModalRoute.of(tester.element(title))?.settings.name, '/login');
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
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MyApp(initialRoute: '/login'));
    await tester.pumpAndSettle();

    final patient = find.text('Patient');
    final doctor = find.text('Doctor');
    expect(tester.getTopLeft(patient).dy, lessThan(tester.getTopLeft(doctor).dy));
    await tester.ensureVisible(doctor);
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

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Continue your journey to wellness'), findsOneWidget);
  });

  testWidgets('Doctor button opens the dedicated doctor login', (tester) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/patient/login'));
    await tester.pumpAndSettle();

    final doctorButton = find.widgetWithText(TextButton, 'Sign in as a doctor');
    await tester.ensureVisible(doctorButton);
    await tester.tap(doctorButton);
    await tester.pumpAndSettle();

    final doctorLogin = find.text('Doctor Login');
    expect(doctorLogin, findsOneWidget);
    expect(ModalRoute.of(tester.element(doctorLogin))?.settings.name,
        '/doctor/login');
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
      expect(find.text('Back'), size.width >= 640 ? findsOneWidget : findsNothing);
      final back = find.byTooltip('Back');
      expect(back, findsOneWidget);
      expect(back.hitTestable(), findsOneWidget);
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
    expect(find.text('Welcome to NovTek ATK'), findsNothing);
  });
}
