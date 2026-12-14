#if DEBUG
import Engine
import Presentation
import SwiftUI
import Sync
import WidgetKit

/// Every widget drawn inside the app with the sample person's glance, at the sizes a 6.1-inch phone's home screen and
/// lock screen give them: `-OLScreen widgets` (the Screenshots workflow; debug builds only), with `-OLScroll` to move
/// down the page. The lock-screen ones are shown grey on a dark panel, near what the system makes of them.
struct WidgetGallery: View {
    @EnvironmentObject var model: AppModel

    static let small = CGSize(width: 158, height: 158)
    static let medium = CGSize(width: 338, height: 158)
    static let large = CGSize(width: 338, height: 354)
    static let circular = CGSize(width: 72, height: 72)
    static let rectangular = CGSize(width: 160, height: 72)

    var body: some View {
        // The page hangs from the top of the screen and runs off its bottom; `-OLScroll` lifts it.
        Color.black.ignoresSafeArea()
            .overlay(alignment: .top) {
                if let glance = model.board?.glance(numbers: model.widgetNumbers) {
                    let now = Date()
                    page(GlanceEntry(date: now, glance: glance), Self.steps(now: now, lang: model.lang))
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(y: -(ScreenshotMode.scroll ?? 0))
                }
            }
            .preferredColorScheme(.dark)
            .onAppear { Self.buildConfigurations() }
    }

    /// Every widget's configuration, built the way the extension builds them when it starts. The page draws the
    /// widgets' views and never ran this part, and a configuration WidgetKit refuses stops the whole extension: on
    /// the phone every widget then stayed a grey placeholder (12 to 14 December 2026, a description written as a
    /// literal with a value in it). Built when the page opens, so the run that opens it stops here instead.
    static func buildConfigurations() {
        _ = TodayWidget().body
        _ = StepsWidget().body
        _ = StepsSleepWidget().body
        _ = SleepWidget().body
        _ = LoadWidget().body
        _ = HealthspanWidget().body
        _ = HorizonWidget().body
        _ = NightRowsWidget().body
        _ = SleepLoadRowsWidget().body
        _ = HRVWidget().body
        _ = SleepHRWidget().body
        _ = RespirationWidget().body
        _ = WristTempWidget().body
    }

    func page(_ entry: GlanceEntry, _ steps: StepsEntry) -> some View {
        let tr = model.tr
        return VStack(spacing: 22) {
            Group {
                title(tr ? "Ana ekran" : "Home screen")
                pair(home(.systemSmall) { TodayWidgetView(entry: entry) }, home(.systemSmall) { HorizonWidgetView(entry: entry) })
                home(.systemMedium) { TodayWidgetView(entry: entry) }
                home(.systemMedium) { HorizonWidgetView(entry: entry) }
                home(.systemLarge) { HorizonWidgetView(entry: entry) }
                home(.systemMedium) { RowsWidgetView(entry: entry, rest: false) }
                home(.systemLarge) { RowsWidgetView(entry: entry, rest: false) }
                home(.systemMedium) { RowsWidgetView(entry: entry, rest: true) }
            }
            Group {
                pair(home(.systemSmall) { MeasureWidgetView(entry: entry, kind: .hrv) },
                     home(.systemSmall) { MeasureWidgetView(entry: entry, kind: .sleepHR) })
                pair(home(.systemSmall) { MeasureWidgetView(entry: entry, kind: .resp) },
                     home(.systemSmall) { MeasureWidgetView(entry: entry, kind: .wtemp) })
                pair(home(.systemSmall) { SleepWidgetView(entry: entry) }, home(.systemSmall) { LoadWidgetView(entry: entry) })
                home(.systemMedium) { LoadWidgetView(entry: entry) }
                pair(home(.systemSmall) { HealthspanWidgetView(entry: entry) }, home(.systemSmall) { StepsWidgetView(entry: steps) })
                home(.systemMedium) { HealthspanWidgetView(entry: entry) }
                home(.systemMedium) { StepsWidgetView(entry: steps) }
                pair(home(.systemSmall) { StepsSleepWidgetView(entry: both(entry, steps)) },
                     lock(.accessoryRectangular) { StepsSleepWidgetView(entry: both(entry, steps)) }
                         .foregroundStyle(.white).frame(width: Self.small.width, height: Self.small.height))
                home(.systemMedium) { StepsSleepWidgetView(entry: both(entry, steps)) }
            }
            title(tr ? "Kilit ekranı" : "Lock screen")
            lockScreen(entry, steps)
        }
        .padding(.top, 72)
        .frame(maxWidth: .infinity)
    }

    func title(_ text: String) -> some View {
        Text(text).font(.system(size: 22, design: .serif)).foregroundStyle(Theme.label)
            .frame(width: Self.medium.width, alignment: .leading)
    }

    func pair<A: View, B: View>(_ a: A, _ b: B) -> some View {
        HStack(spacing: Self.medium.width - 2 * Self.small.width) {
            a
            b
        }
    }

