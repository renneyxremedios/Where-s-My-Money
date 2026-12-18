import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'currency.dart';

import 'package:connectivity_plus/connectivity_plus.dart';

import 'offline_accounts.dart';
import 'ledger_merge.dart';
import 'background_sync.dart';
import 'account_api.dart';
import 'account_page.dart';
import 'borrowed_loan_page.dart';
import 'category_form.dart';
import 'design.dart';
import 'device_preview.dart';
import 'forms.dart';
import 'ledger.dart';
import 'pages.dart';
import 'planner.dart';
import 'privacy_page.dart';
import 'receivables_page.dart';
import 'storage.dart';
part 'shell.dart';
part 'sync_ui.dart';

void main() => runApp(const MoneyApp());

class MoneyApp extends StatefulWidget {
  const MoneyApp({super.key});
  @override
  State<MoneyApp> createState() => _MoneyAppState();
}

class _MoneyAppState extends State<MoneyApp> with WidgetsBindingObserver {
  final tracker = GlobalKey<_TrackerHomeState>();
  final accounts = AccountApi.forApp();
  bool? darkMode;
  bool savingAppearance = false;
  DeviceViewport viewport = DeviceViewport.actual;

  void selectViewport(DeviceViewport selected) =>
      setState(() => viewport = selected);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(loadAppearance());
  }

  Future<void> loadAppearance() async {
    var saved = false;
    try {
      saved = await readDarkMode();
    } catch (_) {
      // Appearance storage can be unavailable even when the ledger opens.
    }
    if (mounted) setState(() => darkMode = saved);
  }

  Future<void> changeAppearance(bool dark) async {
    if (savingAppearance) return;
    savingAppearance = true;
    try {
      await writeDarkMode(dark);
      if (mounted) setState(() => darkMode = dark);
    } catch (_) {
      tracker.currentState?.notice('Could not save your appearance setting.');
    } finally {
      savingAppearance = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    accounts?.close();
    super.dispose();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation info) async {
    if (info.uri.path != '/today') return false;
    tracker.currentState?.openToday();
    return true;
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: brandName,
    debugShowCheckedModeBanner: false,
    theme: lightMoneyTheme,
    darkTheme: darkMoneyTheme,
    themeMode: darkMode == true ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) {
      if (devicePreviewEnabled) {
        return DevicePreviewFrame(viewport: viewport, child: child!);
      }
      return child!;
    },
    routes: {
      '/': (_) => TrackerHome(
        key: tracker,
        accounts: accounts,
        requireAccessChoice: true,
      ),
    },
    onGenerateInitialRoutes: (_) => [
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/'),
        builder: (_) => TrackerHome(
          key: tracker,
          accounts: accounts,
          requireAccessChoice: true,
        ),
      ),
    ],
  );
}

class TrackerHome extends StatefulWidget {
  const TrackerHome({
    super.key,
    this.read = readLedger,
    this.write = writeLedger,
    this.accounts,
    this.requireAccessChoice = false,
  });
  final Future<String?> Function() read;
  final Future<bool> Function(String?, String) write;
  final AccountApi? accounts;
  final bool requireAccessChoice;
  @override
  State<TrackerHome> createState() => _TrackerHomeState();
}

