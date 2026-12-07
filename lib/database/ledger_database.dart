import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

enum TransactionType { income, expense }

typedef LedgerCategory = ({
  int id,
  TransactionType type,
  String name,
  String icon,
});

typedef CategoryReview = ({
  int id,
  TransactionType type,
  int amountMinor,
  DateTime date,
  String? note,
  String previousName,
  int? categoryId,
  String? currentName,
});

class DuplicateCategoryName implements Exception {
  const DuplicateCategoryName();
}

class LedgerDatabase {
  LedgerDatabase._(this._database);

  final Database _database;

  static Future<LedgerDatabase> open({String? databasePath}) async {
    final database = await openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'ledger.db'),
      version: 2,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await _createSchema(db, version);
        await _addCategories(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _addCategories(db);
      },
    );
    return LedgerDatabase._(database);
  }

  static Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY,
        type TEXT NOT NULL CHECK (type IN ('income', 'expense')),
        amount_minor INTEGER NOT NULL
          CHECK (typeof(amount_minor) = 'integer' AND amount_minor > 0),
        date TEXT NOT NULL,
        category TEXT NOT NULL CHECK (length(trim(category)) > 0),
        note TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX transactions_by_date ON transactions(date, id)',
    );
    await db.execute('''
      CREATE TABLE opening_balance (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        amount_minor INTEGER NOT NULL CHECK (typeof(amount_minor) = 'integer'),
        effective_date TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE current_balance (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        amount_minor INTEGER NOT NULL CHECK (typeof(amount_minor) = 'integer')
      )
    ''');
    await db.insert('current_balance', {'id': 1, 'amount_minor': 0});

    // Triggers keep the ledger and the saved total in the same SQLite transaction.
    await db.execute('''
      CREATE TRIGGER transaction_added AFTER INSERT ON transactions
      BEGIN
        UPDATE current_balance
        SET amount_minor = amount_minor
          + CASE NEW.type WHEN 'income' THEN NEW.amount_minor ELSE -NEW.amount_minor END
        WHERE id = 1;
      END
    ''');
    await db.execute('''
      CREATE TRIGGER transaction_edited AFTER UPDATE OF type, amount_minor ON transactions
      BEGIN
        UPDATE current_balance
        SET amount_minor = amount_minor
          - CASE OLD.type WHEN 'income' THEN OLD.amount_minor ELSE -OLD.amount_minor END
          + CASE NEW.type WHEN 'income' THEN NEW.amount_minor ELSE -NEW.amount_minor END
        WHERE id = 1;
      END
    ''');
    await db.execute('''
      CREATE TRIGGER transaction_deleted AFTER DELETE ON transactions
      BEGIN
        UPDATE current_balance
        SET amount_minor = amount_minor
          - CASE OLD.type WHEN 'income' THEN OLD.amount_minor ELSE -OLD.amount_minor END
        WHERE id = 1;
      END
    ''');
    await db.execute('''
      CREATE TRIGGER opening_balance_added AFTER INSERT ON opening_balance
      BEGIN
        UPDATE current_balance
        SET amount_minor = amount_minor + NEW.amount_minor WHERE id = 1;
      END
    ''');
  }

  Future<void> setOpeningBalance(
    int amountMinor,
    DateTime effectiveDate,
  ) async {
    await _database.insert('opening_balance', {
      'id': 1,
      'amount_minor': amountMinor,
      'effective_date': _postedDate(effectiveDate),
    });
  }

  static String _categoryName(String name) =>
      name.trim().replaceAll(RegExp(r'\s+'), ' ');

  static Future<void> _addCategories(Database db) async {
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL CHECK (type IN ('income', 'expense')),
        name TEXT NOT NULL CHECK (length(trim(name)) > 0),
        name_key TEXT NOT NULL,
        icon TEXT NOT NULL,
        UNIQUE(type, name_key)
      )
    ''');
    await db.execute('''
      ALTER TABLE transactions ADD COLUMN category_id INTEGER
        REFERENCES categories(id) ON DELETE SET NULL
    ''');
    await db.execute('''
      ALTER TABLE transactions ADD COLUMN needs_category_review INTEGER
        NOT NULL DEFAULT 0 CHECK (needs_category_review IN (0, 1))
    ''');
    await db.execute(
      'CREATE INDEX transactions_by_category ON transactions(category_id)',
    );
    const starters = [
      (TransactionType.income, 'Salary', 'work'),
      (TransactionType.income, 'Other Income', 'payments'),
      (TransactionType.expense, 'Groceries', 'groceries'),
      (TransactionType.expense, 'Transport', 'transport'),
      (TransactionType.expense, 'Bills', 'bills'),
      (TransactionType.expense, 'Other Expenses', 'category'),
    ];
    final ids = <(TransactionType, String), int>{};
    final batch = db.batch();
    final legacy = await db.rawQuery('''
      SELECT type, category FROM transactions
      GROUP BY type, category ORDER BY MIN(id)
    ''');
    for (final row in legacy) {
      final type = TransactionType.values.byName(row['type'] as String);
      final label = row['category'] as String;
      final name = _categoryName(label);
      final key = (type, name.toLowerCase());
      // Older SQLite constraints allowed some whitespace-only labels.
      if (name.isEmpty) {
        batch.update(
          'transactions',
          {'needs_category_review': 1},
          where: 'type = ? AND category = ?',
          whereArgs: [type.name, label],
        );
        continue;
      }
      final id = ids[key] ??= await db.insert('categories', {
        'type': type.name,
        'name': name,
        'name_key': key.$2,
        'icon':
            starters
                .where(
                  (starter) =>
                      starter.$1 == type && starter.$2.toLowerCase() == key.$2,
                )
                .firstOrNull
                ?.$3 ??
            'category',
      });
      batch.update(
        'transactions',
        {'category_id': id},
        where: 'type = ? AND category = ?',
        whereArgs: [type.name, label],
      );
    }
    for (final (type, name, icon) in starters) {
      if (ids.containsKey((type, name.toLowerCase()))) continue;
      batch.insert('categories', {
        'type': type.name,
        'name': name,
        'name_key': name.toLowerCase(),
        'icon': icon,
      });
    }
    await batch.commit(noResult: true);
  }

  Future<List<LedgerCategory>> categories() async {
    final rows = await _database.query('categories', orderBy: 'name_key');
    return rows
        .map(
          (row) => (
            id: row['id'] as int,
            name: row['name'] as String,
            type: TransactionType.values.byName(row['type'] as String),
            icon: row['icon'] as String,
          ),
        )
        .toList();
  }

  Future<int> categoryUsage(int id) async => Sqflite.firstIntValue(
    await _database.rawQuery(
      'SELECT COUNT(*) FROM transactions WHERE category_id = ?',
      [id],
    ),
  )!;

  Future<void> saveCategory({
    int? id,
    required TransactionType type,
    required String name,
    required String icon,
  }) async {
    final normalizedName = _categoryName(name);
    if (normalizedName.isEmpty) throw ArgumentError.value(name, 'name');
    final key = normalizedName.toLowerCase();
    await _database.transaction((db) async {
      final matches = await db.query(
        'categories',
        where: 'type = ? AND name_key = ?',
        whereArgs: [type.name, key],
      );
      if (matches.any((row) => row['id'] != id)) {
        throw const DuplicateCategoryName();
      }
      final values = {'name': normalizedName, 'name_key': key, 'icon': icon};
      if (id == null) {
        await db.insert('categories', {...values, 'type': type.name});
        return;
      }
      final previous = await _findCategory(db, id, type);
      if (previous['name'] == normalizedName && previous['icon'] == icon) {
        return;
      }
      await db.update(
        'transactions',
        {'category': previous['name'], 'needs_category_review': 1},
        where: 'category_id = ? AND needs_category_review = 0',
        whereArgs: [id],
      );
      await db.update('categories', values, where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> deleteCategory(int id) async {
    await _database.transaction((db) async {
      await db.rawUpdate(
        '''
        UPDATE transactions SET needs_category_review = 1,
          category = (SELECT name FROM categories WHERE id = ?)
        WHERE category_id = ?
      ''',
        [id, id],
      );
      await db.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<CategoryReview>> categoryReviews() async {
    final rows = await _database.rawQuery('''
      SELECT t.*, c.name AS current_name
      FROM transactions t LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.needs_category_review = 1
      ORDER BY t.date DESC, t.id DESC
    ''');
    return rows
        .map(
          (row) => (
            id: row['id'] as int,
            type: TransactionType.values.byName(row['type'] as String),
            amountMinor: row['amount_minor'] as int,
            date: DateTime.parse(row['date'] as String),
            note: row['note'] as String?,
            previousName: row['category'] as String,
            categoryId: row['category_id'] as int?,
            currentName: row['current_name'] as String?,
          ),
        )
        .toList();
  }

  Future<void> resolveCategoryReview(
    CategoryReview review,
    int categoryId,
  ) async {
    await _database.transaction((db) async {
      final category = await _findCategory(db, categoryId, review.type);
      final affected = await db.update(
        'transactions',
        {
          'category_id': categoryId,
          'category': category['name'],
          'needs_category_review': 0,
        },
        where: 'id = ? AND type = ? AND needs_category_review = 1',
        whereArgs: [review.id, review.type.name],
      );
      if (affected != 1) throw StateError('Transaction review is unavailable');
    });
  }

  static Future<Map<String, Object?>> _findCategory(
    DatabaseExecutor db,
    int id,
    TransactionType type,
  ) async {
    final rows = await db.query(
      'categories',
      where: 'id = ? AND type = ?',
      whereArgs: [id, type.name],
    );
    if (rows.isEmpty) throw StateError('Category is unavailable for this type');
    return rows.single;
  }

  Future<int> currentBalance() async {
    final rows = await _database.query(
      'current_balance',
      columns: ['amount_minor'],
    );
    return rows.single['amount_minor'] as int;
  }

  Future<int?> openingBalance() async {
    final rows = await _database.query(
      'opening_balance',
      columns: ['amount_minor'],
      where: 'id = 1',
    );
    return rows.isEmpty ? null : rows.single['amount_minor'] as int;
  }

  Future<({int income, int expenses})> monthlyTotals(DateTime month) async {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final rows = await _database.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount_minor END), 0) AS income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount_minor END), 0) AS expenses
      FROM transactions
      WHERE date >= ? AND date < ?
      ''',
      [_dateKey(start), _dateKey(end)],
    );
    final row = rows.single;
    return (income: row['income'] as int, expenses: row['expenses'] as int);
  }

  Future<List<({TransactionType type, String category, int amount})>>
  monthlyTotalsByCategory(DateTime month) async {
    final rows = await _database.rawQuery(
      '''
      SELECT t.type, COALESCE(c.name, 'Uncategorized') AS category,
        SUM(t.amount_minor) AS amount
      FROM transactions t LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.date >= ? AND t.date < ?
      GROUP BY t.type, c.id, c.name
      ORDER BY amount DESC, category COLLATE NOCASE, c.id
      ''',
      [
        _dateKey(DateTime(month.year, month.month)),
        _dateKey(DateTime(month.year, month.month + 1)),
      ],
    );
    return [
      for (final row in rows)
        (
          type: TransactionType.values.byName(row['type'] as String),
          category: row['category'] as String,
          amount: row['amount'] as int,
        ),
    ];
  }

  Future<List<({DateTime day, int amount})>> monthlyExpensesByDay(
    DateTime month,
  ) async {
    final rows = await _database.rawQuery(
      '''
      SELECT date, SUM(amount_minor) AS amount
      FROM transactions
      WHERE type = 'expense' AND date >= ? AND date < ?
      GROUP BY date ORDER BY date
      ''',
      [
        _dateKey(DateTime(month.year, month.month)),
        _dateKey(DateTime(month.year, month.month + 1)),
      ],
    );
    return [
      for (final row in rows)
        (
          day: DateTime.parse(row['date'] as String),
          amount: row['amount'] as int,
        ),
    ];
  }

  Future<int> addTransaction({
    required TransactionType type,
    required int amountMinor,
    required DateTime date,
    required int categoryId,
    String? note,
  }) => _database.transaction((db) async {
    final category = await _findCategory(db, categoryId, type);
    return db.insert(
      'transactions',
      _entryValues(type, amountMinor, date, category, note),
    );
  });

  Future<int> editTransaction(
    int id, {
    required TransactionType type,
    required int amountMinor,
    required DateTime date,
    required int? categoryId,
    String? note,
  }) => _database.transaction((db) async {
    // Keep category review metadata when the entry stays uncategorized.
    if (categoryId == null) {
      return db.update(
        'transactions',
        {'amount_minor': amountMinor, 'date': _postedDate(date), 'note': note},
        where: 'id = ? AND type = ? AND category_id IS NULL',
        whereArgs: [id, type.name],
      );
    }
    final category = await _findCategory(db, categoryId, type);
    return db.update(
      'transactions',
      _entryValues(type, amountMinor, date, category, note),
      where: 'id = ?',
      whereArgs: [id],
    );
  });

  Future<int> deleteTransaction(int id) =>
      _database.delete('transactions', where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, Object?>>> transactions() => _database.rawQuery('''
    SELECT t.id, t.type, t.amount_minor, t.date, t.note, t.category_id,
      COALESCE(c.name, 'Uncategorized') AS category,
      t.needs_category_review
    FROM transactions t LEFT JOIN categories c ON c.id = t.category_id
    ORDER BY t.date DESC, t.id DESC
  ''');

  Future<void> close() => _database.close();

  static Map<String, Object?> _entryValues(
    TransactionType type,
    int amountMinor,
    DateTime date,
    Map<String, Object?> category,
    String? note,
  ) => {
    'type': type.name,
    'amount_minor': amountMinor,
    'date': _postedDate(date),
    'category': category['name'],
    'category_id': category['id'],
    'needs_category_review': 0,
    'note': note,
  };

  static String _postedDate(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final now = DateTime.now();
    if (day.isAfter(DateTime(now.year, now.month, now.day))) {
      throw ArgumentError.value(date, 'date', 'Use today or an earlier date');
    }
    return _dateKey(day);
  }

  static String _dateKey(DateTime date) =>
      date.toIso8601String().split('T').first;
}
