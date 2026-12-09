import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';
import 'ledger.dart';

class ReceivablesPanel extends StatelessWidget {
  const ReceivablesPanel({
    super.key,
    required this.ledger,
    this.addPerson,
    required this.openPerson,
  });

  final Ledger ledger;
  final VoidCallback? addPerson;
  final ValueChanged<ReceivablePerson> openPerson;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (addPerson != null) ...[
        FilledButton.icon(
          onPressed: addPerson,
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: const Text('Add account'),
        ),
        const SizedBox(height: 12),
      ],
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (ledger.receivablePeople.isEmpty)
              const Text('No accounts added yet.'),
            for (final person in ledger.receivablePeople)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(person.name),
                subtitle: Text(
                  'Remaining balance ${ledger.currency.format(remainingFor(person))}',
                ),
                trailing: CategoryIcon(person.appearance),
                onTap: () => openPerson(person),
              ),
          ],
        ),
      ),
    ],
  );

  int remainingFor(ReceivablePerson person) =>
      ledger.loansFor(person.id).fold(0, (sum, loan) => sum + loan.remaining);
}

class ReceivableDetails extends StatelessWidget {
  const ReceivableDetails({
    super.key,
    required this.ledger,
    required this.person,
  });

  final Ledger ledger;
  final ReceivablePerson person;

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
      ],
    );
  }
}
