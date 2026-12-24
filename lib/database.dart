import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'models.dart';

class LedgerDatabase extends GeneratedDatabase {
  LedgerDatabase(QueryExecutor executor) : super(executor);
  static Future<LedgerDatabase> open() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return LedgerDatabase(
      NativeDatabase.createInBackground(File('${dir.path}/ledger.sqlite')),
    );
  }

  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await customStatement(
        'CREATE TABLE books(id TEXT PRIMARY KEY, name TEXT NOT NULL)',
      );
      await customStatement(
        'CREATE TABLE accounts(id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, name TEXT NOT NULL, type TEXT NOT NULL, archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN(0,1)), UNIQUE(book_id,name))',
      );
      await customStatement(
        'CREATE TABLE categories(id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, name TEXT NOT NULL, type TEXT NOT NULL, icon TEXT NOT NULL, sort INTEGER NOT NULL, archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN(0,1)), UNIQUE(book_id,type,name))',
      );
      await customStatement(
        'CREATE TABLE entries(id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, type TEXT NOT NULL, date TEXT NOT NULL, account_id TEXT NOT NULL REFERENCES accounts(id), category_id TEXT REFERENCES categories(id), target_id TEXT REFERENCES accounts(id), refund_of TEXT REFERENCES entries(id), cents INTEGER NOT NULL, note TEXT NOT NULL)',
      );
      await customStatement(
        'CREATE TABLE postings(entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE, seq INTEGER NOT NULL, account_id TEXT REFERENCES accounts(id), category_id TEXT REFERENCES categories(id), kind TEXT NOT NULL, cents INTEGER NOT NULL, PRIMARY KEY(entry_id,seq))',
      );
      await customStatement(
        'CREATE TABLE budgets(book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, month TEXT NOT NULL, cents INTEGER NOT NULL CHECK(cents>=0), PRIMARY KEY(book_id,month))',
      );
      await customStatement(
        'CREATE TABLE prefs(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
      );
      await customStatement(
        'CREATE INDEX entries_book_date ON entries(book_id,date DESC)',
      );
      await customStatement(
        'CREATE INDEX postings_account ON postings(account_id)',
      );
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys=ON');
    },
  );
  Future<List<Map<String, dynamic>>> rows(
    String sql, [
    List<Object?> args = const [],
  ]) async => (await customSelect(
    sql,
    variables: args.map((x) => Variable(x)).toList(),
  ).get()).map((r) => r.data).toList();
  Future<void> exec(String sql, [List<Object?> args = const []]) =>
      customStatement(sql, args);
  Future<void> initialize() async {
    if ((await rows('SELECT id FROM books LIMIT 1')).isEmpty)
      await createBook('我的日常账本', defaults: true);
  }

  Future<String> createBook(String name, {bool defaults = true}) async {
    final id = newId();
    await transaction(() async {
      await exec('INSERT INTO books VALUES(?,?)', [id, validateName(name)]);
      if (defaults) {
        for (final a in [
          ('银行卡', 'bank'),
          ('支付宝', 'wallet'),
          ('微信', 'wallet'),
          ('现金', 'cash'),
        ]) {
          await putAccount(Account(newId(), id, a.$1, a.$2, false));
        }
        for (final c in [
          ('餐饮', 'restaurant'),
          ('交通', 'bus'),
          ('购物', 'shopping'),
          ('学习', 'book'),
          ('娱乐', 'game'),
          ('居住', 'home'),
          ('健康', 'health'),
          ('其他', 'more'),
        ].indexed) {
          await putCategory(
            LedgerCategory(
              newId(),
              id,
              c.$2.$1,
              'expense',
              c.$2.$2,
              c.$1,
              false,
            ),
          );
        }
        for (final c in [
          ('工资', 'income'),
          ('补助', 'gift'),
          ('其他收入', 'more'),
        ].indexed) {
          await putCategory(
            LedgerCategory(
              newId(),
              id,
              c.$2.$1,
              'income',
              c.$2.$2,
              c.$1,
              false,
            ),
          );
        }
      }
    });
    return id;
  }

  String validateName(String v) {
    final t = v.trim();
    if (t.isEmpty || t.length > 40)
      throw const FormatException('名称应为 1 至 40 字');
    return t;
  }

  Future<List<Book>> books() async => (await rows(
    'SELECT * FROM books ORDER BY rowid',
  )).map((r) => Book(r['id'] as String, r['name'] as String)).toList();
  Future<List<Account>> accounts(String book) async =>
      (await rows('SELECT * FROM accounts WHERE book_id=? ORDER BY rowid', [
            book,
          ]))
          .map(
            (r) => Account(
              r['id'] as String,
              r['book_id'] as String,
              r['name'] as String,
              r['type'] as String,
              r['archived'] == 1,
            ),
          )
          .toList();
  Future<List<LedgerCategory>> categories(String book) async =>
      (await rows(
            'SELECT * FROM categories WHERE book_id=? ORDER BY type,sort,rowid',
            [book],
          ))
          .map(
            (r) => LedgerCategory(
              r['id'] as String,
              r['book_id'] as String,
              r['name'] as String,
              r['type'] as String,
              r['icon'] as String,
              r['sort'] as int,
              r['archived'] == 1,
            ),
          )
          .toList();
  Entry fromRow(Map<String, dynamic> r) => Entry(
    id: r['id'] as String,
    bookId: r['book_id'] as String,
    type: r['type'] as String,
    date: r['date'] as String,
    accountId: r['account_id'] as String,
    categoryId: r['category_id'] as String?,
    targetId: r['target_id'] as String?,
    refundOf: r['refund_of'] as String?,
    cents: r['cents'] as int,
    note: r['note'] as String,
  );
  Future<List<Entry>> entries(String book) async => (await rows(
    'SELECT * FROM entries WHERE book_id=? ORDER BY date DESC,rowid DESC',
    [book],
  )).map(fromRow).toList();
  Future<void> putAccount(Account a) async {
    if (!accountTypes.containsKey(a.type))
      throw const FormatException('账户类型无效');
    await exec(
      'INSERT INTO accounts VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,type=excluded.type,archived=excluded.archived WHERE accounts.book_id=excluded.book_id',
      [a.id, a.bookId, validateName(a.name), a.type, a.archived ? 1 : 0],
    );
  }

  Future<void> putCategory(LedgerCategory c) async {
    if (!['expense', 'income'].contains(c.type) || !icons.contains(c.icon))
      throw const FormatException('分类无效');
    await exec(
      'INSERT INTO categories VALUES(?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name,icon=excluded.icon,sort=excluded.sort,archived=excluded.archived WHERE categories.book_id=excluded.book_id AND categories.type=excluded.type',
      [
        c.id,
        c.bookId,
        validateName(c.name),
        c.type,
        c.icon,
        c.sort,
        c.archived ? 1 : 0,
      ],
    );
  }

  Future<void> putEntry(
    Entry e, {
    bool restoring = false,
  }) async => transaction(() async {
    parseDay(e.date);
    if (e.note.length > 500 || e.id.isEmpty || e.cents.abs() > maxCents)
      throw const FormatException('交易数据无效');
    final ac = await rows('SELECT * FROM accounts WHERE id=? AND book_id=?', [
      e.accountId,
      e.bookId,
    ]);
    if (ac.length != 1) throw const FormatException('账户不存在');
    if (!restoring && ac.first['archived'] == 1) {
      final old = await rows('SELECT account_id FROM entries WHERE id=?', [
        e.id,
      ]);
      if (old.isEmpty || old.first['account_id'] != e.accountId)
        throw const FormatException('账户已归档');
    }
    if (e.type == 'expense' || e.type == 'income' || e.type == 'refund') {
      final ct = e.type == 'income' ? 'income' : 'expense';
      final c = await rows(
        'SELECT * FROM categories WHERE id=? AND book_id=? AND type=?',
        [e.categoryId, e.bookId, ct],
      );
      if (c.length != 1) throw const FormatException('分类不匹配');
      if (e.targetId != null) throw const FormatException('普通收支不能包含转入账户');
    } else if (e.categoryId != null)
      throw const FormatException('非收支交易不能有分类');
    if (e.type == 'transfer') {
      final t = await rows(
        'SELECT id,archived FROM accounts WHERE id=? AND book_id=?',
        [e.targetId, e.bookId],
      );
      if (t.length != 1 || e.targetId == e.accountId)
        throw const FormatException('转入账户无效');
      if (!restoring && t.first['archived'] == 1) {
        final old = await rows('SELECT target_id FROM entries WHERE id=?', [
          e.id,
        ]);
        if (old.isEmpty || old.first['target_id'] != e.targetId)
          throw const FormatException('转入账户已归档');
      }
    } else if (e.targetId != null)
      throw const FormatException('目的账户无效');
    if (e.type == 'opening' && e.cents == 0)
      throw const FormatException('初始余额不可为零');
    if (e.type == 'refund') {
      final originals = await rows(
        'SELECT * FROM entries WHERE id=? AND book_id=? AND type=?',
        [e.refundOf, e.bookId, 'expense'],
      );
      if (originals.isEmpty) throw const FormatException('请选择原支出账单');
      final original = fromRow(originals.first);
      if (original.categoryId != e.categoryId ||
          original.accountId != e.accountId ||
          e.date.compareTo(original.date) < 0)
        throw const FormatException('退款分类、账户和日期必须匹配原账单');
      final r = await rows(
        'SELECT COALESCE(SUM(cents),0) AS refunded FROM entries WHERE refund_of=? AND id<>?',
        [original.id, e.id],
      );
      if ((r.first['refunded'] as int) + e.cents > original.cents)
        throw const FormatException('退款金额超过原支出');
    } else if (e.refundOf != null)
      throw const FormatException('退款关联无效');
    final existingRefunds = await rows(
      'SELECT * FROM entries WHERE refund_of=?',
      [e.id],
    );
    if (existingRefunds.isNotEmpty) {
      final rs = existingRefunds.map(fromRow).toList();
      if (e.type != 'expense' ||
          rs.any(
            (r) =>
                r.categoryId != e.categoryId ||
                r.accountId != e.accountId ||
                r.date.compareTo(e.date) < 0,
          ) ||
          rs.fold<int>(0, (p, r) => p + r.cents) > e.cents)
        throw const FormatException('该笔账单关联退款，修改会使退款无效');
    }
    final ps = journal(e);
    if (ps.fold<int>(0, (n, p) => n + p.cents) != 0)
      throw StateError('不平衡的记账分录');
    final old = await rows('SELECT book_id FROM entries WHERE id=?', [e.id]);
    if (old.isNotEmpty && old.first['book_id'] != e.bookId)
      throw const FormatException('账本不匹配');
    await exec(
      'INSERT INTO entries VALUES(?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET type=excluded.type,date=excluded.date,account_id=excluded.account_id,category_id=excluded.category_id,target_id=excluded.target_id,refund_of=excluded.refund_of,cents=excluded.cents,note=excluded.note',
      [
        e.id,
        e.bookId,
        e.type,
        e.date,
        e.accountId,
        e.categoryId,
        e.targetId,
        e.refundOf,
        e.cents,
        e.note.trim(),
      ],
    );
    await exec('DELETE FROM postings WHERE entry_id=?', [e.id]);
    for (final p in ps.indexed) {
      await exec('INSERT INTO postings VALUES(?,?,?,?,?,?)', [
        e.id,
        p.$1,
        p.$2.accountId,
        p.$2.categoryId,
        p.$2.kind,
        p.$2.cents,
      ]);
    }
  });
  Future<void> removeEntry(String id) async {
    if ((await rows('SELECT id FROM entries WHERE refund_of=? LIMIT 1', [
      id,
    ])).isNotEmpty)
      throw const FormatException('请先删除关联退款');
    await exec('DELETE FROM entries WHERE id=?', [id]);
  }

  Future<void> budget(String book, String month, int cents) async {
    if (cents < 0 ||
        cents > maxCents ||
        !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(month))
      throw const FormatException('预算无效');
    await exec(
      'INSERT INTO budgets VALUES(?,?,?) ON CONFLICT(book_id,month) DO UPDATE SET cents=excluded.cents',
      [book, month, cents],
    );
  }

  Future<Map<String, int>> budgets(String book) async => {
    for (final r in await rows('SELECT * FROM budgets WHERE book_id=?', [book]))
      r['month'] as String: r['cents'] as int,
  };
  Future<String?> pref(String key) async {
    final r = await rows('SELECT value FROM prefs WHERE key=?', [key]);
    return r.isEmpty ? null : r.first['value'] as String;
  }

  Future<void> setPref(String key, String? value) async {
    if (value == null) {
      await exec('DELETE FROM prefs WHERE key=?', [key]);
    } else {
      await exec(
        'INSERT INTO prefs VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value',
        [key, value],
      );
    }
  }

  Future<Map<String, dynamic>> snapshot() async => transaction(
    () async => {
      'version': 1,
      'books': await rows('SELECT * FROM books'),
      'accounts': await rows('SELECT * FROM accounts'),
      'categories': await rows('SELECT * FROM categories'),
      'entries': await rows('SELECT * FROM entries'),
      'budgets': await rows('SELECT * FROM budgets'),
    },
  );
  Future<void> restore(
    Map<String, dynamic> data,
  ) async => transaction(() async {
    if (data['version'] != 1) throw const FormatException('不支持此备份版本');
    List<Map<String, dynamic>> table(String key) {
      final r = data[key];
      if (r is! List || r.length > 100000)
        throw const FormatException('备份格式无效');
      return r.map((x) => Map<String, dynamic>.from(x as Map)).toList();
    }

    final bs = table('books'),
        acs = table('accounts'),
        cs = table('categories'),
        es = table('entries'),
        bud = table('budgets');
    if (bs.isEmpty) throw const FormatException('备份中没有账本');
    // FK deletion order preserves existing data if any validation or insertion fails.
    await exec('DELETE FROM postings');
    await exec("DELETE FROM entries WHERE type='refund'");
    await exec('DELETE FROM entries');
    await exec('DELETE FROM budgets');
    await exec('DELETE FROM accounts');
    await exec('DELETE FROM categories');
    await exec('DELETE FROM books');
    for (final b in bs) {
      await exec('INSERT INTO books VALUES(?,?)', [
        b['id'] as String,
        validateName(b['name'] as String),
      ]);
    }
    final seen = <String>{};
    for (final a in acs) {
      if (!seen.add(a['id'] as String) || ![0, 1].contains(a['archived']))
        throw const FormatException('账户备份无效');
      await putAccount(
        Account(
          a['id'] as String,
          a['book_id'] as String,
          a['name'] as String,
          a['type'] as String,
          a['archived'] == 1,
        ),
      );
    }
    seen.clear();
    for (final c in cs) {
      if (!seen.add(c['id'] as String) || ![0, 1].contains(c['archived']))
        throw const FormatException('分类备份无效');
      await putCategory(
        LedgerCategory(
          c['id'] as String,
          c['book_id'] as String,
          c['name'] as String,
          c['type'] as String,
          c['icon'] as String,
          c['sort'] as int,
          c['archived'] == 1,
        ),
      );
    }
    seen.clear();
    final entries = es.map(fromRow).toList();
    for (final e in entries) {
      if (!seen.add(e.id)) throw const FormatException('账单编号重复');
    }
    for (final e in [
      ...entries.where((e) => e.type != 'refund'),
      ...entries.where((e) => e.type == 'refund'),
    ]) {
      await putEntry(e, restoring: true);
    }
    for (final b in bud) {
      await budget(
        b['book_id'] as String,
        b['month'] as String,
        b['cents'] as int,
      );
    }
  });
}
