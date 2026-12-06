import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mms/database/ledger_database.dart';
import 'package:mms/main.dart';
import 'package:mms/widgets/opening_balance_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Saves a zero opening balance and hides setup after relaunch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'accountProfile': '{"name":"Sam","photo":null,"skipped":false}',
    });
    final ledger = _TestLedger();
    final app = MyApp(openLedger: () async => ledger);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), '0.001');
    await tester.tap(find.text('Save balance'));
    await tester.pumpAndSettle();
    expect(ledger.savedBalance, isNull);

    await tester.enterText(find.byType(TextFormField), '0.00');
    await tester.tap(find.text('Save balance'));
    await tester.pumpAndSettle();
    expect(ledger.savedBalance, 0);
    final displayedBalance = find.descendant(
      of: find.byType(OpeningBalanceCard),
      matching: find.text('₹0.00'),
    );
    expect(displayedBalance, findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing);
    expect(displayedBalance, findsOneWidget);
  });

  testWidgets('Shows monthly totals and browses transaction months', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final ledger = _TestLedger();
    await tester.pumpWidget(MyApp(openLedger: () async => ledger));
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
    expect(
      tester.getTopLeft(find.text('Your profile is incomplete')).dy,
      lessThan(tester.getTopLeft(find.byType(OpeningBalanceCard)).dy),
    );
    expect(find.text('₹25,850.10'), findsOneWidget);
    expect(find.text('₹42,000.25'), findsOneWidget);
    expect(find.text('₹16,150.15'), findsOneWidget);
    expect(find.text('Spending by category'), findsNothing);
    expect(find.text('Recent transactions'), findsNothing);
    final currentMonth = ledger.requestedMonth!;

    await tester.ensureVisible(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();

    expect(
      ledger.requestedMonth,
      DateTime(currentMonth.year, currentMonth.month - 1),
    );
    expect(find.text('₹0.00'), findsNWidgets(3));

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();

    expect(ledger.requestedMonth, currentMonth);
    expect(find.text('₹25,850.10'), findsOneWidget);

    await tester.ensureVisible(find.text('Complete profile'));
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

class _TestLedger implements LedgerDatabase {
  int? savedBalance;
  DateTime? requestedMonth;

  @override
  Future<({int income, int expenses})> monthlyTotals(DateTime month) async {
    requestedMonth = month;
    final now = DateTime.now();
    return month.year == now.year && month.month == now.month
        ? (income: 4200025, expenses: 1615015)
        : (income: 0, expenses: 0);
  }

  @override
  Future<int?> openingBalance() async => savedBalance;

  @override
  Future<int> currentBalance() async => savedBalance ?? 0;

  @override
  Future<void> setOpeningBalance(
    int amountMinor,
    DateTime effectiveDate,
  ) async {
    savedBalance = amountMinor;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
