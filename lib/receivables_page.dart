import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'forms.dart' show confirm;
import 'ledger.dart';

class ReceivablesList extends StatelessWidget {
  const ReceivablesList({
    super.key,
    required this.ledger,
    required this.openPerson,
  });

  final Ledger ledger;
  final ValueChanged<ReceivablePerson> openPerson;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (ledger.receivablePeople.isEmpty) const Text('No accounts added yet.'),
      for (final person in ledger.availablePeople()) accountTile(person),
      if (ledger.receivablePeople.any((person) => person.removed))
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Removed accounts'),
          children: [
            for (final person in ledger.receivablePeople)
              if (person.removed) accountTile(person),
          ],
        ),
    ],
  );

  Widget accountTile(ReceivablePerson person) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(person.name),
    subtitle: Text(
      'Remaining balance ${ledger.currency.format(remainingFor(person))}',
    ),
    leading: CategoryIcon(person.appearance),
    onTap: () => openPerson(person),
  );

  int remainingFor(ReceivablePerson person) =>
      ledger.loansFor(person.id).fold(0, (sum, loan) => sum + loan.remaining);
}

class ReceivableDetails extends StatelessWidget {
  const ReceivableDetails({
    super.key,
    required this.ledger,
    required this.person,
    this.editable = false,
  });

  final Ledger ledger;
  final ReceivablePerson person;
  final bool editable;

  Future<void> changeAccount(
    BuildContext context,
    Iterable<ReceivableLoan> loans,
  ) async {
    if (!person.removed) {
      final remaining = loans.fold<int>(0, (sum, loan) => sum + loan.remaining);
      final approved = await confirm(
        context,
        'Delete ${person.name}?',
        loans.isEmpty
            ? 'This account has no loans. Permanently delete it from Receivables?'
            : 'The remaining ${ledger.currency.format(remaining)} and all transactions will stay in your records. You can restore this account under Removed accounts.',
        'Delete account',
      );
      if (!context.mounted || !approved) return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final loans = ledger.loansFor(person.id).reversed;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    person.name,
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
            const SizedBox(height: 16),
            if (loans.isEmpty) const Text('No loans recorded.'),
            for (final loan in loans)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Panel(child: loanDetails(context, loan)),
              ),
            if (editable) ...[
              const SizedBox(height: 12),
              Center(
                child: TextButton.icon(
                  onPressed: () => changeAccount(context, loans),
                  style: person.removed
                      ? null
                      : TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                  icon: Icon(
                    person.removed
                        ? Icons.restore_rounded
                        : Icons.delete_outline,
                  ),
                  label: Text(
                    person.removed ? 'Restore account' : 'Delete account',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget loanDetails(BuildContext context, ReceivableLoan loan) {
    final expense = loan.expense;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (status, color) = loan.remaining == 0
        ? ('Paid', dark ? const Color(0xff81d995) : const Color(0xff24713e))
        : loan.remaining == expense.amount
        ? ('Unpaid', dark ? const Color(0xffff8a85) : const Color(0xffb22125))
        : (
            'Partially Paid',
            dark ? const Color(0xffffd65b) : const Color(0xff805800),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Loan ${loan.number}',
          style: lettering(15, weight: FontWeight.bold),
        ),
        const SizedBox(height: 7),
        Text('Amount lent / Remaining balance', style: lettering(13)),
        const SizedBox(height: 4),
        Text(
          '${ledger.currency.format(expense.amount)} / ${ledger.currency.format(loan.remaining)}',
          style: lettering(18, weight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        Text('Money type  ${expense.moneyType ?? defaultMoneyType}'),
        const SizedBox(height: 6),
        Text(
          'Date lent  ${DateFormat.yMMMd().format(DateTime.parse(expense.day))}',
        ),
        const SizedBox(height: 8),
        Text(
          status,
          style: lettering(14, weight: FontWeight.bold, color: color),
        ),
        if (expense.note.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Notes', style: lettering(13, weight: FontWeight.bold)),
          Text(expense.note),
        ],
        if (loan.payments.isNotEmpty) ...[
          const Divider(height: 24),
          Text(
            'Payment history',
            style: lettering(14, weight: FontWeight.bold),
          ),
          for (final payment in loan.payments) ...[
            const SizedBox(height: 10),
            Text(
              '${ledger.currency.format(payment.amount)} · ${payment.credit.moneyType ?? 'Method not recorded'}',
              style: lettering(14, weight: FontWeight.bold),
            ),
            const SizedBox(height: 3),
            Text(
              '${DateFormat.yMMMd().format(DateTime.parse(payment.credit.day))} · ${payment.credit.time ?? 'Time not recorded'}',
              style: lettering(
                13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ],
    );
  }
}
