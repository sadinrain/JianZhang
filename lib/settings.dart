import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'controller.dart';
import 'design.dart';
import 'files.dart';
import 'models.dart';
import 'smart_page.dart';

Future<void> accountEditor(
  BuildContext context,
  LedgerController m, {
  Account? account,
}) async {
  final name = TextEditingController(text: account?.name ?? '');
  final opening = TextEditingController(text: '0');
  String type = account?.type ?? 'bank';
  bool archived = account?.archived ?? false, busy = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, state) => AlertDialog(
        title: Text(account == null ? '新增账户' : '编辑账户'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: '账户名称'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: '账户类型'),
                items: [
                  for (final a in accountTypes.entries)
                    DropdownMenuItem(value: a.key, child: Text(a.value)),
                ],
                onChanged: account == null
                    ? (x) {
                        state(() => type = x!);
                      }
                    : null,
              ),
              if (account == null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: opening,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: '初始余额（元）',
                    helperText: '信用卡欠款请输入负数',
                  ),
                ),
              ],
              if (account != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('归档账户'),
                  subtitle: const Text('保留历史账单，不用于新的记账'),
                  value: archived,
                  onChanged: (x) => state(() => archived = x),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    try {
                      state(() => busy = true);
                      await m.saveAccount(
                        Account(
                          account?.id ?? newId(),
                          m.bookId,
                          name.text,
                          type,
                          archived,
                        ),
                        opening: account == null
                            ? parseMoney(opening.text, signed: true)
                            : 0,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted) {
                        state(() => busy = false);
                        toast(
                          ctx,
                          e is FormatException ? e.message : '保存失败：$e',
                        );
                      }
                    }
                  },
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
  name.dispose();
  opening.dispose();
}

Future<void> categoryEditor(
  BuildContext context,
  LedgerController m, {
  LedgerCategory? category,
}) async {
  final name = TextEditingController(text: category?.name ?? '');
  final order = TextEditingController(
    text: '${category?.sort ?? m.categories.length}',
  );
  String type = category?.type ?? 'expense', ico = category?.icon ?? 'more';
  bool archived = category?.archived ?? false, busy = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, state) => AlertDialog(
        title: Text(category == null ? '新增分类' : '编辑分类'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: '分类名称'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: type,
                items: const [
                  DropdownMenuItem(value: 'expense', child: Text('支出')),
                  DropdownMenuItem(value: 'income', child: Text('收入')),
                ],
                onChanged: category == null
                    ? (x) => state(() => type = x!)
                    : null,
                decoration: const InputDecoration(labelText: '类型'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: order,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '排序（数字越小越靠前）'),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final x in icons)
                    InkWell(
                      onTap: () => state(() => ico = x),
                      child: TypeIcon(x, size: 38, selected: ico == x),
                    ),
                ],
              ),
              if (category != null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('归档分类'),
                  value: archived,
                  onChanged: (x) => state(() => archived = x),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    try {
                      state(() => busy = true);
                      final n = int.tryParse(order.text);
                      if (n == null || n < 0 || n > 10000)
                        throw const FormatException('排序数字无效');
                      await m.saveCategory(
                        LedgerCategory(
                          category?.id ?? newId(),
                          m.bookId,
                          name.text,
                          type,
                          ico,
                          n,
                          archived,
                        ),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    } catch (e) {
                      if (ctx.mounted) {
                        state(() => busy = false);
                        toast(
                          ctx,
                          e is FormatException ? e.message : '保存失败：$e',
                        );
                      }
                    }
                  },
            child: const Text('保存'),
          ),
        ],
      ),
    ),
  );
  name.dispose();
  order.dispose();
}

