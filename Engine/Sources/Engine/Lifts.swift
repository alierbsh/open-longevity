import Foundation

/// The lifting log: what the person writes down themselves, and the only data here that Health cannot give back.
/// A lift has one weight in a session and the reps of each set. Progress is double progression: the reps climb
/// through the lift's range at one weight; once every set is at the top the weight goes up a step and the reps
/// start again from the bottom. Sessions that share a name ("Push") share their lifts: the next one opens with
/// the lifts of the last.
public struct LiftLog: Sendable, Codable, Equatable {
    public struct Lift: Sendable, Codable, Equatable, Identifiable {
        public var id: Int
        public var name: String
        /// The rep range: bottom and top.
        public var low: Int
        public var high: Int
        public var sets: Int
        /// What the weight goes up by, in kg.
        public var step: Double

        public init(id: Int, name: String, low: Int, high: Int, sets: Int, step: Double = LiftLog.defaultStep) {
            self.id = id; self.name = name; self.low = low; self.high = high; self.sets = sets; self.step = step
        }
    }

    /// A lift in a session. No reps: the lift belongs to the day but was not written this time.
    public struct Entry: Sendable, Codable, Equatable {
        public var lift: Int
        /// kg.
        public var weight: Double
        public var reps: [Int]

        public init(lift: Int, weight: Double, reps: [Int]) {
            self.lift = lift; self.weight = weight; self.reps = reps
        }
    }

    public struct Session: Sendable, Codable, Equatable, Identifiable {
        public var id: Int
        /// When it was written, on the engine's clock (local seconds).
        public var time: Int
        /// What the person calls the day: "Push", "Legs".
        public var name: String
        public var entries: [Entry]

        public init(id: Int, time: Int, name: String, entries: [Entry]) {
            self.id = id; self.time = time; self.name = name; self.entries = entries
        }

        /// The lifts that were written.
        public var written: [Entry] { entries.filter { !$0.reps.isEmpty } }
    }

    /// What a lift opens with next time.
    public struct Plan: Sendable, Equatable {
        public let weight: Double
        /// A rep count for each set: last time's, or the bottom of the range after the weight went up.
        public let reps: [Int]
        /// Every set reached the top last time: the weight is a step up.
        public let raised: Bool
    }

    public static let defaultStep = 2.5
    /// A name's sessions count for "what comes next" this long after the last of them.
    public static let rotationDays = 42
    /// What a hand-written or edited file may hold: more than a lifetime of sessions is a damaged file.
    static let limits = (lifts: 500, sessions: 20_000, sets: 20, reps: 200, weight: 1000.0)

    public var version = 1
    public var lifts: [Lift] = []
    /// Oldest first.
    public var sessions: [Session] = []

    public init() {}

    // MARK: reading

    public func lift(_ id: Int) -> Lift? { lifts.first { $0.id == id } }

    /// Every time the lift was written, oldest first.
    public func history(of lift: Int) -> [(time: Int, entry: Entry)] {
        sessions.flatMap { s in s.written.filter { $0.lift == lift }.map { (time: s.time, entry: $0) } }
    }

    /// The last time the lift was written (before `time`, when given).
    public func last(of lift: Int, before time: Int? = nil) -> (time: Int, entry: Entry)? {
        history(of: lift).last { time == nil || $0.time < time! }
    }

    /// Every set written and at the top of the range.
    public static func atTop(_ lift: Lift, _ entry: Entry) -> Bool {
        entry.reps.count >= max(lift.sets, 1) && entry.reps.allSatisfy { $0 >= lift.high }
    }

    /// Reps still missing before every set is at the top.
    public static func toTop(_ lift: Lift, _ entry: Entry) -> Int {
        (0..<max(lift.sets, 1)).reduce(0) { $0 + max(lift.high - (entry.reps.indices.contains($1) ? entry.reps[$1] : 0), 0) }
    }

    /// The weight and reps the lift opens with; nil before it was ever written.
    public func plan(for lift: Lift, before time: Int? = nil) -> Plan? {
        guard let last = last(of: lift.id, before: time)?.entry else { return nil }
        if Self.atTop(lift, last) {
            return Plan(weight: last.weight + lift.step, reps: [Int](repeating: lift.low, count: max(lift.sets, 1)), raised: true)
        }
        var reps = last.reps
        while reps.count < lift.sets { reps.append(reps.last ?? lift.low) }
        return Plan(weight: last.weight, reps: Array(reps.prefix(max(lift.sets, 1))), raised: false)
    }

    static func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    /// The newest session of a day's name.
    public func lastSession(named name: String, before time: Int? = nil) -> Session? {
        let k = Self.key(name)
        return sessions.last { Self.key($0.name) == k && (time == nil || $0.time < time!) }
    }

