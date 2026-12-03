import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wheres_my_money/currency.dart';
import 'package:wheres_my_money/design.dart';
import 'package:wheres_my_money/forms.dart';
import 'package:wheres_my_money/main.dart';
import 'package:wheres_my_money/ledger.dart';

Future<void> finishStartup(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Bounce twice, hold for one second, then fade into the app', (
    tester,
  ) async {
    final startup = Completer<String?>();
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(
      () => precacheImage(
        BrandIcon.image,
        tester.element(find.byType(SizedBox).first),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: TrackerHome(read: () => startup.future)),
    );
    await tester.pump();

    final screen = find.byType(StartupScreen);
    final logo = find.byType(BrandIcon);
    final first = find.text("Where's");
    final last = find.text('Money?');
    expect(screen, findsOneWidget);
    expect(logo, findsOneWidget);
    expect(first, findsOneWidget);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      Colors.white,
    );
    expect(tester.getTopRight(logo).dx, lessThan(tester.getTopLeft(first).dx));
    final baseline = tester.getCenter(logo).dy;
    expect(tester.getCenter(first).dy, closeTo(baseline, .1));
    expect(find.text('Add expense'), findsNothing);

    startup.complete(null);
    await tester.pump(const Duration(milliseconds: 140));
    expect(tester.getCenter(first).dy, lessThan(baseline));
    expect(tester.getCenter(last).dy, closeTo(baseline, .1));
    expect(find.text('Add expense'), findsNothing);
    await tester.pump(const Duration(milliseconds: 280));
    expect(tester.getCenter(first).dy, closeTo(baseline, .1));
    await tester.pump(const Duration(milliseconds: 140));
    expect(tester.getCenter(first).dy, lessThan(baseline));
    await tester.pump(const Duration(milliseconds: 480));
    expect(tester.getCenter(first).dy, closeTo(baseline, .1));
    expect(tester.getCenter(last).dy, closeTo(baseline, .1));
    await tester.pumpAndSettle(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 999));
    expect(screen, findsOneWidget);
    expect(find.text('Add expense'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    expect(screen, findsOneWidget);
    expect(find.text('Add expense'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 110));
    final opacity = tester
        .widget<FadeTransition>(
          find
              .ancestor(of: screen, matching: find.byType(FadeTransition))
              .first,
        )
        .opacity
        .value;
    expect(opacity, inExclusiveRange(0.0, 1.0));
    await tester.pumpAndSettle();
    expect(screen, findsNothing);
    expect(first, findsNothing);
    expect(logo, findsOneWidget);
    expect(find.text('Add expense'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Keep the wallet and Settings in place while the page scrolls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final date = dayKey(DateTime.now());
    final ledger = Ledger(
      entries: [
        for (var index = 0; index < 12; index++)
          Expense(
            id: 'expense-$index',
            amount: 100,
            category: Category.food,
            note: 'Expense $index',
            day: date,
            counted: false,
          ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: darkMoneyTheme,
        home: TrackerHome(read: () async => ledger.encode()),
      ),
    );
    await finishStartup(tester);

    final scrollable = find.byType(Scrollable);
    final logo = find.byType(BrandIcon);
    final settings = find.byTooltip('Settings');
    final logoPosition = tester.getTopLeft(logo);
    final settingsPosition = tester.getTopLeft(settings);
    final context = tester.element(logo);
    expect(Theme.of(context).brightness, Brightness.dark);

    final position = tester.state<ScrollableState>(scrollable).position;
    await tester.drag(scrollable, const Offset(0, 225));
    await tester.pump();
    expect(position.pixels, 0);
    expect(tester.getTopLeft(logo), logoPosition);
    expect(tester.getTopLeft(settings), settingsPosition);

    await tester.drag(scrollable, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    await tester.drag(scrollable, const Offset(0, -225));
    await tester.pump();
    expect(position.pixels, position.maxScrollExtent);
    expect(tester.getTopLeft(logo), logoPosition);
    expect(tester.getTopLeft(settings), settingsPosition);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('A starting balance excludes earlier entries and survives a backup round trip', () {
    Expense purchase(String id, int cents, bool counted) => Expense(
      id: id,
      amount: cents,
      category: Category.food,
      note: 'Lunch',
      day: '2026-12-03',
      counted: counted,
    );
    var ledger = const Ledger()
        .withExpense(purchase('prior', 9500, false))
        .addFunds(100000);
    ledger = ledger.withExpense(purchase('later', 6000, true));
    expect(ledger.balance, 94000);
    ledger = Ledger.decode(ledger.encode())
        .withExpense(purchase('later', 5000, true));
    expect(ledger.balance, 95000);
    expect(Ledger.total(ledger.on(DateTime(2026, 12, 3))), 14500);
    expect(ledger.on(DateTime(2026, 12, 4)), isEmpty);
    expect(ledger.without('prior').balance, 95000);
    expect(ledger.without('later').addFunds(2000).balance, 102000);
    expect(parseAmount('0.29'), 29);
    expect(parseAmount('1.001'), isNull);
    expect(() => Ledger.decode('{"version":3}'), throwsFormatException);
  });
  test('Currency changes preserve stored amounts and old TWD backups', () {
    final legacy = Ledger.decode(
      '{"version":1,"currency":"TWD","funds":10001,"expenses":[]}',
    );
    expect(legacy.currency, LedgerCurrency.twd);
    final changed = legacy.withCurrency(LedgerCurrency.jpy);
    expect(changed.currency.format(changed.balance!), '¥100.01');
    final restored = Ledger.decode(changed.encode())
        .addFunds(100)
        .without('id');
    expect(restored.currency, LedgerCurrency.jpy);
    expect(restored.balance, 10101);
    expect(LedgerCurrency.usd.format(-125050), r'−US$1,250.50');
  });
  testWidgets('Record a purchase and inspect the persisted totals on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? data;
    await tester.pumpWidget(
      MaterialApp(
        home: TrackerHome(
          read: () async => data,
          write: (previous, next) async {
            if (data != previous) return false;
            data = next;
            return true;
          },
        ),
      ),
    );
    await finishStartup(tester);
    await tester.tap(find.text('Set starting balance'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount')), '1000');
    await tester.tap(find.text('Set balance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount')), '60');
    await tester.enterText(find.byKey(const Key('note')), 'Coffee');
    await tester.ensureVisible(find.text('Save expense'));
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).balance, 94000);
    expect(find.text('₱940'), findsOneWidget);
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount')), '50');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).balance, 95000);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('US dollar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).currency, LedgerCurrency.php);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('US dollar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change currency'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).currency, LedgerCurrency.usd);
    expect(Ledger.decode(data!).balance, 95000);
    expect(find.text(r'US$50'), findsNWidgets(2));

    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    expect(find.text('Amount (USD)'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('amount')), '55');
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).currency, LedgerCurrency.usd);
    expect(Ledger.decode(data!).balance, 94500);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text(r'US$945'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Center money dialogs and save dated income and itemized plans', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? data;
    await tester.pumpWidget(
      MaterialApp(
        home: TrackerHome(
          read: () async => data,
          write: (previous, next) async {
            if (previous != data) return false;
            data = next;
            return true;
          },
        ),
      ),
    );
    await finishStartup(tester);

    Future<void> tapText(String text) async {
      final target = find.text(text).last;
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tapText('Set starting balance');
    expect(tester.getCenter(find.byType(EntryForm)).dy, closeTo(422, 1));
    expect(find.text('Amount (PHP)'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('amount')), '1000');
    await tapText('Set balance');
    await tapText('Add money');
    expect(tester.getCenter(find.byType(EntryForm)).dy, closeTo(422, 1));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tapText('Plans');
    await tapText('Add income');
    await tester.enterText(find.byType(TextFormField).first, 'Bonus');
    await tapText('Monthly');
    await tapText('Once');
    await tester.enterText(find.byType(TextFormField).last, '200');
    await tapText('Save plan');
    final afterIncome = Ledger.decode(data!);
    expect(afterIncome.income.single.title, 'Bonus');
    expect(afterIncome.balance, 120000);
    expect(afterIncome.schedules, isEmpty);

    await tapText('Add recurring expense');
    await tester.enterText(find.byType(TextFormField).first, 'Groceries');
    await tester.enterText(find.byType(TextFormField).at(1), 'Rice');
    await tester.enterText(find.byType(TextFormField).at(2), '50');
    await tapText('Add item');
    await tester.enterText(find.byType(TextFormField).at(3), 'Eggs');
    await tester.enterText(find.byType(TextFormField).at(4), '25');
    await tester.pump();
    expect(find.text('Total ₱75'), findsOneWidget);
    await tapText('Save plan');

    final afterExpense = Ledger.decode(data!);
    expect(afterExpense.balance, 112500);
    expect(afterExpense.schedules.single.frequency, ScheduleFrequency.weekly);
    expect(afterExpense.schedules.single.items.map((item) => item.amount), [
      5000,
      2500,
    ]);
    expect(
      afterExpense.entries.map((entry) => entry.note),
      containsAll(['Groceries · Rice', 'Groceries · Eggs']),
    );
    await tapText('Groceries');
    await tapText('Delete plan');
    await tapText('Delete');
    final afterDelete = Ledger.decode(data!);
    expect(afterDelete.schedules, isEmpty);
    expect(afterDelete.balance, 112500);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Opening a ledger catches up due income across concurrent loads',
    (tester) async {
      final today = dayOf(DateTime.now());
      final salary = PaymentSchedule(
        id: 'salary',
        title: 'Salary',
        frequency: ScheduleFrequency.monthly,
        nextDate: today,
        monthDay: today.day,
        incomeAmount: 150000,
      );
      var data = Ledger(funds: 10000, schedules: [salary]).encode();
      var attemptedWrites = 0;
      final app = MaterialApp(
        home: TrackerHome(
          read: () async => data,
          write: (previous, next) async {
            expect(previous, data);
            attemptedWrites++;
            data = next;
            return false; // Another window posted the same due payment first.
          },
        ),
      );
      await tester.pumpWidget(app);
      await finishStartup(tester);
      expect(find.text('₱1,600'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app);
      await finishStartup(tester);
      expect(find.text('₱1,600'), findsOneWidget);
      expect(attemptedWrites, 1);
      expect(Ledger.decode(data).income, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
