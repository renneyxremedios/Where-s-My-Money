import 'dart:ui' show PointerDeviceKind;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'currency.dart';
import 'design.dart';
import 'expense_location.dart';
import 'ledger.dart';

const incomeColor = Color(0xFF48A860);
const expenseColor = Color(0xFFFF2C2C);

class ExpenseRows extends StatelessWidget {
  const ExpenseRows({
    super.key,
    required this.currency,
    required this.entries,
    required this.edit,
    this.empty = 'No expenses yet',
    this.hint = 'Your saved expenses will appear here.',
    this.openHistory,
  });
  final LedgerCurrency currency;
  final List<Expense> entries;
  final ValueChanged<Expense> edit;
  final String empty, hint;
  final VoidCallback? openHistory;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Column(
            children: [
              Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.receipt_long_outlined, color: colors.primary),
              ),
              const SizedBox(height: 10),
              Text(empty, style: lettering(15)),
              const SizedBox(height: 4),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: lettering(
                  13,
                  color: colors.onSurfaceVariant,
                  weight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final e in entries)
          Column(
            children: [
              if (e != entries.first) const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CategoryIcon(e.category),
                title: Text(
                  e.note.isEmpty ? e.category.label : e.note,
                  style: lettering(15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.time ?? 'Time not recorded',
                      style: lettering(
                        12,
                        color: colors.onSurfaceVariant,
                        weight: FontWeight.w400,
                      ),
                    ),
                    if (e.note.isNotEmpty)
                      Text(
                        e.category.label,
                        style: lettering(
                          12,
                          color: colors.onSurfaceVariant,
                          weight: FontWeight.w400,
                        ),
                      ),
                    if (e.location case final pin?)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          alignment: Alignment.centerLeft,
                        ),
                        onPressed:
                            openHistory ?? () => openExpenseMap(context, pin),
                        icon: const Icon(Icons.location_on_outlined, size: 16),
                        label: Text(
                          pin.name.isEmpty ? 'View pin' : pin.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          semanticsLabel: openHistory != null
                              ? 'View location in History'
                              : pin.name.isEmpty
                              ? 'Open pin in Google Maps'
                              : 'Open ${pin.name} in Google Maps',
                        ),
                      ),
                  ],
                ),
                trailing: Text(
                  '−${currency.format(e.amount)}',
                  style: lettering(
                    15,
                    weight: FontWeight.bold,
                    color: expenseColor,
                  ),
                ),
                onTap: openHistory ?? () => edit(e),
              ),
            ],
          ),
      ],
    );
  }
}

class QuickAdd extends StatelessWidget {
  const QuickAdd({
    super.key,
    required this.add,
    required this.custom,
    required this.categories,
  });
  final ValueChanged<Category> add;
  final VoidCallback custom;
  final List<Category> categories;

