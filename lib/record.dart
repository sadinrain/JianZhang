import 'package:flutter/material.dart';
import 'controller.dart';
import 'design.dart';
import 'models.dart';
import 'smart.dart';

class RecordPage extends StatefulWidget {
  final LedgerController controller;
  final Entry? existing;
  final String? initialType;
  final String? initialAccount;
  final PaymentDraft? draft;
  final String? suggestedCategory;
  const RecordPage(
    this.controller, {
    super.key,
    this.existing,
    this.initialType,
    this.initialAccount,
    this.draft,
    this.suggestedCategory,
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
  bool remember = false, replaceAmount = false;
  bool confirming = false;
  bool showPad = false;
  bool usingDefault = false;
  PaymentDraft? get draft => widget.draft;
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
    final d = draft;
    if (d != null) {
      type = d.type;
      amount = plainMoney(d.cents);
      replaceAmount = true;
      account = d.account(m) ?? '';
      usingDefault = account.isNotEmpty && d.actualAccount(m) == null;
      category = widget.suggestedCategory;
      note = d.shop;
      date = parseDay(d.date);
    }
  }

  void pickType(int i) {
    setState(() {
      type = types[i];
      if (usingDefault && (type == 'income' || type == 'refund')) {
        account = '';
        usingDefault = false;
      }
      category = choices.firstOrNull?.id;
      target = null;
      refund = null;
    });
  }

  void key(String k) {
    if (saving) return;
    setState(() {
      if (replaceAmount && k != 'del') amount = '0';
      replaceAmount = false;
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
        usingDefault = false;
        category = e.categoryId;
        if (draft != null) return;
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
      if (account.isEmpty) throw const FormatException('请选择账户');
      if ((type == 'expense' || type == 'income') && category == null)
        throw const FormatException('请选择分类');
      final entry = Entry(
        id: widget.existing?.id ?? draft?.id ?? newId(),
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
      );
      final d = draft;
      if (d == null) {
        await m.saveEntry(entry);
      } else {
        setState(() => confirming = true);
        final duplicate = m.entries.any(
          (e) =>
              e.date == entry.date &&
              e.cents == entry.cents &&
              e.type == entry.type,
        );
        final label = type == 'transfer'
            ? '${m.accountNames[account]} → ${m.accountNames[target] ?? "未选账户"}'
            : '${m.accountNames[account]} · ${m.categoryNames[category] ?? txnTypes[type]}';
        if (!await confirm(
              context,
              duplicate ? '同日已有同金额流水' : '确认这笔${txnTypes[type]}？',
              '${m.bookName} · ${entry.date}\n$label\n¥${money(cents)} ${entry.note}\n${duplicate ? "请检查是否已手动记录或收到另一条提醒。" : ""}',
              action: duplicate ? '仍然入账' : '确认入账',
            ) ||
            !mounted)
          return;
        setState(() => confirming = false);
        await d.confirmEntry(m, entry, remember);
        await SmartInbox.instance.refresh(d.id);
      }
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
      if (mounted)
        setState(() {
          saving = false;
          confirming = false;
        });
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
          draft != null
              ? '核对账单'
              : widget.existing != null
              ? '编辑账单'
              : '记一笔',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (draft != null)
            TextButton(
              onPressed: () => setState(() => showPad = !showPad),
              child: Text(showPad ? '收起键盘' : '改金额'),
            ),
          if (widget.existing == null && draft == null)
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
                        SmallLabel(draft == null ? '输入金额（元）' : '识别金额（元）'),
                        const SizedBox(height: 5),
                        InkWell(
                          onTap: draft == null
                              ? null
                              : () => setState(() => showPad = !showPad),
                          child: FittedBox(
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
                        ),
                        SmallLabel(
                          draft == null
                              ? '支持快速输入与连续记账'
                              : [
                                  draft!.source,
                                  if (draft!.method.isNotEmpty) draft!.method,
                                  if (usingDefault)
                                    '默认账户：${m.accountNames[account]}'
                                  else if (draft!.method.isEmpty)
                                    '请核对付款账户',
                                ].join(' · '),
                        ),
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
                  if (draft?.type == 'expense' &&
                      type == 'expense' &&
                      draft!.shop.isNotEmpty)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('记住「${draft!.shop}」的分类'),
                      value: remember,
                      onChanged: (v) => setState(() => remember = v == true),
                    ),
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
                                    setState(() {
                                      account = x.id;
                                      usingDefault = false;
                                    });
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
                  if (draft == null || showPad)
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
                      icon: saving && !confirming
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(
                        saving && !confirming
                            ? '保存中'
                            : draft == null
                            ? '保存账单'
                            : '核对并入账',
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
