import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import 'currency.dart';
import 'category_form.dart';
import 'design.dart';
import 'device_preview.dart';
import 'forms.dart';
import 'ledger.dart';
import 'pages.dart';
import 'planner.dart';
import 'receivables_page.dart';
import 'storage.dart';
import 'web_startup.dart'
    if (dart.library.js_interop) 'web_startup_browser.dart';
part 'shell.dart';

void main() => runApp(const MoneyApp());

class MoneyApp extends StatefulWidget {
  const MoneyApp({super.key});
  @override
  State<MoneyApp> createState() => _MoneyAppState();
}

class _MoneyAppState extends State<MoneyApp> with WidgetsBindingObserver {
  final tracker = GlobalKey<_TrackerHomeState>();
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
      if (darkMode == null) return const ColoredBox(color: Colors.white);
      if (devicePreviewEnabled) {
        return DevicePreviewFrame(viewport: viewport, child: child!);
      }
      return child!;
    },
    routes: {'/': (_) => TrackerHome(key: tracker)},
    onGenerateInitialRoutes: (_) => [
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/'),
        builder: (_) => TrackerHome(key: tracker),
      ),
    ],
  );
}

class TrackerHome extends StatefulWidget {
  const TrackerHome({
    super.key,
    this.read = readLedger,
    this.write = writeLedger,
  });
  final Future<String?> Function() read;
  final Future<bool> Function(String?, String) write;
  @override
  State<TrackerHome> createState() => _TrackerHomeState();
}

