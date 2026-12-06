import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

enum TransactionType { income, expense }

class LedgerDatabase {
  LedgerDatabase._(this._database);

  final Database _database;

  static Future<LedgerDatabase> open({String? databasePath}) async {
    final database = await openDatabase(
      databasePath ?? path.join(await getDatabasesPath(), 'ledger.db'),
      version: 1,
      onCreate: _createSchema,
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

  Future<int> addTransaction({
    required TransactionType type,
    required int amountMinor,
    required DateTime date,
    required String category,
    String? note,
  }) => _database.insert(
    'transactions',
    _entryValues(type, amountMinor, date, category, note),
  );

  Future<int> editTransaction(
    int id, {
    required TransactionType type,
    required int amountMinor,
    required DateTime date,
    required String category,
    String? note,
  }) => _database.update(
    'transactions',
    _entryValues(type, amountMinor, date, category, note),
    where: 'id = ?',
    whereArgs: [id],
  );

  Future<int> deleteTransaction(int id) =>
      _database.delete('transactions', where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, Object?>>> transactions() => _database.query(
    'transactions',
    columns: ['id', 'type', 'amount_minor', 'date', 'category', 'note'],
    orderBy: 'date DESC, id DESC',
  );

  Future<void> close() => _database.close();

  static Map<String, Object?> _entryValues(
    TransactionType type,
    int amountMinor,
    DateTime date,
    String category,
    String? note,
  ) => {
    'type': type.name,
    'amount_minor': amountMinor,
    'date': _postedDate(date),
    'category': category.trim(),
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
