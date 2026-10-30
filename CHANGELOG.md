# Changelog

## 1.0.1 (build 3) — 30 October 2026

- **This version is signed with a new key: uninstall the previous version before installing (your data is not kept).**
- The home-screen widget speaks Hindi and Punjabi too: its own words ("This month", "Add your
  subscriptions", "SubWatch") now come from `res/values-hi` and `res/values-pa`, so a phone set
  to हिन्दी or ਪੰਜਾਬੀ sees them before the app has written the first figures.
- A real README (features, how automatic detection works, permissions, privacy) and this
  changelog; the template's TODO in `android/app/build.gradle.kts` is gone.
- **No Internet permission in the release build.** SubWatch never had one of its own, but Google's
  logging transport (`com.google.android.datatransport`, a dependency of ML Kit's bundled text
  recognition) added `INTERNET` to the merged manifest. It is now removed with
  `tools:node="remove"`; the screenshot reader's model is inside the APK and works offline.
  Debug builds keep it for Flutter's hot reload only.
- Builds: the release APK can also be built per CPU (`flutter build apk --split-per-abi`), about
  a third of the size each; the universal APK remains.

## 1.0.0 (build 2) — 23 October 2026

First release.

- Subscriptions with ready-made Indian services and plans; monthly and yearly totals; what
  renews next; renewal calendar.
- Reminders before each renewal and before a free trial ends, kept after a restart.
- Insights: where the money goes, the next 12 months, yearly plans that would save money.
- Automatic detection from payment notifications (Notification access, optional): adds or
  renews subscriptions, with Undo; ignores OTPs, failed payments, refunds and "will be debited"
  notices. No SMS.
- Suggestions from the streaming apps installed on the phone.
- Read a payment screenshot on the phone (ML Kit bundled text recognition).
- Find a film or show inside the streaming apps you pay for.
- Home-screen widget: this month's total and the next renewal.
- Backup and restore as a file you keep.
- English, Hindi and Punjabi. New look: gradient spend card, cycle rings, category filters,
  KPI tiles, service grid. Icon: a rupee in a watch ring on teal.
