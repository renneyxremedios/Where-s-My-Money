import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'currency.dart';
import 'design.dart';
import 'forms.dart';
import 'ledger.dart';

class PlansPage extends StatelessWidget {
  const PlansPage({
    super.key,
    required this.ledger,
    required this.setBalance,
    required this.addIncome,
    required this.addExpense,
    required this.edit,
  });

  final Ledger ledger;
  final VoidCallback setBalance, addIncome, addExpense;
  final ValueChanged<PaymentSchedule> edit;

  @override
  Widget build(BuildContext context) {
    final schedules = [...ledger.schedules]
      ..sort((a, b) => a.nextDate.compareTo(b.nextDate));
    final recentIncome = [...ledger.income]
      ..sort((a, b) => b.day.compareTo(a.day));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: addIncome,
              icon: const Icon(Icons.add),
              label: const Text('Add income'),
            ),
            OutlinedButton.icon(
              onPressed: addExpense,
              icon: const Icon(Icons.add),
              label: const Text('Add recurring expense'),
            ),
          ],
        ),
        if (ledger.funds == null)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Set a starting balance to apply scheduled entries.',
                ),
                TextButton(
                  onPressed: setBalance,
                  child: const Text('Set starting balance'),
                ),
              ],
            ),
          ),
        _plans(
          context,
          'Scheduled income',
          'No income scheduled.',
          schedules.where((schedule) => schedule.isIncome),
        ),
        _plans(
          context,
          'Recurring expenses',
          'No recurring expenses yet.',
          schedules.where((schedule) => !schedule.isIncome),
        ),
        if (recentIncome.isNotEmpty)
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recent income',
                  style: lettering(17, weight: FontWeight.bold),
                ),
                for (final credit in recentIncome.take(10))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(credit.title),
                    subtitle: Text(
                      DateFormat.yMMMd().format(DateTime.parse(credit.day)),
                    ),
                    trailing: Text(ledger.currency.format(credit.amount)),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _plans(
    BuildContext context,
    String heading,
    String empty,
    Iterable<PaymentSchedule> schedules,
  ) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(heading, style: lettering(17, weight: FontWeight.bold)),
        if (schedules.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              empty,
              style: lettering(
                13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final schedule in schedules)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(schedule.title),
            subtitle: Text(
              '${schedule.frequency.label} · Next ${DateFormat.yMMMd().format(schedule.nextDate)}',
            ),
            trailing: Text(
              ledger.currency.format(schedule.amount),
              style: lettering(14, weight: FontWeight.bold),
            ),
            onTap: () => edit(schedule),
          ),
      ],
    ),
  );
}

class PlanEdit {
  const PlanEdit(this.schedule);

  final PaymentSchedule? schedule;
}

class PlanForm extends StatefulWidget {
  const PlanForm({
    super.key,
    required this.currency,
    required this.isIncome,
    this.existing,
    this.categories = Category.values,
  });

  final LedgerCurrency currency;
  final bool isIncome;
  final PaymentSchedule? existing;
  final List<Category> categories;

  @override
  State<PlanForm> createState() => _PlanFormState();
}

class _ItemDraft {
  _ItemDraft({this.name = '', this.price = ''});

  String name, price;
}

class _PlanFormState extends State<PlanForm> {
  final form = GlobalKey<FormState>();
  late String title = widget.existing?.title ?? '';
  late String incomeAmount = widget.existing == null
      ? ''
      : inputAmount(widget.existing!.incomeAmount);
  late DateTime date = widget.existing?.nextDate ?? dayOf(DateTime.now());
  late ScheduleFrequency frequency =
      widget.existing?.frequency ??
      (widget.isIncome ? ScheduleFrequency.monthly : ScheduleFrequency.weekly);
  late Category category = widget.existing?.category ?? Category.other;
  late final items = widget.existing == null
      ? [_ItemDraft()]
      : [
          for (final item in widget.existing!.items)
            _ItemDraft(name: item.name, price: inputAmount(item.amount)),
        ];

  String? requiredText(String? text) =>
      text == null || text.trim().isEmpty ? 'Required' : null;

  String? validateAmount(String? text) =>
      (parseAmount(text ?? '') ?? 0) <= 0 ? 'Enter a valid amount' : null;

