import 'package:flutter/material.dart';

import '../database/ledger_database.dart';

const categoryIcons = {
  'category': ('General', Icons.category_outlined),
  'work': ('Work', Icons.work_outline),
  'payments': ('Money', Icons.payments_outlined),
  'groceries': ('Groceries', Icons.shopping_basket_outlined),
  'transport': ('Transport', Icons.directions_bus_outlined),
  'bills': ('Bills', Icons.receipt_long_outlined),
  'home': ('Home', Icons.home_outlined),
  'food': ('Dining', Icons.restaurant_outlined),
  'health': ('Health', Icons.favorite_border),
  'gift': ('Gifts', Icons.card_giftcard),
};

IconData categoryIcon(String key) =>
    (categoryIcons[key] ?? categoryIcons['category']!).$2;

class CategoryManagementPage extends StatefulWidget {
  const CategoryManagementPage({super.key, required this.openLedger});

  final Future<LedgerDatabase> Function() openLedger;

  @override
  State<CategoryManagementPage> createState() => _CategoryManagementPageState();
}

class _CategoryManagementPageState extends State<CategoryManagementPage> {
  late Future<List<LedgerCategory>> _data = _load();
  bool _busy = false;
  int? _activeCategoryId;

  Future<List<LedgerCategory>> _load() async =>
      (await widget.openLedger()).categories();

  Future<void> _change(Future<void> Function(LedgerDatabase) action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _activeCategoryId = null;
    });
    try {
      await action(await widget.openLedger());
    } on DuplicateCategoryName {
      _message('A category with that name already exists for this type.');
    } catch (_) {
      _message('Could not change the category. Try again.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _data = _load();
        });
      }
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _edit([LedgerCategory? category]) async {
    final draft = await showModalBottomSheet<(TransactionType, String, String)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _CategoryEditor(category: category),
    );
    if (draft == null || !mounted) return;
    final (type, name, icon) = draft;
    if (name == category?.name && icon == category?.icon) return;
    await _change((ledger) async {
      if (category != null) {
        final count = await ledger.categoryUsage(category.id);
        if (!mounted) return;
        if (count > 0 &&
            !await _confirm(
              'Update ${category.name}?',
              'This updates the category on $count linked transaction(s).',
              'Update',
            )) {
          return;
        }
      }
      await ledger.saveCategory(
        id: category?.id,
        type: type,
        name: name,
        icon: icon,
      );
    });
  }

  Future<void> _delete(LedgerCategory category) => _change((ledger) async {
    final count = await ledger.categoryUsage(category.id);
    if (!mounted) return;
    final confirmed = await _confirm(
      'Delete ${category.name}?',
      count == 0
          ? 'This category will be removed.'
          : '$count transaction(s) will become uncategorized.',
      'Delete',
    );
    if (confirmed) await ledger.deleteCategory(category.id);
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Category Management'),
        actions: [
          IconButton(
            tooltip: 'Add category',
            icon: const Icon(Icons.add),
            onPressed: _busy ? null : () => _edit(),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder(
          future: _data,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: OutlinedButton(
                  onPressed: () => setState(() => _data = _load()),
                  child: const Text('Could not load categories. Retry'),
                ),
              );
            }
            final categories = snapshot.requireData;
            if (categories.isEmpty) {
              return const Center(child: Text('No categories yet.'));
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final category = categories[index];
                final active = _activeCategoryId == category.id;
                return _CategoryTile(
                  category: category,
                  active: active,
                  onLongPress: _busy
                      ? null
                      : () => setState(() {
                          _activeCategoryId = active ? null : category.id;
                        }),
                  onTap: _activeCategoryId == null
                      ? null
                      : () => setState(() => _activeCategoryId = null),
                  onEdit: () => _edit(category),
                  onDelete: () => _delete(category),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.active,
    required this.onLongPress,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final LedgerCategory category;
  final bool active;
  final VoidCallback? onLongPress;
  final VoidCallback? onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final income = category.type == TransactionType.income;
    final tint = income ? const Color(0xFFDFF3E8) : const Color(0xFFFFE9DB);
    final ink = income ? const Color(0xFF176653) : const Color(0xFF934321);
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: active ? ink : colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        minTileHeight: 76,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(categoryIcon(category.icon), color: ink, size: 22),
        ),
        title: Text(
          category.name,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              income ? 'Income' : 'Expense',
              style: theme.textTheme.labelMedium?.copyWith(color: ink),
            ),
          ),
        ),
        onTap: onTap,
        onLongPress: onLongPress,
        trailing: active
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Edit ${category.name}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: onEdit,
                  ),
                  IconButton(
                    tooltip: 'Delete ${category.name}',
                    color: colors.error,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: onDelete,
                  ),
                ],
              )
            : null,
      ),
    );
  }
}

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({required this.category});

  final LedgerCategory? category;

  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  final _form = GlobalKey<FormState>();
  late var _type = widget.category?.type ?? TransactionType.expense;
  late var _name = widget.category?.name ?? '';
  late var _icon = widget.category?.icon ?? 'category';

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.category == null ? 'Add category' : 'Edit category',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 20),
            if (widget.category == null) ...[
              DropdownButtonFormField<TransactionType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const [
                  DropdownMenuItem(
                    value: TransactionType.expense,
                    child: Text('Expense'),
                  ),
                  DropdownMenuItem(
                    value: TransactionType.income,
                    child: Text('Income'),
                  ),
                ],
                onChanged: (type) => _type = type!,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              initialValue: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (name) => _name = name,
              validator: (name) =>
                  name!.trim().isEmpty ? 'Enter a name.' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: categoryIcons.containsKey(_icon)
                  ? _icon
                  : 'category',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Icon'),
              items: [
                for (final entry in categoryIcons.entries)
                  DropdownMenuItem(
                    value: entry.key,
                    child: Row(
                      children: [
                        Icon(entry.value.$2),
                        const SizedBox(width: 8),
                        Text(entry.value.$1),
                      ],
                    ),
                  ),
              ],
              onChanged: (icon) => _icon = icon!,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) {
                  Navigator.pop(context, (
                    _type,
                    _name.trim().replaceAll(RegExp(r'\s+'), ' '),
                    _icon,
                  ));
                }
              },
              child: const Text('Save'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    ),
  );
}
