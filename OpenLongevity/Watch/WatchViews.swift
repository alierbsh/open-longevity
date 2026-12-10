import Presentation
import SwiftUI
import Sync

/// The language the phone wrote the glance in; before the first one, the watch's.
func watchLanguage(_ glance: Glance?) -> Language {
    if let lang = glance?.lang { return lang }
    return Bundle.main.preferredLocalizations.first?.hasPrefix("tr") == true ? .tr : .en
}

/// Four pages, one per question: Recovery, Sleep, Load, Healthspan. Words first, numbers next to them.
struct WatchRootView: View {
    @EnvironmentObject var store: WatchStore

    var body: some View {
        let lang = watchLanguage(store.glance)
        if let g = store.glance {
            TimelineView(.periodic(from: .now, by: 300)) { context in
                let now = LocalTime.seconds(context.date)
                TabView {
                    RecoveryWatchPage(g: g, lang: lang, now: now)
                        .containerBackground(Theme.purple.opacity(0.45).gradient, for: .tabView)
                    SleepWatchPage(g: g, lang: lang)
                        .containerBackground(Theme.sleep.opacity(0.40).gradient, for: .tabView)
                    LoadWatchPage(g: g, lang: lang)
                        .containerBackground(Theme.load.opacity(0.40).gradient, for: .tabView)
                    if g.healthAge != nil {
                        HealthspanWatchPage(g: g, lang: lang)
                            .containerBackground(Theme.healthspan.opacity(0.30).gradient, for: .tabView)
                    }
                }
                .tabViewStyle(.verticalPage)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "iphone").font(.system(size: 28)).foregroundStyle(Theme.purpleLight)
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

struct WatchCaption: View {
    let text: String
    let lang: Language

    var body: some View {
        Text(text.uppercased(with: Locale(identifier: lang.rawValue)))
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RecoveryWatchPage: View {
    let g: Glance
    let lang: Language
    let now: Int

    var body: some View {
        VStack(spacing: 4) {
            WatchCaption(text: lang == .tr ? "Toparlanma" : "Recovery", lang: lang)
            Spacer(minLength: 0)
            WidgetArc(position: g.recoveryPosition, width: 11, dot: 7.5)
                .frame(width: 136, height: 72)
            Text(g.word(lang))
                .font(.system(size: 26, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 6)
            if let updated = g.updatedText(now: now, lang) {
                Text(updated).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SleepWatchPage: View {
    let g: Glance
    let lang: Language

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            WatchCaption(text: lang == .tr ? "Uyku" : "Sleep", lang: lang)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(g.sleepText ?? "–").font(.system(size: 44, weight: .heavy)).monospacedDigit()
                Text(lang == .tr ? "sa" : "h").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            if let detail = g.sleepDetail(lang) {
                Text(detail).font(.footnote).foregroundStyle(.secondary)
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
        VStack(alignment: .leading, spacing: 4) {
            WatchCaption(text: lang == .tr ? "7 günlük yük" : "7-day load", lang: lang)
            Spacer(minLength: 0)
            Text(g.loadText(lang) ?? "–").font(.system(size: 44, weight: .heavy)).monospacedDigit()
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
        VStack(alignment: .leading, spacing: 4) {
            WatchCaption(text: lang == .tr ? "Uzun vade" : "Healthspan", lang: lang)
            Spacer(minLength: 0)
            if let h = g.healthAgeText(lang) {
                Text(h.value).font(.system(size: 44, weight: .heavy)).monospacedDigit()
                Text(h.label).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                if let range = h.range {
                    Text(range).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                }
                if let age = g.age {
                    Text(lang == .tr ? "takvim yaşı \(age)" : "calendar age \(age)").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
