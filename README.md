# Open Longevity

Open-source recovery, sleep, load and healthspan insights from the health data your Apple Watch already writes to Apple Health. Everything is computed on the device; nothing leaves the phone.

Status: early development. Nothing to install yet.

## Layout

- `Engine/` — the score engine as a pure Swift package (no HealthKit, no UI): nights, Recovery, Sleep, Load, daytime heart rate, Health monitor and Healthspan. `swift test` runs it.
- `Probe/` — a small test app that measures what HealthKit actually delivers on a device (background delivery, heartbeat series, widget refresh while locked).
- `OpenLongevity/` — the iPhone app (iOS 26) and its widget: Health read into the engine, the Today, Trends and Healthspan screens, sample data until Health is connected. See `OpenLongevity/README.md`.

## License

MIT — see `LICENSE`.
