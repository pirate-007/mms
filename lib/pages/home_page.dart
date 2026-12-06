import 'dart:typed_data';

import 'package:flutter/material.dart';

const _ink = Color(0xFF142F28);
const _green = Color(0xFF176653);
const _muted = Color(0xFF53655E);

enum _Category {
  salary('Salary', Icons.payments_outlined, _green),
  housing('Housing', Icons.home_outlined, Color(0xFF466D9F)),
  groceries('Groceries', Icons.shopping_basket_outlined, Color(0xFF806019)),
  transport('Transport', Icons.directions_bus_outlined, Color(0xFF71579A));

  const _Category(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;
}

const _sampleEntries = [
  (name: 'Metro pass', day: 23, amount: -1200, category: _Category.transport),
  (
    name: 'Weekly groceries',
    day: 18,
    amount: -2450,
    category: _Category.groceries,
  ),
  (name: 'Apartment rent', day: 5, amount: -12500, category: _Category.housing),
  (name: 'Monthly salary', day: 1, amount: 42000, category: _Category.salary),
];

String _money(int amount) {
  final digits = amount.abs().toString();
  final formatted = digits.replaceAllMapped(
    RegExp(r'\B(?=(?:\d{2})*\d{3}$)'),
    (_) => ',',
  );
  return '${amount < 0 ? '−' : ''}₹$formatted';
}

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.profilePhoto,
    this.showProfileReminder = false,
    this.onSnoozeProfileReminder,
    this.onAccountSettings,
  });

  final Uint8List? profilePhoto;
  final bool showProfileReminder;
  final Future<void> Function()? onSnoozeProfileReminder;
  final VoidCallback? onAccountSettings;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final DateTime _currentMonth;
  late DateTime _month;
  bool _snoozingReminder = false;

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
  }

  void _changeMonth(int offset) {
    setState(() => _month = DateTime(_month.year, _month.month + offset));
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final entries = _month == _currentMonth
        ? _sampleEntries
        : const <({String name, int day, int amount, _Category category})>[];
    var income = 0;
    var expenses = 0;
    final spending = <_Category, int>{};
    for (final entry in entries) {
      if (entry.amount > 0) {
        income += entry.amount;
      } else {
        expenses -= entry.amount;
        spending.update(
          entry.category,
          (total) => total - entry.amount,
          ifAbsent: () => -entry.amount,
        );
      }
    }
    final categories = spending.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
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
                          onPressed: widget.onAccountSettings,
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
                      onOpen: widget.onAccountSettings!,
                      onLater: _snoozingReminder ? null : _snoozeReminder,
                    ),
                    const SizedBox(height: 20),
                  ],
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
                  _CashFlowCard(income: income, expenses: expenses),
                  const SizedBox(height: 20),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final breakdown = _Panel(
                        title: 'Spending by category',
                        child: categories.isEmpty
                            ? const Text('No expenses this month.')
                            : Column(
                                children: [
                                  for (final category in categories)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 16,
                                      ),
                                      child: Column(
                                        children: [
                                          Row(
                                            children: [
                                              Icon(
                                                category.key.icon,
                                                size: 18,
                                                color: category.key.color,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(category.key.label),
                                              ),
                                              Text(_money(category.value)),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          LinearProgressIndicator(
                                            value: category.value / expenses,
                                            minHeight: 7,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            color: category.key.color,
                                            backgroundColor: const Color(
                                              0xFFEDF0EB,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                      );
                      final transactions = _Panel(
                        title: 'Recent transactions',
                        child: entries.isEmpty
                            ? const Text('No transactions this month.')
                            : Column(
                                children: [
                                  for (final entry in entries)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: CircleAvatar(
                                        backgroundColor: entry.category.color
                                            .withValues(alpha: 0.1),
                                        foregroundColor: entry.category.color,
                                        child: Icon(
                                          entry.category.icon,
                                          size: 19,
                                        ),
                                      ),
                                      title: Text(entry.name),
                                      subtitle: Text(
                                        localizations.formatShortMonthDay(
                                          DateTime(
                                            _month.year,
                                            _month.month,
                                            entry.day,
                                          ),
                                        ),
                                      ),
                                      trailing: Text(
                                        '${entry.amount > 0 ? '+' : ''}${_money(entry.amount)}',
                                        style: text.labelLarge?.copyWith(
                                          color: entry.amount > 0
                                              ? _green
                                              : _ink,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      );
                      if (constraints.maxWidth >= 720) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: breakdown),
                            const SizedBox(width: 20),
                            Expanded(child: transactions),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          breakdown,
                          const SizedBox(height: 16),
                          transactions,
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

class _ProfileReminder extends StatelessWidget {
  const _ProfileReminder({required this.onOpen, required this.onLater});

  final VoidCallback onOpen;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFE9F2E9),
        border: Border.all(color: const Color(0xFFD0E2D4)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CircleAvatar(
                backgroundColor: Color(0xFFD4E7D8),
                foregroundColor: _green,
                child: Icon(Icons.person_outline),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your profile is incomplete',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: _ink,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text('You can finish setting it up any time.'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: onLater,
                child: const Text('Remind me later'),
              ),
              FilledButton(
                onPressed: onOpen,
                child: const Text('Complete profile'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({required this.income, required this.expenses});

  final int income;
  final int expenses;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF143B30), Color(0xFF205A48)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Net cash flow',
            style: TextStyle(color: Color(0xFFC6E2D7)),
          ),
          Text(
            _money(income - expenses),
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
        ],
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
              _money(amount),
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

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFDEE5DC)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: _ink, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
