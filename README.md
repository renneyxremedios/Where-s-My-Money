# Where's My Money?

A personal expense tracker built with Flutter for iPhone, Android, Windows, and the web. The iPhone Home Screen widget shows available money and today's spending. The medium size also lists the latest three purchases. Guest ledgers stay on the device, and account ledgers are saved in Neon Postgres.

In **Settings → Currency**, choose the currency for the whole ledger. New ledgers start in Philippine pesos (PHP). Changing the currency applies it to existing amounts at their face value. For example, ₱100 becomes US$100. Your backup saves the selected currency alongside your entries.

## Android and Windows

- **Android.** Run `flutter build apk --release` with the Android SDK and a JDK available to Flutter. The installable APK is `build/app/outputs/flutter-apk/app-release.apk`. This project signs the APK with the local debug key for personal sideloading.
- **Android store signing.** Keep your upload key out of Git. Set `storeFile`, `storePassword`, `keyAlias`, and `keyPassword` in the ignored `android/key.properties` file, set the environment variable `ORG_GRADLE_PROJECT_moneyStoreRelease=true`, then run `flutter build appbundle --release`. Use the same signing key when updating an existing installation.
- **Windows.** Run `flutter build windows --release` with Visual Studio's **Desktop development with C++** workload and permission to create symlinks. On an x64 PC, run `wheres_my_money.exe` in `build/windows/x64/runner/Release`. Keep the executable, DLLs, and `data` folder together when moving the app.

The native versions run directly on each device. Use **Settings → Export backup** and **Restore backup** to transfer the ledger from another device or the web version.

## Private iPhone installation from Windows

The native app and its WidgetKit extension are in the `ios` directory. A signed installation requires an Apple Developer Program membership, a registered iPhone and a macOS build machine. The included Codemagic workflow runs on a cloud Mac.

1. Put this project in a private repository under your control and connect it to Codemagic.
2. In your Apple developer account, register your iPhone and the app IDs `app.wheresmymoney.personal` and `app.wheresmymoney.personal.widget`. Enable the App Groups capability on both and assign both to `group.app.wheresmymoney.personal`. If an identifier is already taken, choose a unique prefix and update the project settings, shared entitlements, SharedLedger.swift and codemagic.yaml together.
3. In Codemagic's team iOS signing settings, generate or upload a distribution certificate and add ad hoc provisioning profiles for **both** app IDs. Both profiles must include your registered device and the shared App Group.
4. Start the **Personal iPhone with Today widget** workflow. Open its private iOS installation link on your phone and follow the device prompts. Open the app once, then long-press the Home Screen, choose **Edit → Add Widget**, and search for **Where's My Money?** Signed ad hoc installations require renewal as their provisioning profiles expire.

[Codemagic signing setup](https://docs.codemagic.io/yaml-code-signing/signing-ios/) · [Apple's registered-device installation guide](https://developer.apple.com/documentation/xcode/distributing-your-app-to-registered-devices)

## Use the web version on iPhone

The Flutter web release supports offline tracking and JSON backup/restore. Native Home Screen widgets come with the signed iPhone app. The web and native apps each have a local ledger. Use **Settings → Export backup** and **Restore backup** to move between them.

The app opens to sign-in for signed-out users. Choose **Continue as guest** to use the device's local ledger offline. Use **Me → Settings → Export backup** to save it as a JSON file. You can sign in later from **Me** and choose whether to copy guest records into an empty account or import a backup.

The privacy policy is available from sign-in and **Me**. On a configured account server, use **Me → Delete account** to remove your account and cloud ledger. Export a backup first if you want a copy.

Android debug and release builds use https://wheres-my-money.financemgr.workers.dev for accounts. Run `flutter run` with your Android emulator selected. The hosted web app uses its own origin. To override the Android endpoint or enable accounts on iOS or Windows, add `--dart-define=MONEY_ACCOUNT_ORIGIN=https://your-host.example` to the Flutter command. An explicit empty value selects guest-only mode. Signed-in accounts cache encrypted records and allow seven days of offline access after online verification. Use Me to review pending changes and conflicts. Keep Neon credentials on the server. [Neon and hosting setup](backend/README.md)

From this project on Windows, with Flutter 3.50.1 available, run these commands in PowerShell.

```powershell
dart run tool/build_web.dart
dart run tool/serve_web.dart
```

Open **http://127.0.0.1:8771** on the PC to preview it. To access it privately from your phone, you can use Tailscale on both devices in your personal network. With the preview server running, run the following in a second terminal.

```powershell
tailscale serve --bg http://127.0.0.1:8771
```

Open the HTTPS address printed by Tailscale in iPhone Safari. Choose **Share → Add to Home Screen**, enable **Open as Web App**, then open the new icon while connected so it can download the offline files. Verify by opening the app again in airplane mode. Keep the same address for the same ledger. Back up before clearing website data or changing phones. [Tailscale Serve](https://tailscale.com/docs/reference/tailscale-cli/serve)

## Balance and storage

The starting balance is the cash available when tracking begins. Existing purchases stay outside that calculation. Each subsequently logged expense is deducted once, including a newly entered expense with an earlier date. Editing or deleting a counted expense adjusts the balance. Adding funds leaves expense totals unchanged. All amounts are stored as integer hundredths.

The iPhone app writes a single ledger file atomically in its App Group. The widget reads that same file after saves and schedules a new summary for local midnight. iOS controls widget refresh timing. Android and Windows use a ledger file in their own application support directory. A file lock protects the compare-and-replace operation across running instances. The web app uses an IndexedDB transaction to compare and replace its ledger, including during backup restoration.

## Local checks

Run `flutter analyze` and `flutter test`. On Windows, Flutter 3.50.1's test runner has a quoting issue with apostrophes in project paths. For this checkout, run the tests through a temporary junction if necessary.

```powershell
$projectAlias = Join-Path $env:TEMP ("wmm-test-" + [guid]::NewGuid())
New-Item -ItemType Junction -Path $projectAlias -Target (Get-Location).Path | Out-Null
Push-Location -LiteralPath $projectAlias
try { flutter test } finally { Pop-Location }
```
