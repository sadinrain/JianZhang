import 'package:flutter/material.dart';
import 'controller.dart';
import 'design.dart';
import 'models.dart';
import 'record.dart';
import 'smart.dart';

Future<void> reviewPayment(
  BuildContext context,
  LedgerController m,
  PaymentDraft d,
) async {
  if (!m.accounts.any((a) => !a.archived)) {
    toast(context, '请先在资产中添加可用账户，草稿已保留');
    return;
  }
  final category = await d.category(m);
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => RecordPage(m, draft: d, suggestedCategory: category),
    ),
  );
}

void openSmart(BuildContext context, LedgerController m) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => SmartPage(m)));
}

class SmartButton extends StatelessWidget {
  final LedgerController m;
  const SmartButton(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final inbox = SmartInbox.instance;
    return ListenableBuilder(
      listenable: inbox,
      builder: (c, _) => Badge(
        isLabelVisible:
            inbox.rows.isNotEmpty || inbox.failed || inbox.error != null,
        label: Text(inbox.rows.isEmpty ? '!' : '${inbox.rows.length}'),
        child: IconBox(
          Icons.document_scanner_outlined,
          tooltip: '智能记账',
          onTap: () => openSmart(c, m),
        ),
      ),
    );
  }
}

class SmartPage extends StatelessWidget {
  final LedgerController m;
  const SmartPage(this.m, {super.key});
  @override
  Widget build(BuildContext context) {
    final inbox = SmartInbox.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('智能记账')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: inbox,
          builder: (c, _) {
            final duplicates = <(String, int, String)>{};
            final keys = <(String, int, String)>{};
            for (final d in inbox.rows) {
              final key = (d.date, d.cents, d.type);
              if (!keys.add(key)) duplicates.add(key);
            }
            for (final e in m.entries) {
              duplicates.add((e.date, e.cents, e.type));
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
              children: [
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('截图记账', style: Theme.of(c).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      const Text('在支付截图上点分享，选择简账。也可以从这里选图。识别在本机完成，不保存原图。'),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: inbox.reading
                            ? null
                            : () => inbox.action('image'),
                        icon: const Icon(Icons.image_outlined),
                        label: Text(inbox.reading ? '正在识别…' : '选择支付截图'),
                      ),
                    ],
                  ),
                ),
                if (inbox.error != null)
                  ListTile(
                    title: Text(inbox.error!),
                    trailing: TextButton(
                      onPressed: () => inbox.refresh(),
                      child: const Text('重试'),
                    ),
                  ),
                if (inbox.failed)
                  ListTile(
                    title: const Text('部分提醒未保存，请检查可用空间及待确认数量（上限 500 笔）'),
                    trailing: TextButton(
                      onPressed: () => inbox.action('toggle', 'failed', false),
                      child: const Text('知道了'),
                    ),
                  ),
                SectionTitle(
                  '待确认 · ${inbox.rows.length}',
                  subtitle: '核对后记入「${m.bookName}」',
                ),
                if (inbox.rows.isEmpty)
                  const Panel(child: SmallLabel('暂无待确认账单。识别结果不会自动入账。')),
                for (final d in inbox.rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Panel(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        title: Text(
                          '${d.shop.isEmpty ? d.source : d.shop}  ¥${money(d.cents)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${d.date} · ${d.source} · ${txnTypes[d.type]}${duplicates.contains((d.date, d.cents, d.type)) ? " · 疑似重复" : ""}',
                        ),
                        onTap: () => reviewPayment(c, m, d),
                        trailing: TextButton(
                          onPressed: () async {
                            if (await confirm(
                              c,
                              '忽略这笔提醒？',
                              '只移除待确认记录，不改变账本。',
                              action: '忽略',
                            ))
                              await inbox.refresh(d.id);
                          },
                          child: const Text('忽略'),
                        ),
                      ),
                    ),
                  ),
                const SectionTitle('支付通知'),
                Panel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.account_balance_wallet_outlined,
                      color: accent(c),
                    ),
                    title: const Text('默认付款账户'),
                    subtitle: const Text('无法识别实际账户时，按应用选用'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      c,
                      MaterialPageRoute(builder: (_) => PaymentDefaultsPage(m)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text('识别消费通知'),
                        subtitle: const Text('默认关闭，只处理勾选来源。每笔都需要你确认。'),
                        value: inbox.listen,
                        onChanged: (value) async {
                          if (value &&
                              !await confirm(
                                c,
                                '开启通知识别？',
                                '系统通知使用权能接触其他应用通知。简账只解析选中来源的支付提醒，提取的字段在本机加密保存。关闭后可在系统中撤销权限。',
                                action: '开启',
                              ))
                            return;
                          await inbox.action('toggle', 'listen', value);
                        },
                      ),
                      if (inbox.listen) ...[
                        for (final source in inbox.sources.entries)
                          CheckboxListTile(
                            title: Text(source.value),
                            value: inbox.allowed.contains(source.key),
                            onChanged: (v) =>
                                inbox.action('toggle', source.key, v),
                          ),
                        if (inbox.allowed.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(8),
                            child: SmallLabel('请至少选择一个支付来源'),
                          ),
                      ],
                      if (inbox.listen || inbox.access)
                        ListTile(
                          title: const Text('系统通知使用权'),
                          subtitle: Text(
                            inbox.access ? '已授权 · 点此管理或撤销' : '未授权，无法接收消费通知',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => inbox.action('access'),
                        ),
                      if (inbox.listen)
                        ListTile(
                          title: const Text('发送记账提醒'),
                          subtitle: Text(
                            inbox.alerts ? '已允许' : '未允许，仍可在待确认列表查看',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => inbox.action('alerts'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const SmallLabel(
                  '仅能识别含金额的部分支付通知。若支付应用隐藏详情或未发送通知，请使用截图。草稿独立于账本，不随备份迁移。',
                ),
                TextButton(
                  onPressed: () async {
                    if (!await confirm(
                      c,
                      '清除本账本的商户分类记忆？',
                      '已保存的账单不会改变。',
                      action: '清除',
                    ))
                      return;
                    final prefix = 'smart:${m.bookId}:';
                    await m.db.exec(
                      'DELETE FROM prefs WHERE substr(key,1,?)=?',
                      [prefix.length, prefix],
                    );
                    if (c.mounted) toast(c, '已清除分类记忆');
                  },
                  child: const Text('清除商户分类记忆'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class PaymentDefaultsPage extends StatelessWidget {
  final LedgerController m;
  const PaymentDefaultsPage(this.m, {super.key});

  Future<void> select(BuildContext c, String source) async {
    final options = {
      '': '手动选择',
      for (final a in m.accounts)
        if (!a.archived) a.id: a.name,
    };
    final id = await choose<String>(
      c,
      '$source · 默认付款账户',
      options.keys.toList(),
      (k) => options[k]!,
    );
    if (id == null || !c.mounted) return;
    try {
      await m.setPaymentDefault(source, id);
    } catch (_) {
      if (c.mounted) toast(c, '无法保存，请检查账户后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final inbox = SmartInbox.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('默认付款账户')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([m, inbox]),
          builder: (c, _) => ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: [
              SectionTitle(m.bookName, subtitle: '优先使用通知中的实际付款账户'),
              Panel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    if (inbox.sources.isEmpty)
                      const ListTile(title: Text('暂时无法获取支付应用')),
                    for (final source in inbox.sources.values)
                      ListTile(
                        title: Text(source),
                        subtitle: Text(
                          m.defaultPaymentAccount(source)?.name ?? '手动选择',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => select(c, source),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const SmallLabel(
                '未设置时使用同名的可用账户。选择「手动选择」可关闭该应用的默认账户。此设置只影响当前账本的支出和转出通知，不改变已有流水。',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
