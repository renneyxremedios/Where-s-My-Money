import 'package:flutter_test/flutter_test.dart';
import 'package:wheres_my_money/ledger.dart';

void main() {
  test(
    'Catch up weekly and month-end schedules exactly once after reopening',
    () {
      final monthly = PaymentSchedule(
        id: 'salary',
        title: 'Salary',
        frequency: ScheduleFrequency.monthly,
        nextDate: DateTime(2027, 1, 31),
        monthDay: 31,
        incomeAmount: 200000,
      );
      final weekly = PaymentSchedule(
        id: 'groceries',
        title: 'Groceries',
        frequency: ScheduleFrequency.weekly,
        nextDate: DateTime(2027, 3, 14),
        monthDay: 14,
        category: Category.food,
        items: const [ScheduleItem('Rice', 2500), ScheduleItem('Eggs', 1500)],
      );
      final oneTime = PaymentSchedule(
        id: 'bonus',
        title: 'Bonus',
        frequency: ScheduleFrequency.once,
        nextDate: DateTime(2027, 4, 2),
        monthDay: 2,
        incomeAmount: 15000,
      );
      final today = DateTime(2027, 3, 31);
      final pending = Ledger(schedules: [monthly, weekly, oneTime]);
      expect(pending.applyScheduled(today), same(pending));

      final saved = Ledger.decode(pending.encode()).addFunds(100000);
      final posted = saved.applyScheduled(today);
      expect(posted.income.map((credit) => credit.day), [
        '2027-03-31',
        '2027-02-28',
        '2027-01-31',
      ]);
      expect(posted.entries, hasLength(6));
      expect(posted.on(DateTime(2027, 3, 21)), hasLength(2));
      expect(posted.balance, 688000);
      expect(posted.schedules.first.nextDate, DateTime(2027, 4, 30));
      expect(posted.schedules[1].nextDate, DateTime(2027, 4, 4));

      final reopened = Ledger.decode(posted.encode());
      expect(reopened.applyScheduled(today), same(reopened));
      final april = reopened.applyScheduled(DateTime(2027, 4, 2));
      expect(april.income.first.title, 'Bonus');
      expect(april.balance, 703000);
      expect(april.schedules.map((schedule) => schedule.id), [
        'salary',
        'groceries',
      ]);
      expect(april.applyScheduled(DateTime(2027, 4, 2)), same(april));
    },
  );
}
