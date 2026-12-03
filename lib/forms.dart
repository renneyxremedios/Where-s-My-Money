import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'amount_keypad.dart';
import 'currency.dart';
import 'ledger.dart';
import 'design.dart';

bool get useFullScreenEntry =>
    kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

class CurrencyPicker extends StatelessWidget {
  const CurrencyPicker({super.key, required this.selected});

  final LedgerCurrency selected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Currency',
                    style: lettering(24, weight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            for (final currency in LedgerCurrency.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(currency.label),
                leading: SizedBox(width: 44, child: Text(currency.code)),
                selected: currency == selected,
                trailing: currency == selected ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, currency),
              ),
          ],
        ),
      ),
    );
  }
}

class EntryForm extends StatefulWidget {
  const EntryForm({
    super.key,
    this.expense,
    this.initialCategory,
    this.fundsTitle,
    this.allowZero = false,
    required this.currency,
    required this.counted,
  });
  final Expense? expense;
  final Category? initialCategory;
  final String? fundsTitle;
  final LedgerCurrency currency;
  final bool allowZero, counted;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> with WidgetsBindingObserver {
  final noteFocus = FocusNode();
  final amountDisplay = GlobalKey();
  late bool keypadOpen = useFullScreenEntry;
  late final amount = TextEditingController(
    text: widget.expense == null ? '' : inputAmount(widget.expense!.amount),
  );
  late final note = TextEditingController(text: widget.expense?.note ?? '');
  late Category category =
      widget.expense?.category ?? widget.initialCategory ?? Category.food;
  late DateTime day = widget.expense == null
      ? dayOf(DateTime.now())
      : DateTime.parse(widget.expense!.day);
  String? error;

  @override
  void initState() {
    super.initState();
    if (useFullScreenEntry) {
      WidgetsBinding.instance.addObserver(this);
      noteFocus.addListener(hideKeypadForNote);
    }
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !noteFocus.hasFocus) return;
      final field = noteFocus.context;
      if (field != null) Scrollable.ensureVisible(field, alignment: 0.25);
    });
  }

  void hideKeypadForNote() {
    if (noteFocus.hasFocus && keypadOpen) {
      setState(() => keypadOpen = false);
      didChangeMetrics();
    }
  }

  @override
  void dispose() {
    if (useFullScreenEntry) WidgetsBinding.instance.removeObserver(this);
    noteFocus.dispose();
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  void openKeypad() {
    noteFocus.unfocus();
    setState(() => keypadOpen = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final display = amountDisplay.currentContext;
      if (display != null) Scrollable.ensureVisible(display);
    });
  }

  void typeAmount(String key) {
    final current = amount.text;
    final next = current.isEmpty && key == '.' ? '0.' : current + key;
    if (RegExp(r'^\d{1,9}(\.\d{0,2})?$').hasMatch(next)) {
      updateAmount(next);
    }
  }

  void deleteDigit() {
    final current = amount.text;
    if (current.isNotEmpty) {
      updateAmount(current.substring(0, current.length - 1));
    }
  }

  void updateAmount(String text) {
    setState(() {
      amount.text = text;
      error = null;
    });
  }

  void save() {
    final text = amount.text;
    final cents = parseAmount(
      useFullScreenEntry && text.endsWith('.')
          ? text.substring(0, text.length - 1)
          : text,
    );
    if (cents == null || (!widget.allowZero && cents == 0)) {
      setState(() {
        error = widget.allowZero
            ? 'Enter a valid amount, including zero.'
            : 'Enter an amount greater than zero (up to 2 decimal places).';
      });
      if (useFullScreenEntry) openKeypad();
      return;
    }
    if (widget.fundsTitle != null) {
      Navigator.pop(context, cents);
      return;
    }
    Navigator.pop(
      context,
      Expense(
        id: widget.expense?.id ?? newId(),
        amount: cents,
        category: category,
        note: note.text.trim(),
        day: dayKey(day),
        counted: widget.expense?.counted ?? widget.counted,
      ),
    );
  }

  Widget amountEntry() {
    final label = 'Amount (${widget.currency.code})';
    final prefix = widget.currency.prefix.trimRight();
    if (!useFullScreenEntry) {
      return TextField(
        key: const Key('amount'),
        controller: amount,
        autofocus: true,
        maxLength: 12,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => save(),
        style: lettering(32, weight: FontWeight.bold),
        decoration: InputDecoration(
          labelText: label,
          prefixText: '$prefix ',
          hintText: '0',
          counterText: '',
          errorText: error,
          errorMaxLines: 2,
        ),
      );
    }
    final value = '$prefix ${amount.text.isEmpty ? '0' : amount.text}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                key: amountDisplay,
                label: label,
                value: value,
                button: true,
                onTap: openKeypad,
                child: ExcludeSemantics(
                  child: InkWell(
                    onTap: openKeypad,
                    borderRadius: BorderRadius.circular(13),
                    child: InputDecorator(
                      isFocused: keypadOpen,
                      decoration: InputDecoration(
                        labelText: label,
                        errorText: error,
                        errorMaxLines: 2,
                      ),
                      child: Text(
                        value,
                        style: lettering(32, weight: FontWeight.bold),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (keypadOpen) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => setState(() => keypadOpen = false),
                child: const Text('Done'),
              ),
            ],
          ],
        ),
        if (keypadOpen) ...[
          const SizedBox(height: 10),
          AmountKeypad(onNumber: typeAmount, onBackspace: deleteDigit),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = widget.fundsTitle == null;
    final colors = Theme.of(context).colorScheme;
    final title =
        widget.fundsTitle ??
        (widget.expense == null ? 'Add expense' : 'Edit expense');
    return Padding(
      padding: EdgeInsets.only(
        bottom: useFullScreenEntry
            ? 0
            : MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!useFullScreenEntry && isExpense)
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outlineVariant,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: lettering(24, weight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (widget.fundsTitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    widget.allowZero
                        ? 'Enter what you have now. Earlier expenses are already accounted for.'
                        : 'This amount will be added to your available money.',
                    style: lettering(
                      14,
                      color: colors.onSurfaceVariant,
                      weight: FontWeight.w400,
                    ),
                  ),
                ),
              if (isExpense) ...[
                const SizedBox(height: 20),
                Text('Category', style: lettering(14)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final c in Category.values)
                      Expanded(
                        child: Semantics(
                          selected: c == category,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(13),
                            onTap: () => setState(() => category = c),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: c == category
                                      ? colors.primary
                                      : Colors.transparent,
                                ),
                              ),
                              child: Column(
                                children: [
                                  CategoryIcon(c, size: 36),
                                  const SizedBox(height: 6),
                                  Text(
                                    c.label,
                                    style: lettering(
                                      11,
                                      color: c == category
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined, size: 20),
                  title: const Text('Date'),
                  trailing: Text(
                    day == dayOf(DateTime.now())
                        ? 'Today'
                        : DateFormat.yMMMd().format(day),
                  ),
                  onTap: () async {
                    final selected = await showDatePicker(
                      context: context,
                      initialDate: day,
                      firstDate: DateTime(1900),
                      lastDate: dayOf(DateTime.now()).isAfter(day)
                          ? DateTime.now()
                          : day,
                    );
                    if (selected != null && mounted) {
                      setState(() => day = selected);
                    }
                  },
                ),
                TextField(
                  key: const Key('note'),
                  controller: note,
                  focusNode: noteFocus,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    hintText: 'e.g. Coffee',
                    counterText: '',
                  ),
                  textInputAction: useFullScreenEntry
                      ? TextInputAction.done
                      : TextInputAction.next,
                  onSubmitted: useFullScreenEntry ? (_) => openKeypad() : null,
                ),
              ],
              const SizedBox(height: 18),
              amountEntry(),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: save,
                  child: Text(
                    isExpense
                        ? 'Save expense'
                        : widget.allowZero
                        ? 'Set balance'
                        : 'Add money',
                  ),
                ),
              ),
              if (widget.expense != null)
                Center(
                  child: TextButton.icon(
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('Delete expense'),
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                    onPressed: () async {
                      final ok = await confirm(
                        context,
                        'Delete this expense?',
                        'The expense will be removed and your totals will be updated.',
                        'Delete',
                      );
                      if (ok && context.mounted) {
                        Navigator.pop(context, 'delete');
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
