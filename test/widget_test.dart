import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mms/database/ledger_database.dart';
import 'package:mms/main.dart';
import 'package:mms/pages/account_management_page.dart';
import 'package:mms/pages/category_management_page.dart';
import 'package:mms/pages/home_page.dart';
import 'package:mms/pages/transaction_history_page.dart';
import 'package:mms/widgets/opening_balance_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Opens the Privacy Policy externally and reports launch failure',
    (tester) async {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger = tester.binding.defaultBinaryMessenger;
      final launches = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        launches.add(call);
        return launches.length == 1;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      const failure = 'Could not open the Privacy Policy in your browser.';
      final link = find.text('Privacy Policy');
      for (final profile in <AccountProfile?>[
        null,
        (name: 'Sam', photo: null),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(profile),
            home: AccountManagementPage(
              profile: profile,
              onSave: (_) async {},
              openLedger: () async => _TestLedger(),
            ),
          ),
        );
        await tester.ensureVisible(link);
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(
          find.text(failure),
          profile == null ? findsNothing : findsOneWidget,
        );
      }

      expect(launches, hasLength(2));
      for (final launch in launches) {
        expect(launch.method, 'launch');
        expect(
          launch.arguments['url'],
          'https://pirate-007.github.io/mms/privacy.html',
        );
        expect(launch.arguments['useSafariVC'], isFalse);
        expect(launch.arguments['useWebView'], isFalse);
      }
    },
  );

  testWidgets('Opens history and combines month, type and category filters', (
    tester,
  ) async {
    final ledger = _HistoryLedger()..savedBalance = 0;
    await tester.pumpWidget(
      MaterialApp(home: HomePage(openLedger: () async => ledger)),
    );
    await tester.pumpAndSettle();
    final cashFlow = find.text('Net cash flow');
    await tester.ensureVisible(cashFlow);
    await tester.tap(cashFlow);
    await tester.pumpAndSettle();

    final deleted = find.text('Former category note');
    final salary = find.text('Monthly pay');
    expect(find.text('Uncategorized'), findsOneWidget);
    expect(find.text('−₹5.25'), findsOneWidget);
    expect(
      tester.getTopLeft(deleted).dy,
      lessThan(tester.getTopLeft(salary).dy),
    );

    Future<void> select(String current, String next) async {
      await tester.tap(find.text(current).first);
      await tester.pumpAndSettle();
      final option = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(next),
      );
      await tester.tap(option);
      await tester.pumpAndSettle();
    }

    await select('Month', 'February 2025');
    expect(salary, findsNothing);
    await select('Type', 'Income');
    expect(find.text('No transactions match these filters.'), findsOneWidget);
    await select('Income', 'All types');
    await select('Category', 'Uncategorized');
    expect(deleted, findsOneWidget);
    expect(find.text('Lunch'), findsNothing);
  });

  testWidgets('Edits an uncategorized entry and confirms deletion', (
    tester,
  ) async {
    final ledger = _HistoryLedger();
    var changes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: TransactionHistoryPage(
          openLedger: () async => ledger,
          onChanged: () => changes++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);
    await tester.longPress(find.text('Former category note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(BottomSheet, 'Edit transaction'),
      findsOneWidget,
    );
    final amount = find.widgetWithText(TextFormField, 'Amount (INR)');
    expect(tester.widget<TextFormField>(amount).controller!.text, '5.25');
    await tester.enterText(amount, '10.75');
    final save = find.text('Save changes');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('−₹10.75'), findsOneWidget);
    expect(find.text('Uncategorized'), findsOneWidget);
    expect(changes, 1);

    await tester.longPress(find.text('Former category note'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('permanently removed'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(changes, 1);
    expect(find.text('Former category note'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Former category note'), findsNothing);
    expect(changes, 2);
  });

  testWidgets(
    'Adds from a bottom sheet and reveals row actions on long press',
    (tester) async {
      final ledger = _CategoryManagementLedger();
      await tester.pumpWidget(
        MaterialApp(
          home: CategoryManagementPage(openLedger: () async => ledger),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ListTile, 'Income'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Expense'), findsOneWidget);
      expect(find.textContaining('Needs review'), findsNothing);
      expect(find.text('Add category'), findsNothing);
      expect(find.byTooltip('Edit Food'), findsNothing);
      expect(find.byTooltip('Delete Food'), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Add category'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<TransactionType>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Income').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Bonus',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(ledger.added?.type, TransactionType.income);
      expect(find.widgetWithText(ListTile, 'Bonus'), findsOneWidget);

      await tester.longPress(find.text('Food'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Edit Food'), findsOneWidget);
      expect(find.byTooltip('Delete Salary'), findsNothing);
      await tester.tap(find.byTooltip('Edit Food'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(BottomSheet, 'Edit category'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete Food'));
      await tester.pumpAndSettle();
      expect(find.textContaining('will become uncategorized'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(ledger.deleted, isFalse);

      await tester.longPress(find.text('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(ledger.deleted, isTrue);

      expect(find.text('Food'), findsNothing);
    },
  );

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
    final ledger = _TestLedger()
      ..savedBalance = 100000
      .._income = 4200025
      .._expenses = 1615015
      ..entries.add((
        type: TransactionType.expense,
        amount: 1615015,
        category: 'Uncategorized',
        note: null,
      ));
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
    expect(find.text('₹16,150.15'), findsNWidgets(2));
    expect(find.text('Category breakdown'), findsOneWidget);
    expect(find.text('Uncategorized'), findsOneWidget);
    expect(find.text('Recent transactions'), findsNothing);
    final currentMonth = ledger.requestedMonth!;

    for (final view in ['Day', 'Week', 'Month', 'Category']) {
      final chip = find.widgetWithText(ChoiceChip, view);
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
      expect(find.text('₹16,150.15'), findsNWidgets(2));
      if (view == 'Day') {
        final days = DateTime(currentMonth.year, currentMonth.month + 1, 0).day;
        expect(find.text('₹0.00'), findsNWidgets(days - 1));
      }
    }

    await tester.ensureVisible(find.byTooltip('Previous month'));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();

    expect(
      ledger.requestedMonth,
      DateTime(currentMonth.year, currentMonth.month - 1),
    );
    expect(find.text('₹0.00'), findsNWidgets(3));
    expect(find.text('No expenses this month.'), findsOneWidget);
    expect(find.text('No income this month.'), findsOneWidget);
    expect(find.text('Uncategorized'), findsNothing);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();

    expect(ledger.requestedMonth, currentMonth);
    expect(find.text('₹25,850.10'), findsOneWidget);
    expect(find.text('Uncategorized'), findsOneWidget);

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

  testWidgets('Day view shows all 29 dates in an empty leap February', (
    tester,
  ) async {
    final ledger = _TestLedger()..savedBalance = 100;
    await tester.pumpWidget(
      MaterialApp(home: HomePage(openLedger: () async => ledger)),
    );
    await tester.pumpAndSettle();

    final previous = find.byTooltip('Previous month');
    do {
      await tester.tap(previous);
      await tester.pumpAndSettle();
    } while (ledger.requestedMonth!.month != DateTime.february ||
        DateTime(ledger.requestedMonth!.year, DateTime.march, 0).day != 29);

    final chip = find.widgetWithText(ChoiceChip, 'Day');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    final dates = MaterialLocalizations.of(tester.element(chip));
    final year = ledger.requestedMonth!.year;
    for (var day = 1; day <= 29; day++) {
      final label = dates.formatShortMonthDay(DateTime(year, 2, day));
      expect(find.widgetWithText(Row, label), findsOneWidget);
    }
    expect(find.text('₹0.00'), findsNWidgets(32));
    expect(find.text('No expenses this month.'), findsNothing);
  });

  testWidgets('Adds income and expense and refreshes Home totals', (
    tester,
  ) async {
    final ledger = _TestLedger()..savedBalance = 100000;
    await tester.pumpWidget(
      MaterialApp(home: HomePage(openLedger: () async => ledger)),
    );
    await tester.pumpAndSettle();

    Future<void> addEntry(
      String type,
      String amount,
      String category,
      String note,
    ) async {
      await tester.tap(find.text('Add transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(type));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (INR)'),
        amount,
      );
      final picker = find.byType(DropdownButtonFormField<int>);
      await tester.ensureVisible(picker);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(category).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Note (optional)'),
        note,
      );
      final save = find.text('Save transaction');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
    }

    await addEntry('Income', '25.50', 'Salary', ' Pay ');
    expect(find.text('₹1,025.50'), findsOneWidget);
    await addEntry('Expense', '5.25', 'Food', ' ');
    expect(find.text('₹1,020.25'), findsOneWidget);
    expect(find.text('₹25.50'), findsNWidgets(2));
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('₹5.25'), findsNWidgets(2));
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('₹20.25'), findsOneWidget);
    expect(ledger.entries, [
      (
        type: TransactionType.income,
        amount: 2550,
        category: 'Salary',
        note: 'Pay',
      ),
      (
        type: TransactionType.expense,
        amount: 525,
        category: 'Food',
        note: null,
      ),
    ]);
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
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Gallery'), findsNothing);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Gallery'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Camera'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Unsaved name');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Sam'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Alex');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}

class _TestLedger implements LedgerDatabase {
  int? savedBalance;
  DateTime? requestedMonth;
  final entries =
      <({TransactionType type, int amount, String category, String? note})>[];
  int _income = 0;
  int _expenses = 0;

  @override
  Future<List<LedgerCategory>> categories() async => const [
    (id: 1, type: TransactionType.income, name: 'Salary', icon: 'work'),
    (id: 2, type: TransactionType.expense, name: 'Food', icon: 'food'),
  ];

  @override
  Future<({int income, int expenses})> monthlyTotals(DateTime month) async {
    requestedMonth = month;
    final now = DateTime.now();
    return month.year == now.year && month.month == now.month
        ? (income: _income, expenses: _expenses)
        : (income: 0, expenses: 0);
  }

  @override
  Future<List<({DateTime day, int amount})>> monthlyExpensesByDay(
    DateTime month,
  ) async {
    final totals = await monthlyTotals(month);
    return [if (totals.expenses > 0) (day: month, amount: totals.expenses)];
  }

  @override
  Future<List<({TransactionType type, String category, int amount})>>
  monthlyTotalsByCategory(DateTime month) async {
    final now = DateTime.now();
    if (month.year != now.year || month.month != now.month) return [];
    final totals = <(TransactionType, String), int>{};
    for (final entry in entries) {
      totals.update(
        (entry.type, entry.category),
        (amount) => amount + entry.amount,
        ifAbsent: () => entry.amount,
      );
    }
    return [
      for (final entry in totals.entries)
        (type: entry.key.$1, category: entry.key.$2, amount: entry.value),
    ];
  }

  @override
  Future<int?> openingBalance() async => savedBalance;

  @override
  Future<int> currentBalance() async =>
      (savedBalance ?? 0) + _income - _expenses;

  @override
  Future<int> addTransaction({
    required TransactionType type,
    required int amountMinor,
    required DateTime date,
    required int categoryId,
    String? note,
  }) async {
    expect(date, DateUtils.dateOnly(DateTime.now()));
    final category = (await categories()).singleWhere(
      (c) => c.id == categoryId,
    );
    expect(category.type, type);
    entries.add((
      type: type,
      amount: amountMinor,
      category: category.name,
      note: note,
    ));
    if (type == TransactionType.income) {
      _income += amountMinor;
    } else {
      _expenses += amountMinor;
    }
    return entries.length;
  }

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

class _HistoryLedger extends _TestLedger {
  final _rows = <Map<String, Object?>>[
    {
      'id': 3,
      'type': 'expense',
      'date': '2025-02-10',
      'amount_minor': 525,
      'category_id': null,
      'category': 'Uncategorized',
      'note': 'Former category note',
    },
    {
      'id': 2,
      'type': 'expense',
      'date': '2025-02-10',
      'amount_minor': 1500,
      'category_id': 2,
      'category': 'Food',
      'note': 'Lunch',
    },
    {
      'id': 1,
      'type': 'income',
      'date': '2025-01-31',
      'amount_minor': 2500,
      'category_id': 1,
      'category': 'Salary',
      'note': 'Monthly pay',
    },
  ];

  @override
  Future<List<Map<String, Object?>>> transactions() async => _rows;

  @override
  Future<int> editTransaction(
    int id, {
    required TransactionType type,
    required int amountMinor,
    required DateTime date,
    required int? categoryId,
    String? note,
  }) async {
    expect(id, 3);
    expect(categoryId, isNull);
    final row = _rows.singleWhere((row) => row['id'] == id);
    row['amount_minor'] = amountMinor;
    row['note'] = note;
    return 1;
  }

  @override
  Future<int> deleteTransaction(int id) async {
    expect(id, 3);
    _rows.removeWhere((row) => row['id'] == id);
    return 1;
  }
}

class _CategoryManagementLedger extends _TestLedger {
  bool deleted = false;
  LedgerCategory? added;

  @override
  Future<List<LedgerCategory>> categories() async => [
    if (!deleted)
      (id: 2, type: TransactionType.expense, name: 'Food', icon: 'food'),
    (id: 3, type: TransactionType.income, name: 'Salary', icon: 'work'),
    ?added,
  ];

  @override
  Future<int> categoryUsage(int id) async => 1;

  @override
  Future<void> deleteCategory(int id) async {
    expect(id, 2);
    deleted = true;
  }

  @override
  Future<void> saveCategory({
    int? id,
    required TransactionType type,
    required String name,
    required String icon,
  }) async {
    expect(id, isNull);
    added = (id: 4, type: type, name: name, icon: icon);
  }
}
