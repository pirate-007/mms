import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../database/ledger_database.dart';
import '../format_inr.dart';
import '../widgets/home_setup_card.dart';
import '../widgets/opening_balance_card.dart';

const _ink = Color(0xFF142F28);
const _green = Color(0xFF176653);
const _muted = Color(0xFF53655E);

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    this.profilePhoto,
    this.showProfileReminder = false,
    this.onSnoozeProfileReminder,
    this.onAccountSettings,
    this.openLedger = LedgerDatabase.open,
  });

  final Uint8List? profilePhoto;
  final bool showProfileReminder;
  final Future<void> Function()? onSnoozeProfileReminder;
  final VoidCallback? onAccountSettings;
  final Future<LedgerDatabase> Function() openLedger;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final DateTime _currentMonth;
  late DateTime _month;
  late Future<({int income, int expenses})> _totals;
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
    _totals = _loadTotals(_month);
  }

  Future<({int income, int expenses})> _loadTotals(DateTime month) async =>
      (await widget.openLedger()).monthlyTotals(month);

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
                  OpeningBalanceCard(openLedger: widget.openLedger),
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
                  FutureBuilder<({int income, int expenses})>(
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
                      return _CashFlowCard(
                        income: totals.income,
                        expenses: totals.expenses,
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