    /// A home-screen widget at its size, with the corners the home screen gives it.
    func home<Face: View>(_ family: WidgetFamily, @ViewBuilder _ face: () -> Face) -> some View {
        let size = family == .systemSmall ? Self.small : (family == .systemMedium ? Self.medium : Self.large)
        return face()
            .environment(\.shownFamily, family)
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    /// A lock-screen widget at its size, without colour.
    func lock<Face: View>(_ family: WidgetFamily, @ViewBuilder _ face: () -> Face) -> some View {
        let size: CGSize
        switch family {
        case .accessoryCircular: size = Self.circular
        case .accessoryInline: size = CGSize(width: Self.medium.width - 16, height: 20)
        default: size = Self.rectangular
        }
        return face()
            .environment(\.shownFamily, family)
            .frame(width: size.width, height: size.height)
            .grayscale(1)
    }

    func lockScreen(_ entry: GlanceEntry, _ steps: StepsEntry) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                lock(.accessoryCircular) { TodayWidgetView(entry: entry) }
                lock(.accessoryCircular) { SleepWidgetView(entry: entry) }
                lock(.accessoryCircular) { LoadWidgetView(entry: entry) }
                lock(.accessoryCircular) { HealthspanWidgetView(entry: entry) }
            }
            HStack(spacing: 14) {
                lock(.accessoryCircular) { MeasureWidgetView(entry: entry, kind: .hrv) }
                lock(.accessoryCircular) { MeasureWidgetView(entry: entry, kind: .sleepHR) }
                lock(.accessoryCircular) { MeasureWidgetView(entry: entry, kind: .resp) }
                lock(.accessoryCircular) { MeasureWidgetView(entry: entry, kind: .wtemp) }
            }
            HStack(spacing: 14) {
                lock(.accessoryCircular) { StepsWidgetView(entry: steps) }
            }
            HStack(spacing: 10) {
                lock(.accessoryRectangular) { HorizonWidgetView(entry: entry) }
                lock(.accessoryRectangular) { TodayWidgetView(entry: entry) }
            }
            HStack(spacing: 10) {
                lock(.accessoryRectangular) { SleepWidgetView(entry: entry) }
                lock(.accessoryRectangular) { LoadWidgetView(entry: entry) }
            }
            HStack(spacing: 10) {
                lock(.accessoryRectangular) { HealthspanWidgetView(entry: entry) }
                lock(.accessoryRectangular) { StepsWidgetView(entry: steps) }
            }
            HStack(spacing: 10) {
                lock(.accessoryRectangular) { MeasureWidgetView(entry: entry, kind: .hrv) }
                lock(.accessoryRectangular) { MeasureWidgetView(entry: entry, kind: .sleepHR) }
            }
            HStack(spacing: 10) {
                lock(.accessoryRectangular) { MeasureWidgetView(entry: entry, kind: .resp) }
                lock(.accessoryRectangular) { MeasureWidgetView(entry: entry, kind: .wtemp) }
            }
            VStack(alignment: .leading, spacing: 8) {
                lock(.accessoryInline) { HorizonWidgetView(entry: entry) }
                lock(.accessoryInline) { TodayWidgetView(entry: entry) }
                lock(.accessoryInline) { SleepWidgetView(entry: entry) }
                lock(.accessoryInline) { LoadWidgetView(entry: entry) }
                lock(.accessoryInline) { HealthspanWidgetView(entry: entry) }
                lock(.accessoryInline) { StepsWidgetView(entry: steps) }
                lock(.accessoryInline) { MeasureWidgetView(entry: entry, kind: .hrv) }
            }
            .font(.system(size: 15, weight: .medium))
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(width: Self.medium.width + 20, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(hex: 0x24313B), Color(hex: 0x101820)], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
    }

    /// The Steps and sleep widget's entry: the sample steps with the sample person's glance.
    func both(_ entry: GlanceEntry, _ steps: StepsEntry) -> StepsSleepEntry {
        StepsSleepEntry(date: steps.date, steps: steps.steps, glance: entry.glance, lang: steps.lang)
    }

    /// A sample person's steps: four weeks of ordinary days, and today up to now.
    static func steps(now: Date, lang: Language) -> StepsEntry {
        var hours: [Double?] = []
        for day in 0..<StepsGlance.usualDays {
            for hour in 0..<24 {
                let awake = hour >= 7 && hour <= 22
                let wave = 420 + 260 * sin(Double(hour) * 0.9 + Double(day) * 1.7) + (day % 7 == 5 ? 240 : 0)
                hours.append(awake ? max(wave, 40) : nil)
            }
        }
        let seconds = LocalTime.seconds(now)
        let hour = ((seconds % 86_400) + 86_400) % 86_400 / 3600
        for h in 0...hour {
            hours.append(h >= 7 ? 460 + 200 * sin(Double(h) * 1.3) : nil)
        }
        return StepsEntry(date: now, steps: StepsGlance(hours: hours, now: seconds), lang: lang)
    }
}
#endif
