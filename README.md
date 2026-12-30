# SubWatch

**Keep track of your subscriptions and never miss a renewal.**

SubWatch keeps all your subscriptions — Netflix, Prime, Hotstar, Spotify, YouTube Premium and
the rest — in one place, with what you spend each month and year. It reminds you before each
renewal or free trial ends, and can add subscriptions for you from payment notifications.
Everything stays on your phone, in English, Hindi or Punjabi.

Flutter, Android 7 and later (`minSdk` from Flutter's default), package `com.subwatch.subwatch`.
Version 1.0.1 (build 3); see `CHANGELOG.md`.

## What it does

- All your subscriptions in one list, with ready-made Indian services and their plans
  (`lib/data/presets.dart`).
- Monthly and yearly spend at a glance, with what renews next; a renewal calendar for the month.
- Reminders before each renewal, on the days you choose, kept after the phone restarts. Free
  trials get their own reminder before they end.
- Insights: where the money goes, the next 12 months of charges, and yearly plans that would
  save money.
- Automatic detection from payment notifications (only if you agree; see below), with Undo.
- Suggests services whose apps are installed on your phone, one tap to add.
- Read a payment screenshot: amount, date and service filled in for you, on the phone.
- Find a film or show inside the streaming apps you pay for.
- Home-screen widget with this month's total and the next renewal.
- Backup and restore as a file you keep wherever you like.
- English, Hindi and Punjabi (`lib/l10n/strings.dart`; the widget's own words are in
  `android/app/src/main/res/values{,-hi,-pa}/strings.xml`).

## How automatic detection works (and what it never does)

SubWatch does **not** read SMS and asks for no SMS permission. Detection uses Android's
*Notification access*, which you grant in Settings only if you want it; until then nothing is
read.

1. Android hands SubWatch the notifications other apps post
   (`android/app/src/main/kotlin/com/subwatch/subwatch/PaymentListener.kt`).
2. A notification is kept **only** when it mentions an amount of money *and* either a service
   SubWatch knows or a subscription word (AutoPay, mandate, renew…). An ordinary UPI payment to
   a shop or a person is never stored. OTPs, failed payments, refunds and "will be debited"
   notices are ignored.
3. What is kept waits in the app's private files until SubWatch next opens, is turned into one
   decision (`lib/services/auto_detect.dart`: renew a listed subscription, add a known service
   with the plan matched by price, or add a recurring charge once the same merchant and amount
   repeat a month, three months or a year apart) and is then deleted.
4. Everything it adds is tagged "Detected automatically" and can be undone.

## Permissions and why

| Permission | Why |
|---|---|
| Notification access (optional) | Automatic detection, only after you turn it on in Settings |
| Notifications | Renewal and trial reminders |
| Start at boot | To put reminders back after a restart |
| Photos (when you pick one) | Reading a payment screenshot you choose or share to SubWatch; read on the phone by Google's bundled text recogniser |

**No Internet permission.** SubWatch declares none, and since 1.0.1 the release build has none
at all: the one library that asked for it, Google's logging transport
(`com.google.android.datatransport`, pulled in by ML Kit's bundled text recognition), is
stripped from the merged manifest with `tools:node="remove"`. The OCR model ships inside the
APK and works offline, so nothing is lost; the transport simply cannot report ML Kit's usage to
Google. Debug builds keep `INTERNET` from `android/app/src/debug/AndroidManifest.xml`, which
Flutter's hot reload needs. Checked on the merged manifests of both builds, 30 Oct 2026.

## Privacy

- No account, no sign-in.
- Your subscriptions stay on the phone (`shared_preferences`); nothing is sent anywhere by
  SubWatch.
- Automatic detection keeps only payment notifications and reads them on the phone.
- The screenshot reader is ML Kit's **bundled** text recognition: the model ships inside the
  APK and runs offline; no image leaves the phone.
- Backups (`lib/services/backup.dart`) are a JSON file you keep — Drive, WhatsApp, a computer —
  and restore from; SubWatch never uploads them.
- Only the named streaming apps are checked for (`<queries>` in the manifest); the full list of
  installed apps is never read (no `QUERY_ALL_PACKAGES`).

## Build

```
flutter pub get
flutter test                      # unit and widget tests
flutter analyze
flutter build apk --debug
flutter build apk --release                   # one APK for every CPU
flutter build apk --release --split-per-abi   # one APK per CPU (about a third of the size each)
```

Release signing: `android/key.properties` (storeFile, storePassword, keyAlias, keyPassword)
with the keystore `android/keystore/subwatch-release.jks`, both git-ignored and kept only on the
owner's machine (back them up off the PC). Without them the release build is signed with the
**debug** key: fine to install and test, not accepted by the Play Store and not installable over
a properly signed build. The key was created anew on 30 October 2026 for 1.0.1.
**This version is signed with a new key: uninstall the previous version before installing (your data is not kept).**

## Layout

- `lib/models/` — the subscription model; `lib/data/` — Indian presets and plans
- `lib/services/` — reminders, automatic detection, receipt parsing and OCR, insights, backup,
  widget sync
- `lib/screens/`, `lib/ui/` — the app; `lib/l10n/strings.dart` — en / hi / pa
- `android/app/src/main/kotlin/com/subwatch/subwatch/` — `PaymentListener` (detection),
  `SubWatchWidgetProvider` (widget), `MainActivity` (platform channel)
- `test/` — 48 tests

## Licence

Meera Ventures' own code is under the MIT License (see LICENSE). Libraries it uses keep their own licences. The Plus Jakarta Sans font is under the SIL Open Font License (`fonts/OFL.txt`).
