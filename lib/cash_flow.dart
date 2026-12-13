part of 'ledger.dart';

DateTime shiftDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
int calendarDays(DateTime start, DateTime end) => DateTime.utc(
  end.year,
  end.month,
  end.day,
).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
DateTime shiftMonths(DateTime d, int n) => DateTime(
  d.year,
  d.month + n,
  min(d.day, DateTime(d.year, d.month + n + 1, 0).day),
);

enum FlowKind { opening, deposit, income, spending, lent, collected, debt }

class CashEvent {
  const CashEvent(
    this.date,
    this.name,
    this.value,
    this.kind, {
    this.planned = false,
    this.forecast = false,
    this.tracked = true,
    this.category,
  });
  final DateTime date;
  final String name;
  final int value;
  final FlowKind kind;
  final bool planned, forecast, tracked;
  final Category? category;
  bool get earned => kind == FlowKind.income || kind == FlowKind.deposit;
  bool get spent => kind == FlowKind.spending;
}

int flowSum(Iterable<CashEvent> events) =>
    events.fold(0, (sum, e) => sum + e.value);

class FlowPeriod {
  FlowPeriod(this.start, this.end, Iterable<CashEvent> all)
    : events = all
          .where((e) => !e.date.isBefore(start) && !e.date.isAfter(end))
          .toList();
  final DateTime start, end;
  final List<CashEvent> events;
  int get days => calendarDays(start, end) + 1;
  late final movements = events
      .where((e) => e.kind != FlowKind.opening)
      .toList();
  late final incoming = flowSum(movements.where((e) => e.value > 0));
  late final outgoing = -flowSum(movements.where((e) => e.value < 0));
  late final income = flowSum(events.where((e) => e.earned));
  late final spending = -flowSum(events.where((e) => e.spent));
  int get net => incoming - outgoing;
  int total(FlowKind kind) =>
      flowSum(events.where((e) => e.kind == kind)).abs();
}

class CashFlow {
  CashFlow(this.ledger, this.today) {
    for (final c in ledger.additions) {
      final person = ledger.personFor(c.personId);
      events.add(
        CashEvent(
          DateTime.parse(c.day),
          person?.name ?? c.title,
          c.amount,
          person != null
              ? FlowKind.collected
              : c.opening
              ? FlowKind.opening
              : FlowKind.deposit,
          category: c.category,
        ),
      );
    }
    for (final c in ledger.income) {
      events.add(
        CashEvent(
          DateTime.parse(c.day),
          c.title,
          c.amount,
          FlowKind.income,
          planned: true,
        ),
      );
    }
    for (final e in ledger.entries) {
      final person = ledger.personFor(e.personId);
      events.add(
        CashEvent(
          DateTime.parse(e.day),
          person?.name ??
              (e.note.isEmpty
                  ? (e.category.isCustom
                        ? e.category.customName
                        : e.category.name)
                  : e.note),
          -e.amount,
          person == null ? FlowKind.spending : FlowKind.lent,
          tracked: e.counted,
          category: e.category,
          planned: person == null && e.fromPlan,
        ),
      );
    }
    for (final plan in ledger.schedules) {
      PaymentSchedule? p = plan;
      while (p != null && !p.nextDate.isAfter(horizon)) {
        if (p.nextDate.isAfter(today)) {
          if (p.isIncome) {
            events.add(
              CashEvent(
                p.nextDate,
                p.title,
                p.amount,
                FlowKind.income,
                planned: true,
                forecast: true,
              ),
            );
          } else {
            for (final item in p.items) {
              events.add(
                CashEvent(
                  p.nextDate,
                  '${p.title} · ${item.name}',
                  -item.amount,
                  FlowKind.spending,
                  planned: true,
                  forecast: true,
                  category: p.category,
                ),
              );
            }
          }
        }
        p = p.advance(p.nextDate);
      }
    }
    for (final loan in ledger.borrowedLoans) {
      if (loan.paid || loan.coveredByPlan) continue;
      var left = loan.outstanding;
      var prepaid = loan.principalPaid;
      void reserve(DateTime date, int amount) {
        if (amount <= 0 || date.isAfter(horizon)) return;
        events.add(
          CashEvent(
            date.isBefore(today) ? today : date,
            loan.lender,
            -amount,
            FlowKind.debt,
            forecast: true,
          ),
        );
      }

      if (loan.monthlyAmount case final installment?) {
        for (var i = 1; left > 0; i++) {
          final date = shiftMonths(loan.borrowedOn, i);
          if (!date.isBefore(loan.dueOn) || date.isAfter(horizon)) break;
          final applied = min(prepaid, installment);
          prepaid -= applied;
          final payment = min(left, installment - applied);
          reserve(date, payment);
          left -= payment;
        }
      }
      reserve(loan.dueOn, left + (loan.isOverdue(today) ? loan.lateFee : 0));
    }
    events.sort((a, b) => a.date.compareTo(b.date));
  }
  final Ledger ledger;
  final DateTime today;
  final events = <CashEvent>[];
  late final horizon = shiftMonths(today, 12);
  late final first = events.isEmpty || events.first.date.isAfter(today)
      ? today
      : events.first.date;
  late final opening = events
      .where((e) => e.kind == FlowKind.opening)
      .firstOrNull
      ?.date;
  FlowPeriod period(DateTime start, DateTime end) =>
      FlowPeriod(start, end, events);
  int? closing(DateTime date, {bool forecast = true}) {
    final balance = ledger.balance;
    if (balance == null || (opening != null && date.isBefore(opening!))) {
      return null;
    }
    // The snapshot includes every saved transaction, including dated additions.
    return balance -
        flowSum(
          events.where((e) => e.tracked && !e.forecast && e.date.isAfter(date)),
        ) +
        (forecast
            ? flowSum(events.where((e) => e.forecast && !e.date.isAfter(date)))
            : 0);
  }

  late final payday = events
      .where((e) => e.forecast && e.earned)
      .firstOrNull
      ?.date;
  late final reserveEnd = payday ?? shiftDays(today, 30);
  late final reserved = -flowSum(
    events.where(
      (e) =>
          (e.forecast || e.date.isAfter(today)) &&
          e.tracked &&
          e.value < 0 &&
          !e.date.isAfter(reserveEnd),
    ),
  );
  int? get safe => available == null ? null : max(0, available! - reserved);
  late final available = closing(today, forecast: false);
  late final sampleStart = shiftDays(
    today,
    -min(29, calendarDays(first, today)),
  );
  late final ordinary = -flowSum(
    period(sampleStart, today).events.where((e) => e.spent && !e.planned),
  );
  int get sampleDays => calendarDays(sampleStart, today) + 1;
  int estimate(DateTime end) =>
      (ordinary * max(0, calendarDays(today, end)) / sampleDays).round();
  DateTime? shortfall(DateTime end) {
    var running = available;
    if (running == null) return null;
    if (running < 0) return today;
    final changes = <DateTime, int>{};
    for (final e in events) {
      if ((e.forecast || e.date.isAfter(today)) &&
          e.tracked &&
          !e.date.isAfter(end)) {
        changes[e.date] = (changes[e.date] ?? 0) + e.value;
      }
    }
    for (final day in changes.keys) {
      running = running! + changes[day]!;
      if (running < 0) return day;
    }
    return null;
  }
}
