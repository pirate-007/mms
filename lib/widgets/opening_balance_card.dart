import 'package:flutter/material.dart';

import '../database/ledger_database.dart';
import '../format_inr.dart';
import 'home_setup_card.dart';

class OpeningBalanceCard extends StatefulWidget {
  const OpeningBalanceCard({
    super.key,
    required this.openLedger,
    this.balanceRevision = 0,
  });

  final Future<LedgerDatabase> Function() openLedger;
  final int balanceRevision;

  @override
  State<OpeningBalanceCard> createState() => _OpeningBalanceCardState();
}

class _OpeningBalanceCardState extends State<OpeningBalanceCard> {
  final _form = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  late Future<({int current, bool hasOpening})> _balance = _loadBalance();
  bool _saving = false;

  @override
  void didUpdateWidget(covariant OpeningBalanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.balanceRevision != widget.balanceRevision) {
      _balance = _loadBalance();
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<({int current, bool hasOpening})> _loadBalance() async {
    final ledger = await widget.openLedger();
    final hasOpening = await ledger.openingBalance() != null;
    return (current: await ledger.currentBalance(), hasOpening: hasOpening);
  }

  void _reload() {
    final balance = _loadBalance();
    setState(() {
      _balance = balance;
    });
  }

  void _submit() {
    if (_saving || _form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    _saving = true;
    final balance = _saveBalance(parseInr(_amountController.text)!)
        .whenComplete(() => _saving = false);
    setState(() {
      _balance = balance;
    });
  }

  Future<({int current, bool hasOpening})> _saveBalance(int amount) async {
    final ledger = await widget.openLedger();
    try {
      await ledger.setOpeningBalance(amount, DateTime.now());
    } catch (_) {
      if (await ledger.openingBalance() == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not save the balance. Try again.'),
            ),
          );
        }
        return (current: await ledger.currentBalance(), hasOpening: false);
      }
    }
    return (current: await ledger.currentBalance(), hasOpening: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<({int current, bool hasOpening})>(
      future: _balance,
      builder: (context, snapshot) {
        Widget content;
        if (snapshot.connectionState != ConnectionState.done) {
          content = const LinearProgressIndicator();
        } else if (snapshot.hasError) {
          content = ListTile(
            title: const Text('Could not load your balance'),
            trailing: TextButton(
              onPressed: _reload,
              child: const Text('Retry'),
            ),
          );
        } else {
          final balance = snapshot.requireData;
          final currentBalance = HomeSetupCard(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Current balance',
            child: Text(
              formatInr(balance.current),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          );
          if (balance.hasOpening) return currentBalance;
          final setup = HomeSetupCard(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Set your opening balance',
            subtitle: 'Enter your current balance once to start tracking it.',
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: 'Amount',
                      prefixText: '₹ ',
                      filled: true,
                      fillColor: theme.colorScheme.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) => parseInr(value ?? '') == null
                        ? 'Enter a valid amount with up to 2 decimal places.'
                        : null,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton(
                      onPressed: _submit,
                      child: const Text('Save balance'),
                    ),
                  ),
                ],
              ),
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [currentBalance, const SizedBox(height: 12), setup],
          );
        }

        return Card(
          margin: EdgeInsets.zero,
          color: theme.colorScheme.primaryContainer,
          child: Padding(padding: const EdgeInsets.all(16), child: content),
        );
      },
    );
  }
}
