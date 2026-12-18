# Where’s My Money? — From UI to storage

This guide explains how the personal expense tracker works and how to apply the same design to another app. Start with the feature map, then trace one expense from the form to the database or file.

## 1. What the app does

| Feature | What you can do | Where to read the code |
| --- | --- | --- |
| Today | See today’s purchases, the seven-day trend, and your available money if you’ve set a starting balance. | [pages.dart](lib/pages.dart), [design.dart](lib/design.dart) |
| Add and edit | Enter an amount, choose Food, Transport, Shopping, or Other, change the date, and add an optional note. Open a saved purchase to edit or delete it. | [forms.dart](lib/forms.dart), [main.dart](lib/main.dart) |
| History | Browse expenses grouped by date, newest days first, and filter by category. | [pages.dart](lib/pages.dart) |
| Insights | View week-to-date or month-to-date spending and a ranked breakdown by category. | [pages.dart](lib/pages.dart) |
| Settings | Set a starting balance, top it up, change currency, and export or restore a JSON backup. | [main.dart](lib/main.dart), [currency.dart](lib/currency.dart) |
| iPhone widget | See available money and today’s spending. The medium widget also lists up to three purchases from today. Tapping the widget opens Today. | [MoneyWidget.swift](ios/MoneyWidget/MoneyWidget.swift) |

## 2. Architecture at a glance

    Flutter screens and forms
                |
                v
    TrackerHome owns the loaded ledger and coordinates saves
                |
                v
    Ledger applies business rules and encodes a JSON snapshot
                |
                v
    The storage adapter selects the platform implementation
        iPhone                          Web                          Android / Windows
        Dart MethodChannel               Dart JavaScript interop
              |                                   |
        Swift AppDelegate                web/storage.js
              |                                   |
        App Group JSON file              IndexedDB                    App support JSON file
              |
        SwiftUI and WidgetKit read the same file

Flutter and Dart implement the screens, navigation, forms, and business rules. The app’s backend responsibilities are local persistence, validation, and the bridge to iOS. A backend server, account system, and automatic cloud sync are outside the current architecture. The web server delivers the app’s static files. Expense data stays in the browser or the native app’s storage. Export and restore move a copy between them.

## 3. Frontend and UI

**App shell.** [main.dart](lib/main.dart) starts Flutter and configures the theme. [shell.dart](lib/shell.dart) lays out the brand header, date, Add expense action, and navigation. Phone widths use bottom navigation. Wider layouts put navigation in the header and let Today display cards in two columns.

**Visual language.** [design.dart](lib/design.dart) defines the colors, type styles, white panels, and circular category icons. DM Sans is bundled locally. The wallet illustration and seven-day trend are drawn with Flutter’s `CustomPainter`. The trend also exposes each day’s amount to assistive technology through a semantic label. The skeleton to reuse is a common theme, a handful of meaningful components, and page layouts built from them.

**Screen state.** `TrackerHome` keeps the active tab, selected day, loaded `Ledger`, the last raw snapshot, and loading or saving status. Pages receive the ledger through their constructors. History keeps its category filter locally, and Insights keeps its period selection locally. These are view preferences. Expense data and currency are durable ledger data. On local midnight and on app resume, Today recalculates which date to show.

**Form state.** `EntryForm` owns the input controllers, selected category and date, and validation message. The same form serves add, edit, starting balance, and top-up flows. On iPhone web, it uses a full-screen layout and an [in-app keypad](lib/amount_keypad.dart) for amounts so Safari’s keyboard cannot push the amount off-screen. Notes still use the system keyboard. The form returns an expense, an amount, or a delete result to `TrackerHome`. Returning a result keeps data writes out of the form and gives every operation the same save behavior.

## 4. Data model and business rules

| Data | Meaning |
| --- | --- |
| `version` | The JSON schema version. The current encoder and decoder use version 1. |
| `currency` | The three-letter code for the entire ledger. TWD is the default. |
| `funds` | Starting balance plus top-ups. `null` means balance tracking has yet to be set up. Zero is a valid opening balance. |
| `expenses` | Records with `id`, `amount`, `category`, `note`, `day`, and `counted`. The ID stays stable when editing. `day` is a local calendar date such as `2026-12-03`. |
| `counted` | Whether this expense affects the available balance. Expenses saved before the opening balance stay excluded from the balance calculation. |

