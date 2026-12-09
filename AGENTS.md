# Where’s My Money?

This project is a local-first Flutter expense tracker for Android, iOS, Windows, and the web. The native iPhone app includes a SwiftUI WidgetKit extension.

## Find the code

- Follow [DESIGN.md](DESIGN.md) when changing the interface. `lib/main.dart` manages app state, navigation, settings, ledger writes, and startup. `lib/shell.dart` owns the footer navigation. Keep the footer outside the scrolling page body.
- `lib/design.dart` defines the light and dark themes, branding, charts, and Flutter startup screen. The web startup screen lives in `web/index.html`. Check both startup paths when changing shared branding or animation behavior.
- `lib/pages.dart` contains Today, Ledger, read-only History, and Insights. `lib/forms.dart` and `lib/amount_keypad.dart` handle entry forms. Check the iPhone web keypad and the native note keyboard when changing amount or date entry.
- `lib/planner.dart` implements scheduled income and itemized recurring expenses. Keep recurrence and balance calculations in `lib/ledger.dart`.
- `lib/storage.dart` selects the platform adapter. Native Android and Windows use `lib/storage_file.dart`, iOS uses the App Group bridge in `ios/Runner/AppDelegate.swift`, and web uses IndexedDB through `web/storage.js`. Appearance is a separate device preference.

## Preserve ledger behavior

- Store amounts as integer hundredths and use local calendar dates for transaction and schedule days. New ledgers default to PHP. Backups supply their saved currency.
- Preserve each expense’s original balance-tracking flag during edits. Transactions entered before the starting balance remain in spending totals. Setting a starting balance of zero is valid.
- Apply due plans and advance their next dates in the same saved snapshot so reopening or concurrent writes cannot post an occurrence twice. Monthly plans use the last available day of shorter months and return to their selected day when possible.
- Keep version 1 and version 2 backups readable. Preserve the storage adapters’ compare-and-replace behavior. Check the Swift widget decoder when changing ledger fields it uses.

## Build and verify

- The project uses Flutter 3.50.1 and Dart 3.14. Format changed Dart files with `dart format`, then run `flutter analyze` and `flutter test`. From a Windows path with an apostrophe, use the temporary junction workaround in [README.md](README.md#local-checks) if the test runner misquotes the path.
- For the web release, run `dart run tool/build_web.dart`. This also prepares the offline cache. Run `dart run tool/serve_web.dart` to serve `build/web` at `http://127.0.0.1:8771`. Verify mobile changes with touch scrolling and text input in a phone-sized viewport. Record the difference between browser emulation and a physical-device check when reporting results.
- For the native Android release, run `flutter build apk --release` with the Android SDK and JDK available. The output is `build/app/outputs/flutter-apk/app-release.apk`. The named APK under `build/releases` is a separate copy. The project uses the local debug signing key for personal sideloading. Use the same application ID and signing key when updating an existing install.
- For Windows, run `flutter build windows --release`. For the signed iOS app and widget, use the macOS workflow in `codemagic.yaml`.
- Edit source files and regenerate the appropriate platform artifact. A shared Dart change ships to each platform through its own build. Web-only startup HTML and browser gesture handling ship with the web release.
