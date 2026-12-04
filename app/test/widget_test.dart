import 'package:atk/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('welcome flow advances and Login Back returns to the intro', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Take Surveys'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(find.text('Continue your journey to wellness'), findsOneWidget);
    // Patient login is strictly isolated from Doctor login.
    expect(find.textContaining('Doctor sign in'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
  });

  testWidgets('system Back returns from login to welcome', (tester) async {
    await tester.pumpWidget(const MyApp());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed('/login');
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Welcome to NovTek ATK'), findsOneWidget);
  });

  testWidgets('doctor login is strictly isolated with no Back button or patient link', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp(initialRoute: '/doctor'));
    await tester.pumpAndSettle();
    expect(find.text('Doctor Login'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.textContaining('Sign in as a patient'), findsNothing);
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
