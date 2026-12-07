import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../database/ledger_database.dart';
import '../format_inr.dart';
import '../widgets/home_setup_card.dart';
import '../widgets/opening_balance_card.dart';
import 'add_transaction_page.dart';
import 'transaction_history_page.dart';

const _ink = Color(0xFF142F28);
const _green = Color(0xFF176653);
const _muted = Color(0xFF53655E);
const _cardText = Color(0xFFC6E2D7);
const _overviewDecoration = BoxDecoration(
  gradient: LinearGradient(colors: [Color(0xFF143B30), Color(0xFF205A48)]),
  borderRadius: BorderRadius.all(Radius.circular(24)),
);

enum _ExpenseView { day, week, month, category }

typedef _MonthlyOverview = ({
  int income,
  int expenses,
  List<({TransactionType type, String category, int amount})> breakdown,
  List<({DateTime day, int amount})> dailyExpenses,
});

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.profilePhoto,
    this.showProfileReminder = false,
    this.onSnoozeProfileReminder,
    this.onAccountSettings,
    this.onCompleteProfile,
    this.openLedger = LedgerDatabase.open,
  });

  final Uint8List? profilePhoto;
  final bool showProfileReminder;
  final Future<void> Function()? onSnoozeProfileReminder;
  final Future<void> Function()? onAccountSettings;
  final Future<void> Function()? onCompleteProfile;
  final Future<LedgerDatabase> Function() openLedger;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final DateTime _currentMonth;
  late DateTime _month;
  late Future<_MonthlyOverview> _totals;
  _ExpenseView _expenseView = _ExpenseView.category;
  bool _snoozingReminder = false;
  int _balanceRevision = 0;

  Future<void> _addTransaction() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddTransactionPage(openLedger: widget.openLedger),
      ),
    );
    if (!mounted || saved != true) return;
    _refreshLedger();
  }

  void _refreshLedger() {
    if (!mounted) return;
    setState(() {
      _balanceRevision++;
      _totals = _loadTotals(_month);
    });
  }

  Future<void> _openAccount(Future<void> Function() open) async {
    await open();
    _refreshLedger();
  }

  Future<void> _snoozeReminder() async {
    setState(() => _snoozingReminder = true);
    try {
      await widget.onSnoozeProfileReminder?.call();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not postpone the reminder. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _snoozingReminder = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _currentMonth = DateTime(now.year, now.month);
    _month = _currentMonth;
    _totals = _loadTotals(_month);
  }

  Future<_MonthlyOverview> _loadTotals(DateTime month) async {
    final ledger = await widget.openLedger();
    final totals = await ledger.monthlyTotals(month);
    final breakdown = await ledger.monthlyTotalsByCategory(month);
    final dailyExpenses = await ledger.monthlyExpensesByDay(month);
    return (
      income: totals.income,
      expenses: totals.expenses,
      breakdown: breakdown,
      dailyExpenses: dailyExpenses,
    );
  }

  void _changeMonth(int offset) {
    final month = DateTime(_month.year, _month.month + offset);
    final totals = _loadTotals(month);
    setState(() {
      _month = month;
      _totals = totals;
    });
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final profilePhoto = widget.profilePhoto;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: _green,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'MMS',
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      if (widget.onAccountSettings != null)
                        IconButton(
                          tooltip: 'Open profile',
                          onPressed: () =>
                              _openAccount(widget.onAccountSettings!),
                          icon: CircleAvatar(
                            radius: 18,
                            child: profilePhoto == null
                                ? const Icon(Icons.person_outline, size: 20)
                                : ClipOval(
                                    child: Image.memory(
                                      profilePhoto,
                                      width: 36,
                                      height: 36,
                                      fit: BoxFit.cover,
                                      excludeFromSemantics: true,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              const Icon(
                                                Icons.person_outline,
                                                size: 20,
                                              ),
                                    ),
                                  ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (widget.showProfileReminder &&
                      widget.onAccountSettings != null) ...[
                    _ProfileReminder(
                      onOpen: () => _openAccount(
                        widget.onCompleteProfile ?? widget.onAccountSettings!,
                      ),
                      onLater: _snoozingReminder ? null : _snoozeReminder,
                    ),
                    const SizedBox(height: 20),
                  ],
                  OpeningBalanceCard(
                    openLedger: widget.openLedger,
                    balanceRevision: _balanceRevision,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _addTransaction,
                    icon: const Icon(Icons.add),
                    label: const Text('Add transaction'),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Monthly overview',
                    style: text.headlineMedium?.copyWith(
                      color: _ink,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          localizations.formatMonthYear(_month),
                          style: text.titleMedium?.copyWith(color: _muted),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Previous month',
                        onPressed: () => _changeMonth(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Next month',
                        onPressed: _month == _currentMonth
                            ? null
                            : () => _changeMonth(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FutureBuilder<_MonthlyOverview>(
                    future: _totals,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const LinearProgressIndicator();
                      }
                      if (snapshot.hasError) {
                        return ListTile(
                          title: const Text('Could not load monthly totals'),
                          trailing: TextButton(
                            onPressed: () => _changeMonth(0),
                            child: const Text('Retry'),
                          ),
                        );
                      }
                      final totals = snapshot.requireData;
                      final cashFlow = _CashFlowCard(
                        income: totals.income,
                        expenses: totals.expenses,
                        onOpenHistory: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => TransactionHistoryPage(
                              openLedger: widget.openLedger,
                              onChanged: _refreshLedger,
                            ),
                          ),
                        ),
                      );
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          cashFlow,
                          const SizedBox(height: 16),
                          _ExpenseBreakdown(
                            month: _month,
                            totals: totals,
                            view: _expenseView,
                            onChanged: (view) =>
                                setState(() => _expenseView = view),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpenseBreakdown extends StatelessWidget {
  const _ExpenseBreakdown({
    required this.month,
    required this.totals,
    required this.view,
    required this.onChanged,
  });

  final DateTime month;
  final _MonthlyOverview totals;
  final _ExpenseView view;
  final ValueChanged<_ExpenseView> onChanged;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final entries = switch (view) {
      _ExpenseView.day => _days(dates, lastDay),
      _ExpenseView.week => _weeks(dates),
      _ExpenseView.month => [
        if (totals.expenses > 0)
          (label: dates.formatMonthYear(month), amount: totals.expenses),
      ],
      _ExpenseView.category => const <({String label, int amount})>[],
    };
    return Container(
      decoration: _overviewDecoration,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            view == _ExpenseView.category ? 'Category breakdown' : 'Expenses',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (option, label) in const [
                (_ExpenseView.day, 'Day'),
                (_ExpenseView.week, 'Week'),
                (_ExpenseView.month, 'Month'),
                (_ExpenseView.category, 'Category'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: view == option,
                  onSelected: (_) => onChanged(option),
                  showCheckmark: false,
                  selectedColor: _cardText,
                  backgroundColor: const Color(0xFF205A48),
                  side: const BorderSide(color: Color(0xFF64897D)),
                  labelStyle: TextStyle(
                    color: view == option ? _ink : Colors.white,
                  ),
                ),
            ],
          ),
          const Divider(color: Color(0xFF64897D)),
          if (view == _ExpenseView.category) ...[
            _categoryGroup(
              TransactionType.income,
              'Income',
              'No income this month.',
            ),
            const Divider(color: Color(0xFF64897D), height: 24),
            _categoryGroup(
              TransactionType.expense,
              'Expenses',
              'No expenses this month.',
            ),
          ] else if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'No expenses this month.',
                style: TextStyle(color: _cardText),
              ),
            ),
          for (final entry in entries) _amountRow(entry.label, entry.amount),
        ],
      ),
    );
  }

  Widget _categoryGroup(TransactionType type, String label, String empty) {
    final entries = totals.breakdown.where((entry) => entry.type == type);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(empty, style: const TextStyle(color: _cardText)),
          ),
        for (final entry in entries) _amountRow(entry.category, entry.amount),
      ],
    );
  }

  Widget _amountRow(String label, int amount) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: _cardText)),
        ),
        const SizedBox(width: 12),
        Text(
          formatInr(amount),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );

  List<({String label, int amount})> _days(
    MaterialLocalizations dates,
    int lastDay,
  ) {
    final amounts = {
      for (final entry in totals.dailyExpenses) entry.day.day: entry.amount,
    };
    return [
      for (var day = 1; day <= lastDay; day++)
        (
          label: dates.formatShortMonthDay(
            DateTime(month.year, month.month, day),
          ),
          amount: amounts[day] ?? 0,
        ),
    ];
  }

  List<({String label, int amount})> _weeks(MaterialLocalizations dates) {
    final amounts = <int, int>{};
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    for (final entry in totals.dailyExpenses) {
      final monday = entry.day.day - entry.day.weekday + DateTime.monday;
      amounts.update(
        monday,
        (sum) => sum + entry.amount,
        ifAbsent: () => entry.amount,
      );
    }
    return [
      for (final entry in amounts.entries)
        (
          label:
              '${dates.formatShortMonthDay(DateTime(month.year, month.month, entry.key.clamp(1, lastDay)))} – '
              '${dates.formatShortMonthDay(DateTime(month.year, month.month, (entry.key + 6).clamp(1, lastDay)))}',
          amount: entry.value,
        ),
    ];
  }
}

