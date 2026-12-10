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
- Health wakes the app when new samples arrive, but only while the phone is unlocked; the morning numbers come with the first unlock. The widget never reads Health: it shows the summary the app wrote last (words and positions, no measured values).

Nothing leaves the phone.
