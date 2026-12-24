import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger/controller.dart';
import 'package:ledger/database.dart';
import 'package:ledger/main.dart';
import 'package:ledger/record.dart';

void main() {
  testWidgets('navigation and record UI on phone screen', (tester) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = LedgerDatabase(NativeDatabase.memory());
    final m = LedgerController(db);
    await tester.runAsync(() async {
      await m.init();
    });
    await tester.pumpWidget(LedgerApp(m));
    await tester.pumpAndSettle();
    expect(find.text('简账'), findsOneWidget);
    expect(find.text('账单流水'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('记一笔'));
    await tester.pumpAndSettle();
    expect(find.byType(RecordPage), findsOneWidget);
    await tester.tap(find.text('3').last);
    await tester.tap(find.text('8').last);
    await tester.tap(find.text('.').last);
    await tester.tap(find.text('5').last);
    await tester.tap(find.text('0').last);
    await tester.pumpAndSettle();
    expect(find.text('¥38.50'), findsOneWidget);
    await tester.tap(find.text('保存账单'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 350));
    });
    await tester.pumpAndSettle();
    expect(m.entries.single.cents, 3850);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('洞察').last);
    await tester.pumpAndSettle();
    expect(find.text('支出趋势'), findsOneWidget);
    await tester.tap(find.text('资产').last);
    await tester.pumpAndSettle();
    expect(find.text('当前净资产'), findsOneWidget);
    expect(m.accountBalances.values.fold<int>(0, (s, n) => s + n), -3850);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => db.close());
    m.dispose();
  });
}
