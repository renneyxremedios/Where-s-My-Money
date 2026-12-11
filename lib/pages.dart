import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'currency.dart';
import 'design.dart';
import 'expense_location.dart';
import 'ledger.dart';
import 'receivables_page.dart';

class ExpenseRows extends StatelessWidget {
  const ExpenseRows({
    super.key,
    required this.currency,
    required this.entries,
    this.edit,
    this.empty = 'No expenses yet',
    this.hint = 'Your saved expenses will appear here.',
    this.openHistory,
    this.receivablePerson,
  });
  final LedgerCurrency currency;
  final List<Expense> entries;
  final ValueChanged<Expense>? edit;
  final String empty, hint;
  final VoidCallback? openHistory;
  final ReceivablePerson? receivablePerson;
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
                    if (e.note.isNotEmpty || receivablePerson != null)
                      Text(
                        [
                          e.category.label,
                          if (receivablePerson case final person?) person.name,
                        ].join(' · '),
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
                              ? 'View location in Ledger'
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
                onTap: openHistory ?? (edit == null ? null : () => edit!(e)),
              ),
            ],
          ),
      ],
    );
  }
}

class QuickAdd extends StatefulWidget {
  const QuickAdd({
    super.key,
    required this.add,
    required this.custom,
    required this.receivable,
    required this.categories,
  });
  final ValueChanged<Category> add;
  final VoidCallback custom, receivable;
  final List<Category> categories;