class _TrackerHomeState extends State<TrackerHome> with WidgetsBindingObserver {
  Ledger? ledger;
  String? raw;
  bool loadError = false, saving = false;
  bool startupFinished = kIsWeb;
  bool webStartupReleased = false;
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
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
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
      if (today != previousDay && !saving) unawaited(load());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(scheduleClock);
      if (!saving) load();
    }
  }

  void openToday() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    selectTab(TrackerTab.today);
    setState(() {
      scheduleClock();
    });
    load();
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
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        var data = await widget.read();
        if (!mounted || generation != readGeneration) return;
        final saved = data == null ? const Ledger() : Ledger.decode(data);
        final result = saved.applyScheduled(today);
        if (!identical(result, saved)) {
          final updated = result.encode();
          if (!await widget.write(data, updated)) continue;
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
      if (!await widget.write(expected, data)) {
        await load();
        notice(
          'Your entries changed in another window. Review the latest totals and try again.',
        );
        return;
      }
      if (mounted) {
        setState(() {
          ledger = updated;
          raw = data;
          loadError = false;
        });
      }
    } catch (_) {
      notice('Could not save on this device. Please try again.');
    } finally {
      if (mounted) {
        setState(() => saving = false);
        if (today != postingDay) unawaited(load());
      }
    }
  }

  Future<T?> sheet<T>(Widget body) => showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => body,
  );

  Future<T?> entry<T>(EntryForm form, {bool centered = false}) {
    if (!useFullScreenEntry) {
      if (!centered) return sheet<T>(form);
      return showDialog<T>(
        context: context,
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          constraints: const BoxConstraints(maxWidth: 520),
          child: form,
        ),
      );
    }
    return Navigator.of(context).push<T>(
      MaterialPageRoute<T>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          body: SafeArea(
            child: Align(
              alignment: centered ? Alignment.center : Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: form,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> expense({
    Expense? existing,
    Category? category,
    bool quick = false,
    TransactionType type = TransactionType.cashOut,
  }) async {
    final isReceivable =
        (existing?.category ?? category) == Category.receivables;
    if (isReceivable && ledger!.receivablePeople.isEmpty) {
      if (type == TransactionType.cashIn) {
        notice(
          'Add an account and record a loan before recording a repayment.',
        );
        return;
      }
      await addReceivablePerson();
      if (!mounted || ledger!.receivablePeople.isEmpty) return;
    }
    final before = ledger!, expected = raw;
    final result = await entry<Object>(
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
        receivablePeople: before.receivablePeople,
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
    final addition = await entry<MoneyAddition>(
      EntryForm(
        currency: before.currency,
        counted: false,
        fundsTitle: opening ? 'Set starting balance' : 'Add money',
        moneyTypes: before.moneyTypes,
        allowZero: opening,
      ),
      centered: true,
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
    final result = await entry<Object>(
      EntryForm(
        currency: before.currency,
        counted: false,
        credit: credit,
        categories: before.categories,
        chooseCustomCategory: chooseCustomCategory,
        lockCategory: filter != null || credit.personId != null,
        receivablePeople: before.receivablePeople,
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

  void openReceivablePerson(ReceivablePerson person) {
    unawaited(sheet<void>(ReceivableDetails(ledger: ledger!, person: person)));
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

  Future<void> customCategory() async {
    final selected = await chooseCustomCategory();
    if (selected == null || !mounted) return;
    final before = ledger!, expected = raw;
    try {
      await commit(before.withCustomCategory(selected), expected);
      if (mounted && ledger!.categories.contains(selected)) {
        await expense(category: selected, quick: true);
      }
    } on FormatException catch (error) {
      notice(error.message);
    }
  }

  Future<void> moneyBreakdown() async {
    final current = ledger!;
    final totals = current.addedMoneyByType;
    await sheet<void>(
      SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Money breakdown',
                      style: lettering(23, weight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const Text('Total money added by type'),
              const SizedBox(height: 8),
              if (totals.isEmpty) const Text('No money added yet.'),
              for (final total in totals.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(total.key),
                  trailing: Text(current.currency.format(total.value)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> readOnlyHistory() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('History')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(17),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 984),
                child: LedgerPage(
                  ledger: ledger!,
                  openPerson: openReceivablePerson,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> chooseDeviceViewport(_MoneyAppState app) async {
    final selected = await sheet<DeviceViewport>(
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
    final result = await Navigator.of(context).push<PlanEdit>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PlanForm(
          currency: before.currency,
          isIncome: isIncome,
          categories: before.categories,
          existing: existing,
        ),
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

  Future<void> changeCurrency() async {
    final before = ledger!, expected = raw;
    final selected = await sheet<LedgerCurrency>(
      CurrencyPicker(selected: before.currency),
    );
    if (!mounted || selected == null || selected == before.currency) return;
    if (before.funds != null ||
        before.entries.isNotEmpty ||
        before.schedules.isNotEmpty) {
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
    final action = await sheet<String>(
      SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Settings', style: lettering(23, weight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (app != null)
                Builder(
                  builder: (context) => SwitchListTile(
                    secondary: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Dark mode'),
                    value: Theme.of(context).brightness == Brightness.dark,
                    onChanged: app.changeAppearance,
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(
                  ledger!.funds == null ? 'Set starting balance' : 'Add money',
                ),
                onTap: () => Navigator.pop(context, 'funds'),
              ),
              ListTile(
                leading: const Icon(Icons.file_download_outlined),
                title: const Text('Export backup'),
                subtitle: const Text('Save your ledger and plans to a file'),
                onTap: () => Navigator.pop(context, 'export'),
              ),
              ListTile(
                leading: const Icon(Icons.restore_page_outlined),
                title: const Text('Restore backup'),
                subtitle: const Text('Load a saved ledger from a file'),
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
                  subtitle: Text(app.viewport.label),
                  onTap: () => Navigator.pop(context, 'preview'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'preview' && devicePreviewEnabled && app != null) {
      await chooseDeviceViewport(app);
      return;
    }
    if (action == 'funds') {
      await funds();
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

  Widget withStartupTransition(Widget screen) {
    if (kIsWeb) return screen;
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => child is StartupScreen
          ? FadeTransition(opacity: animation, child: child)
          : child,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [
          ?current,
          for (final outgoing in previous)
            AbsorbPointer(child: ExcludeSemantics(child: outgoing)),
        ],
      ),
      child: screen,
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = ledger;
    if (!startupFinished || (data == null && !loadError)) {
      if (kIsWeb) return const Scaffold(backgroundColor: Colors.white);
      return withStartupTransition(
        StartupScreen(onFinished: () => setState(() => startupFinished = true)),
      );
    }
    if (kIsWeb && !webStartupReleased) {
      webStartupReleased = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) finishWebStartup();
      });
    }
    final available = data != null && !loadError && !saving;
    Widget page;
    if (loadError) {
      page = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Your saved ledger could not be opened.'),
            TextButton(onPressed: load, child: const Text('Try again')),
          ],
        ),
      );
    } else {
      final current = data!;
      page = switch (tab) {
        TrackerTab.today => TodayPage(
          ledger: current,
          day: today,
          funds: funds,
          moneyBreakdown: moneyBreakdown,
          add: (c) => expense(category: c, quick: true),
          custom: customCategory,
          edit: (e) => expense(existing: e),
          history: () => selectTab(TrackerTab.ledger),
        ),
        TrackerTab.ledger => LedgerPage(
          ledger: current,
          onFilterChanged: (category) => ledgerCategory = category,
          edit: (e, category) => expense(existing: e, category: category),
          editCredit: editCredit,
          addPerson: available ? addReceivablePerson : null,
          openPerson: openReceivablePerson,
        ),
        TrackerTab.insights => InsightsPage(ledger: current, day: today),
        TrackerTab.plans => PlansPage(
          ledger: current,
          setBalance: funds,
          addIncome: () => plan(isIncome: true),
          addExpense: () => plan(isIncome: false),
          edit: (schedule) =>
              plan(isIncome: schedule.isIncome, existing: schedule),
        ),
        TrackerTab.me => Panel(
          child: Column(
            children: [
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
            ],
          ),
        ),
      };
    }
    return withStartupTransition(
      TrackerShell(
        tab: tab,
        title: tab == TrackerTab.today && data != null
            ? data.currency.greeting(now)
            : tab.label,
        day: today,
        select: selectTab,
        onTransaction: tab == TrackerTab.ledger && data != null && !loadError
            ? (type) {
                if (available) expense(type: type, category: ledgerCategory);
              }
            : null,
        child: AbsorbPointer(absorbing: saving, child: page),
      ),
    );
  }
}
