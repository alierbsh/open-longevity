import Engine
import Foundation

/// The words of the lifting log, in Turkish and English. Weights are in kg.
public enum LiftWords {
    /// "60", "57,5", "61,25": no more decimals than the weight has.
    public static func weight(_ kg: Double, _ lang: Language) -> String {
        guard kg.isFinite else { return Format.missing }
        let r = (kg * 100).rounded() / 100
        let decimals = r == r.rounded() ? 0 : (r * 10 == (r * 10).rounded() ? 1 : 2)
        return Format.number(r, decimals: decimals, lang)
    }

    /// "7 · 7 · 6".
    public static func reps(_ reps: [Int]) -> String { reps.map(String.init).joined(separator: " · ") }

    /// "60 kg × 7 · 7 · 6".
    public static func entry(_ e: LiftLog.Entry, _ lang: Language) -> String {
        "\(weight(e.weight, lang)) kg × \(reps(e.reps))"
    }

    /// "aralık 5–8" / "range 5–8".
    public static func range(_ l: LiftLog.Lift, _ lang: Language) -> String {
        (lang == .tr ? "aralık " : "range ") + "\(l.low)–\(l.high)"
    }

    /// "14 Aralık" / "December 14".
    public static func date(_ t: Int, _ lang: Language) -> String {
        let d = Format.Day(t), m = Format.monthsLong[lang]![d.month - 1]
        return lang == .tr ? "\(d.day) \(m)" : "\(m) \(d.day)"
    }

    /// "1. set" / "Set 1".
    public static func set(_ n: Int, _ lang: Language) -> String { lang == .tr ? "\(n). set" : "Set \(n)" }

    /// Under the sets: which one is being written, or that all are.
    public static func ask(active: Int?, _ lang: Language) -> String {
        guard let active else { return lang == .tr ? "Setler yazıldı" : "Every set is written" }
        return lang == .tr ? "\(active + 1). set: kaç tekrar?" : "Set \(active + 1): how many reps?"
    }

    public static func hint(active: Int?, last: Int?, _ lang: Language) -> String {
        guard active != nil else { return lang == .tr ? "değiştirmek için sete dokun" : "tap a set to change it" }
        guard let last else { return "" }
        return lang == .tr ? "geçen sefer \(last)" : "last time \(last)"
    }

    /// The log's page under the day's name: "Pazartesi, 14 Aralık · geçen sefer 9 Aralık".
    public static func logDate(_ t: Int, last: Int?, _ lang: Language) -> String {
        var out = Format.longDate(t, lang)
        if let last { out += " · " + (lang == .tr ? "geçen sefer " : "last time ") + date(last, lang) }
        return out
    }