class _TrackerHomeState extends State<TrackerHome> with WidgetsBindingObserver {
  Ledger? ledger;
  String? raw;
  bool loadError = false, saving = false;
  bool accountBusy = false, opening = true;
  AccountLedger? accountLedger;
  late final vault = widget.accounts?.persistent == true
      ? AccountVault(widget.accounts!.scope)
      : null;
  OfflineLedger? get offline =>
      accountLedger is OfflineLedger ? accountLedger as OfflineLedger : null;
  Timer? retryTimer, expiryTimer;
  StreamSubscription<List<ConnectivityResult>>? connectivity;
  bool disconnected = false, validating = false;
  Future<bool>? otherUploads;
  void setValidating(bool value) => setState(() => validating = value);
  var now = DateTime.now();
  DateTime get today => dayOf(now);
  TrackerTab tab = TrackerTab.today;
  Category? ledgerCategory;
  int readGeneration = 0;
  Timer? clock;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    scheduleClock();
    if (widget.requireAccessChoice) {
      unawaited(restoreAccount());
    } else {
      unawaited(enterTracker());
    }
  }

  Future<void> restoreAccount() async {
    final api = widget.accounts;
    if (api == null) return;
    final generation = readGeneration;
    try {
      if (vault case final store?) {
        final state = await store.read();
        if (!mounted || !opening || generation != readGeneration) return;
        if (state.containsKey('active')) {
          final id = state['active'] as String?;
          if (id == null) return;
          final profile = AccountVault.profile(state, id);
          if (profile == null || profile['session'] == null) return;
          final cloud = OfflineLedger(store, api, profile);
          if (!cloud.valid) {
            await cloud.sync();
            if (!mounted || !opening || generation != readGeneration) return;
            if (!cloud.valid) {
              notice('Connect and sign in again to unlock your saved account.');
              return;
            }
          }
          await enterTracker(cloud);
          return;
        }
      }
      final user = await api.session().timeout(const Duration(seconds: 3));
      if (mounted && opening && generation == readGeneration && user != null) {
        final cloud = await createAccount(user);
        if (mounted && opening && generation == readGeneration) {
          await enterTracker(cloud);
        }
      }
    } catch (_) {
      // The entry screen stays available when the session cannot be restored.
    }
  }

  Future<AccountLedger> createAccount(AccountUser user) async {
    final api = widget.accounts!;
    return vault == null
        ? AccountLedger(api, user)
        : await vault!.login(api, user);
  }

  Future<void> enterTracker([AccountLedger? cloud]) async {
    setState(() {
      opening = false;
      accountLedger = cloud;
    });
    await load();
    if (mounted && cloud == accountLedger) startSync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
    stopSync();
    super.dispose();
  }

  void scheduleClock() {
    clock?.cancel();
    now = DateTime.now();
    final next = [5, 12, 13, 17, 24]
        .map((hour) => DateTime(now.year, now.month, now.day, hour))
        .firstWhere((boundary) => boundary.isAfter(now));
    clock = Timer(next.difference(now), () {
      if (!mounted) return;
      final previousDay = today;
      setState(scheduleClock);
      if (today != previousDay && !saving && !opening) unawaited(load());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(scheduleClock);
      if (!saving && !opening) {
        if (offline != null) {
          unawaited(synchronize());
        } else {
          unawaited(load());
        }
      }
    }
  }

  void openToday() {
    if (opening) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    selectTab(TrackerTab.today);
    setState(() {
      scheduleClock();
    });
    if (!opening) load();
  }

  void selectTab(TrackerTab selected) {
    if (tab == selected) return;
    setState(() {
      tab = selected;
      ledgerCategory = null;
    });
  }

  Future<void> load() async {
    final generation = ++readGeneration;
    final read = accountLedger?.read ?? widget.read;
    final write = accountLedger?.write ?? widget.write;
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        var data = await read();
        if (!mounted || generation != readGeneration) return;
        final saved = data == null ? const Ledger() : Ledger.decode(data);
        final result = saved.applyScheduled(today);
        if (!identical(result, saved)) {
          final updated = result.encode();
          if (!await write(data, updated)) continue;
          queueSync();
          data = updated;
        }
        if (mounted && generation == readGeneration) {
          setState(() {
            raw = data;
            ledger = result;
            loadError = false;
          });
        }
        return;
      }
      throw StateError('Ledger changed during reload');
    } catch (_) {
      if (mounted && generation == readGeneration) {
        setState(() => loadError = true);
      }
    }
  }

  void notice(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
        );
    }
  }

  Future<void> commit(Ledger next, String? expected) async {
    if (saving) return;
    setState(() => saving = true);
    readGeneration++;
    final postingDay = today;
    try {
      final updated = next.applyScheduled(postingDay);
      final data = updated.encode();
      final write = accountLedger?.write ?? widget.write;
      if (!await write(expected, data)) {
        await load();
        notice(
          'Your entries changed in another window. Review the latest totals and try again.',
        );
        return;
      }
      queueSync();
      if (mounted) {
        setState(() {
          ledger = updated;
          raw = data;
          loadError = false;
        });
      }
    } on AccountException catch (error) {
      notice(error.message);
    } catch (_) {
      notice(
        accountLedger == null
            ? 'Could not save on this device. Please try again.'
            : 'Could not save this change. Check device storage and try again.',
      );
    } finally {
      if (mounted) {
        setState(() => saving = false);
        if (today != postingDay) unawaited(load());
      }
    }
  }

  Future<T?> showWindow<T>(Widget body) => showDialog<T>(
    context: context,
    builder: (_) => Dialog(
      constraints: const BoxConstraints(maxWidth: 520),
      child: SizedBox(width: 520, child: body),
    ),
  );

  Future<void> expense({
    Expense? existing,
    Category? category,
    bool quick = false,
    TransactionType type = TransactionType.cashOut,
  }) async {
    final isReceivable =
        (existing?.category ?? category) == Category.receivables;
    if (isReceivable && existing == null && ledger!.availablePeople().isEmpty) {
      if (type == TransactionType.cashIn) {
        notice(
          'Add an account and record a loan before recording a repayment.',
        );
        return;
      }
      await addReceivablePerson();
      if (!mounted || ledger!.availablePeople().isEmpty) return;
    }
    final before = ledger!, expected = raw;
    final result = await showWindow<Object>(
      EntryForm(
        currency: before.currency,
        expense: existing,
        initialCategory: category,
        quick: quick,
        type: type,
        lockCategory: category != null || isReceivable,
        categories: before.categories,
        chooseCustomCategory: chooseCustomCategory,
        moneyTypes: before.moneyTypes,
        receivablePeople: before.availablePeople(editing: existing?.personId),
        receivableLoans: isReceivable && type == TransactionType.cashIn
            ? before.loansFor
            : null,
        validateTransaction: isReceivable
            ? (transaction) => withTransaction(before, transaction)
            : null,
        counted: before.funds != null,
      ),
    );
    if (!mounted) return;
    try {
      if (result is Expense || result is IncomeCredit) {
        await commit(withTransaction(before, result!), expected);
      }
      if (result == 'delete' && existing != null) {
        await commit(before.without(existing.id), expected);
      }
    } on FormatException catch (error) {
      notice(error.message);
    }
  }

  Ledger withTransaction(Ledger before, Object transaction) =>
      switch (transaction) {
        Expense() => withNewCategory(
          before,
          transaction.category,
        ).withExpense(transaction),
        IncomeCredit() => withNewCategory(
          before,
          transaction.category,
        ).addCredit(transaction),
        _ => throw const FormatException('Invalid transaction.'),
      };

  Ledger withNewCategory(Ledger before, Category? category) =>
      category == null ||
          category == Category.receivables ||
          before.categories.contains(category)
      ? before
      : before.withCustomCategory(category);

  Future<void> funds() async {
    final before = ledger!, expected = raw, opening = before.funds == null;
    final addition = await showWindow<MoneyAddition>(
      EntryForm(
        currency: before.currency,
        counted: false,
        fundsTitle: opening ? 'Set starting balance' : 'Add money',
        moneyTypes: before.moneyTypes,
        allowZero: opening,
      ),
    );
    if (addition != null && mounted) {
      try {
        await commit(
          before.addFunds(addition.amount, moneyType: addition.moneyType),
          expected,
        );
      } on FormatException {
        notice('This amount would exceed the balance limit.');
      }
    }
  }

  Future<void> editCredit(IncomeCredit credit, Category? filter) async {
    final before = ledger!, expected = raw;
    final result = await showWindow<Object>(
      EntryForm(
        currency: before.currency,
        counted: false,
        credit: credit,
        categories: before.categories,
        chooseCustomCategory: chooseCustomCategory,
        lockCategory: filter != null || credit.personId != null,
        receivablePeople: before.availablePeople(editing: credit.personId),
        receivableLoans: credit.personId == null
            ? null
            : (person) => before.loansFor(person, excludingPayment: credit),
        validateTransaction: credit.personId == null
            ? null
            : (transaction) =>
                  before.changeCredit(credit, transaction as IncomeCredit),
        moneyTypes: before.additions.contains(credit)
            ? before.moneyTypes
            : null,
        allowZero: before.additions.contains(credit) && credit.personId == null,
      ),
    );
    if (!mounted || result == null) return;
    try {
      final replacement = result is IncomeCredit ? result : null;
      await commit(
        withNewCategory(
          before,
          replacement?.category,
        ).changeCredit(credit, replacement),
        expected,
      );
    } on FormatException catch (error) {
      notice(error.message);
    }
  }

  Future<void> addReceivablePerson() async {
    final appearance = await showDialog<Category>(
      context: context,
      builder: (_) => CategoryForm(
        forPerson: true,
        validate: (name) {
          try {
            Category.custom(name);
            return null;
          } on FormatException catch (error) {
            return error.message;
          }
        },
      ),
    );
    if (appearance == null || !mounted) return;
    final before = ledger!;
    await commit(
      before.withReceivablePerson(ReceivablePerson(newId(), appearance)),
      raw,
    );
  }

  Future<void> quickReceivable() async {
    final before = ledger!, expected = raw;
    final result = await showWindow<Object>(
      EntryForm(
        currency: before.currency,
        initialCategory: Category.receivables,
        quick: true,
        moneyTypes: before.moneyTypes,
        lockCategory: true,
        counted: true,
        receivablePeople: before.availablePeople(),
        receivableLoans: before.loansFor,
        validateTransaction: (transaction) =>
            withTransaction(before, transaction),
      ),
    );
    if (result == null || !mounted) return;
    if (result is QuickReceivable) {
      final updated = before.withReceivablePerson(result.newPerson);
      await commit(updated.withExpense(result.loan), expected);
    } else {
      await commit(withTransaction(before, result), expected);
    }
  }

  Future<void> openReceivablePerson(
    ReceivablePerson person, {
    bool editable = false,
  }) async {
    final before = ledger!, expected = raw;
    final confirmed = await showWindow<bool>(
      ReceivableDetails(ledger: before, person: person, editable: editable),
    );
    if (!mounted || !editable || confirmed != true) return;
    await commit(
      before.setPersonRemoved(person.id, removed: !person.removed),
      expected,
    );
  }

  Future<Category?> chooseCustomCategory() => showDialog<Category>(
    context: context,
    builder: (_) => CategoryForm(
      validate: (name) {
        try {
          ledger!.withCustomCategory(Category.custom(name));
          return null;
        } on FormatException catch (error) {
          return error.message;
        }
      },
    ),
  );

  Future<void> customCategory({bool quick = false}) async {
    final selected = await chooseCustomCategory();
    if (selected == null || !mounted) return;
    final before = ledger!, expected = raw;
    try {
      await commit(before.withCustomCategory(selected), expected);
      if (quick && mounted && ledger!.categories.contains(selected)) {
        await expense(category: selected, quick: true);
      }
    } on FormatException catch (error) {
      notice(error.message);
    }
  }

  Future<void> moneyBreakdown() async {
    final current = ledger!;
    final totals = current.balanceByType;
    final additions = [...current.additions]
      ..sort((a, b) {
        final day = b.day.compareTo(a.day);
        return day != 0 ? day : (b.time ?? '').compareTo(a.time ?? '');
      });
    final olderFunds = current.earlierFunds;
    await showWindow<void>(
      DialogContent(
        title: 'Money breakdown',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text(
                  'Total available',
                  style: lettering(18, weight: FontWeight.bold),
                ),
                Text(
                  current.currency.format(current.balance ?? 0),
                  style: lettering(18, weight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(),
            Text('Balance by money type', style: lettering(16)),
            if (totals.isEmpty) const Text('No transactions yet.'),
            for (final total in totals.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(
                  spacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text(total.key),
                    Text(current.currency.format(total.value)),
                  ],
                ),
              ),
            if (additions.isNotEmpty || olderFunds > 0) ...[
              const Divider(),
              const SizedBox(height: 8),
              Text('Deposit history', style: lettering(16)),
              for (final credit in additions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(credit.title),
                  subtitle: Text(
                    [
                      DateFormat.yMMMd().format(DateTime.parse(credit.day)),
                      ?credit.time,
                      credit.moneyType ?? defaultMoneyType,
                    ].join(' · '),
                  ),
                  trailing: Text(current.currency.format(credit.amount)),
                ),
              if (olderFunds > 0)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Earlier balance'),
                  subtitle: const Text('Date not recorded · Cash'),
                  trailing: Text(current.currency.format(olderFunds)),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> readOnlyHistory() {
    final app = context.findAncestorStateOfType<_MoneyAppState>();
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          body: SafeArea(
            child: _TrackerPageLayout(
              title: 'History',
              leading: const BackButton(),
              onAppearanceChanged: app?.changeAppearance,
              child: LedgerPage(
                ledger: ledger!,
                openPerson: openReceivablePerson,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void switchLedger(AccountLedger? selected) {
    stopSync();
    readGeneration++;
    setState(() {
      accountLedger = selected;
      ledger = null;
      raw = null;
      loadError = false;
      ledgerCategory = null;
    });
  }

  Future<void> signIn() async {
    final api = widget.accounts!;
    final app = context.findAncestorStateOfType<_MoneyAppState>();
    final user = await Navigator.of(context).push<AccountUser>(
      MaterialPageRoute(
        builder: (_) =>
            AccountPage(api: api, onAppearanceChanged: app?.changeAppearance),
      ),
    );
    if (user == null || !mounted) return;
    await openAccount(user);
  }

  Future<void> openAccount(AccountUser user) async {
    late AccountLedger cloud;
    try {
      cloud = await createAccount(user);
    } catch (_) {
      notice(
        'Could not open encrypted storage. Check device storage and try again.',
      );
      return;
    }
    if (!mounted) return;
    if (opening) {
      await enterTracker(cloud);
    } else {
      switchLedger(cloud);
      await load();
      if (mounted && cloud == accountLedger) startSync();
    }
    if (mounted && identical(accountLedger, cloud) && cloud.isEmpty) {
      await importDeviceLedger(automatic: true);
    }
  }

  Future<void> signOut() async {
    final user = accountLedger?.user;
    if (user == null || accountBusy || saving) return;
    final confirmed = await confirm(
      context,
      'Sign out?',
      offline?.pending == true
          ? 'Pending changes will stay encrypted on this device and sync when you sign back in to ${user.email}.'
          : 'Sign out of ${user.email}? Your cloud ledger will stay in your account.',
      'Sign out',
    );
    if (!mounted ||
        !confirmed ||
        accountBusy ||
        saving ||
        accountLedger?.user.id != user.id) {
      return;
    }
    setState(() => accountBusy = true);
    try {
      final current = offline;
      if (current != null) {
        await current.vault.forget(user.id);
        stopSync();
        widget.accounts!.setCookies([]);
        unawaited(
          current.api
              .auth('sign-out', {})
              .catchError((_) {})
              .whenComplete(current.api.close),
        );
      } else {
        await widget.accounts!.auth('sign-out', {});
      }
      await leaveAccount();
    } catch (_) {
      notice('Could not sign out. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => accountBusy = false);
    }
  }

  Future<void> leaveAccount() async {
    if (!mounted) return;
    switchLedger(null);
    if (widget.requireAccessChoice) {
      setState(() {
        opening = true;
        tab = TrackerTab.today;
      });
    } else {
      await load();
    }
  }

  Future<void> deleteAccount(AccountUser user) async {
    if (accountBusy || saving) return;
    var enteredPassword = '';
    var confirmation = '';
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: const Text('Delete account?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Permanently delete ${user.email} and its cloud ledger. '
                'Export a backup first if you want a copy.',
              ),
              const SizedBox(height: 16),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Current password',
                ),
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (value) => update(() => enteredPassword = value),
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Type DELETE to confirm',
                ),
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                onChanged: (value) => update(() => confirmation = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: enteredPassword.isEmpty || confirmation != 'DELETE'
                  ? null
                  : () => Navigator.pop(dialogContext, enteredPassword),
              child: const Text('Delete account'),
            ),
          ],
        ),
      ),
    );
    if (!mounted ||
        password == null ||
        accountBusy ||
        saving ||
        accountLedger?.user.id != user.id) {
      return;
    }
    setState(() => accountBusy = true);
    try {
      await accountLedger!.api.deleteAccount(user, password);
      await vault?.forget(user.id, delete: true);
      widget.accounts!.setCookies([]);
      await leaveAccount();
      notice('Your account and cloud ledger were deleted.');
    } on AccountException catch (error) {
      notice(error.message);
    } catch (_) {
      notice(
        'Could not confirm account deletion. Check your connection and sign in again.',
      );
    } finally {
      if (mounted) setState(() => accountBusy = false);
    }
  }

  Future<void> importDeviceLedger({bool automatic = false}) async {
    try {
      final device = await widget.read();
      if (!mounted) return;
      if (device == null) {
        if (!automatic) {
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('No guest records to copy'),
              content: const Text(
                'This option copies a guest ledger from this device into your account. There are no saved guest records on this device.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        return;
      }
      await importAccountLedger(Ledger.decode(device), fromDevice: true);
    } catch (_) {
      if (!automatic) notice('Could not open the guest ledger on this device.');
    }
  }

  Future<void> importAccountLedger(
    Ledger imported, {
    bool fromDevice = false,
  }) async {
    final cloud = accountLedger;
    if (cloud == null || saving || accountBusy) return;
    if (!cloud.isEmpty) {
      notice(
        'This account already has a ledger. The source records are still available.',
      );
      return;
    }
    final accepted = await confirm(
      context,
      fromDevice
          ? 'Copy guest records to your account?'
          : 'Import this backup?',
      fromDevice
          ? 'Copy your balance, transactions, loans, and plans from this device to ${cloud.user.email}. You can access the copy when you sign in on another device. Your original guest records stay on this device.'
          : 'Copy the balance, transactions, loans, and plans from this backup to ${cloud.user.email}. You can access the copy when you sign in on another device.',
      fromDevice ? 'Copy to account' : 'Import backup',
    );
    if (!accepted || !mounted || !identical(cloud, accountLedger)) return;
    setState(() => accountBusy = true);
    try {
      final saved = await cloud.import(imported.encode());
      if (!mounted) return;
      await load();
      notice(
        saved ? 'Records saved to your account.' : 'This account already has a ledger. The source records are still available.',
      );
    } on AccountException catch (error) {
      notice(error.message);
    } catch (_) {
      notice(
        'Could not confirm the import. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => accountBusy = false);
    }
  }

  Widget mePage(bool available) => Panel(
    padding: 8,
    child: Column(
      children: [
        if (widget.accounts != null) ...[
          if (accountLedger case final cloud?) ...[
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(cloud.user.email, overflow: TextOverflow.ellipsis),
              subtitle: const Text('Account'),
            ),
            if (offline case final current?) ...[
              syncTile(current),
              ListTile(
                leading: const Icon(Icons.switch_account_outlined),
                title: const Text('Switch account'),
                onTap: accountBusy || saving ? null : chooseAccount,
              ),
            ],
            if (cloud.isEmpty)
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: const Text('Copy guest records to account'),
                onTap: available ? importDeviceLedger : null,
              ),
          ] else ...[
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Sign in or create an account'),
              trailing: const Icon(Icons.chevron_right),
              onTap: opening ? null : signIn,
            ),
            if (vault != null)
              ListTile(
                leading: const Icon(Icons.switch_account_outlined),
                title: const Text('Switch account'),
                onTap: chooseAccount,
              ),
          ],
          const Divider(height: 1),
        ],
        ListTile(
          leading: const Icon(Icons.tune_rounded),
          title: const Text('Settings'),
          trailing: const Icon(Icons.chevron_right),
          onTap: available ? settings : null,
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.history_rounded),
          title: const Text('History'),
          subtitle: const Text('View past transactions'),
          trailing: const Icon(Icons.chevron_right),
          onTap: available ? readOnlyHistory : null,
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Privacy policy'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openPrivacyPolicy(context),
        ),
        if (accountLedger != null) ...[
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Sign out'),
            textColor: Theme.of(context).colorScheme.error,
            onTap: accountBusy || saving ? null : signOut,
          ),
        ],
      ],
    ),
  );

  Future<void> chooseDeviceViewport(_MoneyAppState app) async {
    final selected = await showWindow<DeviceViewport>(
      SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Device preview',
                style: lettering(23, weight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text('Portrait layouts in logical pixels'),
              for (final viewport in DeviceViewport.values)
                ListTile(
                  title: Text(viewport.label),
                  subtitle: viewport.dimensions == null
                      ? null
                      : Text(viewport.dimensions!),
                  selected: viewport == app.viewport,
                  trailing: viewport == app.viewport
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, viewport),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && app.mounted) app.selectViewport(selected);
  }

  Future<void> plan({required bool isIncome, PaymentSchedule? existing}) async {
    final before = ledger!, expected = raw;
    final result = await showWindow<PlanEdit>(
      PlanForm(
        currency: before.currency,
        isIncome: isIncome,
        categories: before.categories,
        existing: existing,
      ),
    );
    if (!mounted || result == null) return;
    final schedule = result.schedule;
    await commit(
      schedule == null
          ? before.withoutSchedule(existing!.id)
          : before.withSchedule(schedule),
      expected,
    );
  }

  Future<void> borrowedLoan([BorrowedLoan? existing]) async {
    final before = ledger!, expected = raw;
    final result = await showWindow<BorrowedLoanEdit>(
      BorrowedLoanForm(
        currency: before.currency,
        today: today,
        existing: existing,
      ),
    );
    if (!mounted || result == null) return;
    final loan = result.loan;
    await commit(
      loan == null
          ? before.withoutBorrowedLoan(existing!.id)
          : before.withBorrowedLoan(loan),
      expected,
    );
  }

  Future<void> changeCurrency() async {
    final before = ledger!, expected = raw;
    final selected = await showWindow<LedgerCurrency>(
      CurrencyPicker(selected: before.currency),
    );
    if (!mounted || selected == null || selected == before.currency) return;
    if (before.funds != null ||
        before.entries.isNotEmpty ||
        before.schedules.isNotEmpty ||
        before.borrowedLoans.isNotEmpty) {
      final confirmed = await confirm(
        context,
        'Change currency to ${selected.code}?',
        'Your existing amounts will keep the same numbers and will be shown in '
            '${selected.code}. For example, ${before.currency.format(10000)} '
            'will become ${selected.format(10000)}.',
        'Change currency',
      );
      if (!mounted || !confirmed) return;
    }
    await commit(before.withCurrency(selected), expected);
  }

  Future<void> settings() async {
    final app = context.findAncestorStateOfType<_MoneyAppState>();
    final user = accountLedger?.user;
    final action = await showWindow<String>(
      DialogContent(
        title: 'Settings',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('Export backup'),
              subtitle: const Text(
                'Save a readable JSON file. Keep it private.',
              ),
              onTap: () => Navigator.pop(context, 'export'),
            ),
            ListTile(
              leading: const Icon(Icons.restore_page_outlined),
              title: Text(
                accountLedger == null
                    ? 'Restore backup'
                    : 'Import backup to account',
              ),
              subtitle: Text(
                accountLedger == null
                    ? 'Load a saved ledger from a file'
                    : 'Copy a saved ledger into an empty account',
              ),
              onTap: () => Navigator.pop(context, 'restore'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: const Text('Currency'),
              subtitle: Text(ledger!.currency.label),
              trailing: Text(ledger!.currency.code),
              onTap: () => Navigator.pop(context, 'currency'),
            ),
            if (devicePreviewEnabled && app != null)
              ListTile(
                leading: const Icon(Icons.aspect_ratio),
                title: const Text('Device preview'),
                subtitle: Text('Developer · ${app.viewport.label}'),
                onTap: () => Navigator.pop(context, 'preview'),
              ),
            if (user != null) ...[
              const Divider(),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                textColor: Theme.of(context).colorScheme.error,
                iconColor: Theme.of(context).colorScheme.error,
                title: const Text('Delete account'),
                subtitle: Text(
                  user.canDeleteAccount
                      ? 'Remove your account and cloud ledger'
                      : 'Account deletion is currently unavailable',
                ),
                onTap: user.canDeleteAccount
                    ? () => Navigator.pop(context, 'delete-account')
                    : null,
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'preview' && devicePreviewEnabled && app != null) {
      await chooseDeviceViewport(app);
      return;
    }
    if (action == 'delete-account') {
      if (user != null && accountLedger?.user.id == user.id) {
        await deleteAccount(user);
      }
      return;
    }
    if (action == 'currency') {
      await changeCurrency();
      return;
    }
    try {
      if (action == 'export') {
        await FilePicker.platform.saveFile(
          fileName: 'wheres-my-money-${dayKey(today)}.json',
          bytes: Uint8List.fromList(utf8.encode(ledger!.encode())),
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
        return;
      }
      final expected = raw;
      final file = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (file == null || !mounted) return;
      final bytes = file.files.single.bytes;
      if (bytes == null) throw const FormatException();
      final restored = Ledger.decode(utf8.decode(bytes));
      if (accountLedger != null) {
        await importAccountLedger(restored);
        return;
      }
      if (await confirm(
            context,
            'Restore this backup?',
            'Replace your ledger with the ${restored.entries.length} expenses, '
                '${restored.schedules.length} plans, balance, and '
                '${restored.currency.code} currency in this file?',
            'Restore',
          ) &&
          mounted) {
        await commit(restored, expected);
      }
    } catch (_) {
      notice(
        action == 'export'
            ? 'Could not export the backup.'
            : 'Could not restore this file. Choose a valid tracker backup.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.findAncestorStateOfType<_MoneyAppState>();
    if (validating) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (opening) {
      return AccountPage(
        api: widget.accounts,
        onSignedIn: openAccount,
        onGuest: () => enterTracker(),
        onAppearanceChanged: app?.changeAppearance,
      );
    }
    final data = ledger;
    final available = data != null && !loadError && !saving && !accountBusy;
    Widget page;
    if (tab == TrackerTab.me) {
      page = mePage(available);
    } else if (loadError) {
      page = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              accountLedger == null ? 'Your saved ledger could not be opened.' : 'Could not open your account ledger. Check your connection or sign in again from Me.',
            ),
            TextButton(onPressed: load, child: const Text('Try again')),
          ],
        ),
      );
    } else if (data == null) {
      page = const SizedBox.shrink();
    } else {
      final current = data;
      page = switch (tab) {
        TrackerTab.today => TodayPage(
          ledger: current,
          day: today,
          funds: funds,
          moneyBreakdown: moneyBreakdown,
          add: (c) => expense(category: c, quick: true),
          custom: () => customCategory(quick: true),
          receivable: quickReceivable,
          edit: (e) => expense(existing: e),
          history: () => selectTab(TrackerTab.ledger),
        ),
        TrackerTab.ledger => LedgerPage(
          ledger: current,
          onFilterChanged: (category) => ledgerCategory = category,
          edit: (e, category) => expense(existing: e, category: category),
          editCredit: editCredit,
          addPerson: available ? addReceivablePerson : null,
          addCustomCategory: available ? customCategory : null,
          openPerson: (person) =>
              openReceivablePerson(person, editable: available),
        ),
        TrackerTab.insights => InsightsPage(ledger: current, day: today),
        TrackerTab.plans => PlansPage(
          ledger: current,
          setBalance: funds,
          today: today,
          addLoan: borrowedLoan,
          editLoan: borrowedLoan,
          addIncome: () => plan(isIncome: true),
          addExpense: () => plan(isIncome: false),
          edit: (schedule) =>
              plan(isIncome: schedule.isIncome, existing: schedule),
        ),
        TrackerTab.me => mePage(available),
      };
    }
    return TrackerShell(
      sync: offline == null ? null : syncButton(offline!),
      tab: tab,
      title: tab == TrackerTab.today && data != null
          ? data.currency.greeting(now)
          : tab.label,
      day: today,
      select: selectTab,
      onAppearanceChanged: app?.changeAppearance,
      onTransaction: tab == TrackerTab.ledger && data != null && !loadError
          ? (type) {
              if (available) expense(type: type, category: ledgerCategory);
            }
          : null,
      child: AbsorbPointer(absorbing: saving || accountBusy, child: page),
    );
  }
}
