import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'ledger.dart';

typedef Json = Map<String, dynamic>;
const _groups = [
  'expenses',
  'income',
  'additions',
  'schedules',
  'borrowedLoans',
  'customCategories',
  'receivablePeople',
];

String? normalizeLedger(String? raw) {
  if (raw == null) return null;
  final data =
      jsonDecode(Ledger.decode(raw, cloudLimits: true).encode()) as Json;
  for (final group in ['income', 'additions']) {
    final seen = <String, int>{};
    for (final entry in ((data[group] as List?) ?? []).reversed) {
      if (entry['id'] != null) continue;
      final hash = sha256.convert(utf8.encode(jsonEncode(entry))).toString();
      final ordinal = seen.update(hash, (n) => n + 1, ifAbsent: () => 0);
      entry['id'] = 'legacy:$hash:$ordinal';
    }
  }
  return Ledger.decode(jsonEncode(data)).encode();
}

Map<String, Json> _records(Json data, String group) {
  final items = <String, Json>{};
  for (final item in (data[group] ?? []) as List) {
    final key = item['opening'] == true
        ? 'opening'
        : item['id'] ?? item['name'];
    if (items.containsKey(key)) {
      throw const FormatException('Duplicate record ID');
    }
    items[key] = item as Json;
  }
  return items;
}

String describeRecord(dynamic entry, Ledger ledger) {
  if (entry == null) return 'Removed';
  if (entry is! Json) return entry.toString();
  final label =
      entry['title'] ??
      entry['lender'] ??
      entry['name'] ??
      entry['appearance']?['name'] ??
      entry['note'];
  final amount = entry['amount'] ?? entry['incomeAmount'];
  return [
    if (label != null && label != '')
      label.toString().replaceFirst('custom:', ''),
    if (entry['category'] != null)
      entry['category'].toString().replaceFirst('custom:', ''),
    if (amount != null && amount != 0) ledger.currency.format(amount),
    if (entry['day'] != null) entry['day'],
    if (entry['nextDate'] != null) entry['nextDate'],
    if (entry['dueOn'] != null) entry['dueOn'],
    if (entry['paid'] == true) 'Paid',
    if (entry['removed'] == true) 'Removed account',
    if (entry['principalPaid'] != null)
      'Repaid ${ledger.currency.format(entry['principalPaid'])}',
    if (entry['items'] != null)
      for (final i in entry['items'])
        '${i["name"]} ${ledger.currency.format(i["amount"])}',
    if (entry['moneyType'] != null) entry['moneyType'],
  ].join(' · ');
}

class SyncConflict {
  const SyncConflict(this.key, this.label, this.local, this.remote);
  final String key, label, local, remote;
}

class LedgerMerge {
  LedgerMerge(
    String? base,
    String? local,
    String? remote, {
    Map<String, bool> choices = const {},
  }) {
    final original = jsonDecode(base ?? const Ledger().encode()) as Json;
    final mine = jsonDecode(local ?? const Ledger().encode()) as Json;
    final theirs = jsonDecode(remote ?? const Ledger().encode()) as Json;
    final ledger = Ledger.decode(local ?? const Ledger().encode());
    final result = <String, dynamic>{'version': 3};
    dynamic select(
      String key,
      String label,
      dynamic before,
      dynamic a,
      dynamic b,
    ) {
      if (jsonEncode(a) == jsonEncode(before)) return b;
      changes.add(
        '${before == null
            ? "Added"
            : a == null
            ? "Removed"
            : "Updated"} $label · ${describeRecord(a ?? before, ledger)}',
      );
      if (jsonEncode(b) == jsonEncode(before) ||
          jsonEncode(a) == jsonEncode(b)) {
        return a;
      }
      if (label == 'Plan' && a is Json && b is Json) {
        Json terms(Json p) => {...p}
          ..remove('nextDate')
          ..remove('lastPosted');
        if (jsonEncode(terms(a)) == jsonEncode(terms(b)) &&
            a['lastPosted'] != null &&
            b['lastPosted'] != null) {
          return (a['nextDate'] as String).compareTo(b['nextDate']) > 0 ? a : b;
        }
      }
      if (!choices.containsKey(key)) {
        conflicts.add(
          SyncConflict(
            key,
            label,
            describeRecord(a, ledger),
            describeRecord(b, ledger),
          ),
        );
      }
      return choices[key] == false ? b : a;
    }

    result['currency'] = select(
      'currency',
      'Currency',
      original['currency'],
      mine['currency'],
      theirs['currency'],
    );
    for (final group in _groups) {
      final old = _records(original, group),
          a = _records(mine, group),
          b = _records(theirs, group);
      final label = const {
        'expenses': 'Expense',
        'income': 'Income',
        'additions': 'Deposit',
        'schedules': 'Plan',
        'borrowedLoans': 'Loan',
        'customCategories': 'Category',
        'receivablePeople': 'Contact',
      }[group]!;
      final rows = <Json>[];
      for (final id in {...a.keys, ...b.keys, ...old.keys}) {
        final value = select('$group/$id', label, old[id], a[id], b[id]);
        if (value != null) rows.add(value as Json);
      }
      if (rows.isNotEmpty || group == 'expenses') result[group] = rows;
    }
    int deposits(Json data) => ((data['additions'] ?? []) as List).fold<int>(
      0,
      (n, v) => n + (v['amount'] as int),
    );
    int? residual(Json data) =>
        data['funds'] == null ? null : (data['funds'] as int) - deposits(data);
    final funds = select(
      'funds',
      'Balance tracking',
      residual(original),
      residual(mine),
      residual(theirs),
    ) as int?;
    result['funds'] = funds == null ? null : funds + deposits(result);
    try {
      snapshot = Ledger.decode(jsonEncode(result), cloudLimits: true).encode();
    } on FormatException {
      // Coupled records (such as a deleted loan with a new repayment) must
      // remain a valid set. Require explicit review before replacing either.
      if (conflicts.isNotEmpty) return;
      if (choices.containsKey('ledger')) {
        snapshot = choices['ledger']! ? local : remote;
      } else {
        conflicts.add(
          SyncConflict(
            'ledger',
            'Incompatible linked records · choose a complete ledger',
            'Entire device ledger · ${ledger.entries.length} expenses',
            'Entire online ledger · ${(theirs["expenses"] as List).length} expenses',
          ),
        );
      }
    }
  }
  String? snapshot;
  final changes = <String>[];
  final conflicts = <SyncConflict>[];
}
