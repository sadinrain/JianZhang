import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger/database.dart';
import 'package:ledger/models.dart';
import 'package:ledger/files.dart';

void main() {
  late LedgerDatabase db;
  late Book book;
  late List<Account> ac;
  late List<LedgerCategory> ct;
  setUp(() async {
    db = LedgerDatabase(NativeDatabase.memory());
    await db.initialize();
    book = (await db.books()).first;
    ac = await db.accounts(book.id);
    ct = await db.categories(book.id);
  });
  tearDown(() async => db.close());
  Entry expense({String? id, int cents = 2001, String? date}) => Entry(
    id: id ?? newId(),
    bookId: book.id,
    type: 'expense',
    date: date ?? '2026-12-23',
    accountId: ac[0].id,
    categoryId: ct.firstWhere((x) => x.type == 'expense').id,
    cents: cents,
    note: '晚餐,测试\n换行',
  );
  Entry income() => Entry(
    id: newId(),
    bookId: book.id,
    type: 'income',
    date: '2026-12-22',
    accountId: ac[0].id,
    categoryId: ct.firstWhere((x) => x.type == 'income').id,
    cents: 10000,
  );
  test('支出趋势按自然日汇总，跨期退款计入到账日，空白日补零', () {
    final range = DateRange(DateTime(2024, 2, 28), DateTime(2024, 3, 2));
    final original = expense(date: '2024-01-30');
    final entries = [
      original,
      original.copy(
        id: newId(),
        type: 'refund',
        date: '2024-02-28',
        cents: 501,
        refundOf: original.id,
      ),
      income().copy(date: '2024-02-29'),
      expense(date: '2024-03-01', cents: 1500),
      expense(date: '2024-03-01', cents: 1),
    ];
    expect(range.expenseTrend(entries, cumulative: false), [-501, 0, 1501, 0]);
    expect(range.expenseTrend(entries, cumulative: true), [
      -501,
      -501,
      1000,
      1000,
    ]);
  });
  test('exact cents and dates reject invalid values', () {
    expect(parseMoney('0.01'), 1);
    expect(parseMoney('20.01'), 2001);
    expect(money(-2001), '−20.01');
    for (final x in ['1.001', '1e5', '-1', 'NaN', '1,000']) {
      expect(() => parseMoney(x), throwsFormatException);
    }
    expect(parseDay('2026-02-28'), DateTime(2026, 2, 28));
    expect(() => parseDay('2026-02-30'), throwsFormatException);
  });
  test('journal balances and transfer excludes revenue', () async {
    final e = expense();
    final i = income();
    final transfer = Entry(
      id: newId(),
      bookId: book.id,
      type: 'transfer',
      date: '2026-12-23',
      accountId: ac[0].id,
      targetId: ac[1].id,
      cents: 3000,
    );
    for (final x in [e, i, transfer]) {
      await db.putEntry(x);
      expect(journal(x).fold<int>(0, (s, p) => s + p.cents), 0);
    }
    final es = await db.entries(book.id);
    expect(totals(es).income, 10000);
    expect(totals(es).expense, 2001);
    expect(totals(es).surplus, 7999);
    expect(balances(es)[ac[0].id], 4999);
    expect(balances(es)[ac[1].id], 3000);
    final bad = await db.rows(
      'SELECT entry_id FROM postings GROUP BY entry_id HAVING SUM(cents)<>0',
    );
    expect(bad, isEmpty);
    expect((await db.rows('SELECT * FROM postings')).length, 6);
  });
  test('update and delete maintain posts', () async {
    final e = expense();
    await db.putEntry(e);
    await db.putEntry(expense(id: e.id, cents: 999));
    expect((await db.entries(book.id)).single.cents, 999);
    expect((await db.rows('SELECT * FROM postings')).length, 2);
    await db.removeEntry(e.id);
    expect(await db.entries(book.id), isEmpty);
    expect(await db.rows('SELECT * FROM postings'), isEmpty);
  });
  test(
    'refund is linked, reduces expenses, prevents over-refund and invalid deletion',
    () async {
      final e = expense();
      await db.putEntry(e);
      Entry refund(int n) => Entry(
        id: newId(),
        bookId: book.id,
        type: 'refund',
        date: '2026-12-24',
        accountId: e.accountId,
        categoryId: e.categoryId,
        refundOf: e.id,
        cents: n,
      );
      final r = refund(1000);
      await db.putEntry(r);
      expect(totals(await db.entries(book.id)).expense, 1001);
      await expectLater(db.putEntry(refund(1002)), throwsFormatException);
      await expectLater(db.removeEntry(e.id), throwsFormatException);
      await expectLater(
        db.putEntry(expense(id: e.id, cents: 900)),
        throwsFormatException,
      );
      await db.removeEntry(r.id);
      await db.removeEntry(e.id);
      expect(await db.entries(book.id), isEmpty);
    },
  );
  test('initial balance, rename and multi-book data separation', () async {
    await db.putEntry(
      Entry(
        id: newId(),
        bookId: book.id,
        type: 'opening',
        date: '2026-12-01',
        accountId: ac[0].id,
        cents: 5000,
      ),
    );
    expect(totals(await db.entries(book.id)).income, 0);
    await db.putAccount(
      Account(ac[0].id, book.id, '重命名银行卡', ac[0].type, false),
    );
    expect((await db.accounts(book.id)).first.name, '重命名银行卡');
    expect(balances(await db.entries(book.id))[ac[0].id], 5000);
    final another = await db.createBook('旅行账本');
    expect(await db.entries(another), isEmpty);
    await expectLater(
      db.putEntry(
        Entry(
          id: newId(),
          bookId: another,
          type: 'opening',
          date: '2026-12-01',
          accountId: ac[0].id,
          cents: 1,
        ),
      ),
      throwsFormatException,
    );
  });
  test('budget, snapshot, overwrite and invalid restore rollback', () async {
    final e = expense();
    await db.putEntry(e);
    await db.budget(book.id, '2026-12', 200000);
    final snap = await db.snapshot();
    await db.putEntry(income());
    await db.restore(snap);
    expect((await db.entries(book.id)).single.id, e.id);
    expect((await db.budgets(book.id))['2026-12'], 200000);
    final malformed = Map<String, dynamic>.from(snap);
    malformed['entries'] = [
      ...snap['entries'] as List,
      ...(snap['entries'] as List),
    ];
    await expectLater(db.restore(malformed), throwsFormatException);
    expect((await db.entries(book.id)).single.id, e.id);
  });
  test('file database survives close and reopen', () async {
    final dir = await Directory.systemTemp.createTemp('ledger-db-test');
    try {
      final file = File('${dir.path}/ledger.sqlite');
      final dl = LedgerDatabase(NativeDatabase(file));
      await dl.initialize();
      final b = (await dl.books()).first;
      final a = (await dl.accounts(b.id)).first;
      await dl.putEntry(
        Entry(
          id: 'persist',
          bookId: b.id,
          type: 'opening',
          date: '2026-12-01',
          accountId: a.id,
          cents: 12345,
        ),
      );
      await dl.close();
      final reopened = LedgerDatabase(NativeDatabase(file));
      try {
        expect((await reopened.entries(b.id)).single.cents, 12345);
      } finally {
        await reopened.close();
      }
    } finally {
      await dir.delete(recursive: true);
    }
  });
  test(
    'CSV escapes injection and anonymizes, XLSX contains numeric amount and literal text',
    () async {
      final e = expense();
      final r = billRows([e], {ac[0].id: '私人账号'}, {e.categoryId!: '餐饮'});
      expect(r[1][3], '20.01');
      final csv = utf8.decode(csvBytes(r));
      expect(csv, contains('私人账号'));
      expect(csv, contains('晚餐,测试\n换行'));
      expect(csvCell(' =SUM(1,2)'), startsWith('"\''));
      final anon = utf8.decode(
        csvBytes(
          billRows([e], {ac[0].id: '私人账号'}, {
            e.categoryId!: '餐饮',
          }, anonymous: true),
        ),
      );
      expect(anon, isNot(contains('私人账号')));
      expect(anon, isNot(contains('换行')));
      final x = ZipDecoder().decodeBytes(xlsxBytes(r));
      final sheet = utf8.decode(
        x.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
      );
      expect(sheet, contains('<v>20.01</v>'));
      expect(sheet, contains('私人账号'));
      expect(sheet, contains('晚餐,测试\n换行'));
      expect(sheet, contains('inlineStr'));
      expect(sheet, isNot(contains('<f>')));
    },
  );
  test('anonymous transfer omits both accounts and the note columns', () {
    final transfer = Entry(
      id: newId(),
      bookId: book.id,
      type: 'transfer',
      date: '2026-12-23',
      accountId: ac[0].id,
      targetId: ac[1].id,
      cents: 1234,
      note: '私人备注',
    );
    final names = {ac[0].id: '来源', ac[1].id: '去向'};
    final full = billRows([transfer], names, {});
    expect(full.last.skip(5), ['来源', '去向', '私人备注']);
    final anon = billRows([transfer], names, {}, anonymous: true);
    expect(anon.first, ['日期', '类型', '分类', '金额（元）', '币种']);
    expect(anon.last, full.last.take(5));
  });
  test('empty backup password never produces plaintext', () async {
    final snap = await db.snapshot();
    await expectLater(encodeBackup(snap, password: ''), throwsFormatException);
    await expectLater(
      encodeBackup(snap, password: '        '),
      throwsFormatException,
    );
    await expectLater(
      encodeBackup(snap, password: '1234567'),
      throwsFormatException,
    );
    expect(isEncryptedBackup(await encodeBackup(snap)), isFalse);
  });
  test(
    'encrypted backup roundtrip rejects incorrect password and tampering',
    () async {
      await db.putEntry(expense());
      final snap = await db.snapshot();
      final bytes = await encodeBackup(snap, password: 'test-password');
      expect(isEncryptedBackup(bytes), true);
      final decoded = await decodeBackup(bytes, password: 'test-password');
      expect(decoded['entries'], snap['entries']);
      await db.putEntry(income());
      await db.restore(decoded);
      expect((await db.entries(book.id)).single.cents, 2001);
      await expectLater(
        decodeBackup(bytes, password: 'wrong-password'),
        throwsFormatException,
      );
      final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final ciphertext = base64Decode(envelope['ciphertext'] as String);
      ciphertext[0] ^= 1;
      envelope['ciphertext'] = base64Encode(ciphertext);
      await expectLater(
        decodeBackup(
          utf8.encode(jsonEncode(envelope)),
          password: 'test-password',
        ),
        throwsFormatException,
      );
      final clear = await encodeBackup(snap);
      expect(isEncryptedBackup(clear), false);
      final restored = await decodeBackup(clear);
      expect(restored['version'], 1);
      await db.putEntry(income());
      await db.restore(restored);
      expect((await db.entries(book.id)).single.cents, 2001);
    },
  );
  test('application PIN hash verifies correct PIN only', () async {
    final h = await pinHash('123456');
    expect(await verifyPin('123456', h), true);
    expect(await verifyPin('111111', h), false);
    expect(h, isNot(contains('123456')));
  });
}
