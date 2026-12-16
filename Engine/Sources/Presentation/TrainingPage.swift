import Engine
import Foundation

/// The Training tab: the last eight weeks' load on the band of the usual week, a line for today, the workouts
/// Health holds, and the lifts the person writes down. What comes from Health is worked out once per update and
/// kept on the board; what comes from the lifting log is worked out as the log changes (`TrainingPage+Lifts`).
public struct TrainingPage: Sendable, Codable {
    /// A workout as Health holds it, with the words its row and its page show.
    public struct Workout: Sendable, Codable, Equatable, Identifiable {
        public let record: RawData.WorkoutRecord
        /// "Ağırlık antrenmanı", "Yürüyüş".
        public let name: String
        /// "Bugün 18:05", "Dün 11:20", "Cuma 18:10", "3 Ara 18:10".
        public let when: String
        /// "Pazartesi, 14 Aralık · 18:05–19:03".
        public let dateLine: String
        /// Whole minutes: "58".
        public let minutes: String
        public let load: String?
        public let hrAvg: String?
        public let hrMax: String?

        public var id: String { "\(record.start)-\(record.end)-\(record.activity)" }
    }

    /// Today in two observations side by side: last night against its usual range, the week against the usual
    /// week. A sentence under them says what the two mean together; it colours nothing and sets no target.
    public struct TodayLine: Sendable, Codable, Equatable {
        public let title: String
        public let nightLabel: String
        public let nightWord: String
        /// −1 under the usual range, 0 inside, 1 over; nil with nothing to place.
        public let nightSide: Int?
        public let weekLabel: String
        public let weekWord: String
        public let weekSide: Int?
        public let sentence: String?
    }

    /// What the two observations say together.
    public enum Advice: String, Sendable, Codable {
        /// Nothing to place last night.
        case none
        case asPlanned, roomLeft, heavyWeek, oneNight, twoNights, feel, lowNotLoad, easy
    }

    /// Days on the hero's trail: eight weeks.
    public static let days = 56
    /// Nights in a row under the usual range before the line says so.
    public static let streakNights = 3

    public let title: String
    public let kicker: String
    public let headline: String
    public let sentence: String
    public let bandLabel: String
    /// The 7-day load day by day with the usual week as its band, oldest first, today last.
    public let points: [TrendsPage.Point]
    public let today: TodayLine
    /// Newest first: the workouts of the last eight weeks.
    public let workouts: [Workout]
    public let workoutsTitle: String
    public let noWorkouts: String
    public let hrMax: Double
    /// Today's midnight on the engine's clock: what the lifts' dates are written against.
    public let todayStart: Int

    public init(_ p: Pipeline, snapshot s: Snapshot, trends: TrendsPage, workouts all: [RawData.WorkoutRecord], firstDay: Int,
                day d: Int, _ lang: Language) {
        let tr = lang == .tr
        let start = firstDay + d * 86_400
        todayStart = start
        title = tr ? "Antrenman" : "Training"
        kicker = tr ? "Son 8 hafta · 7 günlük yük" : "Last 8 weeks · 7-day load"
        bandLabel = tr ? "alışılmış haftan" : "your usual week"
        let l = s.load
        switch l.label {
        case -1: headline = tr ? "Hafif bir hafta" : "A light week"
        case 0: headline = tr ? "Alışılmış bir hafta" : "A usual week"
        case 1: headline = tr ? "Ağır bir hafta" : "A heavy week"
        default: headline = l.state == .calibrating ? (tr ? "Alışılmış haftan oluşuyor" : "Your usual week is forming") : Words.noData(lang)
        }
        points = Array((trends.metrics.first { $0.kind == .load }?.days ?? []).suffix(Self.days))
        hrMax = l.maxHR
        let from = start - (Self.days - 1) * 86_400
        let recent = all.filter { $0.start >= from && $0.start < start + 86_400 }.sorted { $0.start > $1.start }
        let loads = Self.loads(p, all, firstDay: firstDay)
        workouts = recent.map { Self.workout($0, load: loads[Self.key($0)], todayStart: start, lang) }
        workoutsTitle = tr ? "Son antrenmanlar" : "Recent workouts"
        noWorkouts = tr ? "Son 8 haftada Sağlık’ta antrenman yok. Saatinle bir antrenman başlattığında burada görünür."
                        : "No workouts in Health in the last 8 weeks. Start one on your watch and it shows up here."
        sentence = Self.sentence(recent.filter { $0.start >= start - 6 * 86_400 }, load: l, lang)
        today = Self.today(p, day: d, load: l, lang)
    }