  Widget categoryButton(Category category, String label, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            children: [
              CategoryIcon(category, size: 45),
              const SizedBox(height: 7),
              Text(
                label,
                style: lettering(12),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Quick add', style: lettering(17, weight: FontWeight.bold)),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, bounds) {
            final buttonWidth = bounds.maxWidth / 4;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        ...ScrollConfiguration.of(context).dragDevices,
                        PointerDeviceKind.mouse,
                      },
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const ClampingScrollPhysics(),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final category in categories.where(
                            (c) => c != Category.other,
                          ))
                            SizedBox(
                              width: buttonWidth,
                              child: categoryButton(
                                category,
                                category.label,
                                () => add(category),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: buttonWidth,
                  child: categoryButton(Category.other, 'Custom', custom),
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.ledger,
    required this.day,
    required this.funds,
    required this.add,
    required this.edit,
    required this.history,
    required this.custom,
  });
  final Ledger ledger;
  final DateTime day;
  final VoidCallback funds, history, custom;
  final ValueChanged<Category> add;
  final ValueChanged<Expense> edit;
  @override
  Widget build(BuildContext context) {
    final entries = ledger.on(day);
    final card = SpendingCard(ledger: ledger, day: day, onFunds: funds),
        trend = TrendCard(ledger: ledger, day: day),
        quick = QuickAdd(
          add: add,
          custom: custom,
          categories: ledger.categories,
        );
    final activity = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  "Today's expenses",
                  style: lettering(17, weight: FontWeight.bold),
                ),
              ),
              TextButton(onPressed: history, child: const Text('History')),
            ],
          ),
          ExpenseRows(
            currency: ledger.currency,
            entries: entries,
            edit: edit,
            openHistory: history,
            empty: 'No expenses today',
            hint: 'Tap Add expense to record your first purchase.',
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth >= 730) {
          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: card),
                  const SizedBox(width: 18),
                  Expanded(child: trend),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: quick),
                  const SizedBox(width: 18),
                  Expanded(child: activity),
                ],
              ),
            ],
          );
        }
        return Column(
          children: [
            card,
            const SizedBox(height: 14),
            quick,
            const SizedBox(height: 14),
            trend,
            const SizedBox(height: 14),
            activity,
          ],
        );
      },
    );
  }
}

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.ledger,
    required this.edit,
    required this.editCredit,
  });
  final Ledger ledger;
  final ValueChanged<Expense> edit;
  final ValueChanged<IncomeCredit> editCredit;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  Category? filter;
  bool moneyOnly = false;

  @override
  Widget build(BuildContext context) {
    final ledger = widget.ledger;
    final transactions =
        <({String day, String? time, Expense? expense, IncomeCredit? credit})>[
          if (!moneyOnly)
            for (final expense in ledger.entries.where(
              (e) => filter == null || e.category == filter,
            ))
              (
                day: expense.day,
                time: expense.time,
                expense: expense,
                credit: null,
              ),
          if (filter == null)
            for (final credit in [...ledger.additions, ...ledger.income])
              (
                day: credit.day,
                time: credit.time,
                expense: null,
                credit: credit,
              ),
        ]..sort((a, b) {
          final date = b.day.compareTo(a.day);
          return date == 0 ? (b.time ?? '').compareTo(a.time ?? '') : date;
        });
    final days = transactions.map((t) => t.day).toSet();
    final spent = <String, int>{};
    final received = <String, int>{};
    for (final transaction in transactions) {
      spent.update(
        transaction.day,
        (total) => total + (transaction.expense?.amount ?? 0),
        ifAbsent: () => transaction.expense?.amount ?? 0,
      );
      received.update(
        transaction.day,
        (total) => total + (transaction.credit?.amount ?? 0),
        ifAbsent: () => transaction.credit?.amount ?? 0,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final c in <Category?>[null, ...ledger.categories])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(c?.label ?? 'All'),
                    selected: !moneyOnly && filter == c,
                    onSelected: (_) => setState(() {
                      filter = c;
                      moneyOnly = false;
                    }),
                    showCheckmark: false,
                  ),
                ),
              ChoiceChip(
                label: const Text('Money in'),
                selected: moneyOnly,
                onSelected: (_) => setState(() {
                  filter = null;
                  moneyOnly = true;
                }),
                showCheckmark: false,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (days.isEmpty)
          Panel(
            child: ExpenseRows(
              currency: ledger.currency,
              entries: const [],
              edit: widget.edit,
              empty: 'No matching transactions',
              hint: 'Saved expenses and added money appear here.',
            ),
          ),
        for (final day in days)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat.yMMMEd().format(DateTime.parse(day)),
                    style: lettering(15, weight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  for (final transaction in transactions.where(
                    (t) => t.day == day,
                  )) ...[
                    if (transaction !=
                        transactions.firstWhere((t) => t.day == day))
                      const Divider(height: 1),
                    if (transaction.expense case final expense?)
                      ExpenseRows(
                        currency: ledger.currency,
                        entries: [expense],
                        edit: widget.edit,
                      ),
                    if (transaction.credit case final credit?)
                      ListTile(
                        onTap: () => widget.editCredit(credit),
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          backgroundColor: Color(0x1948A860),
                          child: Icon(Icons.add_rounded, color: incomeColor),
                        ),
                        title: Text(credit.title, style: lettering(15)),
                        subtitle: Text(
                          credit.time ?? 'Time not recorded',
                          style: lettering(
                            12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            weight: FontWeight.w400,
                          ),
                        ),
                        trailing: Text(
                          '+${ledger.currency.format(credit.amount)}',
                          style: lettering(
                            15,
                            weight: FontWeight.bold,
                            color: incomeColor,
                          ),
                        ),
                      ),
                  ],
                  const Divider(height: 24),
                  Align(
                    alignment: Alignment.centerRight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerLow,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('Total', style: lettering(13)),
                            if (received[day]! > 0 || spent[day] == 0)
                              Text(
                                '+${ledger.currency.format(received[day]!)}',
                                style: lettering(13, color: incomeColor),
                              ),
                            if (spent[day]! > 0)
                              Text(
                                '−${ledger.currency.format(spent[day]!)}',
                                style: lettering(13, color: expenseColor),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class InsightsPage extends StatefulWidget {
  const InsightsPage({super.key, required this.ledger, required this.day});
  final Ledger ledger;
  final DateTime day;
  @override
  State<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends State<InsightsPage> {
  bool monthly = false;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final end = widget.day;
    final start = monthly
        ? DateTime(end.year, end.month)
        : DateTime(end.year, end.month, end.day - end.weekday + 1);
    final entries = widget.ledger.entries.where(
      (e) =>
          e.day.compareTo(dayKey(start)) >= 0 &&
          e.day.compareTo(dayKey(end)) <= 0,
    );
    final total = Ledger.total(entries);
    final amounts = {
      for (final c in widget.ledger.categories)
        c: Ledger.total(entries.where((e) => e.category == c)),
    };
    final cats = widget.ledger.categories.toList()
      ..sort((a, b) => amounts[b]!.compareTo(amounts[a]!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('This week')),
            ButtonSegment(value: true, label: Text('This month')),
          ],
          selected: {monthly},
          onSelectionChanged: (values) =>
              setState(() => monthly = values.first),
          showSelectedIcon: false,
        ),
        const SizedBox(height: 16),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total spent',
                style: lettering(14, color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              Text(
                widget.ledger.currency.format(total),
                style: lettering(36, weight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormat.MMMd().format(start)} – ${DateFormat.MMMd().format(end)}',
                style: lettering(13, color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 24),
              Text(
                'By category',
                style: lettering(18, weight: FontWeight.bold),
              ),
              for (final c in cats)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Row(
                    children: [
                      CategoryIcon(c),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(c.label, style: lettering(14)),
                                ),
                                Text(
                                  widget.ledger.currency.format(amounts[c]!),
                                  style: lettering(14),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            LinearProgressIndicator(
                              value: total == 0 ? 0 : amounts[c]! / total,
                              color: c.accent,
                              backgroundColor: c.tint,
                              borderRadius: BorderRadius.circular(5),
                              minHeight: 5,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
