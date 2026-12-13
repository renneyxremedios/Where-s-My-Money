part of 'ledger.dart';

enum LoanRepayment {
  oneTime('One-time'),
  monthly('Monthly');

  const LoanRepayment(this.label);
  final String label;
}

class BorrowedLoan {
  const BorrowedLoan({
    required this.id,
    required this.lender,
    required this.amount,
    required this.borrowedOn,
    required this.dueOn,
    required this.repayment,
    this.monthlyAmount,
    this.lateRate = 0,
    this.paid = false,
    this.principalPaid = 0,
    this.coveredByPlan = false,
  });

  final String id, lender;
  final int amount, lateRate;
  final int? monthlyAmount;
  final DateTime borrowedOn, dueOn;
  final LoanRepayment repayment;
  final bool paid;
  final int principalPaid;
  final bool coveredByPlan;
  int get outstanding => paid ? 0 : amount - principalPaid;

  bool isOverdue(DateTime today) => !paid && dayOf(today).isAfter(dueOn);

  // The rate is stored in hundredths of a percent. Round to a currency cent.
  BigInt get _lateFee =>
      (BigInt.from(amount) * BigInt.from(lateRate) + BigInt.from(5000)) ~/
      BigInt.from(10000);

  int get lateFee => _lateFee.toInt();

  void validate() {
    final installment = monthlyAmount;
    if (id.isEmpty ||
        id.length > 100 ||
        lender.trim().isEmpty ||
        lender.length > 60 ||
        amount < 1 ||
        principalPaid < 0 ||
        principalPaid >= amount ||
        amount > maxAmount ||
        dueOn.isBefore(borrowedOn) ||
        lateRate < 0 ||
        lateRate > maxAmount ||
        _lateFee > BigInt.from(maxAmount) ||
        (installment != null &&
            (repayment != LoanRepayment.monthly ||
                installment < 1 ||
                installment > maxAmount))) {
      throw const FormatException('Check the loan amount, dates, and terms.');
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'lender': lender,
    'amount': amount,
    'borrowedOn': dayKey(borrowedOn),
    'dueOn': dayKey(dueOn),
    'repayment': repayment.name,
    if (monthlyAmount != null) 'monthlyAmount': monthlyAmount,
    'lateRate': lateRate,
    'paid': paid,
    if (principalPaid > 0) 'principalPaid': principalPaid,
    if (coveredByPlan) 'coveredByPlan': true,
  };

  factory BorrowedLoan.decode(Map<String, dynamic> data) {
    final repayment = switch (data['repayment']) {
      'monthly' => LoanRepayment.monthly,
      'oneTime' => LoanRepayment.oneTime,
      _ => throw const FormatException('Invalid repayment frequency'),
    };
    return BorrowedLoan(
      id: data['id'] as String,
      lender: data['lender'] as String,
      amount: data['amount'] as int,
      borrowedOn: _decodeScheduleDay(data['borrowedOn'] as String),
      dueOn: _decodeScheduleDay(data['dueOn'] as String),
      repayment: repayment,
      monthlyAmount: data['monthlyAmount'] as int?,
      lateRate: data['lateRate'] as int,
      paid: data['paid'] as bool,
      principalPaid: data['principalPaid'] as int? ?? 0,
      coveredByPlan: data['coveredByPlan'] as bool? ?? false,
    )..validate();
  }
}
