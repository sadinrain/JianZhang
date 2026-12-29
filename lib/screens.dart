import 'dart:ui' show FontFeature;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'controller.dart';
import 'design.dart';
import 'models.dart';
import 'smart_page.dart';

part 'calendar.dart';

Widget amountText(
  BuildContext c,
  int n, {
  bool signed = false,
  bool green = false,
}) => Text(
  '${signed && n > 0 ? '+' : ''}${money(n)}',
  style: TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: green ? positive : fg(c),
    fontFeatures: const [FontFeature.tabularFigures()],
  ),
);

class TransactionTile extends StatelessWidget {
  final Entry e;
  final LedgerController m;
  final VoidCallback onTap;
  const TransactionTile(this.e, this.m, this.onTap, {super.key});
  @override
  Widget build(BuildContext c) {
    final cat = m.categories.where((c) => c.id == e.categoryId).firstOrNull;
    final isIncome = e.type == 'income' || e.type == 'refund';
    final name = e.note.isEmpty
        ? (e.type == 'transfer'
              ? '账户转账'
              : e.type == 'opening'
              ? '初始余额'
              : cat?.name ?? txnTypes[e.type] ?? '账单')
        : e.note;
    final info = e.type == 'transfer'
        ? '${m.accountNames[e.accountId] ?? ''} → ${m.accountNames[e.targetId] ?? ''}'
        : '${e.type == 'opening'
              ? '初始余额'
              : e.type == 'refund'
              ? '退款'
              : cat?.name ?? txnTypes[e.type]} · ${m.accountNames[e.accountId] ?? ''}';
    final n = e.type == 'expense' ? -e.cents : e.cents;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            TypeIcon(
              e.type == 'transfer'
                  ? 'transfer'
                  : e.type == 'opening'
                  ? 'bank'
                  : cat?.icon ?? 'income',
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    info,
                    style: TextStyle(fontSize: 11.5, color: mutedColor(c)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            amountText(c, n, signed: isIncome, green: isIncome),
          ],
        ),
      ),
    );
  }
}

class LedgerPage extends StatefulWidget {
  final LedgerController m;
  final ValueChanged<Entry> openEntry;
  final VoidCallback record;
  const LedgerPage(this.m, this.openEntry, this.record, {super.key});
  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  DateTime selected = DateTime.now();
  DateTime? exact;
  String query = '', filter = 'all';
  bool search = false;
  void resetFilters() => setState(() {
    exact = null;
    filter = 'all';
    query = '';
    search = false;
  });