    public static func cancel(_ lang: Language) -> String { lang == .tr ? "Vazgeç" : "Cancel" }
    public static func done(_ lang: Language) -> String { lang == .tr ? "Bitti" : "Done" }
    public static func addLift(_ lang: Language) -> String { lang == .tr ? "Hareket ekle" : "Add a lift" }
    public static func add(_ lang: Language) -> String { lang == .tr ? "Ekle" : "Add" }
    public static func liftName(_ lang: Language) -> String { lang == .tr ? "Hareketin adı" : "The lift's name" }
    public static func repRange(_ lang: Language) -> String { lang == .tr ? "Tekrar aralığı" : "Rep range" }
    public static func sets(_ lang: Language) -> String { lang == .tr ? "Set" : "Sets" }
    public static func step(_ lang: Language) -> String { lang == .tr ? "Ağırlık adımı" : "Weight step" }
    public static func dayName(_ lang: Language) -> String { lang == .tr ? "Günün adı" : "The day's name" }
    public static func dayNameHint(_ lang: Language) -> String { lang == .tr ? "İtiş, Çekiş, Bacak…" : "Push, Pull, Legs…" }
    public static func earlier(_ lang: Language) -> String { lang == .tr ? "Daha önce yazdıkların" : "Lifts you have written before" }
    public static func raised(_ lang: Language) -> String { lang == .tr ? "her set tepedeydi: bir adım arttı" : "every set was at the top: one step up" }
    public static func removeLift(_ lang: Language) -> String { lang == .tr ? "Bu günden çıkar" : "Take out of this day" }
    public static func deleteSession(_ lang: Language) -> String { lang == .tr ? "Bu kaydı sil" : "Delete this entry" }
    public static func deleteAsk(_ lang: Language) -> String { lang == .tr ? "Bu kayıt silinsin mi? Geri alınamaz." : "Delete this entry? It can't be undone." }
    public static func delete(_ lang: Language) -> String { lang == .tr ? "Sil" : "Delete" }
    /// Leaving the log with something written.
    public static func leaveAsk(_ lang: Language) -> String { lang == .tr ? "Yazdıkların kaydedilmeden çıkılsın mı?" : "Leave without saving what you wrote?" }
    public static func leave(_ lang: Language) -> String { lang == .tr ? "Kaydetmeden çık" : "Leave without saving" }
    public static func stay(_ lang: Language) -> String { lang == .tr ? "Yazmaya dön" : "Back to writing" }
    public static func edit(_ lang: Language) -> String { lang == .tr ? "Düzenle" : "Edit" }
    public static func lifts(_ lang: Language) -> String { lang == .tr ? "Ağırlıklar" : "Lifts" }
    public static func written(_ lang: Language) -> String { lang == .tr ? "Yazdıkların" : "What you wrote" }
    public static func otherDay(_ lang: Language) -> String { lang == .tr ? "Başka bir gün" : "Another day" }
    public static func newDay(_ lang: Language) -> String { lang == .tr ? "Yeni gün" : "A new day" }
    public static func emptyDay(_ lang: Language) -> String {
        lang == .tr ? "Bu günde henüz hareket yok. İlkini ekle; sonraki sefer hazır gelir."
                    : "No lifts in this day yet. Add the first; next time they are here waiting."
    }
    /// Under the log: how it meets the watch's workout.
    public static func linkNote(_ lang: Language) -> String {
        lang == .tr ? "O günkü Apple antrenmanına kendiliğinden bağlanır. Yazdıkların telefonunun yedeğine girer."
                    : "It joins that day's workout from Health by itself. What you write goes into your phone's backup."
    }
    public static func liftCount(_ n: Int, _ lang: Language) -> String {
        lang == .tr ? "\(n) hareket" : "\(n) lift\(n == 1 ? "" : "s")"
    }
    public static func showAll(_ n: Int, _ lang: Language) -> String { lang == .tr ? "Hepsini göster (\(n))" : "Show all (\(n))" }
    public static func noLifts(_ lang: Language) -> String {
        lang == .tr ? "Kaldırdığın ağırlıkları buraya yaz: hareket başına tek ağırlık, set set tekrar. Geçen seferki değerler hazır gelir."
                    : "Write down what you lift here: one weight for a lift, the reps set by set. Last time's numbers come ready."
    }
}

extension TrainingPage {
    /// A row of the tab's list: a workout from Health (with the lifts written that day, if any), or lifts written
    /// on a day with no workout.
    public struct Row: Sendable, Equatable, Identifiable {
        public let id: String
        public let title: String
        public let meta: String
        /// "58 dk" / "58 min".
        public let minutes: String?
        /// "yük 61" / "load 61".
        public let load: String?
        public let workout: Workout?
        /// The lifting log's session behind the row.
        public let session: Int?
        let time: Int

        public var spoken: String { [title, meta, minutes, load].compactMap { $0 }.joined(separator: ", ") }
    }

    /// The button that opens the log.
    public struct Start: Sendable, Equatable {
        /// "Bugünü yaz: İtiş", "Bugünü yaz", "İlk antrenmanını yaz".
        public let label: String
        /// The day it opens with; nil: a new day.
        public let name: String?
        /// The other days in use.
        public let others: [String]
    }

