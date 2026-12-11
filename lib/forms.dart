import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'amount_keypad.dart';
import 'currency.dart';
import 'ledger.dart';
import 'design.dart';
import 'expense_location.dart';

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

typedef MoneyAddition = ({int amount, String moneyType});
typedef QuickReceivable = ({Expense loan, ReceivablePerson newPerson});

class EntryForm extends StatefulWidget {
  const EntryForm({
    super.key,
    this.expense,
    this.initialCategory,
    this.quick = false,
    this.lockCategory = false,
    this.type = TransactionType.cashOut,
    this.chooseCustomCategory,
    this.fundsTitle,
    this.allowZero = false,
    this.credit,
    this.moneyTypes,
    this.receivablePeople = const [],
    this.receivableLoans,
    this.validateTransaction,
    this.categories = Category.values,
    required this.currency,
    required this.counted,
  });
  final Expense? expense;
  final IncomeCredit? credit;
  final List<String>? moneyTypes;
  final List<ReceivablePerson> receivablePeople;
  final List<ReceivableLoan> Function(String)? receivableLoans;
  final void Function(Object)? validateTransaction;
  final List<Category> categories;
  final Category? initialCategory;
  final TransactionType type;
  final Future<Category?> Function()? chooseCustomCategory;
  final String? fundsTitle;
  final LedgerCurrency currency;
  final bool allowZero, counted, quick, lockCategory;
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> with WidgetsBindingObserver {
  final noteFocus = FocusNode();
  final placeFocus = FocusNode();
  final nameFocus = FocusNode();
  final amountFocus = FocusNode();
  final personName = TextEditingController();
  final amountDisplay = GlobalKey();
  bool get quickReceivable =>
      widget.quick && widget.initialCategory == Category.receivables;
  bool get enterReceivableName =>
      quickReceivable && isCashOut && personId == null;
  late bool keypadOpen = useFullScreenEntry;
  late final amount = TextEditingController(
    text: widget.credit != null
        ? inputAmount(widget.credit!.amount)
        : widget.expense == null
        ? ''
        : inputAmount(widget.expense!.amount),
  );
  late final note = TextEditingController(
    text: widget.credit?.title ?? widget.expense?.note ?? '',
  );
  late ExpenseLocation? location =
      widget.expense?.location ?? widget.credit?.location;
  late final placeName = TextEditingController(text: location?.name ?? '');
  bool findingLocation = false;
  late String moneyType =
      widget.moneyTypes?.firstWhere(
        (type) =>
            type.toLowerCase() ==
            (widget.credit?.moneyType ?? widget.expense?.moneyType)
                ?.toLowerCase(),
        orElse: () => defaultMoneyType,
      ) ??
      defaultMoneyType;
  String? customMoneyType;
  late String? personId = widget.expense?.personId ?? widget.credit?.personId;
  late String? loanSelection =
      widget.credit?.loanId ?? (allowsOriginalAllocation ? '' : null);
  String? personError, loanError, transactionError;
  bool get allowsOriginalAllocation =>
      widget.credit?.personId != null &&
      widget.credit!.personId == personId &&
      widget.credit!.loanId == null;
  String? locationError;
  late Category category =
      widget.expense?.category ??
      widget.credit?.category ??
      widget.initialCategory ??
      Category.food;
  late TransactionType type = widget.credit == null
      ? widget.type
      : TransactionType.cashIn;
  bool get isCashOut => type == TransactionType.cashOut;
  bool get hasCategory =>
      widget.fundsTitle == null &&
      (widget.credit == null || widget.credit!.category != null);
  late DateTime day = widget.credit != null
      ? DateTime.parse(widget.credit!.day)
      : widget.expense == null
      ? dayOf(DateTime.now())
      : DateTime.parse(widget.expense!.day);
  String? error;
  late String? time = widget.credit != null
      ? widget.credit!.time
      : widget.expense == null
      ? timeKey(DateTime.now())
      : widget.expense!.time;

  @override
  void initState() {
    super.initState();
    if (useFullScreenEntry) {
      WidgetsBinding.instance.addObserver(this);
      noteFocus.addListener(hideKeypadForText);
      placeFocus.addListener(hideKeypadForText);
      nameFocus.addListener(hideKeypadForText);
    }
  }

  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focus = nameFocus.hasFocus
          ? nameFocus
          : placeFocus.hasFocus
          ? placeFocus
          : noteFocus;
      if (!focus.hasFocus) return;
      final field = focus.context;
      if (field != null) Scrollable.ensureVisible(field, alignment: 0.25);
    });
  }

  void hideKeypadForText() {
    if ((noteFocus.hasFocus || placeFocus.hasFocus || nameFocus.hasFocus) &&
        keypadOpen) {
      setState(() => keypadOpen = false);
      didChangeMetrics();
    }
  }

  @override
  void dispose() {
    if (useFullScreenEntry) WidgetsBinding.instance.removeObserver(this);
    noteFocus.dispose();
    placeFocus.dispose();
    nameFocus.dispose();
    amountFocus.dispose();
    personName.dispose();
    placeName.dispose();
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  void openKeypad() {
    noteFocus.unfocus();
    placeFocus.unfocus();
    nameFocus.unfocus();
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

  Future<void> pinLocation() async {
    setState(() {
      findingLocation = true;
      locationError = null;
    });
    try {
      final pin = await currentExpenseLocation();
      if (mounted) setState(() => location = pin);
    } catch (error) {
      if (mounted) setState(() => locationError = locationErrorMessage(error));
    } finally {
      if (mounted) setState(() => findingLocation = false);
    }
  }

  void save() {
    if (findingLocation) return;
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
      Navigator.pop(context, (amount: cents, moneyType: moneyType));
      return;
    }
    if (enterReceivableName) {
      saveQuickReceivable(cents);
      return;
    }
    final isReceivable = category == Category.receivables;
    if (isReceivable && personId == null) {
      setState(
        () => personError = quickReceivable
            ? 'Choose a saved person.'
            : 'Choose a person.',
      );
      return;
    }
    if (isReceivable && !isCashOut && loanSelection == null) {
      setState(() => loanError = 'Choose the loan being repaid.');
      return;
    }
    final now = widget.quick ? DateTime.now() : null;
    final date = dayKey(now ?? day);
    final entryTime = now == null ? time : timeKey(now);
    final description = note.text.trim();
    final pin = location == null
        ? null
        : ExpenseLocation(
            location!.latitude,
            location!.longitude,
            name: placeName.text.trim(),
          );
    if (!isCashOut) {
      if (widget.credit != null && description.isEmpty) {
        setState(() => error = 'Enter a name for this money entry.');
        return;
      }
      submitTransaction(
        IncomeCredit(
          description.isEmpty ? 'Cash In' : description,
          cents,
          date,
          time: entryTime,
          moneyType: widget.moneyTypes == null
              ? widget.credit?.moneyType
              : moneyType,
          category: hasCategory ? category : null,
          location: pin,
          personId: isReceivable ? personId : null,
          loanId: isReceivable && loanSelection != '' ? loanSelection : null,
        ),
      );
      return;
    }
    submitTransaction(
      Expense(
        id: widget.expense?.id ?? newId(),
        amount: cents,
        category: category,
        note: description,
        location: pin,
        day: date,
        time: entryTime,
        counted: isReceivable || (widget.expense?.counted ?? widget.counted),
        moneyType: widget.quick ? null : moneyType,
        personId: isReceivable ? personId : null,
      ),
    );
  }

  void saveQuickReceivable(int cents) {
    final name = personName.text.trim();
    if (name.isEmpty || name.length > 40) {
      setState(() => personError = 'Enter a name up to 40 characters.');
      nameFocus.requestFocus();
      return;
    }
    if (matchingPeople(name).isNotEmpty) {
      setState(() => personError = 'Choose a saved person from the dropdown.');
      return;
    }
    final person = ReceivablePerson(
      newId(),
      Category.custom(name, symbol: CategorySymbol.person),
    );
    final now = DateTime.now();
    Navigator.pop<QuickReceivable>(context, (
      newPerson: person,
      loan: Expense(
        id: newId(),
        amount: cents,
        category: Category.receivables,
        note: note.text.trim(),
        day: dayKey(now),
        time: timeKey(now),
        counted: true,
        personId: person.id,
      ),
    ));
  }

  void submitTransaction(Object transaction) {
    try {
      widget.validateTransaction?.call(transaction);
    } on FormatException catch (error) {
      setState(() => transactionError = error.message);
      return;
    }
    Navigator.pop(context, transaction);
  }

  Iterable<ReceivablePerson> matchingPeople(String input) {
    final name = input.trim().toLowerCase();
    return widget.receivablePeople.where(
      (person) => person.name.toLowerCase() == name,
    );
  }

  void selectPerson(String? id) => setState(() {
    if (id != personId) loanSelection = null;
    personId = id;
    personError = null;
    loanError = null;
    transactionError = null;
  });

  Widget editablePersonEntry() => TextField(
    controller: personName,
    focusNode: nameFocus,
    maxLength: 40,
    textCapitalization: TextCapitalization.words,
    textInputAction: TextInputAction.next,
    onSubmitted: (_) =>
        useFullScreenEntry ? openKeypad() : amountFocus.requestFocus(),
    onChanged: (value) => selectPerson(matchingPeople(value).singleOrNull?.id),
    decoration: InputDecoration(
      labelText: 'Person',
      hintText: isCashOut ? 'Type or choose a name' : 'Enter a saved name',
      errorText: personError,
      errorMaxLines: 2,
      counterText: '',
      suffixIcon: PopupMenuButton<ReceivablePerson>(
        key: const Key('receivable-person'),
        tooltip: widget.receivablePeople.isEmpty
            ? 'No saved people'
            : 'Choose a saved person',
        enabled: widget.receivablePeople.isNotEmpty,
        icon: const Icon(Icons.arrow_drop_down),
        onSelected: (person) {
          personName.value = TextEditingValue(
            text: person.name,
            selection: TextSelection.collapsed(offset: person.name.length),
          );
          selectPerson(person.id);
        },
        itemBuilder: (_) => [
          for (final person in widget.receivablePeople)
            PopupMenuItem(value: person, child: Text(person.name)),
        ],
      ),
    ),
  );

  Widget personEntry() => InputDecorator(
    decoration: InputDecoration(labelText: 'Person', errorText: personError),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        key: const Key('receivable-person'),
        value: personId,
        isDense: true,
        isExpanded: true,
        hint: const Text('Choose a person'),
        disabledHint: const Text('No saved people'),
        items: [
          for (final person in widget.receivablePeople)
            DropdownMenuItem(
              value: person.id,
              child: Row(
                children: [
                  CategoryIcon(person.appearance, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(person.name, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
        ],
        onChanged: selectPerson,
      ),
    ),
  );

  Widget loanEntry() {
    final loans = widget.receivableLoans!(personId!)
        .where((loan) => loan.remaining > 0)
        .toList();
    String label(ReceivableLoan loan) =>
        'Loan ${loan.number} · ${widget.currency.format(loan.remaining)} remaining';
    return InputDecorator(
      decoration: InputDecoration(labelText: 'Loan', errorText: loanError),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const Key('receivable-loan'),
          value: loanSelection,
          isDense: true,
          isExpanded: true,
          hint: const Text('Choose a loan'),
          disabledHint: const Text('No outstanding loans'),
          selectedItemBuilder: (_) => [
            if (allowsOriginalAllocation) const Text('Original allocation'),
            for (final loan in loans)
              Text(label(loan), overflow: TextOverflow.ellipsis),
          ],
          items: [
            if (allowsOriginalAllocation)
              const DropdownMenuItem(
                value: '',
                child: Text('Original allocation'),
              ),
            for (final loan in loans)
              DropdownMenuItem(
                value: loan.expense.id,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label(loan), overflow: TextOverflow.ellipsis),
                    Text(
                      [
                        DateFormat.yMMMd().format(
                          DateTime.parse(loan.expense.day),
                        ),
                        if (loan.expense.note.isNotEmpty) loan.expense.note,
                      ].join(' · '),
                      style: lettering(12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
          onChanged: loans.isEmpty && !allowsOriginalAllocation
              ? null
              : (value) => setState(() {
                  loanSelection = value;
                  loanError = null;
                  transactionError = null;
                }),
        ),
      ),
    );
  }

  Widget moneyTypeEntry() {
    final types = [...widget.moneyTypes!, ?customMoneyType];
    return InputDecorator(
      decoration: const InputDecoration(labelText: 'Money type'),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: moneyType,
          isExpanded: true,
          isDense: true,
          items: [
            for (final type in types)
              DropdownMenuItem(
                value: type,
                child: Text(type, overflow: TextOverflow.ellipsis),
              ),
            const DropdownMenuItem(value: '', child: Text('Add custom type…')),
          ],
          onChanged: (type) async {
            if (type == null) return;
            if (type.isNotEmpty) {
              setState(() => moneyType = type);
              return;
            }
            final custom = await showDialog<String>(
              context: context,
              builder: (_) => const _MoneyTypeDialog(),
            );
            if (!mounted || custom == null) return;
            final existing = types
                .where((type) => type.toLowerCase() == custom.toLowerCase())
                .firstOrNull;
            setState(() {
              if (existing == null) customMoneyType = custom;
              moneyType = existing ?? custom;
            });
          },
        ),
      ),
    );
  }

  Widget noteEntry() => TextField(
    key: const Key('note'),
    controller: note,
    focusNode: noteFocus,
    maxLength: 120,
    decoration: InputDecoration(
      labelText: widget.credit == null ? 'Note (optional)' : 'Name',
      hintText: quickReceivable
          ? null
          : isCashOut
          ? 'e.g. Coffee'
          : 'e.g. Added money',
      counterText: '',
    ),
    textInputAction: TextInputAction.done,
    onSubmitted: useFullScreenEntry && !widget.quick
        ? (_) => openKeypad()
        : null,
  );

  Future<void> selectCategory(Category selected) async {
    final choose = widget.chooseCustomCategory;
    final next = selected == Category.other && choose != null
        ? await choose()
        : selected;
    if (mounted && next != null) setState(() => category = next);
  }

  Widget categoryEntry() {
    final colors = Theme.of(context).colorScheme;
    final categories = widget.lockCategory
        ? [category]
        : {
            ...widget.categories.where((item) => item != Category.other),
            if (category != Category.other) category,
            Category.other,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Category', style: lettering(14)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in categories)
              SizedBox(
                width: 100,
                child: Semantics(
                  selected: item == category,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(13),
                    onTap: widget.lockCategory
                        ? null
                        : () => selectCategory(item),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: item == category
                              ? colors.primary
                              : Colors.transparent,
                        ),
                      ),
                      child: Column(
                        children: [
                          CategoryIcon(item, size: 36),
                          const SizedBox(height: 6),
                          Text(
                            !widget.lockCategory &&
                                    widget.chooseCustomCategory != null &&
                                    item == Category.other
                                ? 'Custom'
                                : item.label,
                            textAlign: TextAlign.center,
                            style: lettering(
                              11,
                              color: item == category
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
      ],
    );
  }

  Widget transactionTypeEntry() {
    final colors = Theme.of(context).colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Transaction type', style: lettering(14)),
        const SizedBox(height: 10),
        Material(
          color: colors.surfaceContainerHighest,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedAlign(
                  duration: duration,
                  curve: Curves.easeInOut,
                  alignment: isCashOut
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    heightFactor: 1,
                    child: AnimatedContainer(
                      duration: duration,
                      decoration: ShapeDecoration(
                        color: transactionColor(type),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final option in TransactionType.values)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: type == option,
                        child: InkWell(
                          overlayColor: const WidgetStatePropertyAll(
                            Colors.transparent,
                          ),
                          splashFactory: NoSplash.splashFactory,
                          onTap: () => setState(() {
                            type = option;
                            personError = null;
                            loanError = null;
                            transactionError = null;
                          }),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 10,
                              ),
                              child: Center(
                                child: Text(
                                  option.label,
                                  textAlign: TextAlign.center,
                                  style: lettering(
                                    12,
                                    color: type == option
                                        ? Colors.black
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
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
      ],
    );
  }

  Widget amountEntry() {
    final label = 'Amount (${widget.currency.code})';
    final prefix = widget.currency.prefix.trimRight();
    if (!useFullScreenEntry) {
      return TextField(
        key: const Key('amount'),
        controller: amount,
        focusNode: amountFocus,
        autofocus: true,
        maxLength: 12,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: widget.fundsTitle == null
            ? TextInputAction.next
            : TextInputAction.done,
        onSubmitted: (_) =>
            widget.fundsTitle == null ? noteFocus.requestFocus() : save(),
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
    final isTransaction = widget.fundsTitle == null;
    final colors = Theme.of(context).colorScheme;
    final title =
        widget.fundsTitle ??
        (widget.credit != null
            ? 'Edit money'
            : quickReceivable
            ? 'Receivables'
            : widget.quick
            ? 'Quick add'
            : widget.expense == null
            ? type.label
            : 'Edit expense');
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
              if (!useFullScreenEntry && isTransaction)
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
              if (hasCategory && category != Category.receivables) ...[
                const SizedBox(height: 20),
                if (widget.quick)
                  LayoutBuilder(
                    builder: (context, bounds) => Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        categoryEntry(),
                        SizedBox(
                          width:
                              (bounds.maxWidth < 270
                                      ? bounds.maxWidth
                                      : bounds.maxWidth - 112)
                                  .clamp(0.0, 245.0),
                          child: transactionTypeEntry(),
                        ),
                      ],
                    ),
                  )
                else
                  categoryEntry(),
              ],
              if (quickReceivable) ...[
                const SizedBox(height: 12),
                transactionTypeEntry(),
              ],
              if (category == Category.receivables) ...[
                const SizedBox(height: 14),
                if (quickReceivable) editablePersonEntry() else personEntry(),
                if (!isCashOut && personId != null) ...[
                  const SizedBox(height: 14),
                  loanEntry(),
                ],
              ],
              const SizedBox(height: 18),
              amountEntry(),
              if (!widget.quick && widget.moneyTypes != null) ...[
                const SizedBox(height: 16),
                moneyTypeEntry(),
              ],
              if (!widget.quick && isTransaction) ...[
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
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.access_time_rounded, size: 20),
                  title: const Text('Time'),
                  trailing: Text(time ?? 'Not recorded'),
                  onTap: () async {
                    FocusScope.of(context).unfocus();
                    final initial = time == null
                        ? DateTime.now()
                        : DateTime.parse('2000-01-01T$time');
                    final selected = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay.fromDateTime(initial),
                    );
                    if (selected != null && mounted) {
                      setState(
                        () => time = timeKey(
                          DateTime(2000, 1, 1, selected.hour, selected.minute),
                        ),
                      );
                    }
                  },
                ),
                if (hasCategory) ...[
                  if (location case final pin?) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.location_on_outlined),
                      title: const Text('Pinned location'),
                      subtitle: Text(pin.coordinates),
                      trailing: IconButton(
                        tooltip: 'Remove pin',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                          location = null;
                          placeName.clear();
                        }),
                      ),
                    ),
                    TextField(
                      controller: placeName,
                      focusNode: placeFocus,
                      maxLength: 120,
                      decoration: const InputDecoration(
                        labelText: 'Place name (optional)',
                        hintText: 'e.g. Saturday market',
                        counterText: '',
                      ),
                      textInputAction: TextInputAction.done,
                      onSubmitted: useFullScreenEntry
                          ? (_) => openKeypad()
                          : null,
                    ),
                  ] else
                    Semantics(
                      button: true,
                      enabled: !findingLocation,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: findingLocation ? null : pinLocation,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            prefixIcon: Icon(
                              Icons.my_location_outlined,
                              size: 20,
                            ),
                          ),
                          child: Text(
                            findingLocation
                                ? 'Finding your location…'
                                : 'Use current location',
                          ),
                        ),
                      ),
                    ),
                  if (locationError != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        locationError!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                ],
              ],
              if (isTransaction) ...[const SizedBox(height: 16), noteEntry()],
              if (transactionError case final message?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(message, style: TextStyle(color: colors.error)),
                ),
              ],
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: findingLocation ? null : save,
                  child: Text(
                    widget.credit != null
                        ? 'Save changes'
                        : quickReceivable
                        ? isCashOut
                              ? 'Save receivable'
                              : 'Save repayment'
                        : isTransaction
                        ? isCashOut
                              ? 'Save expense'
                              : 'Save Cash In'
                        : widget.allowZero
                        ? 'Set balance'
                        : 'Add money',
                  ),
                ),
              ),
              if (widget.expense != null || widget.credit != null) ...[
                const SizedBox(height: 12),
                Center(
                  child: TextButton.icon(
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: Text(
                      widget.credit != null
                          ? 'Delete money entry'
                          : 'Delete expense',
                    ),
                    style: TextButton.styleFrom(foregroundColor: colors.error),
                    onPressed: () async {
                      final ok = await confirm(
                        context,
                        widget.credit != null
                            ? 'Delete this money entry?'
                            : 'Delete this expense?',
                        'The entry will be removed and your balance will be updated.',
                        'Delete',
                      );
                      if (ok && context.mounted) {
                        Navigator.pop(context, 'delete');
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MoneyTypeDialog extends StatefulWidget {
  const _MoneyTypeDialog();

  @override
  State<_MoneyTypeDialog> createState() => _MoneyTypeDialogState();
}

class _MoneyTypeDialogState extends State<_MoneyTypeDialog> {
  String name = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Custom money type'),
    content: TextField(
      autofocus: true,
      maxLength: maxMoneyTypeLength,
      decoration: const InputDecoration(labelText: 'Name'),
      onChanged: (value) => setState(() => name = value.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: name.isEmpty ? null : () => Navigator.pop(context, name),
        child: const Text('Use type'),
      ),
    ],
  );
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