  Future<void> selectDate() async {
    final today = dayOf(DateTime.now());
    var earliest = date.isBefore(today) ? date : today;
    final lastPosted = widget.existing?.lastPosted;
    if (lastPosted != null && !earliest.isAfter(lastPosted)) {
      earliest = DateTime(
        lastPosted.year,
        lastPosted.month,
        lastPosted.day + 1,
      );
    }
    final selected = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: earliest,
      lastDate: DateTime(9999, 12, 31),
    );
    if (selected != null && mounted) setState(() => date = selected);
  }

  void save() {
    if (!form.currentState!.validate()) return;
    final expenseItems = [
      if (!widget.isIncome)
        for (final item in items)
          ScheduleItem(item.name.trim(), parseAmount(item.price)!),
    ];
    if (expenseItems.fold(0, (sum, item) => sum + item.amount) > maxAmount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The total exceeds the expense limit.')),
      );
      return;
    }
    final old = widget.existing;
    Navigator.pop(
      context,
      PlanEdit(
        PaymentSchedule(
          id: old?.id ?? newId(),
          title: title.trim(),
          frequency: frequency,
          nextDate: date,
          monthDay:
              old != null && old.nextDate == date && old.frequency == frequency
              ? old.monthDay
              : date.day,
          lastPosted: old?.lastPosted,
          incomeAmount: widget.isIncome ? parseAmount(incomeAmount)! : 0,
          category: widget.isIncome ? null : category,
          items: expenseItems,
        ),
      ),
    );
  }

  Future<void> delete() async {
    final ok = await confirm(
      context,
      'Delete this plan?',
      'Future payments on this plan will stop.',
      'Delete',
    );
    if (ok && mounted) Navigator.pop(context, const PlanEdit(null));
  }

  @override
  Widget build(BuildContext context) {
    final isIncome = widget.isIncome;
    final isEditing = widget.existing != null;
    final total = items.fold(
      0,
      (sum, item) => sum + (parseAmount(item.price) ?? 0),
    );
    final currency = widget.currency;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isIncome
              ? (isEditing ? 'Edit scheduled income' : 'Schedule income')
              : (isEditing
                    ? 'Edit recurring expense'
                    : 'Add recurring expense'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    TextFormField(
                      initialValue: title,
                      onChanged: (value) => title = value,
                      maxLength: 50,
                      validator: requiredText,
                      decoration: InputDecoration(
                        labelText: 'Name',
                        hintText: isIncome ? 'e.g. Salary' : 'e.g. Groceries',
                        counterText: '',
                      ),
                    ),
                    DropdownButtonFormField<ScheduleFrequency>(
                      initialValue: frequency,
                      decoration: const InputDecoration(labelText: 'Repeat'),
                      items: [
                        for (final option in ScheduleFrequency.values)
                          if (isIncome || option != ScheduleFrequency.once)
                            DropdownMenuItem(
                              value: option,
                              child: Text(option.label),
                            ),
                      ],
                      onChanged: (value) => setState(() => frequency = value!),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today_outlined),
                      title: Text(
                        isEditing
                            ? 'Next date'
                            : frequency == ScheduleFrequency.once
                            ? 'Date'
                            : 'First date',
                      ),
                      trailing: Text(DateFormat.yMMMd().format(date)),
                      onTap: selectDate,
                    ),
                    if (isIncome)
                      TextFormField(
                        initialValue: incomeAmount,
                        onChanged: (value) => incomeAmount = value,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: validateAmount,
                        decoration: InputDecoration(
                          labelText: 'Amount (${currency.code})',
                        ),
                      )
                    else ...[
                      DropdownButtonFormField<Category>(
                        initialValue: category,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        items: [
                          for (final option in widget.categories)
                            DropdownMenuItem(
                              value: option,
                              child: Text(option.label),
                            ),
                        ],
                        onChanged: (value) => setState(() => category = value!),
                      ),
                      Text(
                        'Expense items',
                        style: lettering(17, weight: FontWeight.bold),
                      ),
                      for (final item in items)
                        Row(
                          key: ObjectKey(item),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: [
                            Expanded(
                              child: TextFormField(
                                initialValue: item.name,
                                onChanged: (value) => item.name = value,
                                maxLength: 60,
                                validator: requiredText,
                                decoration: const InputDecoration(
                                  labelText: 'Item',
                                  counterText: '',
                                ),
                              ),
                            ),
                            Expanded(
                              child: TextFormField(
                                initialValue: item.price,
                                onChanged: (value) =>
                                    setState(() => item.price = value),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                validator: validateAmount,
                                decoration: InputDecoration(
                                  labelText: 'Cost (${currency.code})',
                                ),
                              ),
                            ),
                            if (items.length > 1)
                              IconButton(
                                tooltip: 'Remove item',
                                onPressed: () =>
                                    setState(() => items.remove(item)),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                          ],
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => items.add(_ItemDraft())),
                            icon: const Icon(Icons.add),
                            label: const Text('Add item'),
                          ),
                          Flexible(
                            child: Text('Total ${currency.format(total)}'),
                          ),
                        ],
                      ),
                    ],
                    FilledButton(
                      onPressed: save,
                      child: const Text('Save plan'),
                    ),
                    if (isEditing)
                      TextButton(
                        onPressed: delete,
                        child: const Text('Delete plan'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