class _ProfileReminder extends StatelessWidget {
  const _ProfileReminder({required this.onOpen, required this.onLater});

  final VoidCallback onOpen;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    return HomeSetupCard(
      icon: Icons.person_outline,
      title: 'Your profile is incomplete',
      subtitle: 'You can finish setting it up any time.',
      child: OverflowBar(
        alignment: MainAxisAlignment.end,
        spacing: 8,
        children: [
          TextButton(onPressed: onLater, child: const Text('Remind me later')),
          FilledButton(
            onPressed: onOpen,
            child: const Text('Complete profile'),
          ),
        ],
      ),
    );
  }
}

class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({
    required this.income,
    required this.expenses,
    required this.onOpenHistory,
  });

  final int income;
  final int expenses;
  final VoidCallback onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(24),
      child: Ink(
        decoration: _overviewDecoration,
        child: InkWell(
          onTap: onOpenHistory,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Net cash flow',
                  style: TextStyle(color: Color(0xFFC6E2D7)),
                ),
                Text(
                  formatInr(income - expenses),
                  style: text.displaySmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(color: Color(0xFF64897D)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 40,
                  runSpacing: 12,
                  children: [
                    _CashFlowMetric(
                      label: 'Income',
                      amount: income,
                      icon: Icons.south_west,
                    ),
                    _CashFlowMetric(
                      label: 'Expenses',
                      amount: expenses,
                      icon: Icons.north_east,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Transaction history',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    Icon(Icons.chevron_right, color: Colors.white),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CashFlowMetric extends StatelessWidget {
  const _CashFlowMetric({
    required this.label,
    required this.amount,
    required this.icon,
  });

  final String label;
  final int amount;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: const Color(0xFFC6E2D7), size: 18),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Color(0xFFC6E2D7))),
            Text(
              formatInr(amount),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
