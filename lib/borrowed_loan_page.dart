import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'currency.dart';
import 'design.dart';
import 'forms.dart';
import 'ledger.dart';

class BorrowedLoansList extends StatelessWidget {
  const BorrowedLoansList({
    super.key,
    required this.ledger,
    required this.today,
    required this.edit,
  });

  final Ledger ledger;
  final DateTime today;
  final ValueChanged<BorrowedLoan> edit;

  @override
  Widget build(BuildContext context) {
    final loans = [...ledger.borrowedLoans]
      ..sort((a, b) {
        if (a.paid != b.paid) return a.paid ? 1 : -1;
        return a.dueOn.compareTo(b.dueOn);
      });
    final dates = DateFormat.yMMMd();
    final currency = ledger.currency;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text('Loans you owe', style: lettering(17, weight: FontWeight.bold)),
        if (loans.isEmpty)
          Text(
            'No loans added.',
            style: lettering(13, color: colors.onSurfaceVariant),
          ),
        for (final loan in loans)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(loan.lender),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${loan.repayment.label} · Borrowed ${dates.format(loan.borrowedOn)}',
                ),
                Text('Due ${dates.format(loan.dueOn)}'),
                if (!loan.paid && loan.principalPaid > 0)
                  Text('${currency.format(loan.outstanding)} left'),
                if (loan.monthlyAmount case final amount?)
                  Text('${currency.format(amount)} per month'),
                if (loan.lateRate > 0)
                  Text(
                    '${loan.isOverdue(today) ? 'Estimated late interest' : 'Late interest'} '
                    '${currency.format(loan.lateFee)} (${inputAmount(loan.lateRate)}%)',
                  ),
                if (loan.paid)
                  const Text('Paid')
                else if (loan.isOverdue(today))
                  Text('Overdue', style: TextStyle(color: colors.error)),
              ],
            ),
            trailing: Text(currency.format(loan.amount)),
            onTap: () => edit(loan),
          ),
      ],
    );
  }
}

class BorrowedLoanEdit {
  const BorrowedLoanEdit(this.loan);
  final BorrowedLoan? loan;
}

class BorrowedLoanForm extends StatefulWidget {
  const BorrowedLoanForm({
    super.key,
    required this.currency,
    required this.today,
    this.existing,
  });

  final LedgerCurrency currency;
  final DateTime today;
  final BorrowedLoan? existing;

  @override
  State<BorrowedLoanForm> createState() => _BorrowedLoanFormState();
}

class _BorrowedLoanFormState extends State<BorrowedLoanForm> {
  final _form = GlobalKey<FormState>();
  late var _lender = widget.existing?.lender ?? '';
  String _savedAmount(int? amount) =>
      amount == null || amount == 0 ? '' : inputAmount(amount);

  late var _amount = _savedAmount(widget.existing?.amount);
  late var _monthlyAmount = _savedAmount(widget.existing?.monthlyAmount);
  late var _lateRate = _savedAmount(widget.existing?.lateRate);
  late var _borrowedOn = widget.existing?.borrowedOn ?? widget.today;
  late DateTime? _dueOn = widget.existing?.dueOn;
  late var _repayment = widget.existing?.repayment ?? LoanRepayment.oneTime;
  late var _paid = widget.existing?.paid ?? false;
  late var _principalPaid = _savedAmount(widget.existing?.principalPaid);
  late var _covered = widget.existing?.coveredByPlan ?? false;
  String? _error;

  String? _amountError(String? input, {bool optional = false}) {
    final value = input?.trim() ?? '';
    if (optional && (value.isEmpty || parseAmount(value) == 0)) return null;
    return (parseAmount(value) ?? 0) > 0 ? null : 'Enter a valid amount';
  }

