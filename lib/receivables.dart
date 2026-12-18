part of 'ledger.dart';

class ReceivablePerson {
  const ReceivablePerson(this.id, this.appearance, {this.removed = false});
  final bool removed;

  final String id;
  final Category appearance;
  String get name => appearance.customName;

  Map<String, dynamic> toJson() => {
    'id': id,
    'appearance': appearance.toJson(),
    if (removed) 'removed': true,
  };

  factory ReceivablePerson.decode(Object? value) {
    final data = value as Map<String, dynamic>;
    return ReceivablePerson(
      data['id'] as String,
      Category.decodeDefinition(data['appearance']),
      removed: data['removed'] as bool? ?? false,
    );
  }
}

typedef LoanPayment = ({IncomeCredit credit, int amount});
typedef ReceivableLoan = ({
  Expense expense,
  int remaining,
  int number,
  List<LoanPayment> payments,
});

extension Receivables on Ledger {
  ReceivablePerson? personFor(String? id) =>
      receivablePeople.where((person) => person.id == id).firstOrNull;
  Ledger withReceivablePerson(ReceivablePerson person) =>
      _copy(receivablePeople: [...receivablePeople, person])
          ._checkReceivables();

  List<ReceivablePerson> availablePeople({String? editing}) => [
    for (final person in receivablePeople)
      if (!person.removed || person.id == editing) person,
  ];

  // Keep referenced people so old loans and their repayments remain valid.
  Ledger setPersonRemoved(String id, {required bool removed}) {
    final keep = !removed || entries.any((entry) => entry.personId == id);
    return _copy(
      receivablePeople: [
        for (final person in receivablePeople)
          if (person.id != id)
            person
          else if (keep)
            ReceivablePerson(id, person.appearance, removed: removed),
      ],
    )._checkReceivables();
  }

  List<ReceivableLoan> loansFor(
    String personId, {
    IncomeCredit? excludingPayment,
  }) {
    final orderedLoans =
        entries.reversed
            .where((item) => item.personId == personId)
            .indexed
            .toList()
          ..sort((a, b) {
            final ordered = _stamp(
              a.$2.day,
              a.$2.time,
            ).compareTo(_stamp(b.$2.day, b.$2.time));
            return ordered == 0 ? a.$1.compareTo(b.$1) : ordered;
          });
    final loans = orderedLoans.map((entry) => entry.$2).toList();
    final payments = additions.where(
      (item) => item.personId == personId && !identical(item, excludingPayment),
    );
    final olderPayments = payments.where((item) => item.loanId == null).toList()
      ..sort((a, b) => _stamp(a.day, a.time).compareTo(_stamp(b.day, b.time)));
    final remaining = loans.map((loan) => loan.amount).toList();
    final history = List.generate(loans.length, (_) => <LoanPayment>[]);
    void applyPayment(int index, IncomeCredit credit, int amount) {
      remaining[index] -= amount;
      history[index].add((credit: credit, amount: amount));
    }

    var index = 0;
    // Keep the allocation used by backups that predate loan selection.
    for (final payment in olderPayments) {
      var unapplied = payment.amount;
      while (unapplied > 0) {
        if (index == loans.length ||
            _stamp(
                  loans[index].day,
                  loans[index].time,
                ).compareTo(_stamp(payment.day, payment.time)) >
                0) {
          throw const FormatException(
            'A repayment exceeds the amount owed at that date and time.',
          );
        }
        final applied = min(unapplied, remaining[index]);
        applyPayment(index, payment, applied);
        unapplied -= applied;
        if (remaining[index] == 0) index++;
      }
    }
    final loanIndexes = {for (var i = 0; i < loans.length; i++) loans[i].id: i};
    for (final payment in payments.where((item) => item.loanId != null)) {
      final index = loanIndexes[payment.loanId];
      if (index == null) {
        throw const FormatException(
          'A repayment is linked to a loan that is no longer available for this person.',
        );
      }
      final loan = loans[index];
      if (_stamp(
            loan.day,
            loan.time,
          ).compareTo(_stamp(payment.day, payment.time)) >
          0) {
        throw const FormatException(
          'A repayment cannot be dated before its loan.',
        );
      }
      if (payment.amount > remaining[index]) {
        throw const FormatException(
          'Repayments exceed the amount lent for this loan.',
        );
      }
      applyPayment(index, payment, payment.amount);
    }
    for (final payments in history) {
      payments.sort(
        (a, b) => _stamp(
          b.credit.day,
          b.credit.time,
        ).compareTo(_stamp(a.credit.day, a.credit.time)),
      );
    }
    return [
      for (var i = 0; i < loans.length; i++)
        (
          expense: loans[i],
          remaining: remaining[i],
          number: i + 1,
          payments: history[i],
        ),
    ];
  }

  Ledger _checkReceivables() {
    final people = {for (final person in receivablePeople) person.id};
    if (people.length != receivablePeople.length ||
        people.contains('') ||
        receivablePeople.any((person) => !person.appearance.isCustom)) {
      throw const FormatException('Invalid receivable person.');
    }
    for (final expense in entries) {
      if (expense.personId == null &&
          expense.category != Category.receivables) {
        continue;
      }
      if (expense.category != Category.receivables ||
          !people.contains(expense.personId) ||
          !expense.counted) {
        throw const FormatException('Choose a person for the loan.');
      }
    }
    for (final credit in additions) {
      if (credit.personId == null &&
          credit.loanId == null &&
          credit.category != Category.receivables) {
        continue;
      }
      if (credit.category != Category.receivables ||
          !people.contains(credit.personId) ||
          credit.amount <= 0) {
        throw const FormatException(
          'Choose a person and enter a positive repayment.',
        );
      }
    }
    if (schedules.any((plan) => plan.category == Category.receivables) ||
        income.any(
          (credit) =>
              credit.personId != null ||
              credit.loanId != null ||
              credit.category == Category.receivables,
        )) {
      throw const FormatException('Receivables require a manual transaction.');
    }
    for (final person in receivablePeople) {
      loansFor(person.id);
    }
    return this;
  }
}

String _stamp(String day, String? time) => '${day}T${time ?? '00:00:00'}';