Here is a complete example of a ledger with an opening balance of NT$1,000 and a counted NT$60 expense. The displayed balance is NT$940.

    {
      "version": 1,
      "currency": "TWD",
      "funds": 100000,
      "expenses": [
        {
          "id": "f7eda3819db04125a128a9e19b089321",
          "amount": 6000,
          "category": "food",
          "note": "Coffee",
          "day": "2026-12-03",
          "counted": true
        }
      ]
    }

The ledger stores money in integer hundredths. For example, 21.50 is stored as 2150. The form parses the whole and fractional parts from the input, and totals add integers. Keep formatting at the UI boundary so arithmetic and backup data use the same representation.

The available balance is `funds − sum(counted expenses)`. Daily and category totals include all matching expenses. For example, if lunch was already entered when you set your balance to 1,000, lunch still appears in History and spending totals. A new coffee purchase for 60 brings the balance to 940. Editing the coffee to 50 brings it to 950. Deleting it brings the balance back to 1,000. A newly logged expense dated earlier still affects the balance once balance tracking is enabled. Editing an existing entry preserves its original `counted` flag.

**Currency.** [currency.dart](lib/currency.dart) defines 16 supported currencies and their display prefixes. `Ledger.withCurrency` produces a snapshot with the selected currency and the same numeric amounts. A populated ledger prompts for confirmation and shows an example of the change. For example, NT$100 becomes US$100. Exchange rates and mixed-currency bookkeeping are outside the current model. The app keeps up to two decimal places across all enabled currencies so amounts survive switching without rounding. The Swift widget has a matching prefix table.

**Backups.** [ledger.dart](lib/ledger.dart) defines the JSON format used for storage and backup. The reader checks the version, currency, amount ranges, dates, and duplicate expense IDs before an imported ledger can replace current data. [main.dart](lib/main.dart) uses `file_picker` to export or read a JSON file. Restore previews the replacement and asks for confirmation before saving the imported ledger, including its currency.

## 5. Walk through a save

1. Tap **Add expense** or a category in **Quick add**. `TrackerHome.expense` captures the current snapshot and opens the bottom sheet.
2. Enter the amount, category, and optional note. The date starts at today. `EntryForm.save` validates and returns an `Expense`, keeping the existing ID when editing.
3. `Ledger.withExpense` adds the record or replaces the record with that ID. The UI can calculate the new balance and totals from the resulting snapshot.
4. `TrackerHome.commit` sends the encoded snapshot and the raw snapshot it started from to `writeLedger`. It updates displayed data after a successful write.
5. The storage adapter checks that its current snapshot still matches the expected one. If another browser tab saved first, this write is rejected. `TrackerHome` reloads the latest ledger and prompts you to retry. A storage error produces a save message without accepting the proposed change.

This is an example of separating business rules from I/O. Most tests can supply in-memory read and write functions. The same form works whether the real write goes to a browser or a native file.

## 6. How local storage and offline use work

### Signed-in accounts

Sign in online and let the ledger load once on each device. The app saves edits in encrypted storage on that device immediately. Tap the cloud icon or open **Me** to see pending changes, the last completed sync, and the offline access deadline. Use **Sync now** to retry. When two devices change the same record, use **Resolve conflicts** to choose which version to keep. Incompatible linked records can require choosing one complete ledger.

You can work offline for seven days after the last successful online verification. After that, reconnect to verify your session or sign in again. **Me → Switch account** opens eligible profiles without an extra PIN or biometric check. Anyone using your unlocked app can access those profiles. Signing out removes access and keeps unsynced edits encrypted until the same account signs in again.

Keep the app open or reopen it after reconnecting to finish syncing. Android also requests background uploads, which the system may delay. On the web, the browser has one active server session, so switching profiles may require signing in again to sync. Check for **All changes synced** before clearing site data, uninstalling, or changing devices. A change still waiting to upload exists only on this device.

### Guest storage by platform

#### Native iPhone

[storage.dart](lib/storage.dart) selects the platform adapter using a conditional export. On iPhone, [storage_native.dart](lib/storage_native.dart) calls the `read` and `write` methods on the `app.wheresmymoney/ledger` channel. [AppDelegate.swift](ios/Runner/AppDelegate.swift) handles those calls, checks the expected snapshot, and writes the new JSON file atomically. [SharedLedger.swift](ios/SharedLedger.swift) resolves the shared path for both the app and the extension. [Shared.entitlements](ios/Shared.entitlements) grants both the same App Group.