  Future<void> _pickDate({required bool due}) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: due ? _dueOn ?? _borrowedOn : _borrowedOn,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
      helpText: due ? 'Final due date' : 'Date borrowed',
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (due) {
        _dueOn = selected;
      } else {
        _borrowedOn = selected;
      }
      _error = null;
    });
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final dueOn = _dueOn;
    if (dueOn == null) {
      setState(() => _error = 'Choose the final due date.');
      return;
    }
    if (dueOn.isBefore(_borrowedOn)) {
      setState(
        () => _error = 'The due date must be on or after the date borrowed.',
      );
      return;
    }
    final monthlyAmount = _repayment == LoanRepayment.monthly
        ? parseAmount(_monthlyAmount)
        : null;
    final loan = BorrowedLoan(
      id: widget.existing?.id ?? newId(),
      lender: _lender.trim(),
      amount: parseAmount(_amount)!,
      borrowedOn: _borrowedOn,
      dueOn: dueOn,
      repayment: _repayment,
      monthlyAmount: monthlyAmount == 0 ? null : monthlyAmount,
      lateRate: parseAmount(_lateRate) ?? 0,
      paid: _paid,
      principalPaid: parseAmount(_principalPaid) ?? 0,
      coveredByPlan: _covered,
    );
    try {
      loan.validate();
      Navigator.pop(context, BorrowedLoanEdit(loan));
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Future<void> _remove() async {
    final confirmed = await confirm(
      context,
      'Remove this loan?',
      'The loan will be removed from Plans.',
      'Remove loan',
    );
    if (confirmed && mounted) {
      Navigator.pop(context, const BorrowedLoanEdit(null));
    }
  }

  @override
  Widget build(BuildContext context) {
    const numeric = TextInputType.numberWithOptions(decimal: true);
    final dates = DateFormat.yMMMd();
    final existing = widget.existing;
    return DialogContent(
      title: existing == null ? 'Add loan' : 'Edit loan',
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            TextFormField(
              initialValue: _lender,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Lender',
                hintText: 'e.g. a friend or bank',
                counterText: '',
              ),
              onChanged: (value) => _lender = value,
              validator: (value) =>
                  value?.trim().isNotEmpty == true ? null : 'Enter a lender',
            ),
            TextFormField(
              initialValue: _amount,
              keyboardType: numeric,
              decoration: InputDecoration(
                labelText: 'Amount borrowed (${widget.currency.code})',
              ),
              onChanged: (value) => _amount = value,
              validator: _amountError,
            ),
            DropdownButtonFormField<LoanRepayment>(
              initialValue: _repayment,
              decoration: const InputDecoration(labelText: 'Repayment'),
              items: [
                for (final option in LoanRepayment.values)
                  DropdownMenuItem(value: option, child: Text(option.label)),
              ],
              onChanged: (value) => setState(() => _repayment = value!),
            ),
            if (_repayment == LoanRepayment.monthly)
              TextFormField(
                initialValue: _monthlyAmount,
                keyboardType: numeric,
                decoration: InputDecoration(
                  labelText:
                      'Monthly payment (${widget.currency.code}, optional)',
                ),
                onChanged: (value) => _monthlyAmount = value,
                validator: (value) => _amountError(value, optional: true),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_outlined),
              title: const Text('Date borrowed'),
              trailing: Text(dates.format(_borrowedOn)),
              onTap: () => _pickDate(due: false),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: const Text('Final due date'),
              trailing: Text(
                _dueOn == null ? 'Choose date' : dates.format(_dueOn!),
              ),
              onTap: () => _pickDate(due: true),
            ),
            TextFormField(
              initialValue: _lateRate,
              keyboardType: numeric,
              decoration: const InputDecoration(
                labelText: 'Late interest (%, optional)',
                helperText: 'One-time rate on the original amount if unpaid after the due date.',
                helperMaxLines: 2,
              ),
              onChanged: (value) => _lateRate = value,
              validator: (value) => _amountError(value, optional: true),
            ),
            TextFormField(
              initialValue: _principalPaid,
              keyboardType: numeric,
              decoration: const InputDecoration(
                labelText: 'Principal already repaid (optional)',
                helperText: 'Reduces the forecast only. Record cash payments in Ledger.',
                helperMaxLines: 3,
              ),
              onChanged: (value) => _principalPaid = value,
              validator: (value) =>
                  (parseAmount(value ?? '') ?? 0) >=
                      (parseAmount(_amount) ?? maxAmount)
                  ? 'Enter less than the principal'
                  : _amountError(value, optional: true),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Payments included in an expense plan'),
              subtitle: const Text('Use that plan alone in forecasts.'),
              value: _covered,
              onChanged: (value) => setState(() => _covered = value!),
            ),
            if (existing != null)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Paid in full'),
                value: _paid,
                onChanged: (value) => setState(() => _paid = value!),
              ),
            if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton(onPressed: _save, child: const Text('Save loan')),
            if (existing != null)
              TextButton(onPressed: _remove, child: const Text('Remove loan')),
          ],
        ),
      ),
    );
  }
}