    /// The lifts a day opens with: those of its last session, in that order.
    public func template(_ name: String, before time: Int? = nil) -> [Lift] {
        lastSession(named: name, before: time)?.entries.compactMap { lift($0.lift) } ?? []
    }

    /// The days in use, the one written longest ago first: the first is what comes next in a rotation.
    public func rotation(now: Int) -> [String] {
        var newest: [String: (name: String, time: Int)] = [:]
        for s in sessions where !Self.key(s.name).isEmpty && now - s.time < Self.rotationDays * 86_400 {
            newest[Self.key(s.name)] = (s.name, s.time)
        }
        return newest.values.sorted { $0.time < $1.time }.map(\.name)
    }

    // MARK: writing

    /// The lift of that name (letter case aside), made if there is none.
    public mutating func lift(named name: String, low: Int, high: Int, sets: Int, step: Double = LiftLog.defaultStep) -> Lift {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let lo = min(max(min(low, high), 1), Self.limits.reps), hi = min(max(max(low, high), 1), Self.limits.reps)
        let count = min(max(sets, 1), Self.limits.sets)
        let by = step.isFinite && step > 0 ? min(step, 100) : Self.defaultStep
        if let i = lifts.firstIndex(where: { Self.key($0.name) == Self.key(clean) }) {
            lifts[i].low = lo; lifts[i].high = hi; lifts[i].sets = count; lifts[i].step = by
            return lifts[i]
        }
        let made = Lift(id: (lifts.map(\.id).max() ?? 0) + 1, name: clean, low: lo, high: hi, sets: count, step: by)
        lifts.append(made)
        return made
    }

    public var nextSessionID: Int { (sessions.map(\.id).max() ?? 0) + 1 }

    /// Adds the session, or replaces the one with its id.
    public mutating func save(_ session: Session) {
        sessions.removeAll { $0.id == session.id }
        sessions.append(session)
        sessions.sort { ($0.time, $0.id) < ($1.time, $1.id) }
    }

    public mutating func remove(session id: Int) {
        sessions.removeAll { $0.id == id }
    }

    /// The log as a file may give it back (edited by hand, cut short, from a newer version): nothing in it can
    /// stop the app. Values out of any sensible range are dropped, the rest is kept.
    public var repaired: LiftLog {
        var out = LiftLog()
        var seen = Set<Int>()
        for l in lifts.prefix(Self.limits.lifts) where seen.insert(l.id).inserted && !Self.key(l.name).isEmpty {
            let lo = min(max(min(l.low, l.high), 1), Self.limits.reps), hi = min(max(max(l.low, l.high), 1), Self.limits.reps)
            out.lifts.append(Lift(id: l.id, name: String(l.name.prefix(80)), low: lo, high: hi,
                                  sets: min(max(l.sets, 1), Self.limits.sets),
                                  step: l.step.isFinite && l.step > 0 ? min(l.step, 100) : Self.defaultStep))
        }
        var ids = Set<Int>()
        for s in sessions.prefix(Self.limits.sessions) where ids.insert(s.id).inserted {
            let entries = s.entries.prefix(Self.limits.lifts).compactMap { e -> Entry? in
                guard seen.contains(e.lift), e.weight.isFinite else { return nil }
                return Entry(lift: e.lift, weight: min(max(e.weight, 0), Self.limits.weight),
                             reps: e.reps.prefix(Self.limits.sets).map { min(max($0, 0), Self.limits.reps) })
            }
            out.sessions.append(Session(id: s.id, time: s.time, name: String(s.name.prefix(80)), entries: entries))
        }
        out.sessions.sort { ($0.time, $0.id) < ($1.time, $1.id) }
        return out
    }

    // MARK: the file

    /// Saves the log; on the phone readable only while it is unlocked, like Health itself.
    public func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(self)
        #if os(iOS) || os(watchOS) || os(visionOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    public static func load(from url: URL) throws -> LiftLog {
        try JSONDecoder().decode(LiftLog.self, from: Data(contentsOf: url)).repaired
    }
}

