<p align="center">
  <img src="docs/images/banner.svg" alt="Open Longevity: recovery, sleep, load and healthspan from your Apple Watch, read against your own ranges and computed on your iPhone." width="100%">
</p>

<p align="center">
  <a href="https://github.com/alierbsh/open-longevity/actions/workflows/app.yml"><img alt="App build" src="https://github.com/alierbsh/open-longevity/actions/workflows/app.yml/badge.svg"></a>
  <a href="https://github.com/alierbsh/open-longevity/actions/workflows/engine.yml"><img alt="Engine tests" src="https://github.com/alierbsh/open-longevity/actions/workflows/engine.yml/badge.svg"></a>
  <img alt="iOS 26" src="https://img.shields.io/badge/iOS-26-0C9D49?logo=apple&logoColor=white">
  <img alt="watchOS 10" src="https://img.shields.io/badge/watchOS-10-0C9D49?logo=apple&logoColor=white">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-6-4FDC93?logo=swift&logoColor=white">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-94E6B7"></a>
</p>

Open Longevity reads what your Apple Watch already writes to Apple Health and turns it into four readings, **Recovery, Sleep, Load and Healthspan**, each measured against **your own recent nights and days** rather than a population average. Everything is worked out on your iPhone. There is no account and no server, and nothing leaves the phone except a summary for your own Apple Watch.

<p align="center">
  <img src="docs/images/screens.png" alt="Today, Trends, Healthspan and Recovery on an iPhone, with sample data" width="100%">
</p>

<p align="center"><sub>All pictures show the app's built-in sample data: 200 days of a synthetic person, never anyone's Health data.</sub></p>

## Read against yourself

Every reading is a word before it is a number. The words come from where tonight sits in **your** usual range: the band is your own last 28 nights, the dot is tonight. There is no score out of 100, no percentage and no age table.

Today opens on that band as a strip of light with your last 14 nights drawn across it. A glass rests on last night; drag it back along the line and the sentence, the rows under it and the colour of the light follow to that night. Colour only ever says where a value sits against its own range: green inside it, warm over it, cool under it, each with its own mark (a dot, a triangle up, a triangle down) and a word.

<p align="center">
  <img src="docs/images/ranges.svg" alt="Thirty nights of sleeping heart rate over the person's usual range, tonight inside it" width="100%">
</p>

