import 'dart:convert';
import 'dart:math';

import 'package:intl/intl.dart';

import 'currency.dart';

enum Category { food, transport, shopping, other }

enum ScheduleFrequency {
  once('Once'),
  weekly('Weekly'),
  monthly('Monthly');

  const ScheduleFrequency(this.label);
  final String label;
}

const maxAmount = 99999999999;

String inputAmount(int hundredths) =>
    (hundredths / 100).toStringAsFixed(hundredths % 100 == 0 ? 0 : 2);
int? parseAmount(String value) {
  final parts = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$').firstMatch(value.trim());
  if (parts == null) return null;
  return int.parse(parts[1]!) * 100 +
      int.parse((parts[2] ?? '').padRight(2, '0'));
}

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
String dayKey(DateTime d) => DateFormat('yyyy-MM-dd', 'en_US').format(d);
String newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class Expense {
  const Expense({
    required this.id,
    required this.amount,
    required this.category,
    required this.note,
    required this.day,
    required this.counted,
  });
  final String id, note, day;
  final int amount;
  final Category category;
  // Existing expenses stay outside the balance when the opening amount is set.
  final bool counted;
  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'category': category.name,
    'note': note,
    'day': day,
    'counted': counted,
  };
  factory Expense.decode(Map<String, dynamic> m) {
    final day = m['day'] as String;
    if (m['id'] is! String ||
        (m['id'] as String).isEmpty ||
        m['amount'] is! int ||
        m['amount'] < 1 ||
        m['amount'] > maxAmount ||
        dayKey(DateTime.parse(day)) != day) {
      throw const FormatException('Invalid expense');
    }
    return Expense(
      id: m['id'],
      amount: m['amount'],
      category: Category.values.byName(m['category']),
      note: m['note'] as String,
      day: day,
      counted: m['counted'] as bool,
    );
  }
}

class ScheduleItem {
  const ScheduleItem(this.name, this.amount);

  final String name;
  final int amount;

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount};

  factory ScheduleItem.decode(Map<String, dynamic> data) {
    final name = data['name'] as String;
    final amount = data['amount'] as int;
    if (name.trim().isEmpty || amount < 1 || amount > maxAmount) {
      throw const FormatException('Invalid scheduled amount');
    }
    return ScheduleItem(name, amount);
  }
}

DateTime _decodeScheduleDay(String value) {
  final date = DateTime.parse(value);
  if (dayKey(date) != value || date.year < 1900 || date.year > 9999) {
    throw const FormatException('Invalid schedule date');
  }
  return date;
}

class IncomeCredit {
  const IncomeCredit(this.title, this.amount, this.day);

  final String title, day;
  final int amount;

  Map<String, dynamic> toJson() => {
    'title': title,
    'amount': amount,
    'day': day,
  };

  factory IncomeCredit.decode(Map<String, dynamic> data) {
    final title = data['title'] as String;
    final amount = data['amount'] as int;
    final day = data['day'] as String;
    _decodeScheduleDay(day);
    if (title.trim().isEmpty || amount < 1 || amount > maxAmount) {
      throw const FormatException('Invalid income credit');
    }
    return IncomeCredit(title, amount, day);
  }
}

class PaymentSchedule {
  const PaymentSchedule({
    required this.id,
    required this.title,
    required this.frequency,
    required this.nextDate,
    required this.monthDay,
    this.lastPosted,
    this.incomeAmount = 0,
    this.category,
    this.items = const [],
  });

  final String id, title;
  final ScheduleFrequency frequency;
  final DateTime nextDate;
  final int monthDay;
  final DateTime? lastPosted;
  final int incomeAmount;
  final Category? category;
  final List<ScheduleItem> items;

  bool get isIncome => category == null;
  int get amount =>
      isIncome ? incomeAmount : items.fold(0, (sum, item) => sum + item.amount);

