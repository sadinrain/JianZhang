import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'assets.dart';
import 'controller.dart';
import 'database.dart';
import 'design.dart';
import 'files.dart';
import 'models.dart';
import 'record.dart';
import 'screens.dart';
import 'settings.dart';
import 'smart.dart';
import 'smart_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final db = await LedgerDatabase.open();
    final m = LedgerController(db);
    await m.init();
    runApp(LedgerApp(m));
  } catch (_) {
    runApp(const MaterialApp(home: _StorageError()));
  }
}

class _StorageError extends StatelessWidget {
  const _StorageError();
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text(
            '无法打开本地账本。请勿清除数据或卸载应用。请确认设备已解锁、存储空间充足，再重新打开简账。若仍无法打开，请保留原数据并联系维护者。',
          ),
        ),
      ),
    ),
  );
}

class LedgerApp extends StatelessWidget {
  final LedgerController m;
  const LedgerApp(this.m, {super.key});
  @override
  Widget build(BuildContext c) => AnimatedBuilder(
    animation: m,
    builder: (context, _) => MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '简账',
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ledgerTheme(false),
      darkTheme: ledgerTheme(true),
      themeMode: switch (m.themeMode) {
        1 => ThemeMode.light,
        2 => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      builder: (context, child) =>
          LockGate(m, child ?? const SizedBox.shrink()),
      home: LedgerHome(m),
    ),
  );
}

class LockGate extends StatefulWidget {
  final LedgerController m;
  final Widget child;
  const LockGate(this.m, this.child, {super.key});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  LedgerController get m => widget.m;
  bool locked = false, checking = false;
  int fail = 0;
  DateTime? until;
  final controller = TextEditingController();
  @override
  void initState() {
    super.initState();
    locked = m.lock != null;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && m.lock != null && mounted) {
      setState(() {
        locked = true;
        controller.clear();
      });
    }
  }

  Future<void> unlock() async {
    if (checking) return;
    if (until != null && DateTime.now().isBefore(until!)) {
      toast(context, '请稍候再试');
      return;
    }
    setState(() => checking = true);
    final pin = m.lock;
    bool ok = false;
    try {
      ok = pin == null || await verifyPin(controller.text, pin);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      checking = false;
      if (ok) {
        locked = false;
        fail = 0;
        controller.clear();
      } else {
        fail++;
        controller.clear();
        if (fail >= 5) {
          until = DateTime.now().add(const Duration(seconds: 30));
          fail = 0;
        }
        toast(context, 'PIN 错误');
      }
    });
  }

  @override
  Widget build(BuildContext c) {
    final active = locked && m.lock != null;
    return Stack(
      children: [
        Offstage(
          offstage: active,
          child: ExcludeFocus(
            excluding: active,
            child: TickerMode(enabled: !active, child: widget.child),
          ),
        ),
        if (active)
          Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline, size: 48, color: accent(c)),
                      const SizedBox(height: 18),
                      const Text(
                        '简账已锁定',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: controller,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 6,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(labelText: '6 位 PIN'),
                        onSubmitted: (_) => unlock(),
                      ),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: checking ? null : unlock,
                        child: Text(checking ? '验证中' : '解锁'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class LedgerHome extends StatefulWidget {
  final LedgerController m;
  const LedgerHome(this.m, {super.key});
  @override
  State<LedgerHome> createState() => _LedgerHomeState();
}

class _LedgerHomeState extends State<LedgerHome> {
  LedgerController get m => widget.m;
  @override
  void initState() {
    super.initState();
    SmartInbox.instance.start((id, message) {
      if (!mounted) return;
      if (message != null) toast(context, message);
      if (id == null) return;
      final draft = SmartInbox.instance.rows
          .where((d) => d.id == id)
          .firstOrNull;
      if (draft != null) reviewPayment(context, m, draft);
    });
  }

  @override
  void dispose() {
    SmartInbox.instance.stop();
    super.dispose();
  }

  int page = 0;
  void settings() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => SettingsPage(m)),
  );
  Future<void> record({String? type, Entry? e}) async {
    if (m.accounts.where((a) => !a.archived).isEmpty && e == null) {
      toast(context, '请先新增账户');
      await accountEditor(context, m);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecordPage(m, existing: e, initialType: type),
      ),
    );
  }

  void entryDetail(Entry e) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                txnTypes[e.type]!,
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Text(
                '¥${money(e.cents)}',
                style: const TextStyle(
                  fontSize: 35,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SmallLabel('${e.date} · ${m.accountNames[e.accountId] ?? ''}'),
              if (e.note.isNotEmpty)
                Padding(padding: const EdgeInsets.all(8), child: Text(e.note)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await record(e: e);
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('编辑'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        if (!await confirm(
                          context,
                          '删除这笔账单？',
                          '删除后会同步调整账户余额和统计。',
                          action: '删除',
                        ))
                          return;
                        try {
                          await m.deleteEntry(e);
                          if (mounted) toast(context, '已删除');
                        } catch (x) {
                          if (mounted)
                            toast(
                              context,
                              x is FormatException ? x.message : x.toString(),
                            );
                        }
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('删除'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    if (m.loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (m.error != null) return const _StorageError();
    final views = [
      LedgerPage(m, settings, entryDetail, () => record()),
      InsightsPage(m, entryDetail),
      AssetsPage(m, settings, () => record(type: 'transfer'), entryDetail),
    ];
    final labels = ['流水', '洞察', '资产'];
    final navIcons = [
      Icons.receipt_long_outlined,
      Icons.bar_chart_rounded,
      Icons.account_balance_wallet_outlined,
    ];
    return AnimatedBuilder(
      animation: m,
      builder: (c, _) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ListenableBuilder(
                listenable: SmartInbox.instance,
                builder: (c, _) => SmartInbox.instance.reading
                    ? const Column(
                        children: [
                          LinearProgressIndicator(),
                          Text('正在本机识别截图…'),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              Expanded(
                child: IndexedStack(index: page, children: views),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.center,
                  child: FilledButton.icon(
                    onPressed: () => record(),
                    style: FilledButton.styleFrom(
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 10,
                      ),
                      minimumSize: const Size(112, 42),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.add, size: 22),
                    label: const Text(
                      '记一笔',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  radius: 22,
                  child: Row(
                    children: [
                      for (final i in [0, 1, 2])
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => setState(() => page = i),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 52,
                                  height: 31,
                                  decoration: BoxDecoration(
                                    color: page == i
                                        ? Theme.of(
                                            c,
                                          ).colorScheme.secondaryContainer
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Icon(
                                    navIcons[i],
                                    color: page == i
                                        ? accent(c)
                                        : mutedColor(c),
                                    size: 23,
                                  ),
                                ),
                                Text(
                                  labels[i],
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: page == i
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: page == i
                                        ? accent(c)
                                        : mutedColor(c),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
