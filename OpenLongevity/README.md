# Open Longevity (iPhone app)

The app and its widget. Everything the screens say comes from the `Engine` package next to this folder (`Engine`, `Presentation`, `Sync`); this folder adds only what needs Apple's frameworks: reading Health, background updates, SwiftUI screens and WidgetKit.

## Build

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`.
2. Copy `Local.xcconfig.example` to `Local.xcconfig` and put your Apple Developer team ID in it.
3. `xcodegen generate` in this folder, open `OpenLongevity.xcodeproj`, pick your iPhone and run.

iOS 26 or later, iPhone only. Tested with a paid Apple Developer account; the HealthKit, background-delivery and App Group entitlements are set in `project.yml`. The Run action builds the optimised configuration, since the first read goes through a year of Health data.

## What it does

- Starts with sample data: 200 days of a synthetic person (`SyntheticHealth`), so the screens can be seen before Health is connected.
- Settings → Connect Health: asks for read access, then reads up to 400 days of history once (a few minutes), keeps a day ledger on the phone and from then on reads only the days it needs.
- Health wakes the app when new samples arrive, but only while the phone is unlocked; the morning numbers come with the first unlock. The widgets show the summary the app wrote last (words, positions and a few scores, no vital values); only the Steps widget reads Health itself, every 15 minutes or so and whenever the app hears of new steps, and keeps its last reading while the phone is locked.
- The Apple Watch app (`OpenLongevityWatch` scheme) shows what the phone sends after each update; it computes nothing of its own.

Nothing leaves the phone except that summary for the watch, and what the app works out from Health stays out of iCloud and computer backups (after a restore it reads Health again). The lifting log (`lifts.json`, what the person typed) is the one file that stays in the phone's backup.

## Pictures

The README's pictures come from the **Screenshots** workflow (run it by hand in the Actions tab): it builds for a simulator and launches the app with `-OLScreen <screen>` (`today`, `recovery`, `sleep`, `load`, `daytime`, `vitals`, `trends`, `healthspan`, `calm`, and the Training tab's `training`, `trainlog`, `lift`, `workout`), optionally `-OLScroll <points>`, on its sample data. Its `only` input shoots just the screens named (`healthspan:0:en`), and `film` records the last of them from its launch. Debug builds only: a release build ignores those arguments. The app icon is drawn by `Icon/make_icon.py`.