After a save, the app asks WidgetKit to reload. [MoneyWidget.swift](ios/MoneyWidget/MoneyWidget.swift) reads the shared file, calculates a summary for now and another for local midnight, and provides them to WidgetKit. iOS determines when a requested refresh appears. The widget uses SwiftUI views even though the main app uses Flutter. The tapped widget opens `wheresmymoney:///today`, which the app handles as the Today route.

#### Android and Windows

[storage_native.dart](lib/storage_native.dart) uses `path_provider` to locate each platform’s application support directory. [storage_file.dart](lib/storage_file.dart) locks a separate lock file, compares the stored ledger to the starting snapshot, then swaps in a flushed file from the same directory. The same Flutter screens and backup schema serve both platforms. [README.md](README.md#android-and-windows) gives the build commands and output locations.

#### Web and the Safari Home Screen app

[storage_browser.dart](lib/storage_browser.dart) calls the JavaScript adapter in [web/storage.js](web/storage.js). The adapter keeps one record in the IndexedDB database `wheres-my-money`, in the `ledger` store under the `current` key. The read, compare, and replace for a write occur inside a single read-write transaction.

[build_web.dart](tool/build_web.dart) builds Flutter with local renderer files and generates a service worker that caches the app shell, scripts, fonts, and assets. A new worker activates after it caches the whole release, and the cache keeps one previous build for tabs still using its hashed files. The next page load opens the cached update. IndexedDB holds the expense data separately. After the initial connected launch completes caching, the app can open offline. [index.html](web/index.html) loads Flutter and registers the worker on a secure origin. [manifest.json](web/manifest.json) supplies the Home Screen name, icon, and start address. The native WidgetKit extension ships with the signed iPhone app.

Web storage belongs to its browser origin. Keep the same deployment address and export a backup before clearing website data or moving between the web and native versions.

## 7. Run, build, and verify

The project was built with Flutter 3.50.1 and Dart 3.14. The pinned and resolved dependencies are in [pubspec.yaml](pubspec.yaml) and [pubspec.lock](pubspec.lock). `material_ui` supplies the Flutter Material components used by the project, `intl` handles dates and number formatting, and `file_picker` handles backups.

From the project directory on Windows:

    flutter pub get
    flutter analyze
    flutter test
    dart run tool/build_web.dart
    dart run tool/serve_web.dart

The last command serves the built release at `http://127.0.0.1:8771`. If Flutter’s test runner has trouble with the apostrophe in this checkout’s path, use the junction workaround in [README.md](README.md#local-checks). The README also covers private HTTPS access from iPhone Safari. [codemagic.yaml](codemagic.yaml) defines a cloud macOS build for a private signed iPhone package. Native installation requires Apple signing for both the app and widget targets.

The checked-in [tests](test/widget_test.dart) cover balance rules, backup compatibility, currency changes, and adding and editing a purchase in phone layout. Edge and WebKit were used to verify offline web behavior, and WebKit was used to verify that the selected currency survives an offline reload and backup restoration. The native widget code was checked on Windows. Building and testing the signed native app on an actual iPhone is still pending.

## 8. Use this architecture for another app

1. **Pick one daily action.** For a reading tracker, make recording a reading session the first feature. Sketch what the user needs to see before and after saving it.
2. **Define the model and its rules.** A `ReadingSession` could contain a stable ID, book title, date, and whole minutes read. Decide how edits affect daily totals and how old backups should load.
3. **Build a short vertical slice.** Make one form, one list, and one save path. Use an in-memory storage adapter to develop the UI and test the model first.
4. **Add durable local storage.** Keep the same read and write interface. Try saving, quitting, and reopening. Add a versioned export if users need portability. A single snapshot works for a modest personal ledger. Larger datasets may benefit from a database with individual record queries and writes.
5. **Derive views from the model.** Build history, summaries, and charts from saved records. When a record changes, verify that every view shows the new result.
6. **Add platform features after the core works.** For an iPhone widget, identify the few fields it needs and how it can read them. For a web app, test first launch online, then a full offline reopen. Build and test each platform feature in its actual environment.

A good first exercise is to follow the category filter and date grouping in `HistoryPage`, then add a date range filter in a separate practice project. A second exercise is to design your own JSON model and prove you can export it, restore it, and reopen the app with the same data.
