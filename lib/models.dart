import 'dart:math';

const maxCents = 99999999999;
String newId() => List.generate(
  16,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String month(DateTime d) => day(d).substring(0, 7);
DateTime parseDay(String value) {
  final d = DateTime.tryParse(value);
  if (d == null || day(d) != value) throw const FormatException('日期无效');
  return d;
}

int parseMoney(String text, {bool signed = false}) {
  final s = text.trim();
  if (!RegExp(
    signed ? r'^-?\d{1,9}(\.\d{1,2})?$' : r'^\d{1,9}(\.\d{1,2})?$',
  ).hasMatch(s))
    throw const FormatException('金额最多两位小数');
  final sign = s.startsWith('-') ? -1 : 1;
  final p = s.replaceFirst('-', '').split('.');
  final n =
      (int.parse(p[0]) * 100 +
          (p.length == 2 ? int.parse(p[1].padRight(2, '0')) : 0)) *
      sign;
  if (n.abs() > maxCents) throw const FormatException('金额过大');
  return n;
}

String money(int value, {bool comma = true}) {
  final sign = value < 0 ? '−' : '';
  final a = value.abs();
  var whole = (a ~/ 100).toString();
  if (comma)
    whole = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$sign$whole.${(a % 100).toString().padLeft(2, '0')}';
}

String plainMoney(int value) =>
    '${value < 0 ? '-' : ''}${value.abs() ~/ 100}.${(value.abs() % 100).toString().padLeft(2, '0')}';
const accountTypes = {
  'bank': '银行卡',
  'wallet': '电子钱包',
  'cash': '现金',
  'credit': '信用卡',
  'other': '其他',
};
const txnTypes = {
  'expense': '支出',
  'income': '收入',
  'transfer': '转账',
  'refund': '退款',
  'opening': '初始余额',
};
const icons = [
  'restaurant',
  'bus',
  'shopping',
  'book',
  'game',
  'home',
  'health',
  'more',
  'income',
  'gift',
  'bank',
  'wallet',
  'cash',
  'credit',
  'transfer',
];

class Book {
  final String id, name;
  const Book(this.id, this.name);
}

class Account {
  final String id, bookId, name, type;
  final bool archived;
  const Account(this.id, this.bookId, this.name, this.type, this.archived);
  bool get liability => type == 'credit';
}

class LedgerCategory {
  final String id, bookId, name, type, icon;
  final int sort;
  final bool archived;
  const LedgerCategory(
    this.id,
    this.bookId,
    this.name,
    this.type,
    this.icon,
    this.sort,
    this.archived,
  );
}

class Entry {
  final String id, bookId, type, date, accountId, note;
  final String? categoryId, targetId, refundOf;
  final int cents;
  const Entry({
    required this.id,
    required this.bookId,
    required this.type,
    required this.date,
    required this.accountId,
    required this.cents,
    this.note = '',
    this.categoryId,
    this.targetId,
    this.refundOf,
  });
  Entry copy({
    String? id,
    String? bookId,
    String? type,
    String? date,
    String? accountId,
    int? cents,
    String? note,
    String? categoryId,
    String? targetId,
    String? refundOf,
  }) => Entry(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    type: type ?? this.type,
    date: date ?? this.date,
    accountId: accountId ?? this.accountId,
    cents: cents ?? this.cents,
    note: note ?? this.note,
    categoryId: categoryId ?? this.categoryId,
    targetId: targetId ?? this.targetId,
    refundOf: refundOf ?? this.refundOf,
  );
}

class Posting {
  final String entryId;
  final String? accountId, categoryId;
  final String kind;
  final int cents;
  const Posting(
    this.entryId,
    this.accountId,
    this.categoryId,
    this.kind,
    this.cents,
  );
}

List<Posting> journal(Entry e) {
  final n = e.cents;
  if (n.abs() > maxCents || (e.type != 'opening' && n <= 0))
    throw const FormatException('金额必须大于零');
  switch (e.type) {
    case 'expense':
      return [
        Posting(e.id, e.accountId, null, 'asset', -n),
        Posting(e.id, null, e.categoryId, 'expense', n),
      ];
    case 'income':
      return [
        Posting(e.id, e.accountId, null, 'asset', n),
        Posting(e.id, null, e.categoryId, 'income', -n),
      ];
    case 'transfer':
      if (e.targetId == null || e.targetId == e.accountId)
        throw const FormatException('转入与转出账户不能相同');
      return [
        Posting(e.id, e.accountId, null, 'asset', -n),
        Posting(e.id, e.targetId, null, 'asset', n),
      ];
    case 'refund':
      return [
        Posting(e.id, e.accountId, null, 'asset', n),
        Posting(e.id, null, e.categoryId, 'expense', -n),
      ];
    case 'opening':
      return [
        Posting(e.id, e.accountId, null, 'asset', n),
        Posting(e.id, null, null, 'equity', -n),
      ];
    default:
      throw const FormatException('交易类型无效');
  }
}

class Totals {
  final int income, expense;
  const Totals(this.income, this.expense);
  int get surplus => income - expense;
}

Totals totals(Iterable<Entry> es) {
  int income = 0, expense = 0;
  for (final e in es) {
    if (e.type == 'income') income += e.cents;
    if (e.type == 'expense') expense += e.cents;
    if (e.type == 'refund') expense -= e.cents;
  }
  return Totals(income, expense);
}

Map<String, int> categoryTotals(Iterable<Entry> es) {
  final m = <String, int>{};
  for (final e in es.where((e) => e.type == 'expense' || e.type == 'refund')) {
    final id = e.categoryId ?? '';
    m[id] = (m[id] ?? 0) + (e.type == 'expense' ? e.cents : -e.cents);
  }
  return Map.fromEntries(
    m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
  );
}

Map<String, int> balances(Iterable<Entry> es) {
  final result = <String, int>{};
  for (final e in es) {
    for (final p in journal(e).where((p) => p.accountId != null)) {
      result[p.accountId!] = (result[p.accountId!] ?? 0) + p.cents;
    }
  }
  return result;
}

class DateRange {
  final DateTime start, end;
  const DateRange(this.start, this.end);
  List<int> expenseTrend(Iterable<Entry> entries, {required bool cumulative}) {
    final grouped = <String, List<Entry>>{};
    for (final entry in entries) {
      (grouped[entry.date] ??= []).add(entry);
    }
    final values = <int>[];
    var sum = 0;
    final last = DateTime.utc(end.year, end.month, end.day);
    for (
      var date = DateTime.utc(start.year, start.month, start.day);
      !date.isAfter(last);
      date = date.add(const Duration(days: 1))
    ) {
      final expense = totals(grouped[day(date)] ?? const []).expense;
      sum += expense;
      values.add(cumulative ? sum : expense);
    }
    return values;
  }

  bool contains(String d) =>
      d.compareTo(day(start)) >= 0 && d.compareTo(day(end)) <= 0;
  static DateRange forMonth(DateTime date) => DateRange(
    DateTime(date.year, date.month),
    DateTime(date.year, date.month + 1, 0),
  );
  static DateRange forYear(DateTime date) =>
      DateRange(DateTime(date.year), DateTime(date.year + 1, 1, 0));
  static DateRange forWeek(DateTime date) {
    final start = DateTime(date.year, date.month, date.day - date.weekday + 1);
    return DateRange(start, DateTime(start.year, start.month, start.day + 6));
  }
}
