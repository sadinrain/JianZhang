import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger/controller.dart';
import 'package:ledger/database.dart';
import 'package:ledger/main.dart';
import 'package:ledger/models.dart';
import 'package:ledger/smart.dart';

void main() {
  testWidgets('render ledger and payment review with synthetic data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = LedgerDatabase(NativeDatabase.memory());
    final m = LedgerController(db);
    final font = Platform.environment['PREVIEW_FONT'];
    final output = Platform.environment['PREVIEW_DIR'] ?? 'test-previews';
    await tester.runAsync(() async {
      if (font != null) {
        final loader = FontLoader('Roboto');
        loader.addFont(
          File(font).readAsBytes().then((b) => ByteData.sublistView(b)),
        );
        await loader.load();
      }
      final icons = Platform.environment['PREVIEW_ICONS'];
      if (icons != null) {
        final loader = FontLoader('MaterialIcons');
        loader.addFont(
          File(icons).readAsBytes().then((b) => ByteData.sublistView(b)),
        );
        await loader.load();
      }
      await m.init();
      final now = DateTime.now(),
          d = day(now),
          prev = day(now.subtract(const Duration(days: 1)));
      String account(String name) =>
          m.accounts.firstWhere((a) => a.name == name).id;
      String category(String name) =>
          m.categories.firstWhere((a) => a.name == name).id;
      Future<void> add(
        String type,
        String date,
        String acc,
        String cat,
        int cents,
        String note,
      ) async => db.putEntry(
        Entry(
          id: newId(),
          bookId: m.bookId,
          type: type,
          date: date,
          accountId: account(acc),
          categoryId: category(cat),
          cents: cents,
          note: note,
        ),
      );
      await add('income', prev, '银行卡', '补助', 480000, '生活补助');
      await add('expense', d, '微信', '餐饮', 3850, '晚餐');
      await add('expense', d, '支付宝', '交通', 600, '地铁');
      await add('expense', d, '微信', '购物', 2590, '便利店');
      for (final i in [1, 4, 8, 12, 16, 20]) {
        await add(
          'expense',
          day(DateTime(now.year, now.month, i)),
          '微信',
          '餐饮',
          7165,
          '餐饮',
        );
      }
      await add(
        'expense',
        day(DateTime(now.year, now.month, 9)),
        '支付宝',
        '购物',
        15000,
        '购物',
      );
      await add(
        'expense',
        day(DateTime(now.year, now.month, 15)),
        '支付宝',
        '购物',
        18410,
        '购物',
      );
      await add(
        'expense',
        day(DateTime(now.year, now.month, 13)),
        '银行卡',
        '学习',
        24000,
        '学习用品',
      );
      await add(
        'expense',
        day(DateTime(now.year, now.month, 6)),
        '银行卡',
        '交通',
        10600,
        '交通',
      );
      await add(
        'expense',
        day(DateTime(now.year, now.month, 18)),
        '银行卡',
        '交通',
        10600,
        '交通',
      );
      final b = balances(await db.entries(m.bookId));
      for (final x in {
        '银行卡': 625060,
        '支付宝': 318000,
        '微信': 235300,
        '现金': 80000,
      }.entries) {
        final a = account(x.key), v = x.value - (b[a] ?? 0);
        if (v != 0)
          await db.putEntry(
            Entry(
              id: newId(),
              bookId: m.bookId,
              type: 'opening',
              date: day(DateTime(now.year, now.month - 1, 1)),
              accountId: a,
              cents: v,
              note: '初始余额',
            ),
          );
      }
      await db.budget(m.bookId, month(now), 200000);
      await m.reload();
      await Directory(output).create(recursive: true);
    });
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: LedgerApp(m)));
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '$output/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('01-ledger');
    await tester.tap(find.byTooltip('搜索'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '咖啡');
    await capture('10-search');
    await tester.tap(find.text('重置筛选'));
    await tester.pumpAndSettle();
    final inbox = SmartInbox.instance;
    inbox.sources = {
      'com.tencent.mm': '微信',
      'com.eg.android.AlipayGphone': '支付宝',
      'com.unionpay': '云闪付',
      'cmb.pb': '招商银行',
      'com.chinamworld.main': '建设银行',
      'com.icbc': '工商银行',
    };
    inbox.rows = [
      PaymentDraft({
        'id': 'draft-demo',
        'source': '截图',
        'date': day(DateTime.now()),
        'type': 'expense',
        'shop': '示例咖啡',
        'method': '零钱',
        'cents': 2850,
      }),
    ];
    await tester.tap(find.byTooltip('智能记账'));
    await capture('05-smart');
    await tester.tap(find.text('默认付款账户'));
    await capture('07-defaults');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('示例咖啡').first);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 250)),
    );
    await capture('06-review');
    expect(find.text('核对账单'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    inbox.rows = [];
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记一笔'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.tap(find.text('8').last);
    await tester.tap(find.text('.').last);
    await tester.tap(find.text('5').last);
    await tester.tap(find.text('0').last);
    await capture('02-record');
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('洞察').last);
    await capture('03-insights');
    await tester.tap(find.text('每天'));
    await capture('11-daily');
    await tester.tap(find.text('收支日历'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final sample = m.entries.firstWhere((e) => e.type == 'income');
    for (final (date, value) in [
      (4, 10000),
      (9, 125000),
      (13, 8600),
      (21, 28000),
    ]) {
      m.entries.add(
        sample.copy(
          id: newId(),
          date: day(DateTime(now.year, now.month, date)),
          cents: value,
        ),
      );
    }
    await tester.tap(
      find.byKey(ValueKey(day(DateTime(now.year, now.month, 9)))),
    );
    await capture('08-calendar');
    await tester.tap(find.text('只看收入'));
    await capture('09-daily-income');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.runAsync(m.reload);
    await tester.tap(find.text('资产').last);
    await capture('04-assets');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => db.close());
    m.dispose();
  });
}
