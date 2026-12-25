part of 'screens.dart';

class IncomeCalendar extends StatefulWidget {
  final LedgerController m;
  final ValueChanged<Entry> openEntry;
  final DateTime initial;
  const IncomeCalendar(
    this.m,
    this.openEntry, {
    required this.initial,
    super.key,
  });

  @override
  State<IncomeCalendar> createState() => _IncomeCalendarState();
}

class _IncomeCalendarState extends State<IncomeCalendar> {
  late DateTime selected = DateUtils.dateOnly(widget.initial);
  bool incomeOnly = false;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void jump(DateTime date) {
    setState(() => selected = date);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Future<void> pick() async {
    final date = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: DateTime(math.min(1900, selected.year)),
      lastDate: DateTime(math.max(2100, selected.year), 12, 31),
      helpText: '跳转日期',
    );
    if (mounted && date != null) jump(date);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('收支日历'),
      actions: [
        TextButton(
          onPressed: () => jump(DateUtils.dateOnly(DateTime.now())),
          child: const Text('今天'),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.m,
        builder: (c, _) => calendar(c),
      ),
    ),
  );

  Widget calendar(BuildContext c) {
    final m = widget.m;
    final range = DateRange.forMonth(selected);
    final prefix = '${month(selected)}-';
    final byDate = <String, List<Entry>>{};
    for (final e in m.entries) {
      if (!e.date.startsWith(prefix) ||
          e.type == 'opening' ||
          e.type == 'transfer')
        continue;
      (byDate[e.date] ??= []).add(e);
    }
    final daily = byDate.map((date, items) => MapEntry(date, totals(items)));
    final monthly = totals(byDate.values.expand((v) => v));
    final peakIncome = daily.values.fold(1, (n, t) => math.max(n, t.income));
    final peakExpense = daily.values.fold(1, (n, t) => math.max(n, t.expense));
    final offset = range.start.weekday % 7;
    final weeks = (offset + range.end.day + 6) ~/ 7;
    final today = DateTime.now();
    final items = (byDate[day(selected)] ?? const <Entry>[])
        .where((e) => !incomeOnly || e.type == 'income')
        .toList();
    final detail = totals(items);
    final scheme = Theme.of(c).colorScheme;
    final green = scheme.brightness == Brightness.dark
        ? const Color(0xff91dcb4)
        : const Color(0xff16704b);
    final red = scheme.error;
    Widget metric(String label, int cents, Color color) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(color: Color(0xffdaece3), fontSize: 12),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '¥${money(cents)}',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
    Widget cell(int index) {
      final date = DateTime(selected.year, selected.month, index - offset + 1);
      final key = day(date);
      if (date.month != selected.month) {
        return Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${date.day}',
              style: TextStyle(
                color: mutedColor(c).withValues(alpha: .46),
                fontSize: 14,
              ),
            ),
          ),
        );
      }
      final t = daily[key] ?? const Totals(0, 0);
      final chosen = DateUtils.isSameDay(selected, date);
      final isToday = DateUtils.isSameDay(today, date);
      final income = t.income > 0;
      final expense = !incomeOnly && t.expense != 0;
      final heat = income
          ? t.income / peakIncome
          : expense && t.expense > 0
          ? t.expense / peakExpense
          : 0.0;
      final tint = income ? green : red;
      final fill = heat > 0
          ? tint.withValues(alpha: .08 + .23 * math.sqrt(heat))
          : Colors.transparent;
      Widget amount(String text, Color color) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.22,
            fontWeight: FontWeight.w600,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
      return Semantics(
        button: true,
        selected: chosen,
        onTap: () => setState(() => selected = date),
        excludeSemantics: true,
        label:
            '$key${isToday ? " 今天" : ""} 收入${money(t.income)}元${incomeOnly ? "" : " 支出${money(t.expense)}元"}',
        child: InkWell(
          key: ValueKey(key),
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => selected = date),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 3),
            decoration: BoxDecoration(
              color: chosen ? scheme.secondaryContainer : null,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: chosen ? accent(c) : Colors.transparent,
                width: 1.4,
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: 31,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isToday ? scheme.primary : fill,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${date.day}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: isToday ? scheme.onPrimary : fg(c),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                if (income) amount('+${money(t.income, comma: false)}', green),
                if (expense)
                  amount(
                    '${t.expense < 0 ? "退" : "−"}${money(t.expense.abs(), comma: false)}',
                    t.expense < 0 ? accent(c) : red,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: '上个月',
              onPressed: selected.year == 1900 && selected.month == 1
                  ? null
                  : () => jump(DateTime(selected.year, selected.month - 1)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: TextButton(
                onPressed: pick,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '${selected.year} 年 ${selected.month} 月',
                        style: Theme.of(c).textTheme.titleLarge,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: '下个月',
              onPressed: selected.year == 2100 && selected.month == 12
                  ? null
                  : () => jump(DateTime(selected.year, selected.month + 1)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 8),
          decoration: BoxDecoration(
            color: forest,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              metric('月收入', monthly.income, const Color(0xffaef1ca)),
              metric('月支出', monthly.expense, const Color(0xffffc0ae)),
              metric('月结余', monthly.surplus, Colors.white),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SegmentBar(
          const ['每日收支', '只看收入'],
          incomeOnly ? 1 : 0,
          (i) => setState(() => incomeOnly = i == 1),
        ),
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.fromLTRB(5, 14, 5, 6),
          child: Column(
            children: [
              Row(
                children: [
                  for (final name in const ['日', '一', '二', '三', '四', '五', '六'])
                    Expanded(child: Center(child: SmallLabel('周$name'))),
                ],
              ),
              const SizedBox(height: 6),
              for (var w = 0; w < weeks; w++)
                SizedBox(
                  height:
                      (incomeOnly ? 62.0 : 78.0) +
                      math.max(0.0, MediaQuery.textScalerOf(c).scale(12) - 12) *
                          3,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(child: cell(w * 7 + i)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SectionTitle(
          '${selected.month}月${selected.day}日 · ${items.length} 笔',
          subtitle:
              '收入 ¥${money(detail.income)}${incomeOnly ? "" : "   支出 ¥${money(detail.expense)}"}',
        ),
        if (items.isEmpty)
          Panel(
            child: Center(child: SmallLabel(incomeOnly ? '当天暂无收入' : '当天暂无收支')),
          )
        else
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final e in items)
                  TransactionTile(e, m, () => widget.openEntry(e)),
              ],
            ),
          ),
      ],
    );
  }
}