  PaymentSchedule? advance(DateTime posted) {
    final next = switch (frequency) {
      ScheduleFrequency.once => null,
      ScheduleFrequency.weekly => DateTime(
        posted.year,
        posted.month,
        posted.day + 7,
      ),
      ScheduleFrequency.monthly => DateTime(
        posted.year,
        posted.month + 1,
        min(monthDay, DateTime(posted.year, posted.month + 2, 0).day),
      ),
    };
    if (next == null || next.year > 9999) return null;
    return PaymentSchedule(
      id: id,
      title: title,
      frequency: frequency,
      nextDate: next,
      monthDay: monthDay,
      lastPosted: posted,
      incomeAmount: incomeAmount,
      category: category,
      items: items,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'frequency': frequency.name,
    'nextDate': dayKey(nextDate),
    'monthDay': monthDay,
    'lastPosted': lastPosted == null ? null : dayKey(lastPosted!),
    'incomeAmount': incomeAmount,
    'category': category?.name,
    'items': items.map((item) => item.toJson()).toList(),
  };

  factory PaymentSchedule.decode(Map<String, dynamic> data) {
    final category = data['category'] as String?;
    final lastPosted = data['lastPosted'] as String?;
    final schedule = PaymentSchedule(
      id: data['id'] as String,
      title: data['title'] as String,
      frequency: ScheduleFrequency.values.byName(data['frequency'] as String),
      nextDate: _decodeScheduleDay(data['nextDate'] as String),
      monthDay: data['monthDay'] as int,
      lastPosted: lastPosted == null ? null : _decodeScheduleDay(lastPosted),
      incomeAmount: data['incomeAmount'] as int,
      category: category == null ? null : Category.values.byName(category),
      items: (data['items'] as List)
          .map((item) => ScheduleItem.decode(item as Map<String, dynamic>))
          .toList(),
    );
    if (schedule.id.isEmpty ||
        schedule.title.trim().isEmpty ||
        schedule.monthDay < 1 ||
        schedule.monthDay > 31 ||
        schedule.amount < 1 ||
        schedule.amount > maxAmount ||
        (schedule.lastPosted != null &&
            !schedule.nextDate.isAfter(schedule.lastPosted!)) ||
        (schedule.isIncome
            ? schedule.items.isNotEmpty
            : schedule.incomeAmount != 0 ||
                  schedule.frequency == ScheduleFrequency.once)) {
      throw const FormatException('Invalid schedule');
    }
    return schedule;
  }
}

class Ledger {
  const Ledger({
    this.currency = LedgerCurrency.php,
    this.funds,
    this.entries = const [],
    this.schedules = const [],
    this.income = const [],
  });
  final LedgerCurrency currency;
  // Opening balance plus top-ups, in hundredths of the ledger currency.
  final int? funds;
  final List<Expense> entries;
  final List<PaymentSchedule> schedules;
  final List<IncomeCredit> income;
  int? get balance => funds == null
      ? null
      : funds! +
            income.fold<int>(0, (sum, credit) => sum + credit.amount) -
            total(entries.where((e) => e.counted));
  static int total(Iterable<Expense> expenses) =>
      expenses.fold(0, (v, e) => v + e.amount);
  List<Expense> on(DateTime day) =>
      entries.where((e) => e.day == dayKey(day)).toList();
  Ledger _copy({
    LedgerCurrency? currency,
    int? funds,
    List<Expense>? entries,
    List<PaymentSchedule>? schedules,
    List<IncomeCredit>? income,
  }) => Ledger(
    currency: currency ?? this.currency,
    funds: funds ?? this.funds,
    entries: entries ?? this.entries,
    schedules: schedules ?? this.schedules,
    income: income ?? this.income,
  );

  Ledger withCurrency(LedgerCurrency currency) => _copy(currency: currency);

  Ledger addFunds(int amount) {
    final next = (funds ?? 0) + amount;
    if (next > 9000000000000) {
      throw const FormatException('Balance limit exceeded');
    }
    return _copy(funds: next);
  }