    // MARK: the hero's sentence

    /// "Son 7 günde dört antrenman, iki yürüyüş. Yükün alışılmış haftanın içinde."
    static func sentence(_ week: [RawData.WorkoutRecord], load l: Snapshot.LoadCard, _ lang: Language) -> String {
        let tr = lang == .tr
        let walks = week.filter { $0.activity == "Walking" || $0.activity == "Hiking" }.count
        let others = week.count - walks
        var first: String
        if week.isEmpty {
            first = tr ? "Son 7 günde antrenman yok." : "No workouts in the last 7 days."
        } else {
            var parts: [String] = []
            if tr {
                if others > 0 { parts.append("\(Words.count(others, lang)) antrenman") }
                if walks > 0 { parts.append("\(Words.count(walks, lang)) yürüyüş") }
                first = "Son 7 günde \(parts.joined(separator: ", "))."
            } else {
                if others > 0 { parts.append("\(Words.count(others, lang)) workout\(others == 1 ? "" : "s")") }
                if walks > 0 { parts.append("\(Words.count(walks, lang)) walk\(walks == 1 ? "" : "s")") }
                let list = parts.joined(separator: ", ")
                first = list.prefix(1).uppercased() + list.dropFirst() + " in the last 7 days."
            }
        }
        let second: String
        switch l.label {
        case -1: second = tr ? " Yükün alışılmış haftanın altında." : " Your load is under your usual week."
        case 0: second = tr ? " Yükün alışılmış haftanın içinde." : " Your load is inside your usual week."
        case 1: second = tr ? " Yükün alışılmış haftanın üstünde." : " Your load is over your usual week."
        default: second = ""
        }
        return first + second
    }

    // MARK: today

    /// Nights in a row, ending on `d`, that sat under the usual range.
    static func streak(_ p: Pipeline, day d: Int) -> Int {
        var n = 0, k = d
        while k >= 0, p.recovery.indices.contains(k) {
            let r = p.recovery[k]
            guard r.status == .partial || r.status == .full, let level = r.level, level <= -1 else { break }
            n += 1
            k -= 1
        }
        return n
    }

    /// Last night's level (nil with nothing to place), the nights in a row under the range, the week against the
    /// usual week (nil while that forms).
    public static func advice(level: Int?, streak: Int, load: Int?) -> Advice {
        guard let level else { return .none }
        if level <= -1 {
            if streak >= streakNights || level <= -2 {
                if load == 1 { return .easy }
                return streak >= streakNights ? .lowNotLoad : .feel
            }
            return streak >= 2 ? .twoNights : .oneNight
        }
        switch load {
        case 1: return .heavyWeek
        case -1: return .roomLeft
        default: return .asPlanned
        }
    }