  LedgerController get m => widget.m;
  Future<void> pickMonth() async {
    final d = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: '选择月份中的任意日期',
    );
    if (d != null && mounted)
      setState(() {
        selected = d;
        exact = null;
      });
  }

  Future<void> pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: exact ?? selected,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (d != null && mounted)
      setState(() {
        exact = d;
        selected = d;
      });
  }

  @override
  Widget build(BuildContext c) {
    final monthly = m.entries
            .where((e) => month(selected) == e.date.substring(0, 7))
            .toList(),
        t = totals(monthly);
    final keyword = query.toLowerCase();
    final visible = monthly
        .where(
          (e) =>
              (exact == null || e.date == day(exact!)) &&
              (filter == 'all' || filter == e.type) &&
              (keyword.isEmpty ||
                  [
                    e.note,
                    m.accountNames[e.accountId] ?? '',
                    m.accountNames[e.targetId] ?? '',
                    m.categoryNames[e.categoryId] ?? '',
                    txnTypes[e.type] ?? '',
                    e.date,
                  ].any((s) => s.toLowerCase().contains(keyword))),
        )
        .toList();
    final filtered = query.isNotEmpty || filter != 'all' || exact != null;
    final (emptyTitle, emptyHint) = query.isNotEmpty
        ? ('未找到相关流水', '试试其他关键词，或重置筛选查看整月流水')
        : filtered
        ? ('没有符合条件的流水', '试试其他日期或流水类型')
        : ('还没有账单', '每一笔都值得记录');
    final groups = <String, List<Entry>>{};
    for (final e in visible) {
      (groups[e.date] ??= []).add(e);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
      children: [
        PageHeader(
          '简账',
          m.bookName,
          actions: [
            SmartButton(m),
            const SizedBox(width: 8),
            IconBox(
              search ? Icons.close_rounded : Icons.search_rounded,
              tooltip: search ? '关闭搜索' : '搜索',
              onTap: () => setState(() {
                search = !search;
                if (!search) query = '';
              }),
            ),
          ],
        ),
        if (search)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '搜索备注、账户、分类',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => query = v.trim()),
            ),
          ),
        Row(
          children: [
            InkWell(
              onTap: () => setState(() {
                selected = DateTime(selected.year, selected.month - 1);
                exact = null;
              }),
              child: const Padding(
                padding: EdgeInsets.all(7),
                child: Icon(Icons.chevron_left, size: 21),
              ),
            ),
            TextButton(
              onPressed: pickMonth,
              child: Row(
                children: [
                  Text(
                    '${selected.year} 年 ${selected.month} 月',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: fg(c),
                    ),
                  ),
                  const Icon(Icons.expand_more, size: 18),
                ],
              ),
            ),
            InkWell(
              onTap: () => setState(() {
                selected = DateTime(selected.year, selected.month + 1);
                exact = null;
              }),
              child: const Padding(
                padding: EdgeInsets.all(7),
                child: Icon(Icons.chevron_right, size: 21),
              ),
            ),
            const Spacer(),
            IconBox(
              Icons.calendar_today_outlined,
              tooltip: '定位日期',
              onTap: pickDate,
            ),
          ],
        ),
        const SizedBox(height: 10),
        HeroCard(
          label: '本月结余',
          badge: month(selected) == month(DateTime.now())
              ? '本月'
              : '${selected.month}月',
          cents: t.surplus,
          label1: '本月收入',
          cents1: t.income,
          label2: '本月支出',
          cents2: t.expense,
        ),
        SectionTitle(
          '账单流水',
          subtitle: exact == null ? '按日期整理' : day(exact!),
          trailing: OutlinedButton.icon(
            onPressed: () async {
              final i = await choose<String>(c, '筛选类型', [
                'all',
                'expense',
                'income',
                'transfer',
                'refund',
                'opening',
              ], (s) => s == 'all' ? '全部' : txnTypes[s]!);
              if (i != null && mounted) setState(() => filter = i);
            },
            icon: const Icon(Icons.tune_rounded, size: 17),
            label: Text(filter == 'all' ? '筛选' : txnTypes[filter]!),
          ),
        ),
        if (filtered)
          Wrap(
            alignment: WrapAlignment.end,
            children: [
              if (exact != null && (filter != 'all' || query.isNotEmpty))
                TextButton(
                  onPressed: () => setState(() => exact = null),
                  child: const Text('显示整月'),
                ),
              if (visible.isNotEmpty)
                TextButton.icon(
                  onPressed: resetFilters,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('重置筛选'),
                ),
            ],
          ),
        if (visible.isEmpty)
          Panel(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Column(
                children: [
                  Icon(
                    filtered
                        ? Icons.search_off_rounded
                        : Icons.receipt_long_outlined,
                    size: 40,
                    color: mutedColor(c),
                  ),
                  const SizedBox(height: 10),
                  Text(emptyTitle, style: Theme.of(c).textTheme.titleMedium),
                  const SizedBox(height: 7),
                  SmallLabel(emptyHint),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: filtered ? resetFilters : widget.record,
                    icon: Icon(
                      filtered ? Icons.restart_alt_rounded : Icons.add,
                    ),
                    label: Text(filtered ? '重置筛选' : '记第一笔'),
                  ),
                ],
              ),
            ),
          ),
        for (final g in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Row(
              children: [
                Text(
                  '${m.displayDate(g.key)} 周${['一', '二', '三', '四', '五', '六', '日'][parseDay(g.key).weekday - 1]}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                SmallLabel(
                  totals(g.value).income != 0
                      ? '收入 ¥${money(totals(g.value).income)} · 支出 ¥${money(totals(g.value).expense)}'
                      : '支出 ¥${money(totals(g.value).expense)}',
                ),
              ],
            ),
          ),
          Panel(
            padding: EdgeInsets.zero,
            radius: 18,
            child: Column(
              children: [
                for (final item in g.value.indexed) ...[
                  if (item.$1 > 0)
                    Divider(
                      height: 1,
                      indent: 68,
                      endIndent: 12,
                      color: border(c),
                    ),
                  TransactionTile(item.$2, m, () => widget.openEntry(item.$2)),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class InsightsPage extends StatefulWidget {
  final LedgerController m;
  final ValueChanged<Entry> openEntry;
  const InsightsPage(this.m, this.openEntry, {super.key});
  @override
  State<InsightsPage> createState() => _InsightsState();
}

class _InsightsState extends State<InsightsPage> {
  int index = 1;
  bool cumulative = true;
  DateTime selected = DateTime.now();
  DateRange? custom;
  DateRange get range => switch (index) {
    0 => DateRange.forWeek(selected),
    2 => DateRange.forYear(selected),
    3 => custom ?? DateRange.forMonth(selected),
    _ => DateRange.forMonth(selected),
  };
  Future<void> pickRange() async {
    final r = range;
    final d = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(start: r.start, end: r.end),
    );
    if (d != null && mounted)
      setState(() {
        custom = DateRange(d.start, d.end);
        index = 3;
      });
  }

  void shift(int n) {
    setState(() {
      if (index == 0) {
        selected = selected.add(Duration(days: n * 7));
      } else if (index == 2) {
        selected = DateTime(selected.year + n);
      } else {
        selected = DateTime(selected.year, selected.month + n);
      }
    });
  }

  void viewCategory(String id, List<Entry> es) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(14),
          children: [
            Text(
              widget.m.categoryNames[id] ?? '分类流水',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            for (final e in es.where((e) => e.categoryId == id))
              TransactionTile(e, widget.m, () {
                Navigator.pop(ctx);
                widget.openEntry(e);
              }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final m = widget.m,
        r = range,
        es = m.entries.where((e) => r.contains(e.date)).toList(),
        t = totals(es);
    final now = DateTime.now(),
        end = r.end.isAfter(now)
            ? DateTime(now.year, now.month, now.day)
            : r.end;
    final days = math.max(1, end.difference(r.start).inDays + 1);
    final budget = index == 1 ? m.budgets[month(selected)] ?? 0 : 0;
    final cats = categoryTotals(es);
    final trend = r.expenseTrend(es, cumulative: cumulative);
    final out = cats.entries.where((e) => e.value > 0).toList();
    final palette = [
      for (final x in out)
        colorFor(
          m.categories.where((c) => c.id == x.key).firstOrNull?.icon ?? 'more',
        ).$2,
    ];
    final large = es.where((e) => e.type == 'expense').toList()
      ..sort((a, b) => b.cents.compareTo(a.cents));
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
      children: [
        PageHeader(
          '洞察',
          '了解我的消费',
          actions: [
            OutlinedButton.icon(
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: const Text('收支日历'),
              onPressed: () => Navigator.push(
                c,
                MaterialPageRoute(
                  builder: (_) => IncomeCalendar(
                    m,
                    widget.openEntry,
                    initial: index == 3 ? r.start : selected,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconBox(
              Icons.calendar_today_outlined,
              onTap: pickRange,
              tooltip: '自定义日期',
            ),
          ],
        ),
        SegmentBar(['周', '月', '年', '自定义'], index, (i) {
          if (i == 3) {
            pickRange();
          } else {
            setState(() => index = i);
          }
        }),
        const SizedBox(height: 7),
        Row(
          children: [
            if (index != 3)
              IconButton(
                onPressed: () => shift(-1),
                icon: const Icon(Icons.chevron_left),
              ),
            Expanded(
              child: Text(
                index == 1
                    ? '${selected.year} 年 ${selected.month} 月'
                    : index == 2
                    ? '${selected.year} 年'
                    : '${day(r.start)} 至 ${day(r.end)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
            ),
            if (index != 3)
              IconButton(
                onPressed: () => shift(1),
                icon: const Icon(Icons.chevron_right),
              ),
          ],
        ),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SmallLabel('累计支出'),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '¥${money(t.expense)}',
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              color: fg(c),
                              letterSpacing: -1.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const SmallLabel('日均支出'),
                      const SizedBox(height: 6),
                      Text(
                        '¥${money((t.expense / days).round())}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (index != 1)
                Row(
                  children: [
                    SmallLabel('收入 ¥${money(t.income)}'),
                    const Spacer(),
                    SmallLabel('结余 ¥${money(t.surplus)}'),
                  ],
                ),
              if (index == 1) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '月预算 ¥${money(budget)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const Spacer(),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () async {
                        final x = await inputText(
                          c,
                          '设置月预算',
                          initial: plainMoney(budget),
                          keyboard: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        );
                        if (x == null) return;
                        try {
                          await m.setBudget(month(selected), parseMoney(x));
                        } catch (e) {
                          if (c.mounted) toast(c, e.toString());
                        }
                      },
                      child: Text(
                        budget == 0
                            ? '设置预算'
                            : t.expense > budget
                            ? '已超支 ¥${money(t.expense - budget)}'
                            : '剩余 ¥${money(budget - t.expense)}',
                      ),
                    ),
                  ],
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: LinearProgressIndicator(
                    value: budget == 0
                        ? 0
                        : (t.expense / budget).clamp(0, 1).toDouble(),
                    minHeight: 9,
                    color: t.expense > budget && budget > 0
                        ? Theme.of(c).colorScheme.error
                        : const Color(0xff79a18c),
                  ),
                ),
                const SizedBox(height: 5),
                if (budget > 0)
                  SmallLabel('已使用 ${(t.expense / budget * 100).round()}%'),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text('支出趋势', style: Theme.of(c).textTheme.titleMedium),
                  SizedBox(
                    width: 132,
                    child: SegmentBar(
                      const ['每天', '总量'],
                      cumulative ? 1 : 0,
                      (i) => setState(() => cumulative = i == 1),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 114,
                width: double.infinity,
                child: Semantics(
                  container: true,
                  label: cumulative ? '从期初累计的净支出' : '每日净支出',
                  child: CustomPaint(
                    painter: TrendPainter(trend, mutedColor(c), accent(c)),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SmallLabel(day(r.start).substring(5)),
                  SmallLabel(day(r.end).substring(5)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('消费结构', style: Theme.of(c).textTheme.titleMedium),
              const SizedBox(height: 10),
              if (out.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SmallLabel('暂无正支出分类'),
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 134,
                      height: 134,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CustomPaint(
                            size: const Size(134, 134),
                            painter: DonutPainter(
                              out.map((x) => x.value).toList(),
                              palette,
                            ),
                          ),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SmallLabel('净支出'),
                              Text(
                                money(t.expense),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        children: [
                          for (final x in out.indexed)
                            InkWell(
                              onTap: () => viewCategory(x.$2.key, es),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        color: palette[x.$1],
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        m.categoryNames[x.$2.key] ?? '其他',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                    Text(
                                      '¥${money(x.$2.value)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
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
              if (cats.values.any((n) => n < 0))
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: SmallLabel('本期有跨期退款，负支出分类不计入环图占比。'),
                ),
              const SizedBox(height: 8),
              if (out.isNotEmpty) const SmallLabel('点击分类查看对应流水'),
            ],
          ),
        ),
        SectionTitle('大额消费排行'),
        if (large.isEmpty)
          const Panel(child: SmallLabel('没有支出记录'))
        else
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final e in large.take(5))
                  TransactionTile(e, m, () => widget.openEntry(e)),
              ],
            ),
          ),
      ],
    );
  }
}

class TrendPainter extends CustomPainter {
  final List<int> vals;
  final Color muted, accent;
  TrendPainter(this.vals, this.muted, this.accent);
  @override
  void paint(Canvas canvas, Size size) {
    if (vals.isEmpty) return;
    final lo = math.min(0, vals.reduce(math.min)),
        hi = math.max(100, vals.reduce(math.max)),
        span = hi - lo;
    final w = size.width - 42, h = size.height - 8;
    final pen = Paint()
      ..color = muted.withValues(alpha: .2)
      ..strokeWidth = 1;
    for (int i = 0; i <= 3; i++) {
      final y = 4 + h * i / 3;
      canvas.drawLine(Offset(40, y), Offset(size.width, y), pen);
      final label = money(
        (hi - span * i / 3).round(),
        comma: false,
      ).split('.').first;
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(fontSize: 10, color: muted, fontFamily: "Roboto"),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 39);
      tp.paint(canvas, Offset(0, y - 5));
    }
    final path = Path(), fill = Path();
    for (final e in vals.indexed) {
      final x = 40 + w * (vals.length <= 1 ? 1 : e.$1 / (vals.length - 1)),
          y = 4 + h * (hi - e.$2) / span;
      if (e.$1 == 0) {
        path.moveTo(x, y);
        fill.moveTo(x, size.height - 4);
        fill.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    fill.lineTo(size.width, size.height - 4);
    fill.close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            accent.withValues(alpha: .28),
            accent.withValues(alpha: .02),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(size.width, 4 + h * (hi - vals.last) / span),
      4,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant TrendPainter oldDelegate) => true;
}

class DonutPainter extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  DonutPainter(this.values, this.colors);
  @override
  void paint(Canvas c, Size size) {
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: size.width - 20,
      height: size.height - 20,
    );
    final total = values.fold<int>(0, (p, n) => p + n);
    if (total <= 0) return;
    double start = -math.pi / 2;
    for (final v in values.indexed) {
      final sweep = math.pi * 2 * v.$2 / total;
      c.drawArc(
        rect,
        start + .025,
        math.max(0, sweep - .05),
        false,
        Paint()
          ..color = colors[v.$1]
          ..strokeWidth = 17
          ..style = PaintingStyle.stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant DonutPainter oldDelegate) => true;
}