  Ledger withExpense(Expense e) {
    final exists = entries.any((old) => old.id == e.id);
    return _copy(
      entries: exists
          ? [for (final old in entries) old.id == e.id ? e : old]
          : [e, ...entries],
    );
  }

  Ledger without(String id) =>
      _copy(entries: entries.where((e) => e.id != id).toList());

  Ledger withSchedule(PaymentSchedule schedule) => _copy(
    schedules: [...schedules.where((old) => old.id != schedule.id), schedule],
  );

  Ledger withoutSchedule(String id) => _copy(
    schedules: schedules.where((schedule) => schedule.id != id).toList(),
  );

  Ledger applyScheduled(DateTime through) {
    final cutoff = dayOf(through);
    if (funds == null ||
        !schedules.any((schedule) => !schedule.nextDate.isAfter(cutoff))) {
      return this;
    }
    final nextSchedules = <PaymentSchedule>[];
    final newExpenses = <Expense>[];
    final newIncome = <IncomeCredit>[];
    for (final schedule in schedules) {
      PaymentSchedule? pending = schedule;
      while (pending != null && !pending.nextDate.isAfter(cutoff)) {
        final date = pending.nextDate;
        final day = dayKey(date);
        final category = pending.category;
        if (category == null) {
          newIncome.add(IncomeCredit(pending.title, pending.amount, day));
        } else {
          for (final item in pending.items) {
            newExpenses.add(
              Expense(
                id: newId(),
                amount: item.amount,
                category: category,
                note: '${pending.title} · ${item.name}',
                day: day,
                counted: true,
              ),
            );
          }
        }
        pending = pending.advance(date);
      }
      if (pending != null) nextSchedules.add(pending);
    }
    newExpenses.sort((a, b) => b.day.compareTo(a.day));
    newIncome.sort((a, b) => b.day.compareTo(a.day));
    return _copy(
      entries: [...newExpenses, ...entries],
      schedules: nextSchedules,
      income: [...newIncome, ...income],
    );
  }

  String encode() => jsonEncode({
    'version': schedules.isEmpty && income.isEmpty ? 1 : 2,
    'currency': currency.code,
    'funds': funds,
    'expenses': entries.map((e) => e.toJson()).toList(),
    if (schedules.isNotEmpty)
      'schedules': schedules.map((schedule) => schedule.toJson()).toList(),
    if (income.isNotEmpty)
      'income': income.map((credit) => credit.toJson()).toList(),
  });
  static Ledger decode(String raw) {
    final m = jsonDecode(raw);
    if (m is! Map<String, dynamic> ||
        (m['version'] != 1 && m['version'] != 2) ||
        !m.containsKey('funds')) {
      throw const FormatException('Unsupported backup');
    }
    final currency = LedgerCurrency.fromCode(m['currency']);
    final funds = m['funds'];
    if (funds != null &&
        (funds is! int || funds < 0 || funds > 9000000000000)) {
      throw const FormatException('Invalid balance');
    }
    final entries = (m['expenses'] as List)
        .map((m) => Expense.decode(m as Map<String, dynamic>))
        .toList();
    final schedules = ((m['schedules'] ?? const []) as List)
        .map((item) => PaymentSchedule.decode(item as Map<String, dynamic>))
        .toList();
    final income = ((m['income'] ?? const []) as List)
        .map((item) => IncomeCredit.decode(item as Map<String, dynamic>))
        .toList();
    if (entries.map((e) => e.id).toSet().length != entries.length ||
        schedules.map((s) => s.id).toSet().length != schedules.length ||
        (funds == null &&
            (entries.any((e) => e.counted) || income.isNotEmpty))) {
      throw const FormatException('Invalid ledger');
    }
    return Ledger(
      currency: currency,
      funds: funds,
      entries: entries,
      schedules: schedules,
      income: income,
    );
  }
}
