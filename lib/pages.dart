import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'currency.dart';
import 'design.dart';
import 'ledger.dart';

class ExpenseRows extends StatelessWidget {
  const ExpenseRows({
    super.key,
    required this.currency,
    required this.entries,
    required this.edit,
    this.empty = 'No expenses yet',
    this.hint = 'Your saved expenses will appear here.',
  });
  final LedgerCurrency currency;
  final List<Expense> entries;
  final ValueChanged<Expense> edit;
  final String empty, hint;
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
                subtitle: e.note.isEmpty
                    ? null
                    : Text(
                        e.category.label,
                        style: lettering(
                          12,
                          color: colors.onSurfaceVariant,
                          weight: FontWeight.w400,
                        ),
                      ),
                trailing: Text(
                  currency.format(e.amount),
                  style: lettering(15, weight: FontWeight.bold),
                ),
                onTap: () => edit(e),
              ),
            ],
          ),
      ],
    );
  }
}

class QuickAdd extends StatelessWidget {
  const QuickAdd({super.key, required this.add});
  final ValueChanged<Category> add;
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Quick add', style: lettering(17, weight: FontWeight.bold)),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final c in Category.values)
              Expanded(
                child: InkWell(
                  onTap: () => add(c),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        CategoryIcon(c, size: 45),
                        const SizedBox(height: 7),
                        Text(c.label, style: lettering(12)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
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
  });
  final Ledger ledger;
  final DateTime day;
  final VoidCallback funds, history;
  final ValueChanged<Category> add;
  final ValueChanged<Expense> edit;
  @override
  Widget build(BuildContext context) {
    final entries = ledger.on(day);
    final card = SpendingCard(ledger: ledger, day: day, onFunds: funds),
        trend = TrendCard(ledger: ledger, day: day),
        quick = QuickAdd(add: add);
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
  const HistoryPage({super.key, required this.ledger, required this.edit});
  final Ledger ledger;
  final ValueChanged<Expense> edit;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  Category? filter;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final grouped = <String, List<Expense>>{};
    for (final e in widget.ledger.entries.where(
      (e) => filter == null || e.category == filter,
    )) {
      (grouped[e.day] ??= []).add(e);
    }
    final days = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final c in <Category?>[null, ...Category.values])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(c?.label ?? 'All'),
                    selected: filter == c,
                    onSelected: (_) => setState(() => filter = c),
                    showCheckmark: false,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (days.isEmpty)
          Panel(
            child: ExpenseRows(
              currency: widget.ledger.currency,
              entries: const [],
              edit: widget.edit,
              empty: 'No matching expenses',
              hint: 'Expenses appear here after you save them.',
            ),
          ),
        for (final day in days)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          DateFormat.yMMMEd().format(DateTime.parse(day)),
                          style: lettering(15, weight: FontWeight.bold),
                        ),
                      ),
                      Text(
                        widget.ledger.currency.format(
                          Ledger.total(grouped[day]!),
                        ),
                        style: lettering(13, color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ExpenseRows(
                    currency: widget.ledger.currency,
                    entries: grouped[day]!,
                    edit: widget.edit,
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
      for (final c in Category.values)
        c: Ledger.total(entries.where((e) => e.category == c)),
    };
    final cats = Category.values.toList()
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
