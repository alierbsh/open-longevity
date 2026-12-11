# Engine

The score engine of Open Longevity: a pure Swift package with no HealthKit, UI or I/O. It takes raw streams (sleep segments, heart rate with motion context, HRV windows, nightly vitals, workouts, steps) and returns per-day results for every module. The HealthKit layer only has to fill `RawData`.

```swift
let p = Pipeline(raw, age: 30, female: false)
p.recovery[d].composite      // positive = better than usual
p.sleep[d].sri14             // Sleep Regularity Index, last 14 days
p.daytime.load[d].label      // the last 7 days against the habitual band: -1, 0 or +1
p.monitor[d].flag            // two or more vitals out of range in their bad direction
p.healthspan(on: d)          // years, with an interval and the inputs it rests on
p.snapshot(on: d)            // everything above for one day, Codable (widgets and watch read it)
```

Times are local wall-clock seconds (as if local time were UTC); day 0 starts at local midnight of `firstDay`.

## Modules

| File | What it does |
|---|---|
| `Raw.swift` | The input streams (`RawData`). |
| `BeatSeries.swift` | RMSSD from a beat-to-beat series as HealthKit hands it over (beat times and gap flags), with the reference's rule; one HRV window for the engine. |
| `Nights.swift` | Sleep episodes per source, the label boundary, the main sleep of each day, the choice between sources. |
| `Summaries.swift` | Per night: sleeping heart rate, HRV moved to the night's own heart rate, vitals. Per waking day: still heart rate. |
| `Baseline.swift` | The personal range: rolling center and spread with data states (no baseline, calibrating, ready). |
| `Recovery.swift` | Four inputs against their own ranges; reliability-weighted composite. |
| `Sleep.swift` | Typical sleep and target, balances, regularity, onset spread, continuity, bedtime window. |
| `Load.swift` | Heart-rate-reserve load and the habitual band. |
| `Daytime.swift` | Still samples, the resting anchor, daily load, the daytime resting value, the heart-rate strip, evening context. No stress number. |
| `Monitor.swift` | Six nightly vitals against their ranges; flag and slow drift. |
| `Healthspan.swift`, `HealthspanDaily.swift` | Daily inputs, the windowed reading with its interval, the 30-against-180-day direction, "What could I change": a habit change is named only when the main estimate and every alternative curve agree it is a gain (two at most, largest first), and the health age the app calls Body Age (age plus the years; under 40 the interval also takes in the younger mortality slope). |
| `Pipeline.swift` | All of the above in one pass. |
| `Effects.swift` | Trends: habits Health already records (workout, hard day, late workout, late bedtime, short previous night, many steps, weekend) seen together with the next night. Shown only past a strict filter: 20 nights with and without, an adjusted model, a circular-shift permutation test, Benjamini-Hochberg over all tests, the same direction in both halves. A habit kept on the same weekday every week cannot be told apart from the weekday, and is not shown. |
| `Snapshot.swift` | One day as the screens, widgets and watch read it: a Codable card per module, no raw samples. |
| `Ledger.swift` | The day ledger: each night and day computed once from three days of raw samples and kept (about 1.3 KB a day); every score recomputed from the records in milliseconds. Raw samples are never stored. In the app (`advance`), values the whole history decides (maximum heart rate, workout thirds, what counts as still) follow the data from the day it shows up; the past keeps what it was computed with, and a sleep schedule that moves by more than an hour asks for a rebuild. |

`Presentation` (a third library) writes what the screens, widgets and watch say, in Turkish and English: numbers, durations and dates the way the approved design writes them, the Today screen (morning sentence, cards, chips, evidence lines), the Long-term page (Body Age with its range and the arcs of years that draw it, years in your favor or against you next to someone meeting the guidelines, how complete the estimate is, each input's share and what it was, what could change), the Trends findings ("seen together", never "causes", or how many nights are still missing) and the widget glance (words and positions only, no measured values). It has no UI framework, so it is tested on Linux like the engine; its tests hold the design's own sentences.

`Sync` (a fourth library) is the app's bridge between Health and the engine that needs no Apple framework, so it is tested here too: the engine's clock from real dates and time zones (clock changes included), the day ledger kept up to date over an asynchronous reader (the days the ledger will ask for are read first, in one go; a recomputation that reaches further back is redone with the wider window), what the screens show (`Board`), and the widget's file.

`SyntheticHealth` (a second library in the package) generates a synthetic person: seeded, deterministic streams with switches for the defects Health really shows (two sources, no motion flag, clock change, sparse HRV, unstaged sleep, missing streams) and illness days. It feeds demo mode and the end-to-end tests.

## Tests

`swift test` (Swift 5.9 or later; macOS or Linux).

Most tests compare the engine with a reference implementation (Python, not part of this repository) on synthetic data. `Tests/EngineTests/Fixtures/*.json` hold synthetic raw streams and the reference output; values must agree to a relative 1e-9. Six end-to-end profiles cover messy and missing streams: two sleep sources, no motion flag, a clock change, short unstaged sleep, sparse HRV, no sleep at all, 186 days of shifting bedtimes. The Healthspan direction uses its own seeded generator, so it is tested on its properties instead. The ledger, filled one day at a time, must equal the batch pipeline on all six profiles, also after late data and a save and reload; run as the app runs it, it must agree with the batch wherever no history-wide value moved. A last group runs the whole pipeline on `SyntheticHealth` and checks what it finds against what the generator meant: nights, a recovery centred on the person's own range, illness days, data states.
