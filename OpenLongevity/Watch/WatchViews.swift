import Presentation
import SwiftUI
import Sync

/// The language the phone wrote the glance in; before the first one, the watch's.
func watchLanguage(_ glance: Glance?) -> Language {
    if let lang = glance?.lang { return lang }
    return Bundle.main.preferredLocalizations.first?.hasPrefix("tr") == true ? .tr : .en
}

/// Four pages, one per question: Recovery, Sleep, Load, Body Age. They look like the phone's app: a small line
/// saying what the page is about, a serif sentence, light numerals, and colour only for a value against its range
/// (the page's own tint follows it).
struct WatchRootView: View {
    @EnvironmentObject var store: WatchStore

    var body: some View {
        let lang = watchLanguage(store.glance)
        if let g = store.glance {
            TimelineView(.periodic(from: .now, by: 300)) { context in
                let now = LocalTime.seconds(context.date)
                TabView {
                    RecoveryWatchPage(g: g, lang: lang, now: now)
                        .containerBackground(Theme.state(g.side ?? 0).opacity(0.30).gradient, for: .tabView)
                    SleepWatchPage(g: g, lang: lang)
                        .containerBackground(Theme.state(g.mark(.sleep)?.side ?? 0).opacity(0.26).gradient, for: .tabView)
                    LoadWatchPage(g: g, lang: lang)
                        .containerBackground(Theme.state(g.mark(.load)?.side ?? 0).opacity(0.26).gradient, for: .tabView)
                    if g.healthAge != nil {
                        HealthspanWatchPage(g: g, lang: lang)
                            .containerBackground(Theme.usual.opacity(0.26).gradient, for: .tabView)
                    }
                }
                .tabViewStyle(.verticalPage)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "iphone").font(.system(size: 28)).foregroundStyle(Theme.accentLight)
                Text("Open Longevity").font(.headline)
                Text(lang == .tr ? "iPhone’da uygulamayı aç. Sağlık’a bağlandıktan sonra özet buraya gelir."
                                 : "Open the app on your iPhone. Once it's connected to Health, the summary comes here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 6)
        }
    }
}

/// The small line over a page: what it is about.
struct WatchCaption: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The last nights on the band of the usual range, and the sentence the phone's Today opens with.
struct RecoveryWatchPage: View {
    let g: Glance
    let lang: Language
    let now: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            WatchCaption(text: lang == .tr ? "Toparlanma" : "Recovery")
            HorizonGlance(trail: Array((g.trail ?? []).suffix(10)), tint: Theme.state(g.side ?? 0))
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: .infinity)
                .padding(.horizontal, -8)
            Text(g.headline(lang))
                .font(.system(size: 19, design: .serif))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
            if let updated = g.updatedText(now: now, lang) {
                Text(updated).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SleepWatchPage: View {
    let g: Glance
    let lang: Language

    var body: some View {
        let mark = g.mark(.sleep)
        VStack(alignment: .leading, spacing: 3) {
            WatchCaption(text: lang == .tr ? "Uyku" : "Sleep")
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(g.sleepText ?? "–").font(.system(size: 44, weight: .light)).monospacedDigit()
                Text(lang == .tr ? "sa" : "h").font(.footnote).foregroundStyle(.secondary)
            }
            if let detail = g.sleepDetail(lang) {
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            if mark?.dot != nil {
                // Last night against the typical one.
                MarkLine(from: mark?.from, to: mark?.to, dot: mark?.dot, color: Theme.state(mark?.side), weight: 5)
                    .frame(height: 14)
                    .padding(.top, 2)
            }
            if let onset = g.sleepOnset, let wake = g.sleepWake {
                Text("\(Format.clock(onset)) – \(Format.clock(wake))").font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct LoadWatchPage: View {
    let g: Glance
    let lang: Language

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            WatchCaption(text: lang == .tr ? "7 günlük yük" : "7-day load")
            Spacer(minLength: 0)
            Text(g.loadText(lang) ?? "–").font(.system(size: 44, weight: .light)).monospacedDigit()
            if let detail = g.loadDetail(lang) {
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            if let days = g.loadDays, !days.isEmpty {
                LoadBars(days: days).frame(height: 34).padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct HealthspanWatchPage: View {
    let g: Glance
    let lang: Language

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            WatchCaption(text: HealthspanPage.bodyAge)
            Spacer(minLength: 0)
            if let h = g.healthAgeText(lang) {
                Text(h.value).font(.system(size: 44, weight: .light)).monospacedDigit()
                if let range = h.range {
                    Text(range).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
                if let stand = g.healthAgeStand(lang) {
                    Text(stand).font(.system(size: 15, design: .serif)).lineLimit(2).minimumScaleFactor(0.8).padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
