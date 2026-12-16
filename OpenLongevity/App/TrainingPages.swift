import Engine
import Presentation
import SwiftUI
import Sync

/// A page pushed from the Training tab: the system back button, a quiet line, the title in the serif.
struct TrainingFrame<Content: View>: View {
    let kicker: String?
    let title: String
    let subtitle: String?
    @ViewBuilder let content: () -> Content
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    if let kicker { Text(kicker).scaledFont(13).foregroundStyle(Theme.secondary) }
                    Text(title).scaledFont(34, design: .serif).foregroundStyle(Theme.label)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary).padding(.top, 2)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 4)
                content()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollPosition($position)
        .task {
            // The README's pictures of a page's lower part.
            if let y = ScreenshotMode.scroll {
                try? await Task.sleep(for: .seconds(4))
                position.scrollTo(y: y)
            }
        }
        .background(ScreenBackground())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        // The tab's own page hides the bar; this page keeps it for the back button and the swipe back.
        .toolbar(.visible, for: .navigationBar)
    }
}

/// Label on the left, value on the right, a hairline over each: a lift's facts, a session's lifts.
struct FactLines: View {
    let facts: [LiftPage.Fact]
    var closed = false

    var body: some View {
        VStack(spacing: 0) {
            ForEach(facts) { f in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(f.label).scaledFont(16).foregroundStyle(Theme.label)
                    Spacer(minLength: 8)
                    Text(f.value).scaledFont(16, .light).monospacedDigit().foregroundStyle(Theme.label)
                        .multilineTextAlignment(.trailing)
                }
                .frame(minHeight: 44)
                .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
        }
        .overlay(alignment: .bottom) { if closed { Rectangle().fill(Theme.hair).frame(height: 1) } }
    }
}

/// A workout from Health: its numbers, its heart rate, the minutes in each zone, and the lifts written that day.
/// With `workout` nil: lifts written on a day with no workout.
struct WorkoutPageView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lifts: LiftStore
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss
    let workout: String?
    let session: Int?
    @State private var curve: WorkoutCurve?
    @State private var looked = false
    @State private var draft: LogDraft?

    var body: some View {
        let lang = model.lang
        let page = model.board?.training
        let index = page?.workouts.firstIndex { $0.id == workout }
        let w = index.flatMap { page?.workouts[$0] }
        let written = self.written(page, index)
        let named = written.flatMap { $0.name.isEmpty ? nil : $0.name }
        TrainingFrame(kicker: named == nil ? nil : w?.name,
                      title: named ?? w?.name ?? (model.tr ? "Antrenman" : "Workout"),
                      subtitle: w?.dateLine ?? written.map { Format.dateTime($0.time, lang) }) {
            if let w, let page {
                LazyVGrid(columns: flexibleColumns(4, spacing: 8, typeSize), spacing: 8) {
                    ForEach(page.facts(w, lang)) { f in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.value).scaledFont(22, .light).monospacedDigit().foregroundStyle(Theme.label)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text(f.label).scaledFont(12).foregroundStyle(Theme.secondary).lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
                        .background(Theme.card2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                        .accessibilityElement(children: .combine)
                    }
                }
                if let curve {
                    DesignCard {
                        Caption(text: curve.title)
                        WorkoutCurveView(curve: curve, unit: Words.bpm(lang)).frame(height: 150).padding(.top, 10)
                    }
                    DesignCard {
                        Caption(text: curve.zonesTitle)
                        VStack(spacing: 10) {
                            ForEach(curve.zones) { z in ZoneLine(zone: z) }
                        }
                        .padding(.top, 12)
                        Note(text: curve.zonesNote).padding(.top, 12)
                    }
                } else if looked {
                    Note(text: TrainingPage.noCurve(lang)).padding(.horizontal, 4)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
                }
            }
            if let written {
                HStack(alignment: .firstTextBaseline) {
                    Text(LiftWords.written(lang)).scaledFont(27, design: .serif).foregroundStyle(Theme.label)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(LiftWords.edit(lang)) { draft = LogDraft(editing: written, log: lifts.log) }
                        .scaledFont(15, .semibold).foregroundStyle(Theme.accentText)
                        .frame(minHeight: 44)
                }
                .padding(.top, 18)
                .padding(.horizontal, 4)
                FactLines(facts: TrainingPage.lines(written, log: lifts.log, lang), closed: true).padding(.horizontal, 4)
            } else if let w, lifts.ready {
                Button {
                    // Written for this workout: inside its time, so the two stay together.
                    draft = LogDraft(new: "", log: lifts.log, now: w.record.start + 60)
                } label: {
                    Label(TrainingPage.writeThis(lang), systemImage: "square.and.pencil")
                        .scaledFont(16, .semibold).foregroundStyle(Theme.label)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
        }
        .task(id: workout) {
            guard let w else { return }
            let samples = await model.heartRate(of: w.record)
            let top = page?.hrMax ?? 0
            curve = await Task.detached(priority: .userInitiated) { WorkoutCurve(w.record, samples: samples, hrMax: top, lang) }.value
            looked = true
        }
        .fullScreenCover(item: $draft) { d in
            LogView(draft: d).environmentObject(model).environmentObject(lifts)
        }
        // A page opened for written lifts alone has nothing left to show once they are deleted.
        .onChange(of: lifts.log.sessions.count) { _, _ in
            if let session, !lifts.log.sessions.contains(where: { $0.id == session }) { dismiss() }
        }
    }

    /// The session that belongs to this workout, or the one this page was opened for.
    func written(_ page: TrainingPage?, _ index: Int?) -> LiftLog.Session? {
        let log = lifts.log
        if let session { return log.sessions.first { $0.id == session } }
        guard let page, let index else { return nil }
        let links = log.links(page.workouts.map(\.record))
        return log.sessions.first { links[$0.id] == index }
    }
}

/// A workout's heart rate: the curve, its lowest and highest at the left, the clock under its ends.
struct WorkoutCurveView: View {
    let curve: WorkoutCurve
    let unit: String

    var body: some View {
        GeometryReader { g in
            let left = 30.0, w = Double(g.size.width) - left, h = Double(g.size.height) - 20
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Theme.hair).frame(width: w, height: 1).offset(x: left, y: 4)
                Rectangle().fill(Theme.hair).frame(width: w, height: 1).offset(x: left, y: h - 4)
                Path { p in
                    for (i, pt) in curve.points.enumerated() where pt.count == 2 {
                        let q = CGPoint(x: left + min(max(pt[0], 0), 1) * w, y: 4 + (1 - min(max(pt[1], 0), 1)) * (h - 8))
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                }
                .stroke(Theme.mark, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                Text(curve.high).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary).fixedSize()
                    .position(x: 12, y: 4)
                Text(curve.low).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary).fixedSize()
                    .position(x: 12, y: h - 4)
                Text(curve.from).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary).fixedSize()
                    .position(x: left + 16, y: h + 12)
                Text(curve.to).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary).fixedSize()
                    .position(x: left + w - 16, y: h + 12)
            }
        }
        .chartTextLimit()
        .accessibilityElement()
        .accessibilityLabel(curve.title)
        .accessibilityValue(curve.spoken)
    }
}