  @override
  State<QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<QuickAdd> {
  bool showCustomCategories = false;

  Widget categoryButton(Category category, VoidCallback onTap) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          CategoryIcon(category, size: 45),
          const SizedBox(height: 7),
          Text(
            category.label,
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
  Widget build(BuildContext context) {
    final customCategories = widget.categories.where((c) => c.isCustom);
    final colors = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Panel(
      padding: 0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Quick add',
                        style: lettering(17, weight: FontWeight.bold),
                      ),
                    ),
                    Tooltip(
                      message: 'Add custom category',
                      child: FilledButton(
                        onPressed: widget.custom,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(60, 36),
                          padding: EdgeInsets.zero,
                        ),
                        child: const Icon(Icons.add, size: 20),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final category in Category.values)
                      if (category != Category.other)
                        Expanded(
                          child: categoryButton(
                            category,
                            () => widget.add(category),
                          ),
                        ),
                    Expanded(
                      child: categoryButton(
                        Category.receivables,
                        widget.receivable,
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: duration,
                  alignment: Alignment.topCenter,
                  child: !showCustomCategories
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: customCategories.isEmpty
                              ? const Text(
                                  'No custom categories yet.',
                                  textAlign: TextAlign.center,
                                )
                              : Wrap(
                                  spacing: 4,
                                  runSpacing: 8,
                                  children: [
                                    for (final category in customCategories)
                                      SizedBox(
                                        width: 84,
                                        child: categoryButton(
                                          category,
                                          () => widget.add(category),
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            expanded: showCustomCategories,
            child: Tooltip(
              message: showCustomCategories
                  ? 'Hide custom categories'
                  : 'Show custom categories',
              child: InkWell(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
                hoverColor: colors.primary.withValues(alpha: .08),
                onTap: () => setState(() {
                  showCustomCategories = !showCustomCategories;
                }),
                child: SizedBox(
                  height: 36,
                  child: Center(
                    child: AnimatedRotation(
                      turns: showCustomCategories ? .5 : 0,
                      duration: duration,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: colors.primary,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TodayPage extends StatelessWidget {
  const TodayPage({
    super.key,
    required this.ledger,
    required this.day,
    required this.funds,
    required this.moneyBreakdown,
    required this.add,
    required this.edit,
    required this.history,
    required this.custom,
    required this.receivable,
  });
  final Ledger ledger;
  final DateTime day;
  final VoidCallback funds, moneyBreakdown, history, custom, receivable;
  final ValueChanged<Category> add;
  final ValueChanged<Expense> edit;
  @override
  Widget build(BuildContext context) {
    final entries = ledger.on(day);
    final card = SpendingCard(
          ledger: ledger,
          day: day,
          onFunds: funds,
          onMoneyBreakdown: moneyBreakdown,
        ),
        quick = QuickAdd(
          add: add,
          custom: custom,
          receivable: receivable,
          categories: ledger.categories,
        );
    final activity = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Today's expenses",
            style: lettering(17, weight: FontWeight.bold),
          ),
          ExpenseRows(
            currency: ledger.currency,
            entries: entries,
            edit: edit,
            openHistory: history,
            empty: 'No expenses today',
            hint: 'Choose a category in Quick add to record a purchase.',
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
                  Expanded(child: quick),
                ],
              ),
              const SizedBox(height: 18),
              activity,
            ],
          );
        }
        return Column(
          children: [
            card,
            const SizedBox(height: 14),
            quick,
            const SizedBox(height: 14),
            activity,
          ],
        );
      },
    );
  }
}

class LedgerPage extends StatefulWidget {
  const LedgerPage({
    super.key,
    required this.ledger,
    this.onFilterChanged,
    this.edit,
    this.editCredit,
    this.addPerson,
    this.addCustomCategory,
    this.openPerson,
  });
  final Ledger ledger;
  final ValueChanged<Category?>? onFilterChanged;
  final void Function(Expense expense, Category? filter)? edit;
  final void Function(IncomeCredit credit, Category? filter)? editCredit;
  final VoidCallback? addPerson, addCustomCategory;
  final ValueChanged<ReceivablePerson>? openPerson;
  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

class _LedgerPageState extends State<LedgerPage> {
  Category? filter;
  bool moneyOnly = false;

  void setFilter(Category? category, {bool cashInOnly = false}) {
    setState(() {
      filter = category;
      moneyOnly = cashInOnly;
    });
    widget.onFilterChanged?.call(category);
  }

  Widget filterControls(Ledger ledger) => LayoutBuilder(
    builder: (context, bounds) {
      final colors = Theme.of(context).colorScheme;
      final showsReceivables = filter == Category.receivables;
      final add = showsReceivables
          ? widget.addPerson
          : widget.addCustomCategory;
      final textScaler = MediaQuery.textScalerOf(context);
      final scaledWidth = bounds.maxWidth * (14 / textScaler.scale(14));
      final actionTextScale = textScaler.scale(13) / 13;
      final actionWidth = (90 * actionTextScale).clamp(
        0.0,
        bounds.maxWidth * .48,
      );
      final categoryCount = scaledWidth >= 620
          ? 3
          : scaledWidth >= 430
          ? 1
          : 0;
      final categories = ledger.categories.where(
        (category) => widget.edit == null || category != Category.other,
      );
      final visible = [
        null,
        Category.receivables,
        ...categories.take(categoryCount),
      ];
      final overflowSelected = moneyOnly || !visible.contains(filter);
      final selectedOption = moneyOnly
          ? _LedgerFilter.moneyIn
          : overflowSelected
          ? filter
          : null;
      final overflowOptions = <Object, String>{
        _LedgerFilter.moneyIn: 'Money in',
        for (final category in categories.skip(categoryCount))
          category: category.label,
      };
      // Shared widths keep the indicator behind the active tab as it slides.
      final scale = actionTextScale.clamp(.85, 2.5);
      final compact = scaledWidth < 345;
      final widths = <double>[
        (compact ? 34 : 43) * scale,
        (compact ? 89 : 101) * scale,
        for (final category in visible.skip(2))
          (category!.label.length * 7.5 + 22).clamp(60.0, 115.0) * scale,
        (compact ? 63 : 99) * scale,
      ];
      final active = overflowSelected
          ? widths.length - 1
          : visible.indexOf(filter);
      final start = widths
          .take(active)
          .fold(0.0, (total, width) => total + width);
      final motion = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 230);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      AnimatedPositionedDirectional(
                        start: start + 2,
                        width: widths[active] - 4,
                        top: 2,
                        bottom: 2,
                        duration: motion,
                        curve: Curves.easeOutCubic,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (index, category) in visible.indexed)
                            SizedBox(
                              width: widths[index],
                              child: Semantics(
                                selected: active == index,
                                child: SpringPress(
                                  child: TextButton(
                                    onPressed: () => setFilter(category),
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(0, 32),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      foregroundColor: active == index
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                      textStyle: lettering(13),
                                    ),
                                    child: Text(
                                      category?.label ?? 'All',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          SizedBox(
                            width: widths.last,
                            child: SpringPress(
                              child: PopupMenuButton<Object>(
                                tooltip: 'More categories',
                                position: PopupMenuPosition.under,
                                offset: const Offset(0, 4),
                                color: colors.surface,
                                surfaceTintColor: Colors.transparent,
                                elevation: 5,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                  side: BorderSide(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(8),
                                onSelected: (value) =>
                                    value == _LedgerFilter.moneyIn
                                    ? setFilter(null, cashInOnly: true)
                                    : setFilter(value as Category),
                                itemBuilder: (_) => [
                                  for (final option in overflowOptions.entries)
                                    PopupMenuItem(
                                      value: option.key,
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              option.value,
                                              style: lettering(
                                                14,
                                                color: colors.onSurface,
                                              ),
                                            ),
                                          ),
                                          if (option.key == selectedOption) ...[
                                            const SizedBox(width: 8),
                                            Icon(
                                              Icons.check,
                                              size: 18,
                                              color: colors.primary,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                ],
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth: widths.last - 38,
                                          ),
                                          child: Text(
                                            overflowSelected
                                                ? moneyOnly
                                                      ? 'Money in'
                                                      : filter!.label
                                                : 'More',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: lettering(
                                              13,
                                              color: colors.onSurface,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          color: colors.onSurfaceVariant,
                                          size: 18,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (add != null) ...[
            const SizedBox(width: 8),
            SpringPress(
              child: FilledButton(
                onPressed: add,
                style: FilledButton.styleFrom(
                  fixedSize: Size(actionWidth, 32 * actionTextScale),
                  shape: showsReceivables
                      ? null
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  textStyle: lettering(13, weight: FontWeight.w400),
                ),
                child: Text(
                  showsReceivables ? 'Add account' : 'Custom',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final ledger = widget.ledger;
    if (filter == Category.receivables && widget.openPerson != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          filterControls(ledger),
          const SizedBox(height: 16),
          ReceivablesPanel(ledger: ledger, openPerson: widget.openPerson!),
        ],
      );
    }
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
          for (final credit in [...ledger.additions, ...ledger.income])
            if (filter == null || filter == credit.category)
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
        filterControls(ledger),
        const SizedBox(height: 16),
        if (days.isEmpty)
          Panel(
            child: ExpenseRows(
              currency: ledger.currency,
              entries: const [],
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
                        receivablePerson: ledger.personFor(expense.personId),
                        edit: widget.edit == null
                            ? null
                            : (entry) => widget.edit!(entry, filter),
                      ),
                    if (transaction.credit case final credit?)
                      ListTile(
                        onTap: widget.editCredit == null
                            ? null
                            : () => widget.editCredit!(credit, filter),
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          backgroundColor: Color(0x1948A860),
                          child: Icon(Icons.add_rounded, color: incomeColor),
                        ),
                        title: Text(credit.title, style: lettering(15)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [
                                if (credit.category case final category?)
                                  category.label,
                                if (ledger.personFor(credit.personId)
                                    case final person?)
                                  person.name,
                                if (ledger.additions.contains(credit))
                                  credit.moneyType ?? defaultMoneyType,
                                credit.time ?? 'Time not recorded',
                              ].join(' · '),
                              style: lettering(
                                12,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                weight: FontWeight.w400,
                              ),
                            ),
                            if (credit.location case final pin?)
                              TextButton.icon(
                                onPressed: () => openExpenseMap(context, pin),
                                icon: const Icon(
                                  Icons.location_on_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  pin.name.isEmpty ? 'View pin' : pin.name,
                                ),
                              ),
                          ],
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

enum _LedgerFilter { moneyIn }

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
          e.personId == null &&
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
        const SizedBox(height: 16),
        TrendCard(ledger: widget.ledger, day: widget.day),
      ],
    );
  }
}
