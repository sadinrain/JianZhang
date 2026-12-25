import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger/controller.dart';
import 'package:ledger/database.dart';
import 'package:ledger/main.dart';
import 'package:ledger/models.dart';
import 'package:ledger/smart.dart';

Map<String, dynamic> sample({String source = '截图'}) => {
  'id': 'draft-sample',
  'source': source,
  'date': day(DateTime.now()),
  'type': 'expense',
  'shop': '示例咖啡',
  'method': '零钱',
  'cents': 2850,
};

void main() {
  test('各应用默认付款账户按账本保存，实际账户优先，停用及归档后不再预填', () async {
    final db = LedgerDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final m = LedgerController(db);
    await m.init();
    final book = m.bookId;
    final bank = m.accounts.firstWhere((a) => a.name == '银行卡');
    final wx = m.accounts.firstWhere((a) => a.name == '微信');
    PaymentDraft draft(
      String source, {
      String method = '',
      String type = 'expense',
    }) => PaymentDraft({
      ...sample(source: source),
      'method': method,
      'type': type,
    });
    expect(draft('微信').account(m), wx.id);
    expect(draft('云闪付').account(m), isNull);
    await m.setPaymentDefault('微信', bank.id);
    await m.setPaymentDefault('支付宝', wx.id);
    await m.reload();
    expect(draft('微信').account(m), bank.id);
    expect(draft('微信', method: '未知卡').account(m), bank.id);
    expect(draft('微信', method: '零钱').account(m), wx.id);
    expect(draft('支付宝').account(m), wx.id);
    expect(draft('微信', type: 'refund').account(m), isNull);
    expect(draft('微信', type: 'income').account(m), isNull);
    expect(draft('截图').account(m), isNull);
    await m.addBook('另一账本');
    expect(m.accountNames[draft('微信').account(m)], '微信');
    await expectLater(
      m.setPaymentDefault('微信', bank.id),
      throwsFormatException,
    );
    await m.selectBook(book);
    expect(draft('微信').account(m), bank.id);
    await m.saveAccount(Account(bank.id, book, bank.name, bank.type, true));
    expect(draft('微信').account(m), isNull);
    await m.setPaymentDefault('支付宝', '');
    await m.reload();
    expect(draft('支付宝').account(m), isNull);
    expect(m.entries, isEmpty);
  });
  test('分类和账户只建议可用项目，确认一次、拒绝重放，备份不含待确认内容', () async {
    final db = LedgerDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final m = LedgerController(db);
    await m.init();
    final d = PaymentDraft(sample());
    expect(m.categoryNames[await d.category(m)], '餐饮');
    expect(m.accountNames[d.account(m)], '微信');
    expect(
      PaymentDraft({...sample(), 'method': '某银行(6789)'}).account(m),
      isNull,
    );
    final category = m.categories.firstWhere((c) => c.name == '购物').id;
    final e = Entry(
      id: d.id,
      bookId: m.bookId,
      type: d.type,
      date: d.date,
      accountId: d.account(m)!,
      categoryId: category,
      cents: d.cents,
      note: d.shop,
    );
    expect(m.entries, isEmpty);
    await d.confirmEntry(m, e, true);
    expect(await d.category(m), category);
    expect(m.accountBalances[e.accountId], -2850);
    await expectLater(
      d.confirmEntry(m, e.copy(cents: 999), true),
      throwsFormatException,
    );
    expect(m.entries.single.cents, 2850);
    final backup = await db.snapshot();
    expect(backup.containsKey('prefs'), isFalse);
    await m.restore(backup);
    expect(m.categoryNames[await d.category(m)], '餐饮');
    expect(m.entries.single.id, d.id);
    final a = m.accounts.firstWhere((a) => a.id == e.accountId);
    await m.saveAccount(Account(a.id, a.bookId, a.name, a.type, true));
    expect(d.account(m), isNull);
  });

  for (final source in ['截图', '微信']) {
    testWidgets('$source只生成草稿，取消不入账，确认后才写入并移除草稿', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final db = LedgerDatabase(NativeDatabase.memory());
      final m = LedgerController(db);
      await t.runAsync(m.init);
      final rows = [sample(source: source)];
      if (source == '微信') rows.single['method'] = '';
      String? review = rows.single['id'];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SmartInbox.channel, (call) async {
        if (call.method == 'remove')
          rows.removeWhere((d) => d['id'] == call.arguments);
        final state = {
          'rows': jsonEncode(rows),
          'sources': {'com.tencent.mm': '微信'},
          'allowed': <String>[],
          'review': review,
          'access': false,
          'alerts': false,
          'listen': false,
          'failed': false,
          'reading': false,
        };
        review = null;
        return state;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SmartInbox.channel, null),
      );
      Future<void> settle() async {
        await t.pump();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await t.pumpAndSettle();
      }

      await t.pumpWidget(LedgerApp(m));
      await settle();
      expect(find.text('核对账单'), findsOneWidget);
      expect(find.text('¥28.50'), findsOneWidget);
      expect(find.text('连续记账'), findsNothing);
      expect(m.entries, isEmpty);
      if (source == '微信') {
        expect(find.textContaining('默认账户：微信'), findsOneWidget);
        m.lock = 'test';
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pumpAndSettle();
        expect(find.text('简账已锁定'), findsOneWidget);
        expect(find.text('核对并入账'), findsNothing);
        expect(m.entries, isEmpty);
        await t.runAsync(() => m.setLock(null));
        await t.pumpAndSettle();
      }
      await t.tap(find.text('核对并入账'));
      await t.pumpAndSettle();
      expect(m.entries, isEmpty);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(m.entries, isEmpty);
      expect(rows, hasLength(1));
      await t.tap(find.text('核对并入账'));
      await t.pumpAndSettle();
      await t.tap(find.text('确认入账'));
      await settle();
      expect(m.entries.single.cents, 2850);
      expect(rows, isEmpty);
      await t.tap(find.byTooltip('智能记账'));
      await t.pumpAndSettle();
      expect(find.text('选择支付截图'), findsOneWidget);
      expect(find.text('待确认 · 0'), findsOneWidget);
      if (source == '微信') {
        await t.tap(find.text('默认付款账户'));
        await t.pumpAndSettle();
        await t.tap(find.text('微信').first);
        await t.pumpAndSettle();
        await t.tap(find.text('银行卡'));
        await settle();
        expect(m.defaultPaymentAccount('微信')?.name, '银行卡');
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }
      rows.add({...sample(), 'id': 'draft-another'});
      await SmartInbox.instance.refresh();
      await t.pumpAndSettle();
      expect(find.textContaining('疑似重复'), findsOneWidget);
      await t.tap(find.textContaining('疑似重复'));
      await settle();
      await t.tap(find.text('核对并入账'));
      await t.pumpAndSettle();
      expect(find.text('同日已有同金额流水'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.close).last);
      await t.pumpAndSettle();
      await t.tap(find.text('忽略'));
      await t.pumpAndSettle();
      await t.tap(find.text('忽略').last);
      await t.pumpAndSettle();
      expect(rows, isEmpty);
      expect(m.entries, hasLength(1));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
      m.dispose();
    });
  }
}
