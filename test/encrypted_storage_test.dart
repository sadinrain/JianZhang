import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger/database.dart';
import 'package:ledger/encrypted_storage.dart';
import 'package:ledger/models.dart';
import 'package:ledger/files.dart';
import 'package:sqlite3/sqlite3.dart';

Uint8List key([int seed = 1]) =>
    Uint8List.fromList(List.generate(32, (i) => i + seed));

Future<LedgerDatabase> openEncrypted(File file) async {
  final setup = await prepareStorage(file, key().asUnmodifiableView());
  return LedgerDatabase(NativeDatabase.createInBackground(file, setup: setup));
}

Future<Map<String, dynamic>> allRows(LedgerDatabase db) async => {
  for (final t in [
    'books',
    'accounts',
    'categories',
    'entries',
    'postings',
    'budgets',
    'prefs',
  ])
    t: await db.rows('SELECT rowid,* FROM $t ORDER BY rowid'),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File file;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp("ledger-'测试");
    file = File('${dir.path}/ledger.sqlite');
  });
  tearDown(() async => dir.delete(recursive: true));

  test(
    'plaintext v1 preserves all tables, rowids, refunds, balances, PIN and backups',
    () async {
      final old = LedgerDatabase(NativeDatabase(file));
      await old.initialize();
      final b = (await old.books()).first.id;
      final ac = await old.accounts(b);
      final a = ac.first.id, dest = ac.last.id;
      final cats = await old.categories(b);
      final c = cats.firstWhere((x) => x.type == 'expense').id;
      final income = cats.firstWhere((x) => x.type == 'income').id;
      await old.createBook('第二本');
      await old.setPref('book', b);
      await old.setPref('theme', '2');
      await old.setPref('dateStyle', '1');
      await old.setPref('pin', await pinHash('123456'));
      await old.budget(b, '2026-12', 200000);
      Future<void> put(
        String id,
        String type,
        int cents, {
        String? category,
        String? target,
        String? original,
      }) => old.putEntry(
        Entry(
          id: id,
          bookId: b,
          type: type,
          date: original == null ? '2026-11-30' : '2026-12-01',
          accountId: a,
          cents: cents,
          categoryId: category,
          targetId: target,
          refundOf: original,
          note: '迁移测试，保留备注🔒',
        ),
      );
      await put('opening', 'opening', -3800);
      await put('removed', 'expense', 2, category: c);
      await put('salary', 'income', 600005, category: income);
      await old.removeEntry('removed');
      await put('expense', 'expense', 5047, category: c);
      await put('transfer', 'transfer', 6000, target: dest);
      await put('refund1', 'refund', 1501, category: c, original: 'expense');
      await put('refund2', 'refund', 2, category: c, original: 'expense');
      await old.putAccount(Account(dest, b, ac.last.name, ac.last.type, true));
      final before = await allRows(old);
      final snap = await old.snapshot();
      final backup = await encodeBackup(snap, password: 'synthetic-password');
      final expected = balances(await old.entries(b));
      await old.close();
      final stage = File('${file.path}.encrypting');
      await stage.writeAsString('interrupted');
      final db = await openEncrypted(file);
      try {
        await db.initialize();
        expect(await allRows(db), before);
        expect(balances(await db.entries(b)), expected);
        expect(await verifyPin('123456', (await db.pref('pin'))!), isTrue);
        expect(stage.existsSync(), false);
        expect(await db.snapshot(), snap);
        await db.restore(
          await decodeBackup(backup, password: 'synthetic-password'),
        );
        expect(balances(await db.entries(b)), expected);
        await db.budget(b, '2027-01', 100);
      } finally {
        await db.close();
      }
      final reopened = await openEncrypted(file);
      try {
        expect((await reopened.budgets(b))['2027-01'], 100);
        expect(balances(await reopened.entries(b)), expected);
      } finally {
        await reopened.close();
      }
      expect(
        latin1.decode(file.readAsBytesSync()),
        isNot(contains(latin1.decode(utf8.encode('迁移测试')))),
      );
    },
  );

  test(
    'new databases are encrypted, no key or wrong key cannot read or reset',
    () async {
      final db = await openEncrypted(file);
      await db.initialize();
      await db.setPref('secret', 'sensitive-test-string');
      await db.close();
      final bytes = file.readAsBytesSync();
      expect(latin1.decode(bytes), isNot(contains('sensitive-test-string')));
      expect(latin1.decode(bytes), isNot(startsWith('SQLite format 3')));
      final raw = sqlite3.open(file.path);
      try {
        expect(
          () => raw.select('SELECT * FROM prefs'),
          throwsA(isA<SqliteException>()),
        );
      } finally {
        raw.close();
      }
      final wrong = await prepareStorage(file, key(3));
      final other = sqlite3.open(file.path);
      try {
        expect(() => wrong(other), throwsStateError);
      } finally {
        other.close();
      }
      expect(file.readAsBytesSync(), bytes);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('com.jianzhang.ledger/storage');
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.arguments, false);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await expectLater(deviceKey(file), throwsStateError);
      expect(file.readAsBytesSync(), bytes);
    },
  );

  test(
    'unexpected legacy schema fails comparison without replacing source',
    () async {
      final old = LedgerDatabase(NativeDatabase(file));
      await old.initialize();
      await old.exec('CREATE TABLE future_data(id INTEGER)');
      await old.close();
      final bytes = file.readAsBytesSync();
      await expectLater(prepareStorage(file, key()), throwsStateError);
      expect(file.readAsBytesSync(), bytes);
      expect(File('${file.path}.encrypting').existsSync(), false);
    },
  );

  test(
    'committed WAL pages are included and no plaintext sidecars remain',
    () async {
      final old = LedgerDatabase(NativeDatabase(file));
      await old.initialize();
      await old.close();
      final writer = sqlite3.open(file.path);
      final recovered = File('${dir.path}/recovery.sqlite');
      try {
        writer.execute('PRAGMA journal_mode=WAL');
        writer.execute('PRAGMA wal_autocheckpoint=0');
        writer.execute("INSERT INTO prefs VALUES('wal','committed')");
        file.copySync(recovered.path);
        File('${file.path}-wal').copySync('${recovered.path}-wal');
      } finally {
        writer.close();
      }
      final db = await openEncrypted(recovered);
      try {
        expect(await db.pref('wal'), 'committed');
      } finally {
        await db.close();
      }
      for (final suffix in ['-wal', '-shm', '-journal', '.encrypting']) {
        expect(File('${recovered.path}$suffix').existsSync(), false);
      }
    },
  );

  test(
    'a lone migration file is not overwritten by an empty database',
    () async {
      final stage = File('${file.path}.encrypting');
      await stage.writeAsString('pending');
      await expectLater(prepareStorage(file, key()), throwsStateError);
      expect(stage.readAsStringSync(), 'pending');
      expect(file.existsSync(), false);
    },
  );

  test('truncated or corrupted database is never recreated', () async {
    await file.writeAsBytes([1, 2, 3]);
    await expectLater(prepareStorage(file, key()), throwsStateError);
    expect(file.readAsBytesSync(), [1, 2, 3]);
  });
}