struct ZoneLine: View {
    let zone: WorkoutCurve.Zone
    /// The harder the zone, the stronger its bar; the easiest is still plainly there.
    static let strength = [0.38, 0.52, 0.68, 0.84, 1.0]

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(zone.name).scaledFont(14).foregroundStyle(Theme.label)
                Text(zone.range).scaledFont(11).monospacedDigit().foregroundStyle(Theme.secondary)
            }
            .frame(width: 82, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track).frame(height: 2)
                    if zone.share > 0 {
                        Capsule().fill(Theme.mark.opacity(Self.strength[min(max(zone.id - 1, 0), 4)]))
                            .frame(width: max(min(max(zone.share, 0), 1) * Double(g.size.width), 4), height: 7)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            }
            .frame(height: 20)
            Text(zone.minutes).scaledFont(15, .light).monospacedDigit().foregroundStyle(Theme.label)
                .frame(width: 64, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every lift that was written, the newest first.
struct LiftListView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lifts: LiftStore

    var body: some View {
        let lang = model.lang
        let list = LiftList(lifts.log, lang)
        TrainingFrame(kicker: nil, title: LiftWords.lifts(lang), subtitle: LiftWords.liftCount(list.rows.count, lang)) {
            VStack(spacing: 0) {
                ForEach(list.rows) { row in
                    NavigationLink(value: TrainingRoute.lift(row.id)) {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.name).scaledFont(17, .semibold).foregroundStyle(Theme.label)
                                Text(row.when).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                            }
                            Spacer(minLength: 8)
                            Text(row.last).scaledFont(16, .light).monospacedDigit().foregroundStyle(Theme.label)
                            Image(systemName: "chevron.right").scaledFont(13, .semibold).foregroundStyle(Theme.secondary.opacity(0.7))
                        }
                        .padding(.vertical, 12)
                        .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 1) }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
        }
    }
}

/// A lift: its reps on the band of its range, what is left to the top, and the last sessions.
struct LiftPageView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lifts: LiftStore
    let lift: Int
    @State private var editing = false

    var body: some View {
        let lang = model.lang
        if let l = lifts.log.lift(lift) {
            let page = LiftPage(l, log: lifts.log, todayStart: LocalTime.midnight(Date()), lang)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !page.runs.isEmpty {
                        LiftChart(page: page).frame(height: 250)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(page.name).scaledFont(13).foregroundStyle(Theme.secondary)
                        Text(page.headline).scaledFont(30, design: .serif).foregroundStyle(Theme.label)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                            .accessibilityAddTraits(.isHeader)
                        if let sentence = page.sentence {
                            Text(sentence).scaledFont(15).lineSpacing(2).foregroundStyle(Theme.soft)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 8)
                        }
                        FactLines(facts: page.facts).padding(.top, 16)
                        if !page.past.isEmpty {
                            Text(page.pastTitle).scaledFont(13).foregroundStyle(Theme.secondary).padding(.top, 18).padding(.bottom, 4)
                            FactLines(facts: page.past, closed: true)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, page.runs.isEmpty ? 12 : 0)
                    .padding(.bottom, 32)
                }
            }
            .background(ScreenBackground())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(LiftWords.edit(lang)) { editing = true }
                }
            }
            .sheet(isPresented: $editing) {
                LiftForm(lift: l, taken: []) { _ in }
                    .environmentObject(model).environmentObject(lifts)
                    .presentationDetents([.medium, .large])
            }
        } else {
            ProgressView()
        }
    }
}

