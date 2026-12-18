import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'ledger.dart';

part 'insight_charts.dart';

enum _Span { week, month, year, custom, all }

final _date = DateFormat.yMMMd();
String _range(FlowPeriod p) =>
    '${_date.format(p.start)} – ${_date.format(p.end)}';
String _rate(int amount, int base) =>
    base <= 0 ? '—' : '${(100 * amount / base).toStringAsFixed(1)}%';
Widget _heading(String title) =>
    Text(title, style: lettering(18, weight: FontWeight.bold));
Widget _row(String label, String value, {Color? color, bool bold = false}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: lettering(
                14,
                spacing: 0,
                weight: bold ? FontWeight.bold : FontWeight.normal,
              ).copyWith(height: 1.35),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: lettering(14, weight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
const _green = Color(0xff188762);
const _red = Color(0xffd55250);

Duration _motion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 240);

Widget _reveal(
  BuildContext context,
  Object identity,
  int direction,
  Widget child,
) => TweenAnimationBuilder<double>(
  key: ValueKey(identity),
  duration: _motion(context),
  curve: Curves.easeOutCubic,
  tween: Tween(begin: 0.0, end: 1.0),
  child: child,
  builder: (context, t, child) => Opacity(
    opacity: t,
    child: Transform.translate(
      offset: Offset(-direction * 28 * (1 - t), 0),
      child: Transform.scale(
        scale: direction == 0 ? .96 + .04 * t : 1,
        child: child,
      ),
    ),
  ),
);

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key, required this.ledger, required this.day});
  final Ledger ledger;
  final DateTime day;
  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  late CashFlow flow = CashFlow(widget.ledger, dayOf(widget.day));
  _Span span = _Span.month;
  int direction = 0;
  DateTime? anchor;
  DateTimeRange? custom, comparison;
  DateTime get today => flow.today;
  DateTime get focus => anchor ?? today;
  String money(int? n) => n == null ? '—' : widget.ledger.currency.format(n);
  @override
  void didUpdateWidget(InsightsPage old) {
    super.didUpdateWidget(old);
    if (old.ledger != widget.ledger || old.day != widget.day) {
      flow = CashFlow(widget.ledger, dayOf(widget.day));
    }
  }

  DateTime move(int by) => switch (span) {
    _Span.week => shiftDays(focus, 1 - focus.weekday + 7 * by),
    _Span.month => DateTime(focus.year, focus.month + by),
    _ => DateTime(focus.year + by),
  };
  FlowPeriod selected(DateTime d) {
    final monday = shiftDays(d, 1 - d.weekday);
    final (start, end) = switch (span) {
      _Span.week => (monday, shiftDays(monday, 6)),
      _Span.month => (
        DateTime(d.year, d.month),
        DateTime(d.year, d.month + 1, 0),
      ),
      _Span.year => (DateTime(d.year), DateTime(d.year, 12, 31)),
      _Span.custom => (custom!.start, custom!.end),
      _Span.all => (flow.first, today),
    };
    return flow.period(start, end.isAfter(flow.horizon) ? flow.horizon : end);
  }

  void choose(_Span next, [DateTime? date]) => setState(() {
    direction = next == span && next.index < 3
        ? (date ?? today).compareTo(focus).sign
        : 0;
    span = next;
    anchor = date;
    comparison = null;
  });
  Future<void> pickRange({bool compare = false}) async {
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: flow.horizon,
      initialDateRange: compare ? comparison : custom,
      builder: (context, child) => SafeArea(
        child: Dialog(
          clipBehavior: Clip.antiAlias,
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 600),
          child: LayoutBuilder(
            builder: (context, bounds) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                size: bounds.biggest,
                padding: EdgeInsets.zero,
                viewInsets: EdgeInsets.zero,
              ),
              child: DatePickerTheme(
                data: DatePickerTheme.of(context).copyWith(
                  rangePickerHeaderHeadlineStyle: lettering(
                    bounds.maxWidth < 340 ? 13 : 16,
                  ),
                ),
                child: child!,
              ),
            ),
          ),
        ),
      ),
      helpText: compare ? 'Compare with' : 'Select dates',
    );
    if (result == null || !mounted) return;
    if (compare) {
      setState(() => comparison = result);
    } else {
      custom = result;
      choose(_Span.custom);
    }
  }

  Future<void> pick() async {
    if (span == _Span.custom || span == _Span.all) {
      await pickRange();
      return;
    }
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: flow.horizon,
      initialDate: focus,
      initialDatePickerMode: span == _Span.year
          ? DatePickerMode.year
          : DatePickerMode.day,
      helpText: 'Choose a day in the ${span.name}',
    );
    if (date != null && mounted) choose(span, date);
  }

  FlowPeriod previous(FlowPeriod p) {
    if (comparison case final c?) return flow.period(c.start, c.end);
    final end = shiftDays(p.start, -1);
    final start = switch (span) {
      _Span.month => DateTime(end.year, end.month),
      _Span.year => DateTime(end.year),
      _ => shiftDays(p.start, -p.days),
    };
    return flow.period(start, end);
  }

  @override
  Widget build(BuildContext context) {
    final p = selected(focus);
    final past = p.end.isBefore(today);
    final future = p.start.isAfter(today);
    final current = !past && !future;
    final shown = current
        ? FlowPeriod(p.start, today, p.events.where((e) => !e.forecast))
        : p;
    final prior = previous(p);
    final compare = current && comparison == null
        ? FlowPeriod(
            prior.start,
            shiftDays(prior.start, math.min(prior.days, shown.days) - 1),
            prior.events,
          )
        : FlowPeriod(
            prior.start,
            prior.end,
            prior.events.where((e) => !e.forecast || e.date.isAfter(today)),
          );
    final through = flow
        .period(today, p.end)
        .events
        .where((e) => e.tracked && (e.forecast || e.date.isAfter(today)))
        .toList();
    final incoming = flowSum(through.where((e) => e.value > 0));
    final bills = -flowSum(
      through.where((e) => e.value < 0 && e.kind != FlowKind.debt),
    );
    final debt = -flowSum(through.where((e) => e.kind == FlowKind.debt));
    final closing = flow.closing(p.end);
    final remaining = flow.available == null
        ? null
        : flow.available! - flow.reserved;
    final safeDays = math.max(1, calendarDays(today, flow.reserveEnd));
    final colors = Theme.of(context).colorScheme;
    final caption = switch (span) {
      _Span.month => DateFormat.yMMMM().format(focus),
      _Span.year => focus.year.toString(),
      _Span.all =>
        p.start.year == today.year
            ? today.year.toString()
            : '${p.start.year} – ${today.year}',
      _ => _range(p),
    };
    final standard = span.index < 3;
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    final income = shown.events.where((e) => e.earned).toList();
    final expenses = shown.events.where((e) => e.spent).toList();
    final plans = p.events.where((e) => e.planned).toList();
    final loans = widget.ledger.borrowedLoans;
    final collections = {
      for (final person in widget.ledger.receivablePeople)
        person: widget.ledger
            .loansFor(person.id)
            .fold<int>(0, (n, l) => n + l.remaining),
    };
    final owed = loans.fold<int>(
      0,
      (n, l) => n + l.outstanding + (l.isOverdue(today) ? l.lateFee : 0),
    );
    final warning = past ? null : flow.shortfall(p.end);
    final delta = shown.spending - compare.spending;
    final committed =
        -flowSum(plans.where((e) => e.spent)) + p.total(FlowKind.debt);
    final byCategory = <String, int>{};
    for (final e in expenses) {
      final name = e.category!.label;
      byCategory[name] = (byCategory[name] ?? 0) - e.value;
    }
    final top = byCategory.isEmpty
        ? null
        : byCategory.entries.reduce((a, b) => a.value > b.value ? a : b);
    final sections = <Widget>[
      TabbedPanel(
        header: SlidingTabs(
          widths: List.filled(3, 78 * scale),
          active: standard ? span.index : -1,
          children: [
            for (final s in _Span.values.take(3))
              SlidingTabButton(
                label: ['Week', 'Month', 'Year'][s.index],
                selected: span == s,
                onPressed: () => choose(s),
              ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Visibility(
                  visible: standard,
                  maintainSize: true,
                  maintainState: true,
                  maintainAnimation: true,
                  child: IconButton(
                    tooltip: 'Previous ${span.name}',
                    onPressed: move(-1).year >= 1900
                        ? () => choose(span, move(-1))
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: span == _Span.all ? null : pick,
                    child: _reveal(
                      context,
                      (span, focus, caption),
                      direction,
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          caption,
                          textAlign: TextAlign.center,
                          style: lettering(
                            16,
                            weight: FontWeight.bold,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Visibility(
                  visible: standard,
                  maintainSize: true,
                  maintainState: true,
                  maintainAnimation: true,
                  child: IconButton(
                    tooltip: 'Next ${span.name}',
                    onPressed: move(1).isAfter(flow.horizon)
                        ? null
                        : () => choose(span, move(1)),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 4,
              children: [
                for (final option in [_Span.custom, _Span.all])
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: span == option
                          ? colors.primaryContainer
                          : Colors.transparent,
                      foregroundColor: span == option
                          ? colors.onPrimaryContainer
                          : colors.primary,
                    ),
                    onPressed: option == _Span.custom
                        ? pickRange
                        : () => choose(_Span.all),
                    child: Text(option == _Span.custom ? 'Custom' : 'All time'),
                  ),
                TextButton(
                  onPressed: () => choose(standard ? span : _Span.month),
                  child: const Text('Today'),
                ),
              ],
            ),
            const Divider(height: 28),
            _reveal(
              context,
              (span, p.start, p.end),
              direction,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    current
                        ? 'Available balance'
                        : past
                        ? 'Closing balance'
                        : 'Projected balance',
                    style: lettering(14, color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    money(current ? flow.available : closing),
                    style: lettering(32, weight: FontWeight.bold),
                  ),
                  if (flow.available == null)
                    const Text(
                      'Set a starting balance to see available money and forecasts.',
                    ),
                  if (past && closing == null && flow.available != null)
                    const Text('Balance tracking began later.'),
                  const SizedBox(height: 6),
                  Text(
                    _range(shown),
                    style: lettering(13, color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  _row(
                    future ? 'Expected in' : 'Money in',
                    money(shown.incoming),
                    color: _green,
                  ),
                  _row(
                    future ? 'Expected out' : 'Money out',
                    money(shown.outgoing),
                    color: _red,
                  ),
                  _row('Net cash flow', money(shown.net), bold: true),
                  _row(
                    future ? 'Planned spending' : 'Total spent',
                    money(shown.spending),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      if (current && remaining != null)
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _heading('Safe to spend'),
              const SizedBox(height: 8),
              Text(
                money(flow.safe),
                style: lettering(
                  26,
                  weight: FontWeight.bold,
                  color: remaining < 0 ? colors.error : colors.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                flow.payday == null
                    ? 'Next 30 days'
                    : 'Until next income · ${_date.format(flow.reserveEnd)}',
              ),
              const SizedBox(height: 8),
              _row('Reserved for bills and loans', money(flow.reserved)),
              _row('Daily allowance', money(flow.safe! ~/ safeDays)),
              if (remaining < 0)
                _row('Shortfall', money(-remaining), color: colors.error),
            ],
          ),
        ),
      Panel(
        child: _FlowChart(
          key: ValueKey((p.start, p.end, flow)),
          flow: flow,
          period: p,
        ),
      ),
      if (!past && span != _Span.all)
        _report('Projected balance', money(closing), [
          Text('From today through ${_date.format(p.end)}'),
          _row('Available today', money(flow.available)),
          _row('Incoming', money(incoming), color: _green),
          _row('Bills and other outflows', money(bills), color: _red),
          _row('Loan payments', money(debt), color: _red),
          const Divider(),
          _row('After scheduled payments', money(closing), bold: true),
          _row('Estimated everyday spending', money(flow.estimate(p.end))),
          _row(
            'Estimated ending balance',
            money(closing == null ? null : closing - flow.estimate(p.end)),
            bold: true,
          ),
          Text('Based on ${flow.sampleDays} days of everyday spending.'),
          if (through.isNotEmpty)
            ExpansionTile(
              title: const Text('Upcoming transactions'),
              children: [_entries(through)],
            ),
        ], open: true),
      _report(
        future ? 'Expected income' : 'Income breakdown',
        money(shown.income),
        [
          if (shown.total(FlowKind.opening) > 0)
            _row('Starting balance', money(shown.total(FlowKind.opening))),
          _row('From plans', money(shown.total(FlowKind.income))),
          _row('Manual deposits', money(shown.total(FlowKind.deposit))),
          _row('Average per day', money(shown.income ~/ shown.days)),
          _Breakdown(events: income, money: money),
          _entries(income),
        ],
      ),
      _report(
        future ? 'Expected expenses' : 'Expense breakdown',
        money(shown.spending),
        [
          if (shown.events.any((e) => !e.tracked))
            const Text(
              'Spending includes entries from before balance tracking.',
            ),
          _row('From plans', money(-flowSum(expenses.where((e) => e.planned)))),
          _row(
            'Other spending',
            money(-flowSum(expenses.where((e) => !e.planned))),
          ),
          _row('Average per day', money(shown.spending ~/ shown.days)),
          if (expenses.isNotEmpty)
            _row(
              'Largest expense',
              money(-expenses.map((e) => e.value).reduce(math.min)),
            ),
          _heading('By category'),
          _Breakdown(events: expenses, money: money),
          _Heatmap(
            key: ValueKey((shown.start, shown.end)),
            period: shown,
            money: money,
          ),
          _entries(expenses),
        ],
      ),
      _report('Recurring commitments', '${plans.length} items', [
        for (final pending in [false, true]) ...[
          _heading(pending ? 'Upcoming' : 'Posted'),
          for (final credit in [true, false])
            _row(
              credit ? 'Income' : 'Expenses',
              money(
                flowSum(
                  plans.where(
                    (e) => e.forecast == pending && e.earned == credit,
                  ),
                ).abs(),
              ),
            ),
          _entries(plans.where((e) => e.forecast == pending)),
        ],
        const Text('Includes one-time plans.'),
      ]),
      _report('Loans and repayments', '${money(owed)} owed', [
        _row('Lent in period', money(p.total(FlowKind.lent))),
        _row('Collected in period', money(p.total(FlowKind.collected))),
        _row('Payments due in period', money(p.total(FlowKind.debt))),
        _entries(
          p.events.where(
            (e) => [
              FlowKind.debt,
              FlowKind.collected,
              FlowKind.lent,
            ].contains(e.kind),
          ),
        ),
        _heading('Loans you owe today'),
        for (final l in loans)
          _row(
            '${l.lender} · ${l.paid
                ? "Paid"
                : l.isOverdue(today)
                ? "Overdue"
                : _date.format(l.dueOn)}${l.coveredByPlan ? " · In expense plan" : ""}',
            money(l.outstanding + (l.isOverdue(today) ? l.lateFee : 0)),
          ),
        if (loans.isNotEmpty)
          const Text(
            'Monthly installments start one month after borrowing. Unpaid amounts due earlier are reserved today. Without a monthly amount, the balance is due on the final date.',
          ),
        _heading('Potential collections today'),
        _row(
          'Excluded from forecasts',
          money(collections.values.fold<int>(0, (n, v) => n + v)),
        ),
        for (final entry in collections.entries)
          if (entry.value > 0) _row(entry.key.name, money(entry.value)),
      ]),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            _heading('Financial observations'),
            if (top != null)
              Text(
                '${top.key} accounts for ${_rate(top.value, shown.spending)} of spending (${money(top.value)}).',
              ),
            if (warning != null)
              Text(
                'Scheduled cash flow falls below zero on ${_date.format(warning)}.',
                style: TextStyle(color: colors.error),
              ),
            if (!past && loans.any((l) => l.isOverdue(today)))
              Text(
                'You have overdue loans. Check Plans for deadlines and late fees.',
                style: TextStyle(color: colors.error),
              ),
            if (compare.spending > 0 && delta != 0)
              Text(
                'Spending is ${_rate(delta.abs(), compare.spending)} ${delta > 0 ? "higher" : "lower"} than the comparison period.',
              ),
            if (shown.income > 0) ...[
              _row(
                'Income after spending',
                money(shown.income - shown.spending),
              ),
              _row(
                'Savings rate',
                _rate(shown.income - shown.spending, shown.income),
              ),
              _row('Spending / income', _rate(shown.spending, shown.income)),
            ],
            if (p.income > 0)
              _row('Plans and loans / income', _rate(committed, p.income)),
            if (p.income > 0)
              _row(
                'Loan payments due / income',
                _rate(p.total(FlowKind.debt), p.income),
              ),
            if (shown.movements.isEmpty)
              const Text('No cash movements in this period.'),
            if (shown.movements.isNotEmpty)
              Text(
                shown.net >= 0
                    ? 'Inflows cover outflows with ${money(shown.net)} left.'
                    : 'Outflows exceed inflows by ${money(-shown.net)}.',
              ),
          ],
        ),
      ),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading('Period comparison'),
            const SizedBox(height: 12),
            Text(_range(shown)),
            const SizedBox(height: 6),
            Text('vs. ${_range(compare)}'),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => pickRange(compare: true),
                  child: const Text('Choose comparison'),
                ),
                if (comparison != null)
                  TextButton(
                    onPressed: () => setState(() => comparison = null),
                    child: const Text('Automatic'),
                  ),
              ],
            ),
            for (final (label, a, b) in [
              ('Money in', shown.incoming, compare.incoming),
              ('Money out', shown.outgoing, compare.outgoing),
              ('Income', shown.income, compare.income),
              ('Spending', shown.spending, compare.spending),
              ('Net cash flow', shown.net, compare.net),
            ]) ...[
              _row(
                label,
                a == b ? 'No change' : '${a > b ? "+" : ""}${money(a - b)}',
                bold: true,
              ),
              Text('${money(a)} vs. ${money(b)}'),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: sections,
    );
  }

  Widget _entries(Iterable<CashEvent> events) {
    final items = events.toList();
    var limit = 10;
    return StatefulBuilder(
      builder: (context, update) => Column(
        children: [
          for (final e in items.take(limit))
            _row(
              '${_date.format(e.date)} · ${e.name}${e.forecast ? " (planned)" : ""}',
              money(e.value),
            ),
          if (items.length > limit)
            TextButton(
              onPressed: () => update(() => limit += 20),
              child: Text('Show more (${items.length - limit} left)'),
            ),
        ],
      ),
    );
  }

  Widget _report(
    String title,
    String summary,
    List<Widget> content, {
    bool open = false,
  }) => Panel(
    padding: 14,
    child: ExpansionTile(
      key: ValueKey((title, span, focus, custom)),
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      initiallyExpanded: open,
      shape: const Border(),
      collapsedShape: const Border(),
      title: _heading(title),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(summary),
      ),
      children: [
        const SizedBox(height: 12),
        for (final section in content)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: section),
        TextButton.icon(
          icon: const Icon(Icons.open_in_full),
          label: const Text('Full report'),
          onPressed: () {
            final period = selected(focus);
            showGeneralDialog<void>(
              context: context,
              barrierDismissible: true,
              barrierLabel: MaterialLocalizations.of(context)
                  .modalBarrierDismissLabel,
              transitionDuration: _motion(context),
              transitionBuilder: (context, animation, secondary, child) {
                final progress = animation.drive(
                  CurveTween(curve: Curves.easeOutCubic),
                );
                return FadeTransition(
                  opacity: progress,
                  child: ScaleTransition(
                    scale: Tween(begin: .88, end: 1.0).animate(progress),
                    child: child,
                  ),
                );
              },
              pageBuilder: (context, animation, secondary) => SafeArea(
                child: Dialog(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: SizedBox(
                    width: 520,
                    child: DialogContent(
                      title: title,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [Text(_range(period)), ...content],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}