    public func rows(_ log: LiftLog, _ lang: Language) -> [Row] {
        let tr = lang == .tr
        let links = log.links(workouts.map(\.record))
        var byWorkout: [Int: LiftLog.Session] = [:]
        for s in log.sessions { if let i = links[s.id] { byWorkout[i] = s } }
        var rows: [Row] = workouts.enumerated().map { i, w in
            let s = byWorkout[i]
            let named = s.flatMap { $0.name.isEmpty ? nil : $0.name }
            return Row(id: "w" + w.id, title: named ?? w.name, meta: named == nil ? w.when : w.when + " · " + w.name,
                       minutes: w.minutes + (tr ? " dk" : " min"), load: w.load.map { (tr ? "yük " : "load ") + $0 },
                       workout: w, session: s?.id, time: w.record.start)
        }
        let from = todayStart - (Self.days - 1) * 86_400
        for s in log.sessions where links[s.id] == nil && s.time >= from {
            rows.append(Row(id: "s\(s.id)", title: s.name.isEmpty ? (tr ? "Antrenman" : "Workout") : s.name,
                            meta: Self.when(s.time, todayStart: todayStart, lang) + " · " + (tr ? "yazıldı" : "written"),
                            minutes: nil, load: nil, workout: nil, session: s.id, time: s.time))
        }
        return rows.sorted { $0.time > $1.time }
    }

    public func start(_ log: LiftLog, now: Int, _ lang: Language) -> Start {
        let tr = lang == .tr
        let rotation = log.rotation(now: now)
        guard !log.sessions.isEmpty else {
            return Start(label: tr ? "İlk antrenmanını yaz" : "Write your first session", name: nil, others: [])
        }
        guard let next = rotation.first else {
            return Start(label: tr ? "Bugünü yaz" : "Write today", name: nil, others: [])
        }
        return Start(label: (tr ? "Bugünü yaz: " : "Write today: ") + next, name: next, others: Array(rotation.dropFirst()))
    }

    /// The lifts written in a session, a line each.
    public static func lines(_ s: LiftLog.Session, log: LiftLog, _ lang: Language) -> [LiftPage.Fact] {
        s.written.compactMap { e in log.lift(e.lift).map { LiftPage.Fact(label: $0.name, value: LiftWords.entry(e, lang)) } }
    }
}

/// A lift's page: where the reps are in the lift's range, and what happens at the top.
public struct LiftPage: Sendable, Equatable {
    /// Sessions at one weight, oldest first: each the mean reps of its sets.
    public struct Run: Sendable, Equatable {
        public let weight: String
        public let values: [Double]
    }

    public struct Fact: Sendable, Equatable, Identifiable {
        public let label: String
        public let value: String
        public var id: String { label + value }

        public init(label: String, value: String) {
            self.label = label; self.value = value
        }
    }

    /// Sessions on the chart.
    public static let chartSessions = 12
    public static let pastSessions = 8

    public let name: String
    public let headline: String
    public let sentence: String?
    public let low: Int
    public let high: Int
    /// "5 tekrar", "8 tekrar".
    public let lowLabel: String
    public let highLabel: String
    public let runs: [Run]
    /// The newest session's reps, over the lens.
    public let lensLabel: String?
    public let facts: [Fact]
    public let pastTitle: String
    public let past: [Fact]
    /// The chart in a sentence, for VoiceOver.
    public let spoken: String

