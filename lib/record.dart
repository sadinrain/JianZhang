import 'package:flutter/material.dart';
import 'controller.dart';
import 'design.dart';
import 'models.dart';

class RecordPage extends StatefulWidget {
  final LedgerController controller;
  final Entry? existing;
  final String? initialType;
  final String? initialAccount;
  const RecordPage(
    this.controller, {
    super.key,
    this.existing,
    this.initialType,
    this.initialAccount,
  });
  @override
  State<RecordPage> createState() => _RecordPageState();
}

class _RecordPageState extends State<RecordPage> {
  LedgerController get m => widget.controller;
  late String type, amount, account, note;
  String? category, target, refund;
  late DateTime date;
  bool continuous = false, saving = false;
  final types = ['expense', 'income', 'transfer', 'refund'];
  List<LedgerCategory> get choices => m.categories
      .where(
        (c) =>
            c.type == (type == 'income' ? 'income' : 'expense') &&
            (!c.archived || c.id == category),
      )
      .toList();
  List<Account> get active => m.accounts
      .where((a) => !a.archived || a.id == account || a.id == target)
      .toList();
  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    type = e?.type == 'opening'
        ? 'opening'
        : e?.type ?? widget.initialType ?? 'expense';
    amount = e == null ? '0' : plainMoney(e.cents);
    account =
        e?.accountId ??
        widget.initialAccount ??
        m.accounts
            .where((a) => !a.archived && a.name == '微信')
            .firstOrNull
            ?.id ??
        m.accounts.where((a) => !a.archived).firstOrNull?.id ??
        '';
    note = e?.note ?? '';
    category = e?.categoryId;
    target = e?.targetId;
    refund = e?.refundOf;
    date = e == null ? DateTime.now() : parseDay(e.date);
    category ??= choices.firstOrNull?.id;
  }

  void pickType(int i) {
    setState(() {
      type = types[i];
      category = choices.firstOrNull?.id;
      target = null;
      refund = null;
    });
  }

  void key(String k) {
    if (saving) return;
    setState(() {
      if (k == 'del') {
        amount = amount.length > 1
            ? amount.substring(0, amount.length - 1)
            : '0';
        if (amount == '-') amount = '0';
      } else if (k == '.') {
        if (!amount.contains('.')) amount += '.';
      } else if (amount == '0') {
        amount = k;
      } else if (amount.length < 13 &&
          (!amount.contains('.') || amount.split('.').last.length < 2)) {
        amount += k;
      }
    });
  }

  Future<void> chooseRefund() async {
    final list = m.entries.where((e) => e.type == 'expense').toList();
    final e = await choose<Entry>(
      context,
      '选择原支出账单',
      list,
      (e) =>
          '${e.date} ${e.note.isEmpty ? m.categoryNames[e.categoryId] ?? '支出' : e.note} ¥${money(e.cents)}',
    );
    if (e != null && mounted)
      setState(() {
        refund = e.id;
        account = e.accountId;
        category = e.categoryId;
        date = DateTime.now().isBefore(parseDay(e.date))
            ? parseDay(e.date)
            : DateTime.now();
        amount = plainMoney(
          e.cents -
              m.entries
                  .where(
                    (r) => r.refundOf == e.id && r.id != widget.existing?.id,
                  )
                  .fold<int>(0, (s, r) => s + r.cents),
        );
      });
  }

  Future<void> save() async {
    if (saving) return;
    try {
      setState(() => saving = true);
      final cents = parseMoney(amount, signed: type == 'opening');
      if (cents == 0) throw const FormatException('请输入非零金额');
      await m.saveEntry(
        Entry(
          id: widget.existing?.id ?? newId(),
          bookId: m.bookId,
          type: type,
          date: day(date),
          accountId: account,
          cents: cents,
          note: note,
          categoryId: ['expense', 'income', 'refund'].contains(type)
              ? category
              : null,
          targetId: type == 'transfer' ? target : null,
          refundOf: type == 'refund' ? refund : null,
        ),
      );
      if (!mounted) return;
      if (continuous && widget.existing == null) {
        setState(() {
          amount = '0';
          note = '';
          refund = null;
        });
        toast(context, '已保存，可以继续记账');
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) toast(context, e is FormatException ? e.message : '保存失败：$e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget row(
    IconData ico,
    String label,
    String value,
    VoidCallback? action,
  ) => InkWell(
    onTap: action,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
      child: Row(
        children: [
          Icon(ico, size: 20, color: mutedColor(context)),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: mutedColor(context))),
          const Spacer(),
          Flexible(
            child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (action != null) const Icon(Icons.chevron_right_rounded, size: 18),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext c) {
    final canChoose = type == 'expense' || type == 'income';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(c),
        ),
        title: Text(
          widget.existing != null ? '编辑账单' : '记一笔',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (widget.existing == null)
            TextButton(
              onPressed: () => setState(() => continuous = !continuous),
              child: Text(continuous ? '连续记账 ✓' : '连续记账'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
                children: [
                  if (type != 'opening')
                    SegmentBar(
                      types.map((t) => txnTypes[t]!).toList(),
                      types.indexOf(type),
                      pickType,
                    )
                  else
                    const Center(child: Text('初始余额')),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(
                      children: [
                        const SmallLabel('输入金额（元）'),
                        const SizedBox(height: 5),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '¥$amount',
                            style: TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.8,
                              color: fg(c),
                            ),
                          ),
                        ),
                        const SmallLabel('支持快速输入与连续记账'),
                      ],
                    ),
                  ),
                  if (canChoose) ...[
                    Row(
                      children: [
                        Text('选择分类', style: Theme.of(c).textTheme.titleMedium),
                        const Spacer(),
                        TextButton(
                          onPressed: () async {
                            final x = await choose<LedgerCategory>(
                              c,
                              '全部分类',
                              choices,
                              (x) => x.name,
                            );
                            if (x != null && mounted)
                              setState(() => category = x.id);
                          },
                          child: const Text('全部分类'),
                        ),
                      ],
                    ),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: choices.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisExtent: 72,
                            crossAxisSpacing: 7,
                            mainAxisSpacing: 6,
                          ),
                      itemBuilder: (ctx, i) {
                        final x = choices[i];
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() => category = x.id),
                          child: Column(
                            children: [
                              TypeIcon(
                                x.icon,
                                size: 46,
                                selected: category == x.id,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                x.name,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: category == x.id
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  if (type == 'refund')
                    Panel(
                      child: row(
                        Icons.receipt_long_outlined,
                        '原账单',
                        refund == null
                            ? '选择原支出'
                            : m.entries
                                      .where((e) => e.id == refund)
                                      .firstOrNull
                                      ?.note
                                      .isNotEmpty ==
                                  true
                            ? m.entries.firstWhere((e) => e.id == refund).note
                            : '已选择账单',
                        chooseRefund,
                      ),
                    ),
                  const SizedBox(height: 12),
                  Panel(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 3,
                    ),
                    child: Column(
                      children: [
                        row(
                          Icons.account_balance_wallet_outlined,
                          type == 'transfer' ? '转出账户' : '账户',
                          m.accountNames[account] ?? '请选择',
                          type == 'refund'
                              ? null
                              : () async {
                                  final x = await choose<Account>(
                                    c,
                                    '选择账户',
                                    active,
                                    (x) => x.name,
                                  );
                                  if (x != null && mounted)
                                    setState(() => account = x.id);
                                },
                        ),
                        if (type == 'transfer') ...[
                          Divider(height: 1, color: border(c)),
                          row(
                            Icons.swap_horiz_rounded,
                            '转入账户',
                            m.accountNames[target] ?? '请选择',
                            () async {
                              final x = await choose<Account>(
                                c,
                                '转入账户',
                                active.where((x) => x.id != account).toList(),
                                (x) => x.name,
                              );
                              if (x != null && mounted)
                                setState(() => target = x.id);
                            },
                          ),
                        ],
                        Divider(height: 1, color: border(c)),
                        row(
                          Icons.calendar_today_outlined,
                          '日期',
                          day(date) == day(DateTime.now())
                              ? '今天 ${date.month}月${date.day}日'
                              : day(date),
                          () async {
                            final d = await showDatePicker(
                              context: c,
                              initialDate: date,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2100),
                            );
                            if (d != null && mounted) setState(() => date = d);
                          },
                        ),
                        Divider(height: 1, color: border(c)),
                        row(
                          Icons.notes_rounded,
                          '备注',
                          note.isEmpty ? '添加备注' : note,
                          () async {
                            final n = await inputText(c, '备注', initial: note);
                            if (n != null && mounted) setState(() => note = n);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 5, 22, 10),
              child: Column(
                children: [
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisExtent: 44,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 7,
                        ),
                    itemCount: 12,
                    itemBuilder: (context, i) {
                      final k = [
                        '1',
                        '2',
                        '3',
                        '4',
                        '5',
                        '6',
                        '7',
                        '8',
                        '9',
                        '.',
                        '0',
                        'del',
                      ][i];
                      return Material(
                        color: surface(c),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: border(c)),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => key(k),
                          child: Center(
                            child: k == 'del'
                                ? const Icon(Icons.backspace_outlined)
                                : Text(
                                    k,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: saving ? null : save,
                      icon: saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(
                        saving ? '保存中' : '保存账单',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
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
}
