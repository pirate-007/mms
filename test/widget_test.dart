import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mms/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Shows monthly totals and browses transaction months', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.text('Account Management'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Skip for now'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monthly overview'), findsOneWidget);
    expect(find.text('Your profile is incomplete'), findsOneWidget);
    expect(find.text('₹25,850'), findsOneWidget);
    expect(find.text('Metro pass'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();

    expect(find.text('No transactions this month.'), findsOneWidget);
    expect(find.text('Metro pass'), findsNothing);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();

    expect(find.text('Metro pass'), findsOneWidget);

    await tester.tap(find.text('Complete profile'));
    await tester.pumpAndSettle();
    expect(find.text('Account Management'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sam');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.text('Monthly overview'), findsOneWidget);
    expect(find.text('Your profile is incomplete'), findsNothing);
  });

  testWidgets('Snoozes the profile reminder across launches for 24 hours', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'accountProfile': '{"name":"","photo":null,"skipped":true}',
    });
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remind me later'));
    await tester.pumpAndSettle();
    expect(find.text('Your profile is incomplete'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.text('Your profile is incomplete'), findsNothing);
    expect(find.byTooltip('Open profile'), findsOneWidget);

    final preferences = await SharedPreferences.getInstance();
    final deadline = preferences.getInt('profileReminderSnoozedUntil')!;
    expect(
      DateTime.fromMillisecondsSinceEpoch(deadline).difference(DateTime.now()),
      greaterThan(const Duration(hours: 23, minutes: 59)),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await preferences.setInt(
      'profileReminderSnoozedUntil',
      DateTime.now()
          .subtract(const Duration(seconds: 1))
          .millisecondsSinceEpoch,
    );
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    expect(find.text('Your profile is incomplete'), findsOneWidget);
  });

  testWidgets('Saves a local name and opens it again from account settings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '  Sam  ');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Monthly overview'), findsOneWidget);
    final profileButton = find.byTooltip('Open profile');
    expect(
      find.descendant(
        of: profileButton,
        matching: find.byIcon(Icons.person_outline),
      ),
      findsOneWidget,
    );
    await tester.tap(profileButton);
    await tester.pumpAndSettle();
    expect(find.text('Account Management'), findsOneWidget);
    expect(find.text('Skip for now'), findsNothing);
    expect(find.text('Sam'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Gallery'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Camera'), findsOneWidget);
  });
}