    public init(_ lift: LiftLog.Lift, log: LiftLog, todayStart: Int, _ lang: Language) {
        let tr = lang == .tr
        name = lift.name
        low = lift.low
        high = lift.high
        lowLabel = tr ? "\(lift.low) tekrar" : "\(lift.low) reps"
        highLabel = tr ? "\(lift.high) tekrar" : "\(lift.high) reps"
        pastTitle = tr ? "Son antrenmanlar" : "Recent sessions"
        let history = log.history(of: lift.id)
        past = history.suffix(Self.pastSessions).reversed().map { Fact(label: LiftWords.date($0.time, lang), value: LiftWords.entry($0.entry, lang)) }
        // Sessions in a row at one weight make a run.
        var grouped: [(weight: Double, items: [(time: Int, entry: LiftLog.Entry)])] = []
        for h in history {
            if let last = grouped.last, last.weight == h.entry.weight {
                grouped[grouped.count - 1].items.append(h)
            } else {
                grouped.append((h.entry.weight, [h]))
            }
        }
        var shown: [Run] = [], left = Self.chartSessions
        for g in grouped.reversed() where left > 0 {
            let items = g.items.suffix(left)
            left -= items.count
            shown.insert(Run(weight: LiftWords.weight(g.weight, lang) + " kg",
                             values: items.map { Double($0.entry.reps.reduce(0, +)) / Double(max($0.entry.reps.count, 1)) }), at: 0)
        }
        runs = shown
        var rows = [Fact(label: tr ? "Aralık" : "Range",
                         value: tr ? "\(lift.sets) set, \(lift.low)–\(lift.high) tekrar"
                                   : "\(lift.sets) set\(lift.sets == 1 ? "" : "s"), \(lift.low)–\(lift.high) reps")]
        guard let newest = history.last, let run = grouped.last else {
            headline = tr ? "Henüz yazılmadı" : "Not written yet"
            sentence = nil
            lensLabel = nil
            facts = rows
            spoken = tr ? "\(lift.name): henüz yazılmadı." : "\(lift.name): not written yet."
            return
        }
        let n = run.items.count
        rows.append(Fact(label: tr ? "Bu ağırlıkta" : "At this weight",
                         value: tr ? "\(n) antrenman, \(Format.sinceTurkish(run.items[0].time)) beri"
                                   : "\(n) session\(n == 1 ? "" : "s"), since \(Format.monthDay(run.items[0].time))"))
        if grouped.count > 1, let before = grouped[grouped.count - 2].items.last {
            rows.append(Fact(label: tr ? "Önceki ağırlık" : "Previous weight", value: LiftWords.entry(before.entry, lang)))
        }
        facts = rows
        lensLabel = LiftWords.reps(newest.entry.reps)
        let w = LiftWords.weight(newest.entry.weight, lang), next = LiftWords.weight(newest.entry.weight + lift.step, lang)
        let today = newest.time >= todayStart
        let lead = today ? (tr ? "Bugün" : "Today") : (tr ? "Son sefer, \(LiftWords.date(newest.time, lang)):" : "Last time, \(LiftWords.date(newest.time, lang)):")
        let done = tr ? "\(lead) \(w) kg’da \(LiftWords.reps(newest.entry.reps))" : "\(lead) \(LiftWords.reps(newest.entry.reps)) at \(w) kg"
        if LiftLog.atTop(lift, newest.entry) {
            headline = tr ? "Sıra \(next) kg’da" : "Next up: \(next) kg"
            sentence = tr ? "\(done): her set tepede. Sıradaki antrenman \(next) kg’da, \(lift.low) tekrardan başlar."
                          : "\(done): every set at the top. Next time it is \(next) kg, starting from \(lift.low) reps."
        } else {
            let missing = LiftLog.toTop(lift, newest.entry)
            let word = Words.count(missing, lang)
            headline = tr ? "Tepeye \(word) tekrar kaldı" : "\(word.prefix(1).uppercased() + word.dropFirst()) rep\(missing == 1 ? "" : "s") to the top"
            sentence = tr ? "\(done). Her sette \(lift.high) tekrara varınca sıra \(next) kg’da."
                          : "\(done). Once every set reaches \(lift.high), it is \(next) kg."
        }
        spoken = tr ? "\(lift.name): \(headline). \(sentence ?? "")" : "\(lift.name): \(headline). \(sentence ?? "")"
    }
}

/// The lifts in a list, the one written most recently first.
public struct LiftList: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public let id: Int
        public let name: String
        /// "60 kg × 7 · 7 · 6".
        public let last: String
        /// "14 Aralık".
        public let when: String
    }

    public let rows: [Row]

    public init(_ log: LiftLog, _ lang: Language) {
        rows = log.lifts.compactMap { l -> (Int, Row)? in
            guard let last = log.last(of: l.id) else { return nil }
            return (last.time, Row(id: l.id, name: l.name, last: LiftWords.entry(last.entry, lang), when: LiftWords.date(last.time, lang)))
        }
        .sorted { $0.0 > $1.0 }.map(\.1)
    }
}

/// A workout's heart rate from its samples: the curve, and the minutes in each of five zones. The zones are tenths
/// of the person's highest heart rate, from half of it up; the page says so.
public struct WorkoutCurve: Sendable, Equatable {
    public struct Zone: Sendable, Equatable, Identifiable {
        public let id: Int
        /// "1. bölge" / "Zone 1".
        public let name: String
        /// "96–114".
        public let range: String
        /// "31 dk" / "31 min".
        public let minutes: String
        /// Against the longest zone, 0…1.
        public let share: Double
    }