    static func today(_ p: Pipeline, day d: Int, load l: Snapshot.LoadCard, _ lang: Language) -> TodayLine {
        let tr = lang == .tr
        let r = p.recovery[d]
        let worded = r.status == .partial || r.status == .full
        let level = worded ? r.level : nil
        let nights = streak(p, day: d)
        let nightWord: String
        switch r.status {
        case .noData: nightWord = tr ? "veri yok" : "no data"
        case .calibrating: nightWord = tr ? "aralığın oluşuyor" : "range forming"
        case .partial, .full: nightWord = Words.level(level, lang).prefix(1).lowercased() + Words.level(level, lang).dropFirst()
        }
        let weekWord: String
        if let label = l.label, (-1...1).contains(label) {
            weekWord = Trail.word(.load, side: label, lang)
        } else {
            weekWord = l.state == .calibrating ? (tr ? "alışılmış haftan oluşuyor" : "usual week forming") : (tr ? "veri yok" : "no data")
        }
        let label = l.label.flatMap { (-1...1).contains($0) ? $0 : nil }
        return TodayLine(title: tr ? "Bugün" : "Today", nightLabel: tr ? "Dün gece" : "Last night", nightWord: nightWord,
                         nightSide: level.map { $0 > 0 ? 1 : ($0 < 0 ? -1 : 0) }, weekLabel: tr ? "Hafta" : "Week",
                         weekWord: weekWord, weekSide: label,
                         sentence: sentence(advice(level: level, streak: nights, load: label), level: level ?? 0, streak: nights, lang))
    }

    /// The sentence under the two observations. It says what was measured and how sure that is; where it suggests
    /// anything, it is a light day, never a number.
    static func sentence(_ a: Advice, level: Int, streak: Int, _ lang: Language) -> String? {
        let tr = lang == .tr
        let n = Words.count(streak, lang)
        let nights = tr ? n.prefix(1).uppercased() + n.dropFirst() + " gecedir" : "\(n) nights in a row"
        switch a {
        case .none:
            return nil
        case .asPlanned:
            return tr ? "İkisi de yerinde. Planladığın gibi." : "Both are where they usually are. As you planned."
        case .roomLeft:
            return tr ? "Dün gece yerindeydin, haftan hafif. Planladığın gibi; haftanda yer var."
                      : "Last night was where it usually is and your week is light. As you planned; the week has room."
        case .heavyWeek:
            return tr ? "Dün gece yerindeydin ama haftan alışılmıştan ağır. Hafif bir gün onu geri getirir."
                      : "Last night was where it usually is, but your week is heavier than usual. A light day brings it back."
        case .oneNight:
            return tr ? "Tek gece böyle. Planını değiştirmek için tek başına sebep değil."
                      : "One night like this. Not a reason on its own to change your plan."
        case .twoNights:
            return tr ? "İki gecedir böyle. Bir gece daha sürerse dikkate değer." : "Two nights like this. One more and it is worth a look."
        case .feel:
            return tr ? "Dün gece alışılmışın çok altındaydın, haftan ağır değil. Nasıl hissettiğine bak; isteksizsen hafif tut."
                      : "Last night was well below your usual and your week isn't heavy. Go by how you feel; keep it light if you aren't up to it."
        case .lowNotLoad:
            return tr ? "\(nights) alışılmışın altındasın, haftan ağır değil. Sebep antrenman olmayabilir: uykuna bak."
                      : "\(nights.prefix(1).uppercased() + nights.dropFirst()) below your usual, and your week isn't heavy. Training may not be the reason: look at your sleep."
        case .easy:
            let lead = streak >= streakNights ? (tr ? "\(nights) alışılmışın altındasın" : "\(nights.prefix(1).uppercased() + nights.dropFirst()) below your usual")
                                              : (tr ? "Dün gece alışılmışın çok altındaydın" : "Last night was well below your usual")
            return tr ? "\(lead) ve haftan alışılmıştan ağır. Bugün hafif bir gün mantıklı."
                      : "\(lead), and your week is heavier than usual. A light day makes sense today."
        }
    }

    // MARK: workouts

    /// A workout's page: the four numbers under its title.
    public func facts(_ w: Workout, _ lang: Language) -> [LiftPage.Fact] {
        let tr = lang == .tr
        var out = [LiftPage.Fact(label: tr ? "Süre, dk" : "Minutes", value: w.minutes)]
        if let load = w.load { out.append(.init(label: tr ? "Yük" : "Load", value: load)) }
        if let avg = w.hrAvg { out.append(.init(label: tr ? "Ortalama nabız" : "Average heart rate", value: avg)) }
        if let max = w.hrMax { out.append(.init(label: tr ? "En yüksek nabız" : "Highest heart rate", value: max)) }
        return out
    }