class AccountsManager extends StatelessWidget {
  final LedgerController m;
  const AccountsManager(this.m, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: const Text('账户管理'),
      actions: [
        IconButton(
          onPressed: () => accountEditor(c, m),
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: AnimatedBuilder(
      animation: m,
      builder: (c, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final a in m.accounts)
            Card(
              child: ListTile(
                leading: TypeIcon(a.type),
                title: Text(a.name),
                subtitle: Text(
                  '${accountTypes[a.type] ?? a.type}${a.archived ? ' · 已归档' : ''}',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => accountEditor(c, m, account: a),
              ),
            ),
        ],
      ),
    ),
  );
}

class CategoriesManager extends StatelessWidget {
  final LedgerController m;
  const CategoriesManager(this.m, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(
      title: const Text('分类管理'),
      actions: [
        IconButton(
          onPressed: () => categoryEditor(c, m),
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: AnimatedBuilder(
      animation: m,
      builder: (c, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final kind in ['expense', 'income']) ...[
            SectionTitle(txnTypes[kind]!),
            for (final a in m.categories.where((x) => x.type == kind))
              Card(
                child: ListTile(
                  leading: TypeIcon(a.icon),
                  title: Text(a.name),
                  subtitle: Text('排序 ${a.sort}${a.archived ? ' · 已归档' : ''}'),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => categoryEditor(c, m, category: a),
                ),
              ),
          ],
        ],
      ),
    ),
  );
}

class SettingsPage extends StatefulWidget {
  final LedgerController m;
  const SettingsPage(this.m, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  LedgerController get m => widget.m;
  bool busy = false;
  Future<void> guarded(Future<void> Function() op) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await op();
    } catch (e) {
      if (mounted) toast(context, e is FormatException ? e.message : '操作失败：$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export(bool excel, bool anonymous) async => guarded(() async {
    final scope = await choose<String>(
      context,
      '导出时间范围',
      ['all', 'month', 'custom'],
      (s) => s == 'all'
          ? '全部流水'
          : s == 'month'
          ? '本月'
          : '自定义日期',
    );
    if (scope == null || !mounted) return;
    DateRange? range;
    if (scope == 'month') range = DateRange.forMonth(DateTime.now());
    if (scope == 'custom') {
      final r = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1900),
        lastDate: DateTime(2100),
      );
      if (r == null) return;
      range = DateRange(r.start, r.end);
    }
    final entries = range == null
        ? m.entries
        : m.entries.where((e) => range!.contains(e.date)).toList();
    final rows = billRows(
      entries,
      m.accountNames,
      m.categoryNames,
      anonymous: anonymous,
    );
    final bytes = excel ? xlsxBytes(rows) : csvBytes(rows);
    final ok = await LocalFiles.save(
      '简账-${anonymous ? '脱敏-' : ''}${day(DateTime.now())}.${excel ? 'xlsx' : 'csv'}',
      excel
          ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
          : 'text/csv',
      bytes,
    );
    if (mounted && ok) toast(context, '已导出 ${rows.length - 1} 条账单');
  });
  Future<void> backup(bool encrypted) async => guarded(() async {
    String? password;
    if (encrypted) {
      password = await inputText(
        context,
        '设置备份密码',
        hint: '至少 8 位，请妥善保管',
        obscure: true,
      );
      if (password == null) return;
      validateBackupPassword(password);
      if (!mounted) return;
      final verify = await inputText(context, '再次输入备份密码', obscure: true);
      if (verify == null) return;
      if (verify != password) throw const FormatException('两次密码不一致');
    }
    final bytes = await encodeBackup(await m.db.snapshot(), password: password);
    final ok = await LocalFiles.save(
      '简账-备份-${day(DateTime.now())}.json',
      'application/json',
      bytes,
    );
    if (mounted && ok) toast(context, encrypted ? '加密备份已保存' : '完整备份已保存');
  });
  Future<void> restore() async => guarded(() async {
    final Uint8List? bytes = await LocalFiles.open();
    if (bytes == null || !mounted) return;
    String? password;
    if (isEncryptedBackup(bytes)) {
      password = await inputText(context, '输入备份密码', obscure: true);
      if (password == null) return;
    }
    final data = await decodeBackup(bytes, password: password);
    if (!mounted) return;
    final bs = data['books'], es = data['entries'];
    if (bs is! List || es is! List) throw const FormatException('备份内容无效');
    if (!await confirm(
      context,
      '覆盖恢复全部账本？',
      '此备份包含 ${bs.length} 个账本、${es.length} 笔记录。当前全部账本、账户、分类、预算会被覆盖，请先备份当前数据。',
      action: '确认恢复',
    ))
      return;
    await m.restore(data);
    if (mounted) toast(context, '恢复成功');
  });
  Future<void> lock() async => guarded(() async {
    if (m.lock != null) {
      final old = await inputText(
        context,
        '输入当前 PIN',
        obscure: true,
        keyboard: TextInputType.number,
      );
      if (old == null) return;
      if (!await verifyPin(old, m.lock!)) throw const FormatException('PIN 错误');
      if (!mounted) return;
      final mode = await choose<String>(context, '应用锁', [
        'change',
        'off',
      ], (s) => s == 'change' ? '更改 PIN' : '关闭应用锁');
      if (mode == null) return;
      if (mode == 'off') {
        await m.setLock(null);
        return;
      }
    }
    if (!mounted) return;
    final pin = await inputText(
      context,
      '设置 6 位数字 PIN',
      obscure: true,
      keyboard: TextInputType.number,
    );
    if (pin == null) return;
    if (!RegExp(r'^\d{6}$').hasMatch(pin))
      throw const FormatException('请输入 6 位数字 PIN');
    if (!mounted) return;
    final again = await inputText(
      context,
      '再次输入 PIN',
      obscure: true,
      keyboard: TextInputType.number,
    );
    if (again == null) return;
    if (pin != again) throw const FormatException('两次 PIN 不一致');
    await m.setLock(await pinHash(pin));
    if (mounted) toast(context, '应用锁已启用');
  });
  Widget item(IconData icon, String title, String sub, VoidCallback action) =>
      ListTile(
        leading: Icon(icon, color: accent(context)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          sub,
          style: TextStyle(fontSize: 11.5, color: mutedColor(context)),
        ),
        trailing: const Icon(Icons.chevron_right, size: 18),
        enabled: !busy,
        onTap: action,
      );
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: const Text('设置')),
    body: AnimatedBuilder(
      animation: m,
      builder: (c, _) => ListView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
        children: [
          if (busy) const LinearProgressIndicator(),
          SectionTitle('账本与管理'),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                item(Icons.edit_note_rounded, '重命名账本', m.bookName, () async {
                  final name = await inputText(c, '账本名称', initial: m.bookName);
                  if (name == null) return;
                  try {
                    await m.renameBook(name);
                  } catch (e) {
                    if (c.mounted) toast(c, e.toString());
                  }
                }),
                item(Icons.book_outlined, '切换账本', m.bookName, () async {
                  final b = await choose<Book>(
                    c,
                    '切换账本',
                    m.books,
                    (b) => b.name,
                  );
                  if (b != null) await m.selectBook(b.id);
                }),
                item(Icons.add, '新建账本', '独立记录不同用途的钱', () async {
                  final s = await inputText(c, '账本名称');
                  if (s == null) return;
                  try {
                    await m.addBook(s);
                  } catch (e) {
                    if (c.mounted) toast(c, e.toString());
                  }
                }),
                item(
                  Icons.wallet_outlined,
                  '账户管理',
                  '新增、重命名、归档账户',
                  () => Navigator.push(
                    c,
                    MaterialPageRoute(builder: (_) => AccountsManager(m)),
                  ),
                ),
                item(
                  Icons.category_outlined,
                  '分类管理',
                  '图标、名称、排序和归档',
                  () => Navigator.push(
                    c,
                    MaterialPageRoute(builder: (_) => CategoriesManager(m)),
                  ),
                ),
                item(
                  Icons.pie_chart_outline,
                  '本月预算',
                  '当前 ¥${money(m.budgets[month(DateTime.now())] ?? 0)}',
                  () async {
                    final s = await inputText(
                      c,
                      '本月预算（元）',
                      initial: plainMoney(
                        m.budgets[month(DateTime.now())] ?? 0,
                      ),
                      keyboard: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    );
                    if (s == null) return;
                    try {
                      await m.setBudget(month(DateTime.now()), parseMoney(s));
                    } catch (e) {
                      if (c.mounted) toast(c, e.toString());
                    }
                  },
                ),
              ],
            ),
          ),
          const SectionTitle('智能记账'),
          Panel(
            padding: EdgeInsets.zero,
            child: item(
              Icons.document_scanner_outlined,
              '截图与支付通知',
              '逐笔核对 · 管理待确认账单与权限',
              () => openSmart(c, m),
            ),
          ),
          SectionTitle('导出与备份'),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                item(
                  Icons.table_chart_outlined,
                  '导出 CSV',
                  '当前账本，支持日期范围',
                  () => export(false, false),
                ),
                item(
                  Icons.table_view_outlined,
                  '导出 Excel',
                  '可在 Excel 或 WPS 中查看',
                  () => export(true, false),
                ),
                item(
                  Icons.privacy_tip_outlined,
                  '导出脱敏 CSV',
                  '移除账户、转入账户和备注，日期、金额与分类仍可能敏感',
                  () => export(false, true),
                ),
                item(
                  Icons.save_alt,
                  '完整 JSON 备份',
                  '明文保存所有账本、账户、分类、流水和预算',
                  () => backup(false),
                ),
                item(
                  Icons.lock_outline,
                  '加密备份',
                  'AES-GCM 加密、密码至少 8 位',
                  () => backup(true),
                ),
                item(Icons.restore, '恢复备份', '先读取、预览并确认覆盖', restore),
              ],
            ),
          ),
          SectionTitle('外观及隐私'),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                item(
                  Icons.calendar_today_outlined,
                  '日期显示',
                  ['月日（12月23日）', 'ISO（2026-12-23）', '斜杠（2026/12/23）'][m
                      .dateStyle
                      .clamp(0, 2)],
                  () async {
                    final n = await choose<int>(
                      c,
                      '日期格式',
                      [0, 1, 2],
                      (n) => [
                        '月日（12月23日）',
                        'ISO（2026-12-23）',
                        '斜杠（2026/12/23）',
                      ][n],
                    );
                    if (n != null) await m.setDateStyle(n);
                  },
                ),

                item(
                  Icons.dark_mode_outlined,
                  '主题',
                  ['跟随系统', '浅色', '深色'][m.themeMode.clamp(0, 2)],
                  () async {
                    final choice = await choose<int>(c, '主题', [
                      0,
                      1,
                      2,
                    ], (n) => ['跟随系统', '浅色', '深色'][n]);
                    if (choice != null) await m.setTheme(choice);
                  },
                ),
                item(
                  Icons.lock_outline,
                  '应用锁',
                  m.lock == null ? '未启用 · 本地 PIN' : '已启用 · 本地 PIN',
                  lock,
                ),
                item(
                  Icons.info_outline,
                  '关于简账',
                  '版本 1.1.1 · 完全离线',
                  () => showDialog<void>(
                    context: c,
                    builder: (ctx) => const AlertDialog(
                      title: Text('简账'),
                      content: Text(
                        '本机账本已加密，密钥由 Android 系统保护。PIN 用于界面访问控制。换机或卸载前请先创建加密备份并妥善保管密码。',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
