import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wheres_my_money/account_api.dart';
import 'package:wheres_my_money/ledger.dart';
import 'package:wheres_my_money/ledger_merge.dart';
import 'package:wheres_my_money/offline_accounts.dart';
import 'package:wheres_my_money/vault_native.dart';

class MemoryStore implements VaultStorage {
  String? data;
  @override
  Future<(String?, String?)> read() async => (data, data);
  @override
  Future<bool> write(String? expected, String value) async {
    if (data != expected) return false;
    data = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Expense item(String id, int amount) => Expense(
  id: id,
  amount: amount,
  note: 'Food',
  category: Category.food,
  day: '2026-12-12',
  counted: true,
);
void main() {
  const user = (id: 'a', email: 'a@example.test', canDeleteAccount: false);
  late AccountVault vault;
  late AccountApi api;
  late OfflineLedger cloud;
  late bool connected;
  bool loseReply = false;
  late String online;
  late int revision;
  Completer<void>? hold;
  Completer<void>? started;
  setUp(() async {
    hold = null;
    started = null;
    connected = true;
    revision = 1;
    online = const Ledger(funds: 10000).encode();
    vault = AccountVault.testing(MemoryStore());
    api = AccountApi(
      origin: Uri.parse('https://example.test'),
      client: MockClient((request) async {
        if (!connected) throw http.ClientException('offline');
        expect(request.headers['X-WMM-Account'], 'a');
        if (request.method == 'PUT') {
          final body = jsonDecode(request.body);
          started?.complete();
          await hold?.future;
          if (body['revision'] != revision) return http.Response('{}', 409);
          online = body['snapshot'];
          revision++;
          if (loseReply) throw http.ClientException("lost reply");
        }
        return http.Response(
          jsonEncode({'snapshot': online, 'revision': revision}),
          200,
        );
      }),
    );
    cloud = await vault.login(api, user);
    expect(await cloud.read(), online);
  });

  test(
    'Offline restart and independent changes merge with revision check',
    () async {
      connected = false;
      final old = await cloud.read();
      final local = Ledger.decode(old!).withExpense(item('A', 150)).encode();
      expect(await cloud.write(old, local), true);
      expect(await cloud.write(old, local), false);
      await cloud.sync();
      expect(cloud.status.value, SyncStatus.offline);
      cloud = OfflineLedger(
        vault,
        api,
        AccountVault.profile(await vault.read(), 'a')!,
      );
      expect(await cloud.read(), local);
      online = Ledger.decode(online).withExpense(item('B', 300)).encode();
      revision++;
      connected = true;
      await cloud.sync();
      await cloud.sync();
      expect(Ledger.decode(online).balance, 9550);
      expect(revision, 3);
      expect(cloud.pending, false);
    },
  );
  test('Edit during upload stays pending', () async {
    final a = Ledger.decode(online).withExpense(item('A', 100)).encode();
    await cloud.write(online, a);
    started = Completer();
    hold = Completer();
    final sending = cloud.sync();
    await started!.future;
    final b = Ledger.decode(a).withExpense(item('B', 200)).encode();
    await cloud.write(a, b);
    hold!.complete();
    await sending;
    expect(cloud.pending, true);
    started = null;
    await cloud.sync();
    expect(online, b);
  });
  test(
    'Undo survives an accepted upload with a lost reply and restart',
    () async {
      final original = online;
      final added = Ledger.decode(online).withExpense(item('A', 100)).encode();
      await cloud.write(original, added);
      loseReply = true;
      await cloud.sync();
      expect(online, added);
      await cloud.write(added, original);
      expect(cloud.pending, true);
      loseReply = false;
      final restored = OfflineLedger(
        vault,
        api,
        AccountVault.profile(await vault.read(), 'a')!,
      );
      await restored.sync();
      expect(online, original);
      expect(restored.pending, false);
    },
  );
  test('Account switching isolates local edits and invalidates a signed-out session', () async {
    final local = Ledger.decode(online).addFunds(1234).encode();
    await cloud.write(online, local);
    final second = await vault.login(api, (
      id: 'b',
      email: 'b@example.test',
      canDeleteAccount: false,
    ));
    expect(second.initialized, false);
    expect(second.pending, false);
    expect(second.data['local'], isNull);
    await vault.forget('a');
    expect((await vault.read())['active'], 'b');
    await cloud.sync();
    expect(cloud.valid, false);
    expect(online, isNot(local));
    final unlocked = await vault.login(api, user);
    expect(await unlocked.read(), local);
    await unlocked.sync();
    expect(online, local);
  });
  test('Loan changes survive an independent remote transaction', () async {
    final local = Ledger.decode(online).withBorrowedLoan(
      BorrowedLoan(
        id: 'loan',
        lender: 'Bank',
        amount: 20000,
        principalPaid: 1500,
        borrowedOn: DateTime(2026, 1, 1),
        dueOn: DateTime(2027, 1, 1),
        repayment: LoanRepayment.monthly,
        monthlyAmount: 2000,
      ),
    );
    await cloud.write(online, local.encode());
    online = Ledger.decode(online).withExpense(item('B', 100)).encode();
    revision++;
    await cloud.sync();
    expect(Ledger.decode(online).borrowedLoans.single.outstanding, 18500);
    expect(Ledger.decode(online).balance, 9900);
  });
  test('Conflicting edits require an explicit decision', () async {
    online = Ledger.decode(online).withExpense(item('A', 100)).encode();
    revision++;
    await cloud.sync();
    await cloud.write(
      online,
      Ledger.decode(online).withExpense(item('A', 200)).encode(),
    );
    online = Ledger.decode(online).withExpense(item('A', 300)).encode();
    revision++;
    await cloud.sync();
    expect(cloud.status.value, SyncStatus.conflict);
    expect(cloud.diff.conflicts.single.key, 'expenses/A');
    await cloud.resolve(cloud.data, {'expenses/A': true});
    await cloud.sync();
    expect(Ledger.decode(online).balance, 9800);
  });
  test(
    'Seven-day cutoff and sign-out retain pending data for the same identity',
    () async {
      final local = Ledger.decode(online).withExpense(item('A', 100)).encode();
      await cloud.write(online, local);
      await vault.update((state) {
        AccountVault.profile(state, 'a')!['verified'] = DateTime.now()
            .subtract(offlineLimit)
            .millisecondsSinceEpoch;
      });
      await expectLater(cloud.read(), throwsStateError);
      expect(await cloud.write(local, online), false);
      await vault.forget('a');
      await expectLater(cloud.read(), throwsA(isA<AccountException>()));
      final restored = await vault.login(api, user);
      expect(await restored.read(), local);
      expect(restored.pending, true);
    },
  );
  test(
    'Concurrent month-end postings, identical item names and manual additions',
    () {
      final base = const Ledger(funds: 100)
          .withSchedule(
            PaymentSchedule(
              id: 'rent',
              title: 'Rent',
              frequency: ScheduleFrequency.monthly,
              nextDate: DateTime(2026, 1, 31),
              monthDay: 31,
              category: Category.other,
              items: const [ScheduleItem('x', 10), ScheduleItem('x', 10)],
            ),
          )
          .withSchedule(
            PaymentSchedule(
              id: 'salary',
              title: 'Salary',
              frequency: ScheduleFrequency.monthly,
              nextDate: DateTime(2026, 1, 31),
              monthDay: 31,
              incomeAmount: 500,
            ),
          );
      final a = base.applyScheduled(DateTime(2026, 2, 28)).addFunds(30);
      final b = base.applyScheduled(DateTime(2026, 3, 31)).addFunds(30);
      final merge = LedgerMerge(base.encode(), a.encode(), b.encode());
      expect(merge.conflicts, isEmpty);
      final data = Ledger.decode(merge.snapshot!);
      expect(data.entries.length, 6);
      expect(data.income.length, 3);
      expect(data.balance, 1600);
      expect(data.schedules.first.nextDate, DateTime(2026, 4, 30));
    },
  );
}