    public static func noCurve(_ lang: Language) -> String {
        lang == .tr ? "Bu antrenmanın nabız örnekleri okunamadı ya da çizmeye yetecek kadar yok."
                    : "This workout's heart-rate readings couldn't be read, or there are too few to draw."
    }

    /// On a workout's page with nothing written for it.
    public static func writeThis(_ lang: Language) -> String { lang == .tr ? "Bu antrenmanın ağırlıklarını yaz" : "Write this workout's lifts" }

    /// The lifting log could not be read and was set aside under another name.
    public static func setAside(_ lang: Language) -> String {
        lang == .tr ? "Ağırlık kaydın okunamadı. Dosya silinmedi; uygulamanın belgelerinde başka bir adla duruyor. Yeni kayıt boş başladı."
                    : "Your lifting log couldn't be read. The file wasn't deleted; it is in the app's documents under another name. A new log started empty."
    }

    public static func notSaved(_ lang: Language) -> String {
        lang == .tr ? "Son yazdığın kaydedilemedi. Uygulama açıkken duruyor; telefonda yer olup olmadığına bak."
                    : "What you wrote last couldn't be saved. It is kept while the app is open; check the phone's free space."
    }

    static func key(_ w: RawData.WorkoutRecord) -> String { "\(w.start)-\(w.end)-\(w.activity)" }

    /// Each workout's load: a day's part keeps the loads of the workouts that started on it, in order.
    static func loads(_ p: Pipeline, _ workouts: [RawData.WorkoutRecord], firstDay: Int) -> [String: Double] {
        var byDay: [Int: [RawData.WorkoutRecord]] = [:]
        for w in workouts { byDay[Int((Double(w.start - firstDay) / 86_400).rounded(.down)), default: []].append(w) }
        var out: [String: Double] = [:]
        for (day, list) in byDay where day >= 0 && day < p.daytime.parts.count {
            guard let part = p.daytime.parts[day] else { continue }
            for (k, w) in list.sorted(by: { $0.start < $1.start }).enumerated() where k < part.workoutLoads.count {
                if let v = part.workoutLoads[k] { out[key(w)] = v }
            }
        }
        return out
    }

    /// "Bugün 18:05", "Dün 11:20", a weekday inside the week, a date before it.
    static func when(_ t: Int, todayStart: Int, _ lang: Language) -> String {
        let tr = lang == .tr
        let midnight = t - ((t % 86_400) + 86_400) % 86_400
        let ago = Int((Double(todayStart - midnight) / 86_400).rounded())
        let day: String
        switch ago {
        case ...0: day = tr ? "Bugün" : "Today"
        case 1: day = tr ? "Dün" : "Yesterday"
        case 2...6: day = Format.weekdaysLong[lang]![Format.Day(t).weekday]
        default: day = Format.dayMonth(t, lang)
        }
        return day + " " + Format.clock(t)
    }

    static func workout(_ w: RawData.WorkoutRecord, load: Double?, todayStart: Int, _ lang: Language) -> Workout {
        let minutes = w.minutes ?? Double(w.end - w.start) / 60
        return Workout(record: w, name: Details.activityName(w.activity, lang), when: when(w.start, todayStart: todayStart, lang),
                       dateLine: Format.longDate(w.start, lang) + " · " + Format.clock(w.start) + "–" + Format.clock(w.end),
                       minutes: Format.number(minutes, lang), load: load.map { Format.number($0, lang) },
                       hrAvg: w.hrAvg.map { Format.number($0, lang) }, hrMax: w.hrMax.map { Format.number($0, lang) })
    }
}

extension Words {
    /// A small count in words, as a sentence writes it: "dört antrenman", "four workouts". Digits past ten.
    public static func count(_ n: Int, _ lang: Language) -> String {
        let words: [Language: [String]] = [
            .tr: ["sıfır", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz", "on"],
            .en: ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]]
        return (0...10).contains(n) ? words[lang]![n] : String(n)
    }
}
