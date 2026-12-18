import 'dart:convert';
import 'dart:math';

import 'package:intl/intl.dart';

import 'currency.dart';

part 'receivables.dart';
part 'borrowed_loans.dart';
part 'cash_flow.dart';

enum CategorySymbol {
  person,
  label,
  heart,
  health,
  home,
  rent,
  utilities,
  phone,
  internet,
  education,
  book,
  work,
  fitness,
  coffee,
  restaurant,
  groceries,
  car,
  fuel,
  flight,
  travel,
  hotel,
  pet,
  gift,
  entertainment,
  music,
  gaming,
  clothing,
  beauty,
  tools,
  savings,
  tech,
}

class Category {
  const Category._(this.name, {this.symbol = CategorySymbol.label, this.image});
  static const food = Category._('food');
  static const transport = Category._('transport');
  static const shopping = Category._('shopping');
  static const other = Category._('other');
  static const receivables = Category._(
    'receivables',
    symbol: CategorySymbol.person,
  );
  static const values = [food, transport, shopping, other];
  final String name;
  final CategorySymbol symbol;
  final String? image;
  bool get isCustom => name.startsWith('custom:');
  String get customName => name.substring(7);
  factory Category.custom(
    String label, {
    CategorySymbol symbol = CategorySymbol.label,
    String? image,
  }) {
    final text = label.trim();
    if (text.isEmpty || text.length > 40) {
      throw const FormatException('Enter a category name up to 40 characters.');
    }
    if (image != null) {
      if (image.length > 350000) {
        throw const FormatException('Category image is too large.');
      }
      final bytes = base64Decode(image);
      if (bytes.length < 8 ||
          bytes.take(8).join(',') != '137,80,78,71,13,10,26,10') {
        throw const FormatException('Invalid category image');
      }
    }
    return Category._('custom:$text', symbol: symbol, image: image);
  }
  static Category decode(String name) {
    if (name == receivables.name) return receivables;
    if (name.startsWith('custom:')) return Category.custom(name.substring(7));
    return values.firstWhere(
      (c) => c.name == name,
      orElse: () => throw const FormatException('Invalid category'),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'symbol': symbol.name,
    if (image != null) 'image': image,
  };
  static Category decodeDefinition(Object? value) {
    if (value is String) return decode(value);
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid category');
    }
    final category = decode(value['name'] as String);
    if (!category.isCustom) {
      throw const FormatException('Invalid custom category');
    }
    return Category.custom(
      category.customName,
      symbol: CategorySymbol.values.byName(
        value['symbol'] as String? ?? 'label',
      ),
      image: value['image'] as String?,
    );
  }

  static Category resolve(String name, List<Category> categories) =>
      categories.firstWhere((c) => c.name == name, orElse: () => decode(name));

  @override
  bool operator ==(Object other) => other is Category && other.name == name;
  @override
  int get hashCode => name.hashCode;
}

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
String timeKey(DateTime d) => DateFormat('HH:mm:ss', 'en_US').format(d);
String? decodeTime(Object? value) {
  if (value == null) return null;
  if (value is String &&
      RegExp(r'^([01]\d|2[0-3]):[0-5]\d:[0-5]\d$').hasMatch(value)) {
    return value;
  }
  throw const FormatException('Invalid transaction time');
}

String newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class ExpenseLocation {
  const ExpenseLocation(this.latitude, this.longitude, {this.name = ''});

  final double latitude, longitude;
  final String name;

  String get coordinates =>
      '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    if (name.isNotEmpty) 'name': name,
  };

  factory ExpenseLocation.decode(Object? value) {
    if (value case {'latitude': final num lat, 'longitude': final num lon}
        when lat.isFinite &&
            lat.abs() <= 90 &&
            lon.isFinite &&
            lon.abs() <= 180) {
      final name = value['name'];
      if (name == null || name is String) {
        return ExpenseLocation(
          lat.toDouble(),
          lon.toDouble(),
          name: (name as String?) ?? '',
        );
      }
    }
    throw const FormatException('Invalid expense location');
  }
}

