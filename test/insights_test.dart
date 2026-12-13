import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wheres_my_money/design.dart';
import 'package:wheres_my_money/ledger.dart';
import 'package:wheres_my_money/insights.dart';

void main() {
  final today = DateTime(2026, 2, 20);
  final ledger = const Ledger()
      .addFunds(100000, at: DateTime(2026, 1, 1))
      .withSchedule(
        PaymentSchedule(
          id: 'pay',
          title: 'Pay',
          frequency: ScheduleFrequency.monthly,
          nextDate: DateTime(2026, 1, 31),
          monthDay: 31,
          incomeAmount: 50000,
        ),
      )
      .withSchedule(
        PaymentSchedule(
          id: 'bill',
          title: 'Rent',
          frequency: ScheduleFrequency.monthly,
          nextDate: DateTime(2026, 1, 23),
          monthDay: 23,
          category: Category.other,
          items: const [ScheduleItem('Room', 20000)],
        ),
      )
      .withExpense(
        const Expense(
          id: 'lunch',
          amount: 3000,
          category: Category.food,
          note: 'Lunch',
          day: '2026-02-10',
          counted: true,
        ),
      )
      .withBorrowedLoan(
        BorrowedLoan(
          id: 'loan',
          lender: 'Bank',
          amount: 25000,
          borrowedOn: DateTime(2025, 12, 25),
          dueOn: DateTime(2026, 3, 25),
          repayment: LoanRepayment.monthly,
          monthlyAmount: 10000,
          principalPaid: 10000,
        ),
      )
      .applyScheduled(today);
  test('Cash flow separates recorded activity, reserved funds and month-end projections', () {
    final snapshot = ledger.encode();
    final flow = CashFlow(Ledger.decode(snapshot, cloudLimits: true), today);
    expect(flow.available, 127000);
    expect(flow.closing(DateTime(2026, 1, 31)), 130000);
    expect(flow.period(flow.first, today).income, 50000);
    expect(flow.period(flow.first, today).spending, 23000);
    expect(flow.payday, DateTime(2026, 2, 28));
    expect(flow.reserved, 30000);
    expect(flow.safe, 97000);
    expect(flow.closing(DateTime(2026, 2, 28)), 147000);
    expect(flow.estimate(DateTime(2026, 2, 28)), 800);
    expect(flow.closing(DateTime(2026, 3, 31)), 172000);
    expect(flow.period(today, flow.horizon).total(FlowKind.debt), 15000);
    expect(ledger.encode(), snapshot);
  });
  test('Overdue debt includes the late fee once, and covered loans stay out of reserves', () {
    final data = ledger
        .withBorrowedLoan(
          BorrowedLoan(
            id: 'loan',
            lender: 'A',
            amount: 10000,
            lateRate: 250,
            borrowedOn: DateTime(2025),
            dueOn: DateTime(2026),
            repayment: LoanRepayment.oneTime,
          ),
        )
        .withBorrowedLoan(
          BorrowedLoan(
            id: 'rent',
            lender: 'B',
            amount: 20000,
            borrowedOn: DateTime(2025),
            dueOn: DateTime(2026, 2, 23),
            repayment: LoanRepayment.oneTime,
            coveredByPlan: true,
          ),
        );
    final flow = CashFlow(Ledger.decode(data.encode()), today);
    expect(flow.reserved, 30250);
    expect(flow.period(today, flow.horizon).total(FlowKind.debt), 10250);
    expect(CashFlow(const Ledger(), today).safe, isNull);
    expect(CashFlow(const Ledger(funds: 0), today).safe, 0);
  });
  test('Only received repayments enter cash flow and lending stays outside spending', () {
    final data = const Ledger()
        .addFunds(10000, at: DateTime(2026, 2))
        .withReceivablePerson(
          ReceivablePerson('person', Category.custom('Chris')),
        )
        .withExpense(
          const Expense(
            id: 'lent',
            personId: 'person',
            amount: 8000,
            category: Category.receivables,
            note: '',
            day: '2026-02-02',
            counted: true,
          ),
        )
        .addCredit(
          const IncomeCredit(
            'Repayment',
            3000,
            '2026-02-10',
            category: Category.receivables,
            personId: 'person',
            loanId: 'lent',
          ),
        );
    final flow = CashFlow(data, today);
    final period = flow.period(flow.first, today);
    expect(period.incoming, 3000);
    expect(period.outgoing, 8000);
    expect(period.spending, 0);
    expect(period.income, 0);
    expect(flow.closing(flow.horizon), 5000);
    expect(flow.safe, 5000);
  });
  for (final dark in [true, false]) {
    testWidgets('Mobile reports and period navigation, dark = $dark', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(
        Size(dark ? 320 : 390, dark ? 620 : 844),
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? darkMoneyTheme : lightMoneyTheme,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                textScaler: TextScaler.linear(dark ? 1.4 : 1),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: InsightsPage(ledger: ledger, day: today),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f.first);
        await tester.pumpAndSettle();
        await tester.tap(f.first);
        await tester.pumpAndSettle();
      }

      expect(find.text('February 2026'), findsOneWidget);
      for (final (arrow, month, sign) in [
        ('Previous month', 'January 2026', -1),
        ('Next month', 'February 2026', 1),
      ]) {
        await tester.tap(find.byTooltip(arrow));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        final moving = tester.getCenter(find.text(month)).dx;
        await tester.pumpAndSettle();
        expect(
          (tester.getCenter(find.text(month)).dx - moving) * sign,
          greaterThan(0),
        );
      }
      await tap(find.text('Year'));
      await tap(find.text('Balance'));
      await tap(find.text('Expense breakdown'));
      expect(find.text('By category'), findsOneWidget);
      await tester.ensureVisible(find.text('All time'));
      await tester.pumpAndSettle();
      final safeTop = tester.getTopLeft(find.text('Safe to spend')).dy;
      await tester.tap(find.text('All time'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.getTopLeft(find.text('Safe to spend')).dy,
        closeTo(safeTop, .01),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Safe to spend')).dy,
        closeTo(safeTop, .01),
      );
      await tap(find.text('Income breakdown'));
      await tap(find.text('Full report'));
      expect(find.byType(Dialog), findsOneWidget);
      await tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tap(find.text('Custom'));
      expect(find.byType(DateRangePickerDialog), findsOneWidget);
    });
  }
}