    /// Share of the workout (0…1) and of the chart's height (0 bottom … 1 top).
    public let points: [[Double]]
    public let low: String
    public let high: String
    public let from: String
    public let to: String
    public let title: String
    public let zonesTitle: String
    public let zonesNote: String
    public let zones: [Zone]
    public let spoken: String

    /// Points on the curve.
    static let buckets = 90
    /// A reading stands for the time until the next one, but never longer than this.
    static let longestGap = 30.0

    /// Nil with too few readings to draw.
    public init?(_ w: RawData.WorkoutRecord, samples: [RawData.HeartRate], hrMax: Double, _ lang: Language) {
        let tr = lang == .tr
        let inside = samples.filter { $0.time >= w.start && $0.time <= w.end && $0.bpm.isFinite && $0.bpm > 20 && $0.bpm < 260 }
            .sorted { $0.time < $1.time }
        let length = Double(w.end - w.start)
        guard inside.count >= 8, length > 0 else { return nil }
        // The curve: the median of each stretch of the workout.
        var raw: [(x: Double, bpm: Double)] = []
        for b in 0..<Self.buckets {
            let t0 = Double(w.start) + length * Double(b) / Double(Self.buckets), t1 = t0 + length / Double(Self.buckets)
            let values = inside.filter { Double($0.time) >= t0 && Double($0.time) < t1 }.map(\.bpm).sorted()
            if !values.isEmpty { raw.append(((Double(b) + 0.5) / Double(Self.buckets), values[values.count / 2])) }
        }
        // The chart runs from the lowest reading to the highest, so its two labels are the workout's own; the
        // curve's medians stay inside them.
        let lo = inside.map(\.bpm).min() ?? 0, hi = max(inside.map(\.bpm).max() ?? 1, lo + 1)
        points = raw.map { [$0.x, ($0.bpm - lo) / (hi - lo)] }
        low = Format.number(lo, lang)
        high = Format.number(hi, lang)
        from = Format.clock(w.start)
        to = Format.clock(w.end)
        title = tr ? "Nabız" : "Heart rate"
        zonesTitle = tr ? "Nabız bölgelerinde geçen süre" : "Time in heart-rate zones"
        // Minutes in each zone: a reading counts until the next one.
        let top = hrMax.isFinite && hrMax > 60 ? hrMax : 190
        let bounds = [0.5, 0.6, 0.7, 0.8, 0.9].map { ($0 * top).rounded() }
        var minutes = [Double](repeating: 0, count: 5)
        for (i, s) in inside.enumerated() {
            let until = i + 1 < inside.count ? Double(inside[i + 1].time) : Double(w.end)
            let held = min(max(until - Double(s.time), 0), Self.longestGap) / 60
            if let z = bounds.lastIndex(where: { s.bpm >= $0 }) { minutes[z] += held }
        }
        let longest = max(minutes.max() ?? 0, 1e-9)
        zones = (0..<5).map { z in
            let range = z < 4 ? "\(Format.number(bounds[z], lang))–\(Format.number(bounds[z + 1] - 1, lang))" : "\(Format.number(bounds[z], lang))+"
            return Zone(id: z + 1, name: tr ? "\(z + 1). bölge" : "Zone \(z + 1)", range: range,
                        minutes: Format.number(minutes[z], lang) + (tr ? " dk" : " min"), share: minutes[z] / longest)
        }
        zonesNote = tr ? "Bölgeler en yüksek nabzının (\(Format.number(top, lang))) onda birlik dilimleri, yarısından başlayarak. Apple’ın bölgeleri farklı hesaplanır."
                       : "The zones are tenths of your highest heart rate (\(Format.number(top, lang))), from half of it up. Apple works its zones out differently."
        spoken = tr ? "Nabız \(from) ile \(to) arasında \(low) ile \(high) atım arasında."
                    : "Heart rate between \(low) and \(high) bpm from \(from) to \(to)."
    }
}