/// The lift's sessions against its rep range: the band is the range, each run of sessions at one weight a trail
/// that climbs it, the newest session under the lens.
struct LiftChart: View {
    let page: LiftPage

    var body: some View {
        GeometryReader { g in
            let w = Double(g.size.width), h = Double(g.size.height)
            // The range's two ends, and what one rep is worth.
            let top = h * 0.385, bottom = h * 0.61
            let span = Double(max(page.high - page.low, 1))
            let rep = (bottom - top) / span
            let count = page.runs.reduce(0) { $0 + $1.values.count }
            let x0 = 34.0, x1 = max(w - 54, x0 + 1)
            let x = { (k: Int) -> Double in count > 1 ? x0 + (x1 - x0) * Double(k) / Double(count - 1) : x1 }
            let y = { (v: Double) -> Double in
                bottom - (min(max(v, Double(page.low) - 1.6), Double(page.high) + 1.6) - Double(page.low)) * rep
            }
            let starts = page.runs.indices.map { r in page.runs[..<r].reduce(0) { $0 + $1.values.count } }
            ZStack(alignment: .topLeading) {
                // The band: light over the range, fading above and below it.
                Rectangle()
                    .fill(LinearGradient(stops: [.init(color: Theme.usual.opacity(0), location: 0),
                                                 .init(color: Theme.usual.opacity(0.07), location: 0.216),
                                                 .init(color: Theme.usual.opacity(0.25), location: 0.295),
                                                 .init(color: Theme.usual.opacity(0.36), location: 0.5),
                                                 .init(color: Theme.usual.opacity(0.25), location: 0.705),
                                                 .init(color: Theme.usual.opacity(0.07), location: 0.784),
                                                 .init(color: Theme.usual.opacity(0), location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: w, height: (bottom - top) * 2.47)
                    .offset(y: (top + bottom) / 2 - (bottom - top) * 1.235)
                Text(page.highLabel).font(.system(size: 11)).foregroundStyle(Theme.secondary).fixedSize()
                    .offset(x: 20, y: top - 20)
                Text(page.lowLabel).font(.system(size: 11)).foregroundStyle(Theme.secondary).fixedSize()
                    .offset(x: 20, y: bottom + 12)
                ForEach(page.runs.indices, id: \.self) { r in
                    let run = page.runs[r], first = starts[r]
                    // Where the weight went up.
                    if r > 0 {
                        Path { p in
                            let lx = (x(first - 1) + x(first)) / 2
                            p.move(to: CGPoint(x: lx, y: top - 22))
                            p.addLine(to: CGPoint(x: lx, y: bottom + 37))
                        }
                        .stroke(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    }
                    Path { p in
                        for (k, v) in run.values.enumerated() {
                            let q = CGPoint(x: x(first + k), y: y(v))
                            if k == 0 {
                                p.move(to: q)
                            } else {
                                let before = CGPoint(x: x(first + k - 1), y: y(run.values[k - 1]))
                                let dx = (q.x - before.x) / 2
                                p.addCurve(to: q, control1: CGPoint(x: before.x + dx, y: before.y), control2: CGPoint(x: q.x - dx, y: q.y))
                            }
                        }
                    }
                    .stroke(Color.white.opacity(0.88), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    ForEach(run.values.indices, id: \.self) { k in
                        Circle().fill(Color.white.opacity(0.6)).frame(width: 3.6, height: 3.6)
                            .position(x: x(first + k), y: y(run.values[k]))
                    }
                    Text(run.weight).font(.system(size: 11)).monospacedDigit()
                        .foregroundStyle(r == page.runs.count - 1 ? Theme.soft : Theme.secondary).fixedSize()
                        .position(x: min(max((x(first) + x(first + run.values.count - 1)) / 2, 30), w - 30), y: bottom + 63)
                }
                // The newest session under the lens.
                if let last = page.runs.last?.values.last {
                    let c = CGPoint(x: x(count - 1), y: y(last))
                    Circle()
                        .fill(RadialGradient(colors: [Color.white.opacity(0.26), Color.white.opacity(0.05)],
                                             center: UnitPoint(x: 0.38, y: 0.32), startRadius: 0, endRadius: 34))
                        .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1.2))
                        .frame(width: 42, height: 42)
                        .position(c)
                    Circle().fill(Color.white).frame(width: 7.2, height: 7.2).position(c)
                    if let label = page.lensLabel {
                        Text(label).font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.soft).fixedSize()
                            .position(x: min(max(c.x, 40), w - 40), y: c.y - 32)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement()
        .accessibilityLabel(page.spoken)
    }
}
