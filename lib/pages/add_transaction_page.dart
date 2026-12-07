import 'package:flutter/material.dart';

import '../database/ledger_database.dart';
import '../format_inr.dart';
import '../widgets/selection_sheet.dart';
import 'category_management_page.dart';

typedef TransactionEdit = ({
  int id,
  TransactionType type,
  int amountMinor,
  DateTime date,
  int? categoryId,
  String? note,
});

Future<bool?> showTransactionEditor(
  BuildContext context, {
  required Future<LedgerDatabase> Function() openLedger,
  required TransactionEdit entry,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: false,
  enableDrag: false,
  builder: (_) => _TransactionEditor(openLedger: openLedger, entry: entry),
);

class AddTransactionPage extends StatelessWidget {
  const AddTransactionPage({super.key, required this.openLedger});

  final Future<LedgerDatabase> Function() openLedger;

  @override
  Widget build(BuildContext context) =>
      _TransactionEditor(openLedger: openLedger);
}

class _TransactionEditor extends StatefulWidget {
  const _TransactionEditor({required this.openLedger, this.entry});

  final Future<LedgerDatabase> Function() openLedger;
  final TransactionEdit? entry;

  @override
  State<_TransactionEditor> createState() => _AddTransactionPageState();
}

class _AddTransactionPageState extends State<_TransactionEditor> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: _initialAmount());
  late final _note = TextEditingController(text: widget.entry?.note);
  late Future<List<LedgerCategory>> _categories = _loadCategories();
  late int? _categoryId = widget.entry?.categoryId;
  late TransactionType _type = widget.entry?.type ?? TransactionType.expense;
  late DateTime _date =
      widget.entry?.date ?? DateUtils.dateOnly(DateTime.now());
  bool _saving = false;
  String? _saveError;

  String? _initialAmount() {
    final amount = widget.entry?.amountMinor;
    if (amount == null) return null;
    return '${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}';
  }

  bool get _canKeepUncategorized {
    final entry = widget.entry;
    return entry != null && entry.categoryId == null && _type == entry.type;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<List<LedgerCategory>> _loadCategories() async =>
      (await widget.openLedger()).categories();

  Future<void> _manageCategories() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CategoryManagementPage(openLedger: widget.openLedger),
      ),
    );
    if (mounted) {
      setState(() {
        _categoryId = null;
        _categories = _loadCategories();
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1),
      lastDate: DateTime.now(),
    );
    if (mounted && picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (_saving ||
        !_form.currentState!.validate() ||
        (_categoryId == null && !_canKeepUncategorized)) {
      return;
    }
    FocusScope.of(context).unfocus();
    final amountMinor = parseInr(_amount.text)!;
    final note = _note.text.trim();
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final ledger = await widget.openLedger();
      final entry = widget.entry;
      if (entry == null) {
        await ledger.addTransaction(
          type: _type,
          amountMinor: amountMinor,
          date: _date,
          categoryId: _categoryId!,
          note: note.isEmpty ? null : note,
        );
      } else {
        final updated = await ledger.editTransaction(
          entry.id,
          type: _type,
          amountMinor: amountMinor,
          date: _date,
          categoryId: _categoryId,
          note: note.isEmpty ? null : note,
        );
        if (updated != 1) throw StateError('Transaction is unavailable');
      }
    } catch (_) {
      if (!mounted) return;
      const message = 'Could not save the transaction. Try again.';
      setState(() {
        _saving = false;
        if (widget.entry != null) _saveError = message;
      });
      if (widget.entry == null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text(message)));
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel = MaterialLocalizations.of(context).formatMediumDate(_date);
    final editing = widget.entry != null;
    final form = SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (editing) ...[
                Text(
                  'Edit transaction',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
              ],
              SegmentedButton<TransactionType>(
                segments: const [
                  ButtonSegment(
                    value: TransactionType.expense,
                    label: Text('Expense'),
                  ),
                  ButtonSegment(
                    value: TransactionType.income,
                    label: Text('Income'),
                  ),
                ],
                selected: {_type},
                onSelectionChanged: _saving
                    ? null
                    : (selection) => setState(() {
                        _type = selection.single;
                        _categoryId = null;
                      }),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _amount,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Amount (INR)',
                  prefixText: '₹ ',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => (parseInr(value ?? '') ?? 0) <= 0
                    ? 'Enter a positive amount with up to 2 decimal places.'
                    : null,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _saving ? null : _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text('Date · $dateLabel'),
              ),
              const SizedBox(height: 16),
              FutureBuilder(
                future: _categories,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return OutlinedButton(
                      onPressed: () =>
                          setState(() => _categories = _loadCategories()),
                      child: const Text('Could not load categories. Retry'),
                    );
                  }
                  final categories = snapshot.requireData.where(
                    (category) => category.type == _type,
                  );
                  final selected = categories.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null;
                  if (editing) {
                    return FormField<int>(
                      validator: (_) =>
                          selected != null || _canKeepUncategorized
                          ? null
                          : 'Select a category.',
                      builder: (field) => InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Category',
                          border: const OutlineInputBorder(),
                          errorText: field.errorText,
                        ),
                        child: TextButton.icon(
                          onPressed: _saving
                              ? null
                              : () async {
                                  final choice = await showSelectionSheet(
                                    context,
                                    title: 'Category',
                                    selected: selected,
                                    options: {
                                      for (final category in categories)
                                        category.id: category.name,
                                    },
                                    allLabel: _canKeepUncategorized
                                        ? 'Uncategorized'
                                        : null,
                                  );
                                  if (mounted && choice != null) {
                                    setState(() => _categoryId = choice.$1);
                                    field.didChange(choice.$1);
                                  }
                                },
                          icon: const Icon(Icons.category_outlined),
                          label: Text(
                            selected == null
                                ? (_canKeepUncategorized
                                      ? 'Uncategorized'
                                      : 'Select category')
                                : categories
                                      .firstWhere(
                                        (category) => category.id == selected,
                                      )
                                      .name,
                          ),
                        ),
                      ),
                    );
                  }
                  return DropdownButtonFormField<int>(
                    key: ValueKey((_type, _categories)),
                    initialValue: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final category in categories)
                        DropdownMenuItem(
                          value: category.id,
                          child: Row(
                            children: [
                              Icon(categoryIcon(category.icon)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  category.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (id) => setState(() => _categoryId = id),
                    validator: (id) => id != null
                        ? null
                        : categories.isEmpty
                        ? 'Create a category to continue.'
                        : 'Select a category.',
                  );
                },
              ),
              if (!editing)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _saving ? null : _manageCategories,
                    child: const Text('Manage categories'),
                  ),
                ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _note,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 24),
              if (_saveError case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              FilledButton(
                onPressed: _saving
                    ? null
                    : () async {
                        try {
                          await _categories;
                        } catch (_) {
                          return;
                        }
                        if (mounted) await _save();
                      },
                child: Text(
                  _saving
                      ? 'Saving…'
                      : editing
                      ? 'Save changes'
                      : 'Save transaction',
                ),
              ),
              if (editing)
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_saving,
      child: editing
          ? Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: form,
            )
          : Scaffold(
              appBar: AppBar(title: const Text('Add transaction')),
              body: form,
            ),
    );
  }
}
