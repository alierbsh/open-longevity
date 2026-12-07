# OL Probe

A small throwaway iOS app that measures what HealthKit actually does on a real phone before the main app is built. It answers the questions the documentation leaves open:

1. Which characteristics (birth date, sex) can be read after the permission sheet.
2. How dense heart rate is inside old and recent workouts (points and median gap).
3. Whether each HRV sample has a beat-to-beat series with the same window, and how many beats it holds.
4. How often background delivery really wakes the app, whether it happens while the phone is locked, and how long after a new sample (for sleep: after waking up).
5. What a widget can read while the phone is locked.
6. Whether a `BarMark` chart by day renders correctly.

The summary it copies holds counts, delays and error codes only, no health values.

## Build

1. `brew install xcodegen`
2. `cd app/Probe && xcodegen generate`
3. Open `OLProbe.xcodeproj`. For both targets (OLProbe, OLProbeWidget) open Signing & Capabilities and pick your Apple ID as Team. If Xcode says the bundle identifier is taken, replace `io.github.alierbsh` in `project.yml` and run `xcodegen generate` again.
4. Connect the iPhone, pick it as the destination and press Run. The first time, turn on Developer Mode on the phone and trust the developer in Settings › General › VPN & Device Management.

A free Apple ID is enough. Apps signed with it stop launching after 7 days; run again from Xcode.

## Use

1. Tap Request Health access and allow everything.
2. Run sections 2, 3 and 6.
3. Add the OL Probe widget to the home screen and to the lock screen.
4. Leave the phone for a night with the watch on.
5. Next morning open the app, pull down to refresh, tap Copy summary and paste it into the chat.
