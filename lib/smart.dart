import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'controller.dart';
import 'models.dart';

class PaymentDraft {
  final String id, source, date, type, shop, method;
  final int cents;
  PaymentDraft(Map<String, dynamic> row)
    : id = row['id'],
      source = row['source'],
      date = row['date'],
      type = row['type'],
      shop = row['shop'],
      method = row['method'],
      cents = row['cents'];

  String ruleKey(String book) => 'smart:$book:$type:$shop';
  String? account(LedgerController m) => actualAccount(m) ?? fallbackAccount(m);

  String? fallbackAccount(LedgerController m) {
    if (source == '截图' || (type != 'expense' && type != 'transfer'))
      return null;
    return m.defaultPaymentAccount(source)?.id;
  }

  String? actualAccount(LedgerController m) {
    if (method.isEmpty) return null;
    final label = switch (method) {
      '零钱' || '微信零钱' || '零钱支付' => '微信',
      '支付宝余额' => '支付宝',
      '余额' when source == '支付宝' => '支付宝',
      _ => method,
    };
    final exact = m.accounts
        .where((a) => !a.archived && a.name == label)
        .firstOrNull;
    if (exact != null) return exact.id;
    final matches = m.accounts.where(
      (a) =>
          !a.archived &&
          a.name.length >= 3 &&
          !accountTypes.values.contains(a.name) &&
          label.contains(a.name),
    );
    return matches.length == 1 ? matches.single.id : null;
  }

  Future<String?> category(LedgerController m) async {
    if (shop.isEmpty || type != 'expense') return null;
    final saved = await m.db.pref(ruleKey(m.bookId));
    final options = m.categories.where((c) => !c.archived && c.type == type);
    if (options.any((c) => c.id == saved)) return saved;
    for (final item in const {
      '餐饮': '餐饮|餐厅|外卖|咖啡|星巴克|饿了么|茶饮|奶茶|饭店|麦当劳|肯德基|面馆',
      '交通': '出行|滴滴|交通|地铁|公交|打车|铁路|停车|加油',
      '健康': '药房|药店|医院|医疗',
      '学习': '书店|教育|培训|课程',
      '居住': '物业|电网|水费|电费|燃气',
      '娱乐': '游戏|电影|音乐|steam',
      '购物': '淘宝|京东|拼多多|超市|商场|便利店|百货',
    }.entries) {
      if (RegExp(item.value, caseSensitive: false).hasMatch(shop)) {
        return options.where((c) => c.name == item.key).firstOrNull?.id;
      }
    }
    return null;
  }

  Future<void> confirmEntry(LedgerController m, Entry e, bool remember) async {
    if (e.id != id || e.bookId != m.bookId || !id.startsWith('draft-'))
      throw const FormatException('请重新打开待确认账单');
    await m.db.transaction(() async {
      if ((await m.db.rows('SELECT id FROM entries WHERE id=?', [
        id,
      ])).isNotEmpty) {
        throw const FormatException('这笔已入账，请在待确认列表中忽略');
      }
      await m.db.putEntry(e);
      if (remember && shop.isNotEmpty && type == 'expense' && e.type == type) {
        await m.db.setPref(ruleKey(m.bookId), e.categoryId);
      }
    });
    await m.reload();
  }
}

class SmartInbox extends ChangeNotifier with WidgetsBindingObserver {
  static final instance = SmartInbox();
  static const channel = MethodChannel('com.jianzhang.ledger/smart');
  List<PaymentDraft> rows = [];
  Map<String, String> sources = {};
  Set<String> allowed = {};
  bool listen = false,
      access = false,
      alerts = false,
      reading = false,
      failed = false;
  String? error;
  void Function(String? id, String? message)? onOpen;
  void start(void Function(String?, String?) open) {
    onOpen = open;
    WidgetsBinding.instance.addObserver(this);
    channel.setMethodCallHandler((_) => refresh());
    refresh();
  }

  void stop() {
    channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    onOpen = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  Future<void> refresh([String? remove]) async {
    try {
      final data = await channel.invokeMapMethod<String, dynamic>(
        remove == null ? 'state' : 'remove',
        remove,
      );
      if (data == null) return;
      rows = (jsonDecode(data['rows']) as List).reversed
          .map((v) => PaymentDraft(v))
          .toList();
      sources = Map<String, String>.from(data['sources']);
      allowed = Set<String>.from(data['allowed']);
      listen = data['listen'];
      access = data['access'];
      alerts = data['alerts'];
      reading = data['reading'];
      failed = data['failed'];
      error = null;
      notifyListeners();
      if (data['review'] != null || data['notice'] != null)
        onOpen?.call(data['review'], data['notice']);
    } on MissingPluginException {
      return;
    } on PlatformException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }

  Future<void> action(String method, [String? key, bool? value]) async {
    try {
      await channel.invokeMethod<void>(method, {'key': key, 'value': value});
      await refresh();
    } on PlatformException catch (e) {
      error = e.message;
      notifyListeners();
    }
  }
}
