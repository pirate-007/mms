import 'package:flutter/material.dart';

import '../database/ledger_database.dart';
import '../format_inr.dart';
import '../widgets/selection_sheet.dart';
import 'add_transaction_page.dart';

typedef _Entry = ({
  int id,
  TransactionType type,
  int amountMinor,
  DateTime date,
  int? categoryId,
  String category,
  String? note,
});

class TransactionHistoryPage extends StatefulWidget {
  const TransactionHistoryPage({
    super.key,
    required this.openLedger,
    this.onChanged,
  });

  final Future<LedgerDatabase> Function() openLedger;
  final VoidCallback? onChanged;

  @override
  State<TransactionHistoryPage> createState() => _TransactionHistoryPageState();
}

class _TransactionHistoryPageState extends State<TransactionHistoryPage> {
  late Future<List<_Entry>> _entries = _loadEntries();
  DateTime? _month;
  TransactionType? _type;
  // The record distinguishes an uncategorized selection from all categories.
  (int?,)? _category;
  int? _activeId;
  bool _deleting = false;

  Future<List<_Entry>> _loadEntries() async {
    final ledger = await widget.openLedger();
    final rows = await ledger.transactions();
    final entries = [
      for (final row in rows)
        (
          id: row['id'] as int,
          type: TransactionType.values.byName(row['type'] as String),
          amountMinor: row['amount_minor'] as int,
          date: DateTime.parse(row['date'] as String),
          categoryId: row['category_id'] as int?,
          category: row['category'] as String,
          note: row['note'] as String?,
        ),
    ];
    if (mounted) {
      if (_month != null &&
          !entries.any((entry) => _monthOf(entry.date) == _month)) {
        _month = null;
      }
      if (_category != null &&
          !entries.any((entry) => (entry.categoryId,) == _category)) {
        _category = null;
      }
    }
    return entries;
  }

  void _reloadAfterChange() {
    setState(() {
      _activeId = null;
      _entries = _loadEntries();
    });
  }

  Future<void> _edit(_Entry entry) async {
    final onChanged = widget.onChanged;
    final saved = await showTransactionEditor(
      context,
      openLedger: widget.openLedger,
      entry: (
        id: entry.id,
        type: entry.type,
        amountMinor: entry.amountMinor,
        date: entry.date,
        categoryId: entry.categoryId,
        note: entry.note,
      ),
    );
    if (saved != true) return;
    onChanged?.call();
    if (mounted) _reloadAfterChange();
  }

  Future<void> _delete(_Entry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete transaction?'),
        content: Text(
          'The ${formatInr(entry.amountMinor)} ${_typeLabel(entry.type).toLowerCase()} '
          'will be permanently removed from your ledger. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _deleting) return;
    final onChanged = widget.onChanged;
    setState(() => _deleting = true);
    try {
      final ledger = await widget.openLedger();
      if (await ledger.deleteTransaction(entry.id) != 1) {
        throw StateError('Transaction is unavailable');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete the transaction. Try again.'),
          ),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
    onChanged?.call();
    if (mounted) _reloadAfterChange();
  }

  DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  String _typeLabel(TransactionType type) => switch (type) {
    TransactionType.income => 'Income',
    TransactionType.expense => 'Expense',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction history')),
      body: FutureBuilder(
        future: _entries,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: () => setState(() => _entries = _loadEntries()),
                child: const Text('Could not load transactions. Retry'),
              ),
            );
          }
          return _history(context, snapshot.requireData);
        },
      ),
    );
  }

  Widget _history(BuildContext context, List<_Entry> entries) {
    if (entries.isEmpty) {
      return const Center(child: Text('No transactions yet.'));
    }

    final dates = MaterialLocalizations.of(context);
    final months = {for (final entry in entries) _monthOf(entry.date)};
    final categories = {
      for (final entry in entries)
        (entry.categoryId,): entry.categoryId == null
            ? entry.category
            : '${entry.category} · ${_typeLabel(entry.type)}',
    };
    final categoryOptions = categories.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    final visible = entries.where((entry) {
      return (_month == null || _month == _monthOf(entry.date)) &&
          (_type == null || _type == entry.type) &&
          (_category == null || _category == (entry.categoryId,));
    }).toList();

    return SafeArea(
      top: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                spacing: 8,
                children: [
                  _Filter(
                    label: 'Month',
                    icon: Icons.calendar_today_outlined,
                    allLabel: 'All months',
                    value: _month,
                    options: {
                      for (final month in months)
                        month: dates.formatMonthYear(month),
                    },
                    onChanged: (month) => setState(() => _month = month),
                  ),
                  _Filter(
                    label: 'Type',
                    icon: Icons.swap_vert,
                    allLabel: 'All types',
                    value: _type,
                    options: {
                      for (final type in TransactionType.values)
                        type: _typeLabel(type),
                    },
                    onChanged: (type) => setState(() => _type = type),
                  ),
                  _Filter(
                    label: 'Category',
                    icon: Icons.category_outlined,
                    allLabel: 'All categories',
                    value: _category,
                    options: Map.fromEntries(categoryOptions),
                    onChanged: (category) =>
                        setState(() => _category = category),
                  ),
                ],
              ),
            ),
          ),
          if (visible.isEmpty)
            const SliverToBoxAdapter(
              child: Center(
                child: Text('No transactions match these filters.'),
              ),
            ),
          SliverList.builder(
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final entry = visible[index];
              final income = entry.type == TransactionType.income;
              final amount = income
                  ? '+${formatInr(entry.amountMinor)}'
                  : formatInr(-entry.amountMinor);
              return ListTile(
                key: ValueKey(entry.id),
                onLongPress: _deleting
                    ? null
                    : () => setState(() {
                        _activeId = _activeId == entry.id ? null : entry.id;
                      }),
                onTap: _activeId == null || _deleting
                    ? null
                    : () => setState(() => _activeId = null),
                leading: Icon(
                  income ? Icons.arrow_downward : Icons.arrow_upward,
                ),
                title: Text(entry.category),
                subtitle: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${dates.formatMediumDate(entry.date)} · ${_typeLabel(entry.type)}',
                    ),
                    if (entry.note case final note? when note.trim().isNotEmpty)
                      Text(note),
                    Text(amount, style: Theme.of(context).textTheme.titleSmall),
                    if (_activeId == entry.id)
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: _deleting ? null : () => _edit(entry),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            onPressed: _deleting ? null : () => _delete(entry),
                            style: TextButton.styleFrom(
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .error,
                            ),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Delete'),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Filter<T extends Object> extends StatelessWidget {
  const _Filter({
    required this.label,
    required this.icon,
    required this.allLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final String allLabel;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final selectedLabel = options[value];
    return Tooltip(
      message: selectedLabel == null ? allLabel : '$label · $selectedLabel',
      child: InputChip(
        avatar: Icon(icon, size: 18),
        selected: value != null,
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 120),
          child: Text(selectedLabel ?? label, overflow: TextOverflow.ellipsis),
        ),
        onPressed: () async {
          final result = await showSelectionSheet(
            context,
            title: label,
            selected: value,
            options: options,
            allLabel: allLabel,
          );
          if (context.mounted && result != null) onChanged(result.$1);
        },
      ),
    );
  }
}