class Expense {
  const Expense({
    required this.id,
    required this.amount,
    required this.category,
    required this.note,
    required this.day,
    required this.counted,
    this.fromPlan = false,
    this.location,
    this.time,
    this.moneyType,
    this.personId,
  });
  final String id, note, day;
  final int amount;
  final Category category;
  final ExpenseLocation? location;
  final String? time, moneyType, personId;
  // Existing expenses stay outside the balance when the opening amount is set.
  final bool counted;
  final bool fromPlan;
  Map<String, dynamic> toJson() => {
    'id': id,
    'amount': amount,
    'category': category.name,
    'note': note,
    'day': day,
    'counted': counted,
    if (fromPlan) 'fromPlan': true,
    if (location != null) 'location': location!.toJson(),
    if (time != null) 'time': time,
    if (moneyType != null) 'moneyType': moneyType,
    if (personId != null) 'personId': personId,
  };
  factory Expense.decode(
    Map<String, dynamic> m, {
    List<Category> categories = const [],
  }) {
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
      category: Category.resolve(m['category'], categories),
      note: m['note'] as String,
      day: day,
      counted: m['counted'] as bool,
      // Older posted items only carried the plan and item in the note.
      fromPlan:
          m['fromPlan'] as bool? ??
          (m['time'] == null && (m['note'] as String).contains(' · ')),
      time: decodeTime(m['time']),
      moneyType: decodeMoneyType(m['moneyType']),
      personId: m['personId'] as String?,
      location: m['location'] == null
          ? null
          : ExpenseLocation.decode(m['location']),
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

const defaultMoneyType = 'Cash';
const standardMoneyTypes = [defaultMoneyType, 'Debit', 'E-wallet'];
const maxMoneyTypeLength = 32;

String? decodeMoneyType(Object? value) {
  if (value == null) return null;
  if (value is! String ||
      value.trim().isEmpty ||
      value.length > maxMoneyTypeLength) {
    throw const FormatException('Invalid money type');
  }
  return value.trim();
}

enum TransactionType {
  cashIn('Cash In'),
  cashOut('Cash Out');

  const TransactionType(this.label);
  final String label;
}

class IncomeCredit {
  const IncomeCredit(
    this.title,
    this.amount,
    this.day, {
    this.time,
    this.moneyType,
    this.category,
    this.location,
    this.personId,
    this.loanId,
    this.id,
    this.opening = false,
  });

  final String title, day;
  final int amount;
  final String? time, moneyType, personId, loanId;
  final String? id;
  IncomeCredit identified(String key) => IncomeCredit(
    title,
    amount,
    day,
    id: key,
    time: time,
    moneyType: moneyType,
    category: category,
    location: location,
    personId: personId,
    loanId: loanId,
    opening: opening,
  );
  final bool opening;
  final Category? category;
  final ExpenseLocation? location;

  Map<String, dynamic> toJson() => {
    'title': title,
    'amount': amount,
    'day': day,
    if (time != null) 'time': time,
    if (moneyType != null) 'moneyType': moneyType,
    if (category != null) 'category': category!.name,
    if (location != null) 'location': location!.toJson(),
    if (personId != null) 'personId': personId,
    if (loanId != null) 'loanId': loanId,
    if (id != null) 'id': id,
    if (opening || title == 'Starting balance') 'opening': opening,
  };

  factory IncomeCredit.decode(
    Map<String, dynamic> data, {
    bool allowZero = false,
    List<Category> categories = const [],
  }) {
    final title = data['title'] as String;
    final amount = data['amount'] as int;
    final day = data['day'] as String;
    _decodeScheduleDay(day);
    if (title.trim().isEmpty ||
        amount < (allowZero ? 0 : 1) ||
        amount > maxAmount) {
      throw const FormatException('Invalid income credit');
    }
    return IncomeCredit(
      title,
      amount,
      day,
      time: decodeTime(data['time']),
      moneyType: decodeMoneyType(data['moneyType']),
      personId: data['personId'] as String?,
      loanId: data['loanId'] as String?,
      id: data['id'] as String?,
      opening:
          data['opening'] as bool? ??
          (allowZero &&
              title == 'Starting balance' &&
              data['category'] == null),
      category: data['category'] == null
          ? null
          : Category.resolve(data['category'] as String, categories),
      location: data['location'] == null
          ? null
          : ExpenseLocation.decode(data['location']),
    );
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

  factory PaymentSchedule.decode(
    Map<String, dynamic> data, {
    List<Category> categories = const [],
  }) {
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
      category: category == null
          ? null
          : Category.resolve(category, categories),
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
    this.additions = const [],
    this.customCategories = const [],
    this.receivablePeople = const [],
    this.borrowedLoans = const [],
  });
  final LedgerCurrency currency;
  // Opening balance plus top-ups, in hundredths of the ledger currency.
  final int? funds;
  final List<Expense> entries;
  final List<PaymentSchedule> schedules;
  final List<IncomeCredit> income;
  // Recorded manual additions are already included in funds.
  final List<IncomeCredit> additions;
  final List<Category> customCategories;
  final List<ReceivablePerson> receivablePeople;
  final List<BorrowedLoan> borrowedLoans;
  List<String> get moneyTypes => {
    for (final type in standardMoneyTypes) type.toLowerCase(): type,
    for (final type in [
      ...additions.map((credit) => credit.moneyType),
      ...income.map((credit) => credit.moneyType),
      ...entries.map((expense) => expense.moneyType),
    ].whereType<String>())
      if (!standardMoneyTypes.any(
        (standard) => standard.toLowerCase() == type.toLowerCase(),
      ))
        type.toLowerCase(): type,
  }.values.toList();

  // Older ledgers may have funds without individual deposit records.
  int get earlierFunds =>
      (funds ?? 0) -
      additions.fold<int>(0, (sum, credit) => sum + credit.amount);

  Map<String, int> get balanceByType {
    final types = moneyTypes;
    final names = {for (final type in types) type.toLowerCase(): type};
    final totals = <String, int>{};
    void apply(String? type, int amount) {
      final name = names[type?.toLowerCase()] ?? defaultMoneyType;
      totals[name] = (totals[name] ?? 0) + amount;
    }

    final earlier = earlierFunds;
    if (earlier != 0) apply(defaultMoneyType, earlier);
    for (final credit in additions.followedBy(income)) {
      apply(credit.moneyType, credit.amount);
    }
    for (final expense in entries) {
      if (expense.counted) apply(expense.moneyType, -expense.amount);
    }
    return {
      for (final type in types)
        if (totals.containsKey(type)) type: totals[type]!,
    };
  }

  List<Category> get categories => [
    ...Category.values.where((category) => category != Category.other),
    ...{
      ...customCategories,
      ...entries.map((e) => e.category).where((c) => c.isCustom),
      ...additions
          .map((credit) => credit.category)
          .whereType<Category>()
          .where((c) => c.isCustom),
      ...schedules
          .map((s) => s.category)
          .whereType<Category>()
          .where((c) => c.isCustom),
    },
    Category.other,
  ];
  int? get balance => funds == null
      ? null
      : funds! +
            income.fold<int>(0, (sum, credit) => sum + credit.amount) -
            total(entries.where((e) => e.counted));
  static int total(Iterable<Expense> expenses) =>
      expenses.fold(0, (v, e) => v + e.amount);
  List<Expense> on(DateTime day) =>
      entries.where((e) => e.personId == null && e.day == dayKey(day)).toList();
  Ledger _copy({
    LedgerCurrency? currency,
    int? funds,
    List<Expense>? entries,
    List<PaymentSchedule>? schedules,
    List<IncomeCredit>? income,
    List<IncomeCredit>? additions,
    List<Category>? customCategories,
    List<ReceivablePerson>? receivablePeople,
    List<BorrowedLoan>? borrowedLoans,
  }) => Ledger(
    currency: currency ?? this.currency,
    funds: funds ?? this.funds,
    entries: entries ?? this.entries,
    schedules: schedules ?? this.schedules,
    income: income ?? this.income,
    additions: additions ?? this.additions,
    customCategories: customCategories ?? this.customCategories,
    receivablePeople: receivablePeople ?? this.receivablePeople,
    borrowedLoans: borrowedLoans ?? this.borrowedLoans,
  );

  Ledger withCurrency(LedgerCurrency currency) => _copy(currency: currency);

  Ledger withCustomCategory(Category category) {
    if (!category.isCustom) {
      throw const FormatException('Enter a custom category.');
    }
    if (category.customName.toLowerCase() == Category.receivables.name ||
        categories.any(
          (c) =>
              (c.isCustom ? c.customName : c.name).toLowerCase() ==
              category.customName.toLowerCase(),
        )) {
      throw const FormatException('This category already exists.');
    }
    return _copy(customCategories: [...customCategories, category]);
  }

  Ledger changeCredit(IncomeCredit original, IncomeCredit? replacement) {
    final additionIndex = additions.indexOf(original);
    final credits = additionIndex >= 0 ? additions : income;
    final index = additionIndex >= 0
        ? additionIndex
        : credits.indexOf(original);
    if (index < 0) {
      throw const FormatException('This money entry is no longer available.');
    }
    if (replacement?.personId != null &&
        replacement?.loanId == null &&
        (original.loanId != null ||
            replacement!.personId != original.personId)) {
      throw const FormatException('Choose the loan being repaid.');
    }
    final updated = [...credits];
    if (replacement == null) {
      updated.removeAt(index);
    } else {
      updated[index] = original.id == null
          ? replacement
          : replacement.identified(original.id!);
    }
    if (additionIndex < 0) return _copy(income: updated);
    final nextFunds = funds! - original.amount + (replacement?.amount ?? 0);
    if (nextFunds < 0 || nextFunds > 9000000000000) {
      throw const FormatException('Balance limit exceeded');
    }
    return _copy(funds: nextFunds, additions: updated)._checkReceivables();
  }

  Ledger addFunds(
    int amount, {
    DateTime? at,
    String moneyType = defaultMoneyType,
  }) {
    final date = at ?? DateTime.now();
    return addCredit(
      IncomeCredit(
        funds == null ? 'Starting balance' : 'Added money',
        amount,
        dayKey(date),
        opening: funds == null,
        time: timeKey(date),
        moneyType: moneyType.trim(),
      ),
    );
  }

  Ledger addCredit(IncomeCredit credit) {
    if (credit.amount < 0 || credit.amount > maxAmount) {
      throw const FormatException('Invalid added amount');
    }
    if (credit.personId != null && credit.loanId == null) {
      throw const FormatException('Choose the loan being repaid.');
    }
    final moneyType = credit.moneyType;
    if (moneyType != null &&
        (moneyType.trim().isEmpty || moneyType.length > maxMoneyTypeLength)) {
      throw const FormatException('Invalid money type');
    }
    final next = (funds ?? 0) + credit.amount;
    if (next > 9000000000000) {
      throw const FormatException('Balance limit exceeded');
    }
    return _copy(
      funds: next,
      additions: [
        credit.id == null ? credit.identified(newId()) : credit,
        ...additions,
      ],
    )._checkReceivables();
  }

  Ledger withExpense(Expense e) {
    final exists = entries.any((old) => old.id == e.id);
    return _copy(
      funds: e.personId == null ? null : (funds ?? 0),
      entries: exists
          ? [for (final old in entries) old.id == e.id ? e : old]
          : [e, ...entries],
    )._checkReceivables();
  }

  Ledger without(String id) =>
      _copy(entries: entries.where((e) => e.id != id).toList())
          ._checkReceivables();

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
    final posted = {
      for (final entry in entries) entry.id,
      for (final credit in income) credit.id,
    };
    for (final schedule in schedules) {
      PaymentSchedule? pending = schedule;
      while (pending != null && !pending.nextDate.isAfter(cutoff)) {
        final date = pending.nextDate;
        final day = dayKey(date);
        final key = 'plan:${pending.id}:$day';
        if (posted.contains(key) || posted.contains('$key:0')) {
          pending = pending.advance(date);
          continue;
        }
        final category = pending.category;
        if (category == null) {
          newIncome.add(
            IncomeCredit(
              pending.title,
              pending.amount,
              day,
              id: 'plan:${pending.id}:$day',
            ),
          );
        } else {
          for (final (index, item) in pending.items.indexed) {
            newExpenses.add(
              Expense(
                id: 'plan:${pending.id}:$day:$index',
                amount: item.amount,
                category: category,
                note: '${pending.title} · ${item.name}',
                fromPlan: true,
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

  Ledger withBorrowedLoan(BorrowedLoan loan) {
    loan.validate();
    return _copy(
      borrowedLoans: [
        ...borrowedLoans.where((saved) => saved.id != loan.id),
        loan,
      ],
    );
  }

  Ledger withoutBorrowedLoan(String id) => _copy(
    borrowedLoans: borrowedLoans.where((loan) => loan.id != id).toList(),
  );

  String encode() => jsonEncode({
    'version': borrowedLoans.isNotEmpty
        ? 3
        : schedules.isEmpty && income.isEmpty
        ? 1
        : 2,
    'currency': currency.code,
    'funds': funds,
    'expenses': entries.map((e) => e.toJson()).toList(),
    if (borrowedLoans.isNotEmpty)
      'borrowedLoans': borrowedLoans.map((loan) => loan.toJson()).toList(),
    if (schedules.isNotEmpty)
      'schedules': schedules.map((schedule) => schedule.toJson()).toList(),
    if (income.isNotEmpty)
      'income': income.map((credit) => credit.toJson()).toList(),
    if (additions.isNotEmpty)
      'additions': additions.map((credit) => credit.toJson()).toList(),
    if (customCategories.isNotEmpty)
      'customCategories': customCategories.map((c) => c.toJson()).toList(),
    if (receivablePeople.isNotEmpty)
      'receivablePeople': receivablePeople
          .map((person) => person.toJson())
          .toList(),
  });
  static Ledger decode(String raw, {bool cloudLimits = false}) {
    final m = jsonDecode(raw);
    if (m is! Map<String, dynamic> ||
        !const [1, 2, 3].contains(m['version']) ||
        !m.containsKey('funds')) {
      throw const FormatException('Unsupported backup');
    }
    if (cloudLimits) _checkCloudRecordLimits(m);
    final borrowedLoans = ((m['borrowedLoans'] ?? const []) as List)
        .map((item) => BorrowedLoan.decode(item as Map<String, dynamic>))
        .toList();
    if (borrowedLoans.isNotEmpty && m['version'] != 3 ||
        borrowedLoans.map((loan) => loan.id).toSet().length !=
            borrowedLoans.length) {
      throw const FormatException('Invalid borrowed loans');
    }
    final currency = LedgerCurrency.fromCode(m['currency']);
    final funds = m['funds'];
    if (funds != null &&
        (funds is! int || funds < 0 || funds > 9000000000000)) {
      throw const FormatException('Invalid balance');
    }
    final customCategories = ((m['customCategories'] ?? const []) as List)
        .map(Category.decodeDefinition)
        .toList();
    final people = ((m['receivablePeople'] ?? const []) as List)
        .map(ReceivablePerson.decode)
        .toList();
    final entries = (m['expenses'] as List)
        .map(
          (m) => Expense.decode(
            m as Map<String, dynamic>,
            categories: customCategories,
          ),
        )
        .toList();
    final schedules = ((m['schedules'] ?? const []) as List)
        .map(
          (item) => PaymentSchedule.decode(
            item as Map<String, dynamic>,
            categories: customCategories,
          ),
        )
        .toList();
    final income = ((m['income'] ?? const []) as List)
        .map((item) => IncomeCredit.decode(item as Map<String, dynamic>))
        .toList();
    final additions = ((m['additions'] ?? const []) as List)
        .map(
          (item) => IncomeCredit.decode(
            item as Map<String, dynamic>,
            allowZero: true,
            categories: customCategories,
          ),
        )
        .toList();
    if (customCategories.any((c) => !c.isCustom) ||
        customCategories.map((c) => c.name.toLowerCase()).toSet().length !=
            customCategories.length) {
      throw const FormatException('Invalid custom categories');
    }
    if (entries.map((e) => e.id).toSet().length != entries.length ||
        schedules.map((s) => s.id).toSet().length != schedules.length ||
        (funds == null &&
            (entries.any((e) => e.counted) ||
                income.isNotEmpty ||
                additions.isNotEmpty))) {
      throw const FormatException('Invalid ledger');
    }
    return Ledger(
      currency: currency,
      funds: funds,
      entries: entries,
      schedules: schedules,
      income: income,
      additions: additions,
      customCategories: customCategories,
      receivablePeople: people,
      borrowedLoans: borrowedLoans,
    )._checkReceivables();
  }

  static void _checkCloudRecordLimits(Map<String, dynamic> ledger) {
    const maxRecords = 20000;
    var count = 0;
    for (final key in [
      'expenses',
      'income',
      'additions',
      'customCategories',
      'receivablePeople',
      'schedules',
      'borrowedLoans',
    ]) {
      final records = (ledger[key] ?? const []) as List;
      if (key == 'receivablePeople' && records.length > 500) {
        throw const FormatException('Too many receivable people');
      }
      count += records.length;
      if (count > maxRecords) throw const FormatException('Too many records');
      if (key == 'schedules') {
        for (final schedule in records) {
          count += (schedule['items'] as List).length;
          if (count > maxRecords) {
            throw const FormatException('Too many records');
          }
        }
      }
    }
  }
}
