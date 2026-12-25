import 'package:flutter/foundation.dart';
import 'database.dart';
import 'models.dart';

class LedgerController extends ChangeNotifier {
  final LedgerDatabase db;
  LedgerController(this.db);
  bool loading = true;
  String? error;
  List<Book> books = [];
  List<Account> accounts = [];
  List<LedgerCategory> categories = [];
  List<Entry> entries = [];
  Map<String, int> budgets = {};
  Map<String, String> _paymentDefaults = {};
  String get _paymentPrefix => 'smart:payment:$bookId:';

  // An explicit empty ID opts out of the same-name fallback.
  Account? defaultPaymentAccount(String source) {
    final saved = _paymentDefaults[source];
    return accounts
        .where(
          (a) =>
              !a.archived &&
              a.bookId == bookId &&
              (saved == null ? a.name == source : a.id == saved),
        )
        .firstOrNull;
  }

  Future<void> setPaymentDefault(String source, String id) async {
    if (id.isNotEmpty &&
        !accounts.any((a) => a.bookId == bookId && !a.archived && a.id == id)) {
      throw const FormatException('请选择当前账本的可用账户');
    }
    final book = bookId;
    await db.setPref('$_paymentPrefix$source', id);
    if (bookId == book) {
      _paymentDefaults[source] = id;
      notifyListeners();
    }
  }

  String bookId = '';
  bool dark = false;
  String? lock;
  int themeMode = 0;
  int dateStyle = 0;
  String get bookName =>
      books.where((b) => b.id == bookId).firstOrNull?.name ?? '我的日常账本';
  Map<String, String> get accountNames => {
    for (final a in accounts) a.id: a.name,
  };
  Map<String, String> get categoryNames => {
    for (final c in categories) c.id: c.name,
  };
  Map<String, int> get accountBalances => balances(entries);
  Future<void> init() async {
    try {
      await db.initialize();
      books = await db.books();
      bookId = await db.pref('book') ?? books.first.id;
      if (!books.any((b) => b.id == bookId)) bookId = books.first.id;
      themeMode = int.tryParse(await db.pref('theme') ?? '0') ?? 0;
      lock = await db.pref('pin');
      dateStyle = int.tryParse(await db.pref('dateStyle') ?? '0') ?? 0;
      await reload();
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> reload() async {
    books = await db.books();
    if (!books.any((b) => b.id == bookId)) bookId = books.first.id;
    accounts = await db.accounts(bookId);
    final prefix = _paymentPrefix;
    _paymentDefaults = {
      for (final row in await db.rows(
        'SELECT key,value FROM prefs WHERE instr(key,?)=1',
        [prefix],
      ))
        (row['key'] as String).substring(prefix.length): row['value'] as String,
    };
    categories = await db.categories(bookId);
    entries = await db.entries(bookId);
    budgets = await db.budgets(bookId);
    notifyListeners();
  }

  Future<void> selectBook(String id) async {
    bookId = id;
    await db.setPref('book', id);
    await reload();
  }

  Future<void> addBook(String name) async =>
      selectBook(await db.createBook(name));
  Future<void> saveEntry(Entry e) async {
    await db.putEntry(e);
    await reload();
  }

  Future<void> deleteEntry(Entry e) async {
    await db.removeEntry(e.id);
    await reload();
  }

  Future<void> saveAccount(Account a, {int opening = 0}) async {
    await db.transaction(() async {
      await db.putAccount(a);
      if (opening != 0) {
        await db.putEntry(
          Entry(
            id: newId(),
            bookId: bookId,
            type: 'opening',
            date: day(DateTime.now()),
            accountId: a.id,
            cents: opening,
            note: '初始余额',
          ),
        );
      }
    });
    await reload();
  }

  Future<void> saveCategory(LedgerCategory c) async {
    await db.putCategory(c);
    await reload();
  }

  Future<void> setBudget(String month, int cents) async {
    await db.budget(bookId, month, cents);
    await reload();
  }

  Future<void> setTheme(int n) async {
    themeMode = n;
    await db.setPref('theme', '$n');
    notifyListeners();
  }

  String displayDate(String iso) {
    final d = parseDay(iso);
    return switch (dateStyle) {
      1 => iso,
      2 =>
        '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}',
      _ => '${d.month}月${d.day}日',
    };
  }

  Future<void> renameBook(String name) async {
    await db.exec('UPDATE books SET name=? WHERE id=?', [
      db.validateName(name),
      bookId,
    ]);
    await reload();
  }

  Future<void> setDateStyle(int n) async {
    dateStyle = n;
    await db.setPref('dateStyle', '$n');
    notifyListeners();
  }

  Future<void> setLock(String? hash) async {
    lock = hash;
    await db.setPref('pin', hash);
    notifyListeners();
  }

  Future<void> restore(Map<String, dynamic> data) async {
    await db.restore(data);
    await reload();
  }
}
