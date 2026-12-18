import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:wheres_my_money/account_api.dart';
import 'package:wheres_my_money/currency.dart';
import 'package:wheres_my_money/design.dart';
import 'package:wheres_my_money/device_preview.dart';
import 'package:wheres_my_money/forms.dart';
import 'package:wheres_my_money/main.dart';
import 'package:wheres_my_money/ledger.dart';
import 'package:wheres_my_money/receivables_page.dart';

Future<void> openTracker(WidgetTester tester) async {
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Copying guest records requires confirmation and keeps the local ledger',
    (tester) async {
      final guest = const Ledger(funds: 12300).encode();
      String? copied;
      final api = AccountApi(
        origin: Uri.parse('https://app.example.test'),
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/account':
              return http.Response(
                '{"user":{"id":"cloud","email":"user@example.test"}}',
                200,
              );
            case '/api/ledger':
              return http.Response(
                jsonEncode({
                  'revision': copied == null ? 0 : 1,
                  'snapshot': copied,
                }),
                200,
              );
            case '/api/ledger/import':
              copied = jsonDecode(request.body)['snapshot'] as String;
              return http.Response('{"revision":1}', 200);
            default:
              throw StateError('Unexpected request: ${request.url.path}');
          }
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerHome(
            requireAccessChoice: true,
            accounts: api,
            read: () async => guest,
            write: (_, _) async =>
                throw StateError('Guest records must stay unchanged.'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Me'));
      await tester.pumpAndSettle();
      final copy = find.text('Copy guest records to account');
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Your original guest records stay on this device.'),
        findsOneWidget,
      );
      expect(copied, isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(copied, isNull);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy to account'));
      await tester.pumpAndSettle();
      expect(copied, guest);
      expect(copy, findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Guest entry waits for a choice and keeps backup export available',
    (tester) async {
      final session = Completer<http.Response>();
      final api = AccountApi(
        origin: Uri.parse('https://app.example.test'),
        client: MockClient((_) => session.future),
      );
      addTearDown(api.close);
      var localReads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerHome(
            requireAccessChoice: true,
            accounts: api,
            read: () async {
              localReads++;
              return null;
            },
          ),
        ),
      );
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.text('Quick add'), findsNothing);
      expect(localReads, 0);
      final guest = find.text('Continue as guest');
      await tester.ensureVisible(guest);
      await tester.tap(guest);
      await tester.pumpAndSettle();
      session.complete(
        http.Response(
          '{"user":{"id":"cloud","email":"user@example.test"}}',
          200,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quick add'), findsOneWidget);
      expect(localReads, 1);
      await tester.tap(find.text('Me'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in or create an account'), findsOneWidget);
      final titleX = tester.getTopLeft(find.text('Me').first).dx;
      await tester.tap(find.text('Sign in or create an account'));
      await tester.pumpAndSettle();
      final accountHeader = find.byType(TrackerPageHeader);
      expect(tester.widget<TrackerPageHeader>(accountHeader).title, 'Sign in');
      final accountTitle = find.descendant(
        of: accountHeader,
        matching: find.text('Sign in'),
      );
      final accountTitleX = tester.getTopLeft(accountTitle).dx;
      expect(accountTitleX, greaterThanOrEqualTo(titleX));
      expect(
        tester.getTopRight(find.byType(BackButton)).dx,
        lessThan(accountTitleX),
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TrackerPageHeader>(accountHeader).title,
        'Create account',
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Export backup'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Launch sign-in opens the account and sign-out returns to login',
    (tester) async {
      var signedIn = false;
      final api = AccountApi(
        origin: Uri.parse('https://app.example.test'),
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/account':
              return http.Response(
                signedIn
                    ? '{"user":{"id":"cloud","email":"user@example.test"}}'
                    : '{"user":null}',
                200,
              );
            case '/api/auth/sign-in/email':
              signedIn = true;
              return http.Response('{}', 200);
            case '/api/auth/sign-out':
              signedIn = false;
              return http.Response('{}', 200);
            case '/api/ledger':
              expect(request.headers['X-WMM-Account'], 'cloud');
              return http.Response(
                jsonEncode({
                  'revision': 1,
                  'snapshot': const Ledger().encode(),
                }),
                200,
              );
            default:
              throw StateError('Unexpected request: ${request.url.path}');
          }
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerHome(requireAccessChoice: true, accounts: api),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'user@example.test',
      );
      await tester.enterText(find.byType(TextFormField).last, 'test-password');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Quick add'), findsOneWidget);
      await tester.tap(find.text('Me'));
      await tester.pumpAndSettle();
      expect(find.text('user@example.test'), findsOneWidget);
      final signOut = find.widgetWithText(ListTile, 'Sign out');
      expect(
        find.descendant(of: find.byType(Panel), matching: signOut),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(signOut).dy,
        greaterThan(tester.getBottomLeft(find.text('Privacy policy')).dy),
      );
      final row = tester.widget<ListTile>(signOut);
      expect(
        row.textColor,
        Theme.of(tester.element(signOut)).colorScheme.error,
      );
      expect(row.tileColor, isNull);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign out?'), findsOneWidget);
      expect(signedIn, isTrue);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(signedIn, isTrue);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Sign out'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(find.text('Continue as guest'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Account deletion confirms the password and clears the tracker', (
    tester,
  ) async {
    var deletionRequests = 0;
    final api = AccountApi(
      origin: Uri.parse('https://app.example.test'),
      client: MockClient((request) async {
        if (request.method == 'DELETE') {
          expect(request.url.path, '/api/account');
          expect(request.headers['X-WMM-Account'], 'cloud');
          expect(jsonDecode(request.body), {'password': 'test-password'});
          deletionRequests++;
          return http.Response('{}', 200);
        }
        if (request.url.path == '/api/account') {
          return http.Response(
            '{"user":{"id":"cloud","email":"user@example.test"},"canDeleteAccount":true}',
            200,
          );
        }
        return http.Response(
          jsonEncode({'revision': 1, 'snapshot': const Ledger().encode()}),
          200,
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(home: TrackerHome(requireAccessChoice: true, accounts: api)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final settings = find.byType(Dialog);
    final deleteSetting = find.descendant(
      of: settings,
      matching: find.text('Delete account'),
    );
    await tester.ensureVisible(deleteSetting);
    await tester.tap(deleteSetting);
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final confirm = find.descendant(
      of: dialog,
      matching: find.widgetWithText(TextButton, 'Delete account'),
    );
    expect(tester.widget<TextButton>(confirm).onPressed, isNull);
    expect(deletionRequests, 0);
    await tester.enterText(
      find.widgetWithText(TextField, 'Current password'),
      'test-password',
    );
    final typedConfirmation = find.widgetWithText(
      TextField,
      'Type DELETE to confirm',
    );
    await tester.enterText(typedConfirmation, 'delete');
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(confirm).onPressed, isNull);
    expect(deletionRequests, 0);
    await tester.enterText(typedConfirmation, 'DELETE');
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(confirm).onPressed, isNotNull);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(deletionRequests, 1);
    expect(find.text('Continue as guest'), findsOneWidget);
    expect(find.text('user@example.test'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Opens the tracker as soon as the saved ledger is ready', (
    tester,
  ) async {
    final saved = Completer<String?>();
    await tester.pumpWidget(
      MaterialApp(home: TrackerHome(read: () => saved.future)),
    );
    expect(find.textContaining('Loading'), findsNothing);
    saved.complete(null);
    await tester.pump();
    expect(find.text('Quick add'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Keep the footer in place and open Settings from Me', (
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
    await openTracker(tester);

    final scrollable = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    final me = find.text('Me');
    final navPosition = tester.getTopLeft(me);
    final context = tester.element(me);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(find.byType(AppBar), findsNothing);

    final position = tester.state<ScrollableState>(scrollable).position;
    await tester.drag(scrollable, const Offset(0, 225));
    await tester.pump();
    expect(position.pixels, 0);
    expect(tester.getTopLeft(me), navPosition);

    await tester.drag(scrollable, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    await tester.drag(scrollable, const Offset(0, -225));
    await tester.pump();
    expect(position.pixels, position.maxScrollExtent);
    expect(tester.getTopLeft(me), navPosition);
    await tester.tap(me);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Export backup'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('Greeting follows the currency and each local time boundary', () {
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(2026, 12, 4, hour, minute);
    const dollars = LedgerCurrency.usd;
    expect(dollars.greeting(at(4, 59)), 'Good evening!');
    expect(dollars.greeting(at(5)), 'Good morning!');
    expect(dollars.greeting(at(11, 59)), 'Good morning!');
    expect(dollars.greeting(at(12)), 'Good noon!');
    expect(dollars.greeting(at(12, 59)), 'Good noon!');
    expect(dollars.greeting(at(13)), 'Good afternoon!');
    expect(dollars.greeting(at(16, 59)), 'Good afternoon!');
    expect(dollars.greeting(at(17)), 'Good evening!');
    expect(LedgerCurrency.php.greeting(at(12)), 'Magandang tanghali!');
  });

  testWidgets('Add a custom money type and open the balance breakdown', (
    tester,
  ) async {
    String? data = const Ledger(funds: 10000).encode();
    await tester.pumpWidget(
      MaterialApp(
        home: TrackerHome(
          read: () async => data,
          write: (_, next) async {
            data = next;
            return true;
          },
        ),
      ),
    );
    await openTracker(tester);
    await tester.tap(find.text('Add money'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
          .value,
      'Cash',
    );
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Debit'), findsOneWidget);
    expect(find.text('E-wallet'), findsOneWidget);
    await tester.tap(find.text('Add custom type…'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Travel wallet',
    );
    await tester.pump();
    await tester.tap(find.text('Use type'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.enterText(find.byKey(const Key('amount')), '25');
    final submit = find.widgetWithText(FilledButton, 'Add money');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).additions.single.moneyType, 'Travel wallet');
    await tester.tap(find.text('Money breakdown'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    expect(tester.getCenter(dialog), tester.getCenter(find.byType(Scaffold)));
    expect(find.text('Total available'), findsOneWidget);
    expect(
      find.descendant(of: dialog, matching: find.text('₱125')),
      findsOneWidget,
    );
    expect(find.text('Balance by money type'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('Travel wallet'), findsOneWidget);
    expect(find.text('₱25'), findsNWidgets(2));
    final addition = Ledger.decode(data!).additions.single;
    final day = DateFormat.yMMMd().format(DateTime.parse(addition.day));
    expect(
      find.text('$day · ${addition.time} · Travel wallet'),
      findsOneWidget,
    );
    expect(find.text('Date not recorded · Cash'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('Balances follow loan and repayment methods independently', () {
    const day = '2026-12-18';
    final lent = const Ledger()
        .addFunds(100000, moneyType: 'E-wallet', at: DateTime(2026, 12, 18))
        .withReceivablePerson(ReceivablePerson('alex', Category.custom('Alex')))
        .withExpense(
          const Expense(
            id: 'loan',
            amount: 50000,
            category: Category.receivables,
            note: '',
            day: day,
            counted: true,
            personId: 'alex',
            moneyType: 'E-wallet',
          ),
        );
    expect(lent.balance, 50000);
    expect(lent.balanceByType, {'E-wallet': 50000});
    IncomeCredit payment(String type) => IncomeCredit(
      'Repayment',
      20000,
      day,
      category: Category.receivables,
      personId: 'alex',
      loanId: 'loan',
      moneyType: type,
    );
    final repaid = Ledger.decode(lent.addCredit(payment('e-Wallet')).encode());
    expect(repaid.balanceByType, {'E-wallet': 70000});
    final changed = repaid.changeCredit(
      repaid.additions.first,
      payment('Debit'),
    );
    expect(changed.balanceByType, {'Debit': 20000, 'E-wallet': 50000});
    expect(changed.balance, 70000);
    expect(
      changed.changeCredit(changed.additions.first, null).balanceByType,
      lent.balanceByType,
    );
    expect(lent.without('loan').balanceByType, {'E-wallet': 100000});
  });

  test(
    'Balances include scheduled entries and ignore pre-balance spending',
    () {
      const day = '2026-12-18';
      final ledger = Ledger(
        funds: 0,
        income: [IncomeCredit('Salary', 10000, day)],
        entries: [
          for (final counted in [false, true])
            Expense(
              id: 'expense-$counted',
              amount: 12000,
              category: Category.food,
              note: '',
              day: day,
              counted: counted,
              fromPlan: counted,
            ),
        ],
      );
      expect(ledger.balanceByType, {'Cash': -2000});
      expect(ledger.balanceByType.values.single, ledger.balance);
    },
  );

  test('Money type totals include older cash and survive backup edits', () {
    final ledger = const Ledger(funds: 2000)
        .addFunds(10000, moneyType: 'Debit')
        .addFunds(3000, moneyType: 'Travel wallet')
        .addFunds(2500, moneyType: 'travel wallet');
    final restored = Ledger.decode(ledger.encode());
    expect(restored.moneyTypes, ['Cash', 'Debit', 'E-wallet', 'Travel wallet']);
    expect(restored.balanceByType, {
      'Cash': 2000,
      'Debit': 10000,
      'Travel wallet': 5500,
    });
    expect(restored.balance, 17500);
    final entry = restored.additions.last;
    final updated = restored.changeCredit(
      entry,
      IncomeCredit(
        entry.title,
        5000,
        entry.day,
        time: entry.time,
        moneyType: 'E-wallet',
      ),
    );
    expect(updated.balanceByType, {
      'Cash': 2000,
      'E-wallet': 5000,
      'Travel wallet': 5500,
    });
    expect(updated.balance, 12500);
  });

  testWidgets(
    'Device presets set logical size and keep the layout interactive',
    (tester) async {
      const label = Key('preview-label');
      var presses = 0;
      Future<void> preview(DeviceViewport viewport) => tester.pumpWidget(
        MaterialApp(
          builder: (context, child) =>
              DevicePreviewFrame(viewport: viewport, child: child!),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: label,
                  onPressed: () => presses++,
                  child: Text(
                    '${MediaQuery.sizeOf(context).width.toInt()} × '
                    '${MediaQuery.sizeOf(context).height.toInt()} · '
                    '${MediaQuery.paddingOf(context).bottom.toInt()}',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await preview(DeviceViewport.androidSmall);
      expect(find.text('320 × 640 · 24'), findsOneWidget);
      await preview(DeviceViewport.androidCompact);
      expect(find.text('360 × 800 · 24'), findsOneWidget);
      await tester.tap(find.byKey(label));
      await preview(DeviceViewport.iosTall);
      expect(find.text('393 × 852 · 34'), findsOneWidget);
      await tester.tap(find.byKey(label));
      expect(presses, 2);
      await preview(DeviceViewport.iosLarge);
      expect(find.text('430 × 932 · 34'), findsOneWidget);
      await preview(DeviceViewport.actual);
      expect(find.text('800 × 600 · 0'), findsOneWidget);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1105, 893);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await preview(DeviceViewport.androidCompact);
      final device = find
          .descendant(
            of: find.byType(DevicePreviewFrame),
            matching: find.byType(ClipRect),
          )
          .first;
      expect(tester.getRect(device), const Rect.fromLTWH(373, 47, 360, 800));
    },
  );

  testWidgets('Ledger pills and Quick add record the chosen transaction type', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? data = const Ledger(funds: 10000).encode();
    await tester.pumpWidget(
      MaterialApp(
        theme: darkMoneyTheme,
        home: TrackerHome(
          read: () async => data,
          write: (_, next) async {
            data = next;
            return true;
          },
        ),
      ),
    );
    await openTracker(tester);

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    expect(find.text('Spending trend'), findsNothing);
    await tap(find.text('Insights'));
    expect(find.text('Spending trend'), findsOneWidget);
    final insightPanel = find.byType(TabbedPanel);
    expect(
      find.descendant(of: insightPanel, matching: find.text('Total spent')),
      findsOneWidget,
    );
    final weekTab = tester.getRect(find.widgetWithText(TextButton, 'Week'));
    final monthTab = tester.getRect(find.widgetWithText(TextButton, 'Month'));
    final panel = tester.getRect(insightPanel);
    expect(weekTab.top, closeTo(panel.top, .01));
    expect(weekTab.left, closeTo(panel.left, .01));
    expect(weekTab.height, closeTo(40, .01));
    expect(weekTab.right, closeTo(monthTab.left, .01));
    expect(weekTab.width, closeTo(monthTab.width, .01));
    final yearTab = tester.getRect(find.widgetWithText(TextButton, 'Year'));
    expect(monthTab.right, closeTo(yearTab.left, .01));
    expect(yearTab.right, closeTo(panel.right, .01));
    expect(tester.widget<SlidingTabs>(find.byType(SlidingTabs)).active, 1);
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    final contentCard = find.descendant(
      of: insightPanel,
      matching: find.byType(Panel),
    );
    expect(tester.getRect(contentCard).top, closeTo(weekTab.bottom, .01));
    expect(tester.widget<Panel>(contentCard).openTop, isTrue);
    final tabStrip = find.byType(SlidingTabs);
    final rules = find.descendant(
      of: tabStrip,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is AnimatedPositionedDirectional &&
            widget.child is ColoredBox,
      ),
    );
    expect(tester.getSize(rules.first).width, 0);
    expect(tester.getRect(rules.last).left, closeTo(weekTab.right, .01));
    expect(tester.getRect(rules.last).right, closeTo(panel.right, .01));
    expect(tester.getRect(rules.last).bottom, closeTo(weekTab.bottom, .01));
    await tap(find.text('Month'));
    expect(tester.getRect(rules.first).right, closeTo(monthTab.left, .01));
    expect(tester.getSize(rules.last).width, closeTo(yearTab.width, .01));
    expect(tester.widget<SlidingTabs>(tabStrip).active, 1);
    final highlight = tester.widget<AnimatedPositionedDirectional>(
      find.descendant(
        of: tabStrip,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AnimatedPositionedDirectional &&
              widget.child is DecoratedBox,
        ),
      ),
    );
    expect(highlight.start, closeTo(weekTab.width, .01));
    final decoration =
        (highlight.child as DecoratedBox).decoration as BoxDecoration;
    final outline = BorderSide(
      color: Theme.of(tester.element(tabStrip)).colorScheme.outlineVariant,
    );
    expect(
      decoration.border,
      Border(top: outline, left: outline, right: outline),
    );
    final inactive = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Week'),
    );
    final overlayColor = inactive.style!.overlayColor!;
    expect(overlayColor.resolve({WidgetState.hovered}), Colors.transparent);
    expect(
      overlayColor.resolve({WidgetState.focused, WidgetState.hovered}),
      isNot(Colors.transparent),
    );
    final inactiveFill = find.descendant(
      of: tabStrip,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is BoxDecoration &&
            (widget.decoration as BoxDecoration).color ==
                darkMoneyTheme.colorScheme.surfaceContainerLow,
      ),
    );
    expect(inactiveFill, findsNothing);
    await tap(find.text('Ledger'));
    expect(
      Theme.of(tester.element(find.byTooltip('More categories'))).hoverColor,
      Colors.transparent,
    );
    expect(find.text('Add expense'), findsNothing);
    await tap(find.widgetWithText(FilledButton, 'Custom'));
    final dialog = find.byType(AlertDialog);
    Future<void> verifyIconPicker() async {
      Finder icon(String label) =>
          find.descendant(of: dialog, matching: find.byTooltip(label));
      final firstRow = [
        'Person',
        'Label',
        'Heart',
        'Health',
        'Home',
      ].map(icon).toList();
      List<Offset> positions() => firstRow.map(tester.getCenter).toList();

      final collapsed = positions();
      expect(collapsed.map((point) => point.dy).toSet(), hasLength(1));
      expect(icon('Rent'), findsNothing);
      final iconButtons = find.descendant(
        of: dialog,
        matching: find.byType(IconButton),
      );
      expect(iconButtons, findsNWidgets(6)); // Five icons and the chevron.
      expect(
        tester.getCenter(find.byTooltip('Show more icons')).dy,
        greaterThan(collapsed.first.dy),
      );
      final reveal = find.descendant(
        of: dialog,
        matching: find.byType(AnimatedSwitcher),
      );
      expect(tester.getSize(reveal).height, 0);
      await tester.tap(find.byTooltip('Show more icons'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 48));
      final expandingHeight = tester.getSize(reveal).height;
      await tester.pumpAndSettle();
      expect(expandingHeight, greaterThan(0));
      expect(expandingHeight, lessThan(tester.getSize(reveal).height));
      final expanded = positions();
      expect(
        expanded.map((point) => point.dx),
        collapsed.map((point) => point.dx),
      );
      expect(expanded.map((point) => point.dy).toSet(), hasLength(1));
      expect(icon('Rent'), findsOneWidget);
      await tap(find.byTooltip('Show fewer icons'));
      expect(icon('Rent'), findsNothing);
      expect(iconButtons, findsNWidgets(6));
      expect(positions(), collapsed);
    }

    await verifyIconPicker();
    final categoryName = find
        .descendant(of: dialog, matching: find.byType(TextFormField))
        .first;
    await tester.enterText(categoryName, 'Books');
    await tap(find.text('Save category'));
    expect(find.byType(EntryForm), findsNothing);
    expect(Ledger.decode(data!).customCategories.single.label, 'Books');
    await tap(find.byTooltip('More categories'));
    expect(find.text('Other'), findsNothing);
    expect(find.text('Books'), findsOneWidget);
    await tester.tapAt(const Offset(30, 650));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Receivables')).dy,
      lessThan(tester.getTopLeft(find.text('Cash In')).dy),
    );
    await tap(find.text('Cash Out'));
    final form = find.byType(EntryForm);
    final amount = find.byKey(const Key('amount'));
    final note = find.byKey(const Key('note'));
    void verifyFieldOrder(String timeLabel) {
      final ordered = [
        amount,
        find.text('Money type'),
        find.text('Date'),
        find.text(timeLabel),
        find.text('Use current location'),
        note,
      ].map((target) => tester.getTopLeft(target).dy).toList();
      expect(ordered, ordered.toList()..sort());
      expect(find.byType(DropdownButton<String>), findsOneWidget);
    }

    verifyFieldOrder('Time');
    await tap(find.descendant(of: form, matching: find.text('Custom')));
    expect(find.text('Custom category'), findsOneWidget);
    await tester.enterText(
      find.descendant(of: dialog, matching: find.byType(TextFormField)).first,
      'Market',
    );
    await tap(find.text('Save category'));
    await tester.enterText(amount, '25');
    await tap(find.text('Save expense'));
    expect(Ledger.decode(data!).entries.single.category.label, 'Market');
    expect(Ledger.decode(data!).balance, 7500);

    await tap(find.text('Cash In'));
    verifyFieldOrder('Time');
    await tap(find.descendant(of: form, matching: find.text('Custom')));
    expect(find.text('Custom category'), findsOneWidget);
    await tester.enterText(categoryName, 'Refunds');
    await tap(find.text('Save category'));
    await tester.enterText(amount, '10');
    await tester.enterText(note, 'Refund');
    await tap(find.text('Save Cash In'));
    expect(Ledger.decode(data!).additions.single.title, 'Refund');
    expect(Ledger.decode(data!).additions.single.category?.label, 'Refunds');
    expect(Ledger.decode(data!).balance, 8500);
    await tap(find.text('Refund'));
    expect(
      tester.getTopLeft(find.text('Delete money entry')).dy -
          tester
              .getBottomLeft(find.widgetWithText(FilledButton, 'Save changes'))
              .dy,
      greaterThanOrEqualTo(12),
    );
    await tap(find.byTooltip('Close'));

    await tap(find.text('Today'));
    await tap(find.text('Food'));
    expect(find.text('Transaction type'), findsOneWidget);
    await tap(find.text('Cash In'));
    expect(find.text('Date'), findsNothing);
    await tap(find.byType(DropdownButton<String>));
    await tap(find.text('Add custom type…'));
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'GCash');
    await tester.pump();
    await tap(find.text('Use type'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('GCash'), findsOneWidget);
    await tester.enterText(amount, '5');
    await tester.pumpAndSettle();
    await tap(find.text('Save Cash In'));
    final updated = Ledger.decode(data!);
    expect(updated.additions.first.category, Category.food);
    expect(updated.additions.first.moneyType, 'GCash');
    expect(updated.balance, 9000);
    expect(updated.entries, hasLength(1));

    final showCategories = find.byTooltip('Show custom categories');
    final hideCategories = find.byTooltip('Hide custom categories');
    final quickAddPanel = find.ancestor(
      of: showCategories,
      matching: find.byType(Panel),
    );
    final arrowBounds = tester.getRect(showCategories);
    final panelBounds = tester.getRect(quickAddPanel).deflate(1);
    expect(arrowBounds.left, panelBounds.left);
    expect(arrowBounds.right, panelBounds.right);
    expect(arrowBounds.bottom, panelBounds.bottom);
    final receivableIcon = find.byWidgetPredicate(
      (widget) =>
          widget is CategoryIcon && widget.category == Category.receivables,
    );
    final addCategory = find.byTooltip('Add custom category');
    expect(
      tester.getCenter(addCategory).dx,
      greaterThan(tester.getCenter(receivableIcon).dx),
    );
    final quickAddIcon = find.descendant(
      of: addCategory,
      matching: find.byType(CircleAvatar),
    );
    expect(
      tester.getCenter(quickAddIcon).dy,
      closeTo(tester.getCenter(receivableIcon).dy, 2),
    );
    expect(tester.getSize(quickAddIcon), const Size.square(45));
    expect(
      find.descendant(of: addCategory, matching: find.text('Custom')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: quickAddPanel, matching: find.text('Shopping')),
      findsNothing,
    );
    final collapsedArrowY = tester.getCenter(showCategories).dy;
    expect(find.text('Books'), findsNothing);
    await tester.tapAt(Offset(arrowBounds.right - 4, collapsedArrowY));
    await tester.pumpAndSettle();
    expect(tester.getCenter(hideCategories).dy, greaterThan(collapsedArrowY));
    expect(
      tester.getTopLeft(hideCategories).dy,
      greaterThan(tester.getBottomLeft(find.text('Books')).dy),
    );
    await tap(find.text('Books'));
    expect(
      find.descendant(of: form, matching: find.text('Books')),
      findsOneWidget,
    );
    await tap(find.byTooltip('Close'));
    await tap(hideCategories);
    expect(find.text('Books'), findsNothing);
    await tap(find.descendant(of: addCategory, matching: find.text('Custom')));
    await verifyIconPicker();
    await tester.enterText(categoryName, 'Travel');
    await tap(find.text('Save category'));
    expect(
      find.descendant(of: form, matching: find.text('Travel')),
      findsOneWidget,
    );
    expect(
      Ledger.decode(data!).customCategories.any((c) => c.label == 'Travel'),
      isTrue,
    );
    await tap(find.byTooltip('Close'));
    expect(find.text('Travel'), findsNothing);
    await tap(showCategories);
    expect(find.text('Travel'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Receivables Quick add creates loans and repays a selected loan',
    (tester) async {
      String? data = const Ledger()
          .withReceivablePerson(ReceivablePerson('sam', Category.custom('Sam')))
          .encode();
      var writes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerHome(
            read: () async => data,
            write: (_, next) async {
              writes++;
              data = next;
              return true;
            },
          ),
        ),
      );
      await openTracker(tester);

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final quickAdd = find.widgetWithText(InkWell, 'Receivables');
      expect(find.widgetWithText(OutlinedButton, 'Receivables'), findsNothing);
      final amount = find.byKey(const Key('amount'));
      final name = find.widgetWithText(TextField, 'Person');
      final note = find.byKey(const Key('note'));
      final save = find.text('Save receivable');
      await tap(quickAdd);
      expect(
        tester.getTopLeft(name).dy,
        greaterThan(tester.getBottomLeft(find.text('Cash Out')).dy),
      );
      expect(
        tester.getTopLeft(name).dy,
        lessThan(tester.getTopLeft(amount).dy),
      );
      await tester.enterText(amount, '15.50');
      await tap(save);
      expect(find.text('Enter a name up to 40 characters.'), findsOneWidget);
      expect(writes, 0);
      await tester.enterText(name, 'Alex');
      await tester.enterText(note, 'Lunch');
      await tap(find.byType(DropdownButton<String>));
      await tap(find.text('E-wallet').last);
      await tap(save);
      final first = Ledger.decode(data!);
      final person = first.receivablePeople.singleWhere(
        (person) => person.name == 'Alex',
      );
      expect(person.name, 'Alex');
      expect(first.loansFor(person.id).single.expense.note, 'Lunch');
      expect(first.entries.first.moneyType, 'E-wallet');
      expect(first.balance, -1550);
      expect(first.on(DateTime.now()), isEmpty);
      expect(writes, 1);

      await tap(quickAdd);
      await tester.enterText(amount, '5');
      final people = find.byKey(const Key('receivable-person'));
      await tap(people);
      expect(find.text('Sam'), findsOneWidget);
      await tap(find.text('Alex'));
      expect(tester.widget<TextField>(name).controller!.text, 'Alex');
      await tap(save);
      final second = Ledger.decode(data!);
      expect(second.receivablePeople, hasLength(2));
      expect(second.loansFor(person.id), hasLength(2));
      expect(second.entries.first.note, isEmpty);
      expect(second.balance, -2050);
      expect(writes, 2);

      await tap(quickAdd);
      await tap(find.text('Cash In'));
      expect(name, findsOneWidget);
      await tap(people);
      await tap(find.text('Sam'));
      expect(find.text('No outstanding loans'), findsOneWidget);
      await tester.enterText(name, 'alex');
      await tester.pumpAndSettle();
      await tap(find.byKey(const Key('receivable-loan')));
      expect(find.textContaining('E-wallet · '), findsWidgets);
      await tap(find.textContaining('Loan 2 ·').last);
      expect(
        find.descendant(
          of: find.byKey(const Key('receivable-loan')),
          matching: find.textContaining('Cash · '),
        ),
        findsOneWidget,
      );
      await tester.enterText(amount, '6');
      await tap(find.text('Save repayment'));
      expect(
        find.text('Repayments exceed the amount lent for this loan.'),
        findsOneWidget,
      );
      expect(writes, 2);
      await tester.enterText(amount, '2');
      await tap(find.widgetWithText(DropdownButton<String>, 'Cash'));
      await tap(find.text('Debit').last);
      await tap(find.text('Save repayment'));
      final third = Ledger.decode(data!);
      expect(third.loansFor(person.id).map((loan) => loan.remaining), [
        1550,
        300,
      ]);
      expect(third.additions.first.moneyType, 'Debit');
      expect(third.balance, -1850);
      expect(writes, 3);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Receivables profiles show unpaid, partial, and paid loans', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? data = const Ledger(funds: 20000)
        .withCustomCategory(Category.custom('Books'))
        .encode();
    await tester.pumpWidget(
      MaterialApp(
        home: TrackerHome(
          read: () async => data,
          write: (_, next) async {
            data = next;
            return true;
          },
        ),
      ),
    );
    await openTracker(tester);

    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Ledger'));
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Food'), findsNothing);
    final more = find.byTooltip('More categories');
    expect(
      tester.getCenter(find.widgetWithText(TextButton, 'Receivables')).dy,
      closeTo(tester.getCenter(more).dy, 1),
    );
    tester.view.physicalSize = const Size(706, 844);
    await tester.pumpAndSettle();
    for (final label in ['Food', 'Transport', 'Shopping']) {
      expect(find.widgetWithText(TextButton, label), findsOneWidget);
    }
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('Books'), findsNothing);
    await tap(more);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Transport'), findsOneWidget);
    expect(find.text('Shopping'), findsOneWidget);
    expect(find.text('Other'), findsNothing);
    await tap(find.text('Books'));
    await tap(find.text('Receivables'));
    expect(find.widgetWithText(FilledButton, 'Custom'), findsNothing);
    final addAccount = find.widgetWithText(FilledButton, 'Add account');
    expect(
      tester.getCenter(addAccount).dy,
      closeTo(tester.getCenter(more).dy, 1),
    );
    final addAccountSize = tester.getSize(addAccount);
    final addAccountShape = tester
        .widget<FilledButton>(addAccount)
        .style!
        .shape!
        .resolve({});
    expect(
      addAccountShape,
      isA<RoundedRectangleBorder>().having(
        (shape) => shape.borderRadius,
        'corner radius',
        const BorderRadius.all(Radius.circular(6)),
      ),
    );
    await tap(find.text('All'));
    final custom = find.widgetWithText(FilledButton, 'Custom');
    expect(tester.getSize(custom), addAccountSize);
    expect(
      tester.widget<FilledButton>(custom).style!.shape!.resolve({}),
      addAccountShape,
    );
    expect(addAccount, findsNothing);
    await tap(find.text('Receivables'));
    await tap(addAccount);
    await tester.enterText(find.byType(TextFormField).first, 'Alex');
    expect(find.byTooltip('Pets'), findsNothing);
    await tap(find.byTooltip('Show more icons'));
    await tap(find.byTooltip('Pets'));
    await tap(find.text('Save account'));
    expect(
      Ledger.decode(data!).receivablePeople.single.appearance.symbol,
      CategorySymbol.pet,
    );

    Future<void> transaction(
      String kind,
      String value,
      String save, {
      String? loanLabel,
      String? moneyType,
      String? note,
    }) async {
      await tap(find.text(kind));
      expect(find.text('Category'), findsNothing);
      await tap(find.byKey(const Key('receivable-person')));
      await tap(
        find.descendant(
          of: find.byType(DialogContent),
          matching: find.widgetWithText(ListTile, 'Alex'),
        ),
      );
      if (moneyType != null) {
        await tap(find.widgetWithText(DropdownButton<String>, 'Cash'));
        await tap(find.text(moneyType).last);
      }
      if (loanLabel != null) {
        await tap(find.byKey(const Key('receivable-loan')));
        await tap(find.text(loanLabel).last);
      }
      await tester.enterText(find.byKey(const Key('amount')), value);
      if (note != null) {
        await tester.enterText(find.byKey(const Key('note')), note);
      }
      await tap(find.text(save));
    }

    Future<void> checkProfile(String status, String balance) async {
      await tap(find.text('Alex'));
      expect(find.text(status), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(ReceivableDetails),
          matching: find.byType(CategoryIcon),
        ),
        findsNothing,
      );
      expect(find.text('Loan 1'), findsOneWidget);
      expect(find.text('Loan 2'), findsOneWidget);
      expect(find.text('Money type  Cash'), findsOneWidget);
      expect(find.text('Money type  E-wallet'), findsOneWidget);
      expect(find.text('₱70 / ₱70'), findsOneWidget);
      expect(find.text('₱100 / $balance'), findsOneWidget);
      expect(find.text('Lunch loan'), findsOneWidget);
      final payments = Ledger.decode(data!).additions
          .where((credit) => credit.personId != null);
      expect(
        find.text('Payment history'),
        payments.isEmpty ? findsNothing : findsOneWidget,
      );
      for (final payment in payments) {
        final date = DateFormat.yMMMd().format(DateTime.parse(payment.day));
        expect(find.text('$date · ${payment.time}'), findsWidgets);
      }
      if (payments.isNotEmpty) expect(find.text('₱40 · Debit'), findsOneWidget);
      if (payments.length == 2) expect(find.text('₱60 · Cash'), findsOneWidget);
      await tap(find.byTooltip('Close'));
    }

    await transaction('Cash Out', '70', 'Save expense', note: 'Earlier loan');
    await transaction(
      'Cash Out',
      '100',
      'Save expense',
      moneyType: 'E-wallet',
      note: 'Lunch loan',
    );
    await checkProfile('Unpaid', '₱100');
    await transaction(
      'Cash In',
      '40',
      'Save Cash In',
      loanLabel: 'Loan 2 · ₱100 remaining',
      moneyType: 'Debit',
    );
    await checkProfile('Partially Paid', '₱60');
    await transaction(
      'Cash In',
      '60',
      'Save Cash In',
      loanLabel: 'Loan 2 · ₱60 remaining',
    );
    await checkProfile('Paid', '₱0');
    final saved = Ledger.decode(data!);
    expect(saved.balance, 13000);
    final loans = saved.loansFor(saved.receivablePeople.single.id);
    expect(loans.map((loan) => loan.remaining), [7000, 0]);
    expect(
      saved.additions.map((payment) => payment.loanId),
      everyElement(loans.last.expense.id),
    );
    expect(saved.on(DateTime.now()), isEmpty);
    expect(find.text('Delete account'), findsNothing);
    expect(find.byIcon(Icons.person_remove_outlined), findsNothing);
    tester.view.physicalSize = const Size(360, 480);
    await tester.pumpAndSettle();
    await tap(find.text('Alex'));
    await tester.dragUntilVisible(
      find.text('Delete account').hitTestable(),
      find.byType(ReceivableDetails),
      const Offset(0, -160),
      maxIteration: 8,
    );
    await tester.pumpAndSettle();
    expect(find.text('Delete account').hitTestable(), findsOneWidget);
    await tap(find.text('Delete account'));
    await tap(find.widgetWithText(FilledButton, 'Delete account'));
    expect(find.text('Alex'), findsNothing);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    final removed = Ledger.decode(data!);
    expect(removed.availablePeople(), isEmpty);
    expect(removed.balance, saved.balance);
    expect(
      removed.loansFor(saved.receivablePeople.single.id).first.remaining,
      7000,
    );
    await tap(find.text('Removed accounts'));
    await tap(find.text('Alex'));
    await tap(find.text('Restore account'));
    expect(Ledger.decode(data!).availablePeople().single.name, 'Alex');
    await tap(addAccount);
    await tester.enterText(find.byType(TextFormField).first, 'Sam');
    await tap(find.text('Save account'));
    final withEmptyAccount = data;
    await tap(find.text('Sam'));
    await tap(find.text('Delete account'));
    expect(find.text('Delete Sam?'), findsOneWidget);
    await tap(find.text('Cancel'));
    expect(data, withEmptyAccount);
    expect(find.widgetWithText(ReceivableDetails, 'Sam'), findsOneWidget);
    await tap(find.text('Delete account'));
    await tap(find.widgetWithText(FilledButton, 'Delete account'));
    expect(Ledger.decode(data!).receivablePeople.single.name, 'Alex');
    await tester.pumpWidget(const SizedBox());
  });

  test('Repayments stay on their selected loan and older backups keep their allocation', () {
    const day = '2026-12-05';
    const id = 'alex';
    Expense loan(String name, int amount, String time) => Expense(
      id: name,
      amount: amount,
      time: time,
      category: Category.receivables,
      note: name,
      day: day,
      counted: true,
      personId: id,
    );
    IncomeCredit payment(
      int amount,
      String time, {
      String? loanId,
      String person = id,
    }) => IncomeCredit(
      'Paid',
      amount,
      day,
      time: time,
      category: Category.receivables,
      personId: person,
      loanId: loanId,
    );
    final ledger = const Ledger()
        .withReceivablePerson(ReceivablePerson(id, Category.custom('Alex')))
        .withReceivablePerson(ReceivablePerson('sam', Category.custom('Sam')))
        .withExpense(loan('First', 10000, '08:00:00'))
        .withExpense(loan('Second', 5000, '11:00:00'));
    expect(ledger.balance, -15000);
    expect(
      () => ledger.addCredit(payment(1250, '10:00:00', loanId: 'Second')),
      throwsFormatException,
    );
    expect(
      () => ledger.addCredit(payment(2500, '12:00:00')),
      throwsFormatException,
    );
    expect(
      () => ledger.addCredit(
        payment(2500, '12:00:00', loanId: 'Second', person: 'sam'),
      ),
      throwsFormatException,
    );
    final posted = ledger.addCredit(
      payment(2500, '12:00:00', loanId: 'Second'),
    );
    final restored = Ledger.decode(posted.encode());
    expect(restored.loansFor(id).map((loan) => loan.remaining), [10000, 2500]);
    expect(restored.balance, -12500);
    expect(() => restored.without('Second'), throwsFormatException);
    expect(
      () => restored.addCredit(payment(2501, '13:00:00', loanId: 'Second')),
      throwsFormatException,
    );
    final edited = restored.changeCredit(
      restored.additions.single,
      payment(3000, '12:00:00', loanId: 'First'),
    );
    expect(edited.loansFor(id).map((loan) => loan.remaining), [7000, 5000]);
    final backup = jsonDecode(ledger.encode()) as Map<String, dynamic>;
    backup['funds'] = 12500;
    backup['additions'] = [payment(12500, '12:00:00').toJson()];
    final legacy = Ledger.decode(jsonEncode(backup));
    expect(legacy.loansFor(id).map((loan) => loan.remaining), [0, 2500]);
    expect(legacy.loansFor(id).map((loan) => loan.payments.single.amount), [
      10000,
      2500,
    ]);
    final combined = legacy.addCredit(
      payment(2500, '11:30:00', loanId: 'Second'),
    );
    expect(combined.loansFor(id).map((loan) => loan.remaining), [0, 0]);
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
  test('Timed cash additions survive backups without counting twice', () {
    final opening = const Ledger().addFunds(0, at: DateTime(2026, 12, 4, 9));
    final ledger = opening.addFunds(
      5000,
      at: DateTime(2026, 12, 4, 10, 12, 34),
    );
    final restored = Ledger.decode(ledger.encode())
        .withCurrency(LedgerCurrency.usd);
    expect(restored.balance, 5000);
    expect(restored.additions.map((e) => e.amount), [5000, 0]);
    expect(restored.additions.first.time, '10:12:34');
    expect(opening.additions.single.title, 'Starting balance');
    expect(() => decodeTime('25:00:00'), throwsFormatException);
  });
  test('Edit and delete duplicate cash additions independently', () {
    final at = DateTime(2026, 12, 4, 10);
    var ledger = Ledger.decode(
      const Ledger()
          .addFunds(0, at: at)
          .addFunds(5000, at: at)
          .addFunds(5000, at: at)
          .encode(),
    );
    final untouched = ledger.additions[1];
    ledger = ledger.changeCredit(
      ledger.additions.first,
      const IncomeCredit('Refund', 7000, '2026-12-03', time: '09:05:00'),
    );
    expect(ledger.balance, 12000);
    expect(ledger.additions[1], same(untouched));
    ledger = Ledger.decode(ledger.encode());
    ledger = ledger.changeCredit(ledger.additions.first, null);
    expect(ledger.balance, 5000);
    expect(ledger.additions, hasLength(2));
    final withIncome = Ledger(
      funds: ledger.funds,
      additions: ledger.additions,
      income: const [IncomeCredit('Salary', 10000, '2026-12-04')],
    );
    expect(
      withIncome
          .changeCredit(
            withIncome.income.single,
            const IncomeCredit('Salary', 20000, '2026-12-04'),
          )
          .balance,
      25000,
    );
  });
  test(
    'Custom categories survive storage and retain distinct spending totals',
    () {
      final health = Category.custom('Health');
      var ledger = const Ledger()
          .withCustomCategory(health)
          .withExpense(
            Expense(
              id: 'health',
              amount: 8000,
              category: health,
              note: '',
              day: '2026-12-04',
              counted: false,
            ),
          );
      ledger = Ledger.decode(ledger.encode()).withCurrency(LedgerCurrency.usd);
      expect(ledger.categories, contains(Category.custom('Health')));
      expect(ledger.entries.single.category, health);
      expect(ledger.entries.single.category.label, 'Health');
      expect(
        () => ledger.withCustomCategory(Category.custom('health')),
        throwsFormatException,
      );
      expect(() => Category.custom('  '), throwsFormatException);
    },
  );
  test('Category icons restore on their expenses and older category lists load', () {
    final health = Category.custom('Health', symbol: CategorySymbol.health);
    final ledger = const Ledger()
        .withCustomCategory(health)
        .withExpense(
          Expense(
            id: 'health-icon',
            amount: 100,
            category: health,
            note: '',
            day: '2026-12-04',
            counted: false,
          ),
        );
    final restored = Ledger.decode(ledger.encode());
    expect(categorySymbols.keys, unorderedEquals(CategorySymbol.values));
    expect(restored.entries.single.category.symbol, CategorySymbol.health);
    expect(restored.customCategories.single.symbol, CategorySymbol.health);
    final legacy = Ledger.decode(
      '{"version":1,"currency":"PHP","funds":null,"expenses":[],"customCategories":["custom:Health"]}',
    );
    expect(legacy.customCategories.single.symbol, CategorySymbol.label);
    const png =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aXWQAAAAASUVORK5CYII=';
    final photo = Category.custom('Photo', image: png);
    final photos = Ledger.decode(
      const Ledger().withCustomCategory(photo).encode(),
    );
    expect(photos.customCategories.single.image, png);
    expect(
      () => Category.custom('Bad image', image: 'aGVsbG8='),
      throwsFormatException,
    );
  });
  test('Expense pins survive backups and leave older entries readable', () {
    const expense = Expense(
      id: 'pinned',
      amount: 900,
      category: Category.food,
      note: '',
      day: '2026-12-04',
      counted: false,
      location: ExpenseLocation(-33.8688, 151.2093, name: 'Market'),
    );
    final ledger = Ledger.decode(const Ledger(entries: [expense]).encode());
    final pin = ledger.entries.single.location!;
    expect(pin.latitude, -33.8688);
    expect(pin.longitude, 151.2093);
    expect(pin.name, 'Market');
    final legacy = expense.toJson()..remove('location');
    expect(Expense.decode(legacy).toJson(), legacy);
    expect(
      () => ExpenseLocation.decode({'latitude': 91, 'longitude': 0}),
      throwsFormatException,
    );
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
    await openTracker(tester);
    final pageTitle = find
        .descendant(
          of: find.byType(TrackerPageHeader),
          matching: find.byType(Text),
        )
        .first;
    expect(tester.getTopLeft(pageTitle).dx, 17);
    for (final tab in ['Insights', 'Plans', 'Me', 'Today']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(pageTitle).dx, 17);
    }
    await tester.tap(find.text('Set starting balance'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount')), '1000');
    await tester.tap(find.text('Set balance'));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsNothing);
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Quick add'), findsWidgets);
    expect(find.text('Purchase time'), findsNothing);
    expect(find.text('Use current location'), findsNothing);
    expect(find.text('Date'), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(const Key('amount'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('note'))).dy),
    );
    await tester.enterText(find.byKey(const Key('amount')), '60');
    await tester.enterText(find.byKey(const Key('note')), 'Coffee');
    await tester.ensureVisible(find.text('Save expense'));
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).balance, 94000);
    expect(Ledger.decode(data!).entries.single.category, Category.food);
    expect(Ledger.decode(data!).entries.single.time, isNotNull);
    expect(find.text('₱940'), findsOneWidget);
    await tester.tap(find.text('Ledger'));
    await tester.pumpAndSettle();
    final ledgerTitleStyle = tester
        .widget<Text>(find.text('Ledger').first)
        .style;
    final ledgerPanelLeft = tester.getTopLeft(find.byType(TabbedPanel)).dx;
    final ledgerTitleLeft = tester.getTopLeft(find.text('Ledger').first).dx;
    expect(ledgerTitleLeft, ledgerPanelLeft);
    await tester.tap(find.byTooltip('More categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<Object>, 'Food'));
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);
    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(EntryForm),
        matching: find.text('Transport'),
      ),
      findsNothing,
    );
    await tester.enterText(find.byKey(const Key('amount')), '50');
    await tester.ensureVisible(find.text('Save expense'));
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).balance, 95000);
    await tester.tap(find.text('Me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsNothing);
    expect(tester.widget<Text>(find.text('History')).style, ledgerTitleStyle);
    expect(
      tester.getTopRight(find.byType(BackButton)).dx,
      lessThan(tester.getTopLeft(find.text('History')).dx),
    );
    expect(tester.getTopLeft(find.byType(TabbedPanel)).dx, ledgerPanelLeft);
    expect(find.text('Custom'), findsNothing);
    expect(find.text('Cash Out'), findsNothing);
    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryForm), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('US dollar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).currency, LedgerCurrency.php);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('US dollar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change currency'));
    await tester.pumpAndSettle();
    expect(Ledger.decode(data!).currency, LedgerCurrency.usd);
    expect(Ledger.decode(data!).balance, 95000);
    await tester.tap(find.text('Ledger'));
    await tester.pumpAndSettle();
    expect(find.text('−US\$50'), findsNWidgets(2));

    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    expect(find.text('Amount (USD)'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('amount')), '55');
    await tester.ensureVisible(find.text('Save expense'));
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
    await openTracker(tester);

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

    await tapText('Expenses');
    expect(tester.widget<SlidingTabs>(find.byType(SlidingTabs)).active, 1);
    expect(find.text('No recurring expenses yet.'), findsOneWidget);
    expect(find.text('Scheduled income'), findsNothing);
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
    'Borrowed loans preserve their terms without posting to the ledger',
    (tester) async {
      String? data = const Ledger(funds: 20000).encode();
      await tester.pumpWidget(
        MaterialApp(
          home: TrackerHome(
            read: () async => data,
            write: (previous, next) async {
              expect(previous, data);
              data = next;
              return true;
            },
          ),
        ),
      );
      await openTracker(tester);

      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Plans');
      await tap('Loans');
      expect(find.text('Loans you owe'), findsOneWidget);
      await tap('Add loan');
      expect(find.byType(Dialog), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Lender'),
        'Alex',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount borrowed (PHP)'),
        '1000',
      );
      await tap('One-time');
      await tap('Monthly');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Monthly payment (PHP, optional)'),
        '200',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Late interest (%, optional)'),
        '2.50',
      );
      await tap('Final due date');
      await tap('OK');
      await tap('Save loan');

      final restored = Ledger.decode(data!, cloudLimits: true);
      expect(jsonDecode(data!)['version'], 3);
      final loan = restored.borrowedLoans.single;
      expect(loan.lender, 'Alex');
      expect(loan.repayment, LoanRepayment.monthly);
      expect(loan.monthlyAmount, 20000);
      expect(loan.lateFee, 2500);
      expect(loan.isOverdue(loan.dueOn), isFalse);
      expect(
        loan.isOverdue(
          DateTime(loan.dueOn.year, loan.dueOn.month, loan.dueOn.day + 1),
        ),
        isTrue,
      );
      expect(restored.balance, 20000);
      await tap('Alex');
      await tap('Paid in full');
      await tap('Save loan');
      expect(Ledger.decode(data!).borrowedLoans.single.paid, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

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
      await openTracker(tester);
      expect(find.text('₱1,600'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app);
      await openTracker(tester);
      expect(find.text('₱1,600'), findsOneWidget);
      expect(attemptedWrites, 1);
      expect(Ledger.decode(data).income, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