extension LiftLog {
    /// Which workout a session belongs to: one of the same day that the session was written during or within a
    /// few hours of; a strength workout before any other, then the nearest. Each workout takes one session.
    /// Returns, for each session id, the index of its workout in `workouts`.
    public func links(_ workouts: [RawData.WorkoutRecord]) -> [Int: Int] {
        var taken = Set<Int>(), out: [Int: Int] = [:]
        for s in sessions {
            let day = Self.floorDay(s.time)
            var best: (index: Int, strength: Bool, distance: Int)?
            for (i, w) in workouts.enumerated() where !taken.contains(i) && Self.floorDay(w.start) == day {
                guard s.time >= w.start - 3600, s.time <= w.end + 6 * 3600 else { continue }
                let distance = s.time < w.start ? w.start - s.time : (s.time > w.end ? s.time - w.end : 0)
                let strength = w.activity.hasSuffix("StrengthTraining")
                if best == nil || (strength && !best!.strength) || (strength == best!.strength && distance < best!.distance) {
                    best = (i, strength, distance)
                }
            }
            if let b = best {
                taken.insert(b.index)
                out[s.id] = b.index
            }
        }
        return out
    }

    static func floorDay(_ t: Int) -> Int { t >= 0 ? t / 86_400 : (t - 86_399) / 86_400 }
}

/// A session while it is being written: each lift with its weight and a place for each set. A set holds its
/// reps once they are written; until then it shows what the lift opens with (last time's reps).
public struct LogDraft: Sendable, Equatable, Identifiable {
    public struct Item: Sendable, Equatable, Identifiable {
        public var lift: LiftLog.Lift
        public var weight: Double
        public var reps: [Int?]
        /// What each set shows until it is written.
        public var hints: [Int]
        /// The weight opened a step above last time's.
        public var raised: Bool
        /// The last time the lift was written before this session.
        public var last: LiftLog.Entry?

        public var id: Int { lift.id }
        /// The set being written: the first without reps.
        public var active: Int? { reps.firstIndex { $0 == nil } }
        public var written: [Int] { reps.compactMap { $0 } }

        public mutating func write(_ n: Int) {
            guard let i = active else { return }
            reps[i] = n
        }

        /// A set's reps are taken back: it is the one being written again.
        public mutating func reopen(_ set: Int) {
            guard reps.indices.contains(set) else { return }
            reps[set] = nil
        }

        public mutating func step(_ direction: Int) {
            weight = min(max(((weight + Double(direction) * lift.step) * 100).rounded() / 100, 0), 1000)
        }
    }

    public var id: Int
    public var time: Int
    public var name: String
    public var items: [Item]
    /// The time of the day's session before this one.
    public var lastTime: Int?
    public var isNew: Bool

    /// A new session of the day `name`, opening with the lifts of that day's last session before `now` (a session
    /// may be written afterwards for an earlier workout: what came later does not count for it).
    public init(new name: String, log: LiftLog, now: Int) {
        id = log.nextSessionID
        time = now
        self.name = name
        isNew = true
        lastTime = log.lastSession(named: name, before: now)?.time
        items = log.template(name, before: now).map { Self.item($0, log: log, before: now, entry: nil) }
    }

    /// A session already in the log, to change.
    public init(editing s: LiftLog.Session, log: LiftLog) {
        id = s.id
        time = s.time
        name = s.name
        isNew = false
        lastTime = log.lastSession(named: s.name, before: s.time)?.time
        items = s.entries.compactMap { e in log.lift(e.lift).map { Self.item($0, log: log, before: s.time, entry: e) } }
    }

    static func item(_ lift: LiftLog.Lift, log: LiftLog, before: Int?, entry: LiftLog.Entry?) -> Item {
        let plan = log.plan(for: lift, before: before)
        let count = max(lift.sets, entry?.reps.count ?? 0, 1)
        var hints = plan?.reps ?? []
        while hints.count < count { hints.append(hints.last ?? lift.low) }
        var reps = [Int?](repeating: nil, count: count)
        if let entry { for (i, r) in entry.reps.enumerated() where i < count { reps[i] = r } }
        return Item(lift: lift, weight: entry?.weight ?? plan?.weight ?? 0, reps: reps, hints: hints,
                    raised: entry == nil && plan?.raised == true, last: log.last(of: lift.id, before: before)?.entry)
    }

    public mutating func add(_ lift: LiftLog.Lift, log: LiftLog) {
        guard !items.contains(where: { $0.lift.id == lift.id }) else { return }
        items.append(Self.item(lift, log: log, before: time, entry: nil))
    }

    public mutating func remove(_ lift: Int) {
        items.removeAll { $0.lift.id == lift }
    }

    /// Something was written: a session with nothing in it is not kept.
    public var hasReps: Bool { items.contains { !$0.written.isEmpty } }

    /// The session as the log keeps it: every lift of the day, with the sets that were written.
    public var session: LiftLog.Session {
        LiftLog.Session(id: id, time: time, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                        entries: items.map { LiftLog.Entry(lift: $0.lift.id, weight: $0.weight, reps: $0.written) })
    }
}
