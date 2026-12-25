import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger/controller.dart';
import 'package:ledger/database.dart';
import 'package:ledger/design.dart';
import 'package:ledger/models.dart';
import 'package:ledger/screens.dart';

void main() {
  testWidgets('闰月每日收支与月汇总一致，跨期退款不算收入，忽略转账和初始余额', (t) async {
    t.view.physicalSize = const Size(360, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final db = LedgerDatabase(NativeDatabase.memory());
    final m = LedgerController(db);
    await t.runAsync(m.init);
    final a = m.accounts.first;
    final b = m.accounts.last;
    final inc = m.categories.firstWhere((c) => c.type == 'income').id;
    final exp = m.categories.firstWhere((c) => c.type == 'expense').id;
    Entry item(
      String id,
      String type,
      int cents, {
      String date = '2024-02-29',
    }) => Entry(
      id: id,
      bookId: m.bookId,
      date: date,
      accountId: a.id,
      note: id,
      cents: cents,
      type: type,
      categoryId: type == 'income'
          ? inc
          : ['expense', 'refund'].contains(type)
          ? exp
          : null,
      targetId: type == 'transfer' ? b.id : null,
      refundOf: type == 'refund' ? '原支出' : null,
    );
    await t.runAsync(() async {
      for (final e in [
        item('原支出', 'expense', 9000, date: '2024-01-30'),
        item('退款测试', 'refund', 5000, date: '2024-02-02'),
        item('本月消费', 'expense', 6000),
        item('工资测试', 'income', 10000),
        item('补贴测试', 'income', 2500),
        item('转账测试', 'transfer', 15000),
        item('期初', 'opening', 8000),
      ]) {
        await db.putEntry(e);
      }
      await m.saveAccount(Account(a.id, a.bookId, a.name, a.type, true));
    });
    String? opened;
    await t.pumpWidget(
      MaterialApp(
        theme: ledgerTheme(true),
        home: IncomeCalendar(
          m,
          (e) => opened = e.id,
          initial: DateTime(2024, 2, 29),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('¥125.00'), findsOneWidget);
    expect(find.text('¥10.00'), findsOneWidget);
    expect(find.text('¥115.00'), findsOneWidget);
    expect(find.text('退50.00'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('2024-02-29')),
        matching: find.text('−60.00'),
      ),
      findsOneWidget,
    );
    expect(find.text('2月29日 · 3 笔'), findsOneWidget);
    expect(find.text('转账测试'), findsNothing);
    expect(find.text('期初'), findsNothing);
    await t.tap(find.text('只看收入'));
    await t.pumpAndSettle();
    expect(find.text('退50.00'), findsNothing);
    expect(find.text('本月消费'), findsNothing);
    expect(find.text('2月29日 · 2 笔'), findsOneWidget);
    await t.ensureVisible(find.text('工资测试'));
    await t.pumpAndSettle();
    await t.tap(find.text('工资测试'));
    expect(opened, '工资测试');
    await t.tap(find.byKey(const ValueKey('2024-02-02')));
    await t.pumpAndSettle();
    expect(find.text('当天暂无收入'), findsOneWidget);
    await t.tap(find.byTooltip('下个月'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('2024-03-31')), findsOneWidget);
    await t.tap(find.text('今天'));
    await t.pumpAndSettle();
    expect(find.byKey(ValueKey(day(DateTime.now()))), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(db.close);
    m.dispose();
  });
}