| | What it reads | Measured against |
|---|---|---|
| **Recovery** | Four overnight inputs: HRV (RMSSD from the watch's beat-to-beat series), sleeping heart rate, breathing rate and wrist temperature | Your last 28 nights; ±1 spread is *usual*, ±2 *near*, beyond that *far* |
| **Sleep** | Last night's main sleep, its stages, the last 14 nights' windows and how regular they are | Your typical night (median of the last 90) |
| **Load** | Heart-rate load from workouts and clear effort outside them, day by day and over 7 days | Your usual week (15th–85th percentile of the 8 before) |
| **Daytime** | Heart rate while still, hour by hour | The usual value at that hour over your last 28 days |
| **Night vitals** | Six overnight vitals | A flag when at least two leave their range in their bad direction (on screen only, never a notification) |
| **Healthspan** | **Body Age**: your age moved by the years your habits are worth, from steps, activity, strength, sleep length and regularity, resting heart rate and VO₂ max, with its range and the changes worth the most years | Published dose–response curves and someone meeting the guidelines |
| **Trends** | Each metric over 30 days to a year, what changed in the last four weeks, and what is seen together with your habits | Your own history; associations, never causes |
| **Training** | The workouts in Health with their load, heart rate and minutes in each zone; and the lifts you write down yourself: one weight for a lift, the reps set by set | Load against your usual week; a lift's reps against its own rep range, the weight going up a step when every set is at the top |

## Behind every row

Tap a row and it grows into its page. Every chart can be read by touch: hold it and slide, and the value under your finger appears above it, with a light tick at each point.

<p align="center">
  <img src="docs/images/details.png" alt="The Recovery, Sleep and Load pages" width="100%">
</p>

- **Recovery**: each input over 14 nights against tonight's range, heart rate through the night over the deep-sleep stretches, the evening before sleep against your usual evening, and the last 30 mornings.
- **Sleep**: a four-lane hypnogram, the share of each stage, the last 14 nights as floating bars with tonight's bedtime window, and a 24-hour dial with one ring per night, oldest inside.
- **Load**: the week day by day, today as it built up since midnight against today's range, each workout with its minutes in the watch's heart-rate zones, and eight weeks against your usual week.
- **Earlier days**: on Today, drag the glass back through the last 14 nights; on a page, the arrows at the top step to any earlier day.

**Healthspan** opens on **Body Age**, drawn as arcs of years: an arc for every year you have lived, your own age dashed, Body Age the bright one with its range as a band, inside the dashed arc when your habits are in your favor and outside it when they are against you. A glass sits on Body Age and magnifies the years around it; touch a contribution and the picture shows where you would stand without it. The arcs grow out of the centre; with Reduce Motion they stay still.

<p align="center">
  <img src="docs/images/opening.gif" alt="Today: the last nights draw in across the band with the glass riding them; then the glass goes back through the nights, and the light, the sentence and the rows follow it" width="320">
  &nbsp;&nbsp;
  <img src="docs/images/bodyage.gif" alt="Body Age: an arc a year grows out of the centre, the bright arc of Body Age under its glass" width="320">
</p>

<p align="center"><sub>Recorded from the app on its sample data. For the recording the app moves the glass itself.</sub></p>

## Made to be read by everyone

<p align="center">
  <img src="docs/images/more.png" alt="The calm view, the night vitals, Daytime and Today in Turkish" width="100%">
</p>

- **VoiceOver** says what every chart shows and reads it in a sentence; series charts play as **Audio Graphs**.
- **Dynamic Type**: the text follows the phone's text size, and cards reflow at the accessibility sizes.
- **Calm view** (Settings) keeps the words on Today and the numbers on the pages behind it.
- **Reduce Motion** turns the animations off; the only haptic the app adds is the tick while reading a chart.
- **Turkish and English**, following the phone or the app's own language setting.

## Home Screen, Lock Screen and Apple Watch

<p align="center">
  <img src="docs/images/widgets.png" alt="Widgets on the Home Screen and the Lock Screen: Today, Horizon in three sizes, HRV and Sleep HR, the night's measures, Sleep, Load, Body Age, Steps and sleep, and Steps" width="100%">
</p>

- **Widgets**, thirteen of them in the app's look: **Today** (the day in a sentence, with sleep and load), **Horizon** (your last nights on the band; the large size adds the six rows), **The night's measures** and **Sleep and load** as rows, one for each overnight measure (**HRV**, **Sleep HR**, **Respiration**, **Wrist temperature**), **Sleep**, **Load**, **Body Age** (the medium size draws your years as rings), **Steps** (today's count against your usual count by this time of day, kept current through the day) and **Steps and sleep** together in one. All but the two row widgets also come in Lock Screen sizes.
- **Apple Watch**: an app with four pages, and complications and Smart Stack widgets for Recovery, the horizon, Sleep, Load, Body Age and each overnight measure. The watch shows what the phone sends; it computes nothing of its own.

## Private by design

- Open Longevity **only reads** Apple Health; it never writes to it.
- The day ledger it keeps is stored on the phone with complete file protection, like Health itself: unreadable while the phone is locked. So is every other file the app makes, the app switcher's pictures of its screens among them.
- What it works out from Health stays out of iCloud and computer backups; after a restore it reads Health again. The one file that does go into your phone's backup is the lifting log: it is what you typed yourself, and nothing could bring it back.
- There is **no network code** in the app: no account, no analytics, no server.
- The widgets show a small summary the app writes after each update. It holds the overnight measures as places on a line and words. Their numbers go into it only if you turn on **Numbers on widgets** in Settings (off to begin with), because a widget on the Lock Screen can be read without unlocking the phone. Only the two widgets that show steps read Health themselves, on the phone, and only while the phone is unlocked. On the Lock Screen their values are marked private.
- What other apps write to Health is checked where it comes in: values that cannot be a measurement (not finite, outside wide physiological bounds, spans that run backwards or for days) are dropped before they reach a baseline, the saved ledger or a screen.

Found a way around any of this? [SECURITY.md](SECURITY.md) says how to report it privately.

## How it works

```mermaid
flowchart LR
    H[(Apple Health)] -->|read only| R[HealthReader]
    R --> L[Day ledger<br/>on the phone]
    L --> E["Engine<br/>nights · Recovery · Sleep · Load<br/>daytime · vitals · Healthspan"]
    E --> P["Presentation<br/>words and numbers, Turkish and English"]
    P --> A[iPhone app]
    P --> W[Widgets]
    P --> WA[Apple Watch]
```

The first run reads up to 400 days of history once (a few minutes); after that each update reads only the days it needs. Health wakes the app when new samples arrive, but only while the phone is unlocked, so the morning's numbers come with the first unlock.

| Folder | What is in it |
|---|---|
| [`Engine/`](Engine) | A Swift package with no HealthKit and no UI: **Engine** (the computations), **Presentation** (every sentence on screen, in both languages), **Sync** (the ledger and the widget summary) and **SyntheticHealth** (the sample person). `swift test` runs on macOS and Linux. |
| [`OpenLongevity/`](OpenLongevity) | The iPhone app, its widgets, the Apple Watch app and its complications: reading Health, background updates, SwiftUI and WidgetKit. |
| [`Probe/`](Probe) | A small app that measured what HealthKit actually delivers on a device (background delivery, beat-to-beat series, widget refresh while locked). |

## Build and run

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`.
2. In `OpenLongevity/`, copy `Local.xcconfig.example` to `Local.xcconfig` and put your Apple Developer team ID in it.
3. Run `xcodegen generate`, open `OpenLongevity.xcodeproj`, pick your iPhone and run. For the watch, run the `OpenLongevityWatch` scheme on a watch in Developer Mode.

iOS 26 or later on iPhone, watchOS 10 or later on the watch. The app starts with its sample data; Settings → Connect Health switches to yours. The engine's tests need only Swift: `cd Engine && swift test`.

## Not a medical device

Open Longevity is not a medical device and is not meant for diagnosis or treatment. It describes your data against your own history; it does not tell you what is normal for anyone else.

## License

MIT, see [`LICENSE`](LICENSE).
