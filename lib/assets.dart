import 'package:flutter/material.dart';
import 'controller.dart';
import 'design.dart';
import 'models.dart';
import 'screens.dart';
import 'settings.dart';

class AssetsPage extends StatelessWidget {
  final LedgerController m;
  final VoidCallback settings;
  final VoidCallback transfer;
  final ValueChanged<Entry> openEntry;
  const AssetsPage(
    this.m,
    this.settings,
    this.transfer,
    this.openEntry, {
    super.key,
  });
  void accountDetail(BuildContext context, Account a) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          appBar: AppBar(
            title: Text(a.name),
            actions: [
              IconButton(
                onPressed: () => accountEditor(c, m, account: a),
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          body: AnimatedBuilder(
            animation: m,
            builder: (c, _) => ListView(
              padding: const EdgeInsets.all(20),
              children: [
                HeroCard(
                  label: '账户余额',
                  badge: accountTypes[a.type] ?? a.type,
                  cents: m.accountBalances[a.id] ?? 0,
                  label1: '流入',
                  cents1: m.entries
                      .where((e) => e.accountId == a.id || e.targetId == a.id)
                      .expand(journal)
                      .where((p) => p.accountId == a.id && p.cents > 0)
                      .fold(0, (s, p) => s + p.cents),
                  label2: '流出',
                  cents2: -m.entries
                      .where((e) => e.accountId == a.id || e.targetId == a.id)
                      .expand(journal)
                      .where((p) => p.accountId == a.id && p.cents < 0)
                      .fold(0, (s, p) => s + p.cents),
                ),
                const SectionTitle('账户流水'),
                for (final e in m.entries.where(
                  (e) => e.accountId == a.id || e.targetId == a.id,
                ))
                  Panel(
                    padding: EdgeInsets.zero,
                    child: TransactionTile(e, m, () => openEntry(e)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final bal = m.accountBalances;
    final assets = m.accounts.fold<int>(
      0,
      (s, a) => s + ((bal[a.id] ?? 0) > 0 ? (bal[a.id] ?? 0) : 0),
    );
    final debts = -m.accounts.fold<int>(
      0,
      (s, a) => s + ((bal[a.id] ?? 0) < 0 ? (bal[a.id] ?? 0) : 0),
    );
    final acc = m.accounts.where((a) => !a.liability && !a.archived).toList(),
        liab = m.accounts.where((a) => a.liability && !a.archived).toList();
    Widget tile(Account a) => InkWell(
      onTap: () => accountDetail(c, a),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        child: Row(
          children: [
            TypeIcon(a.name == '微信' ? 'wechat' : a.type),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SmallLabel(
                    a.type == 'bank'
                        ? '储蓄账户'
                        : a.type == 'cash'
                        ? '现金账户'
                        : accountTypes[a.type] ?? a.type,
                  ),
                ],
              ),
            ),
            Text(
              '¥${money(bal[a.id] ?? 0)}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const Icon(Icons.chevron_right, size: 17),
          ],
        ),
      ),
    );
    Widget action(IconData ico, String label, VoidCallback cb) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: cb,
        child: Panel(
          padding: const EdgeInsets.symmetric(vertical: 9),
          radius: 17,
          child: Column(
            children: [
              Icon(ico, color: accent(c)),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(fontSize: 11.5, color: accent(c))),
            ],
          ),
        ),
      ),
    );
    Widget list(List<Account> a) => Panel(
      padding: EdgeInsets.zero,
      radius: 18,
      child: Column(
        children: [
          for (final item in a.indexed) ...[
            if (item.$1 > 0)
              Divider(height: 1, indent: 67, endIndent: 10, color: border(c)),
            tile(item.$2),
          ],
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
      children: [
        PageHeader(
          '资产',
          '掌握自己的钱',
          actions: [
            IconBox(Icons.settings_outlined, onTap: settings, tooltip: '设置'),
          ],
        ),
        HeroCard(
          label: '当前净资产',
          badge: '人民币 CNY',
          cents: assets - debts,
          label1: '资产合计',
          cents1: assets,
          label2: '负债合计',
          cents2: debts,
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            action(Icons.swap_horiz_rounded, '账户转账', transfer),
            const SizedBox(width: 8),
            action(Icons.add, '新增账户', () => accountEditor(c, m)),
            const SizedBox(width: 8),
            action(
              Icons.list_alt_outlined,
              '资产明细',
              () => Navigator.push(
                c,
                MaterialPageRoute(builder: (_) => AccountsManager(m)),
              ),
            ),
          ],
        ),
        SectionTitle(
          '我的账户',
          subtitle: '${acc.length} 个资金账户',
          trailing: TextButton(
            onPressed: () => Navigator.push(
              c,
              MaterialPageRoute(builder: (_) => AccountsManager(m)),
            ),
            child: const Text('管理 ›'),
          ),
        ),
        if (acc.isEmpty)
          Panel(
            child: TextButton(
              onPressed: () => accountEditor(c, m),
              child: const Text('添加资金账户'),
            ),
          )
        else
          list(acc),
        SectionTitle('负债账户', trailing: SmallLabel('合计 ¥${money(debts)}')),
        if (liab.isNotEmpty) list(liab),
        const SizedBox(height: 8),
        Panel(
          child: InkWell(
            onTap: () => accountEditor(c, m),
            child: Row(
              children: [
                Icon(Icons.credit_card_outlined, size: 26, color: accent(c)),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '添加信用卡',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      SmallLabel('记录还款、欠款及账单'),
                    ],
                  ),
                ),
                Icon(Icons.add, color: accent(c)),
              ],
            ),
          ),
        ),
        if (m.accounts.any((a) => a.archived)) ...[
          SectionTitle('已归档账户', subtitle: '余额仍计入净资产'),
          list(m.accounts.where((a) => a.archived).toList()),
        ],
      ],
    );
  }
}
