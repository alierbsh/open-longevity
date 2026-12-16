import Engine
import Presentation
import SwiftUI
import Sync

/// Where the Training tab's rows lead.
enum TrainingRoute: Hashable {
    /// A workout from Health, by its id.
    case workout(String)
    /// Lifts written on a day with no workout.
    case session(Int)
    case lifts
    case lift(Int)
}

/// Training: the last eight weeks' load as the same scene as Today (the band is the usual week), a line for today,
/// the button that opens the lifting log, the workouts Health holds and the lifts written down.
struct TrainingView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lifts: LiftStore
    @State private var draft: LogDraft?
    @State private var all = false
    /// The README's pictures: the page to open over the tab.
    @State private var shot: TrainingRoute?

    /// Rows before "show all".
    static let shown = 6

    var body: some View {
        let page = model.board?.training
        Screen(page?.title ?? (model.tr ? "Antrenman" : "Training"), hero: page.map(hero)) {
            if let page {
                list(page)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
            }
        }
        .fullScreenCover(item: $draft) { d in
            LogView(draft: d).environmentObject(model).environmentObject(lifts)
        }
        #if DEBUG
        .task { await picture() }
        #endif
    }

    func hero(_ page: TrainingPage) -> (CGSize) -> AnyView {
        let lang = model.lang
        return { size in AnyView(TrainingHero(page: page, lang: lang, size: size)) }
    }

    @ViewBuilder func list(_ page: TrainingPage) -> some View {
        let lang = model.lang
        let log = lifts.log
        let rows = page.rows(log, lang)
        let start = page.start(log, now: LocalTime.seconds(Date()), lang)
        let written = LiftList(log, lang)
        VStack(alignment: .leading, spacing: 0) {
            TodayLineView(line: page.today).padding(.top, 16)
            StartRow(start: start, lang: lang, more: !log.sessions.isEmpty) { open($0) }
                .disabled(!lifts.ready)
                .padding(.top, 14)
            if log.sessions.isEmpty {
                Note(text: LiftWords.noLifts(lang)).padding(.top, 12).padding(.horizontal, 4)
            }
            if lifts.setAside { Note(text: TrainingPage.setAside(lang)).padding(.top, 12).padding(.horizontal, 4) }
            if lifts.notSaved {
                Label(TrainingPage.notSaved(lang), systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(13).foregroundStyle(Theme.attentionText).padding(.top, 12).padding(.horizontal, 4)
            }
            SectionTitle(title: page.workoutsTitle)
            if rows.isEmpty { Note(text: page.noWorkouts) }
            ForEach(all ? rows : Array(rows.prefix(Self.shown))) { row in
                NavigationLink(value: Self.route(row)) { TrainingRowView(row: row) }
            }
            if !all, rows.count > Self.shown {
                Button { withAnimation(.easeInOut(duration: 0.25)) { all = true } } label: {
                    Text(LiftWords.showAll(rows.count, lang))
                        .scaledFont(15, .semibold).foregroundStyle(Theme.soft)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 1) }
                        .contentShape(Rectangle())
                }
            }
            if !written.rows.isEmpty {
                NavigationLink(value: TrainingRoute.lifts) {
                    HStack(spacing: 10) {
                        Text(LiftWords.lifts(lang)).scaledFont(27, design: .serif).foregroundStyle(Theme.label)
                        Spacer(minLength: 8)
                        Text(LiftWords.liftCount(written.rows.count, lang)).scaledFont(15).foregroundStyle(Theme.secondary)
                        Image(systemName: "chevron.right").scaledFont(13, .semibold).foregroundStyle(Theme.secondary.opacity(0.7))
                    }
                    .padding(.top, 30)
                    .padding(.bottom, 8)
                    .contentShape(Rectangle())
                }
            }
        }
        .buttonStyle(.plain)
        .navigationDestination(for: TrainingRoute.self) { TrainingDestination(route: $0) }
        .navigationDestination(item: $shot) { TrainingDestination(route: $0) }
    }

    static func route(_ row: TrainingPage.Row) -> TrainingRoute {
        if let w = row.workout { return .workout(w.id) }
        return .session(row.session ?? 0)
    }

    /// Opens the log on a day's name (nil: a day that is new).
    func open(_ name: String?) {
        guard lifts.ready else { return }
        draft = LogDraft(new: name ?? "", log: lifts.log, now: LocalTime.seconds(Date()))
    }

    #if DEBUG
    /// The Screenshots workflow: the log half written, a lift's page, a workout's page.
    private func picture() async {
        guard let screen = ScreenshotMode.screen, ["trainlog", "lift", "workout"].contains(screen) else { return }
        while (model.board?.training == nil || !lifts.ready) && !Task.isCancelled { try? await Task.sleep(for: .seconds(0.5)) }
        try? await Task.sleep(for: .seconds(1))
        guard let page = model.board?.training else { return }
        let log = lifts.log
        switch screen {
        case "trainlog":
            let start = page.start(log, now: LocalTime.seconds(Date()), model.lang)
            var d = LogDraft(new: start.name ?? "", log: log, now: LocalTime.seconds(Date()))
            if !d.items.isEmpty, d.items[0].hints.count > 1 {
                d.items[0].write(d.items[0].hints[0] + 1)
                d.items[0].write(d.items[0].hints[1])
            }
            draft = d
        case "lift":
            if let first = log.lifts.first { shot = .lift(first.id) }
        default:
            if let row = page.rows(log, model.lang).first(where: { $0.session != nil && $0.workout != nil }) { shot = Self.route(row) }
        }
    }
    #endif
}

struct TrainingDestination: View {
    let route: TrainingRoute

    var body: some View {
        switch route {
        case .workout(let id): WorkoutPageView(workout: id, session: nil)
        case .session(let id): WorkoutPageView(workout: nil, session: id)
        case .lifts: LiftListView()
        case .lift(let id): LiftPageView(lift: id)
        }
    }
}

/// Eight weeks of the 7-day load on the band of the usual week; the lens reads a day.
struct TrainingHero: View {
    @Environment(\.sceneTop) private var sceneTop
    @EnvironmentObject var model: AppModel
    let page: TrainingPage
    let lang: Language
    let size: CGSize
    @State private var motion = SceneMotion()
    @State private var dragX: Double?
    /// Where the lens was left; nil: on today.
    @State private var rest: Double?
    @State private var grab = 0.0

    var body: some View {
        let points = page.points
        let geo = SceneGeometry.days(size: size, points: points, dotted: false)
        let i = geo.index(dragX ?? rest ?? geo.right)
        let newest = i >= points.count - 1
        let ago = max(points.count - 1 - i, 0)
        let value = points.indices.contains(i) ? points[i].mean : nil
        let date = Format.dayMonth(page.todayStart - ago * 86_400, lang)
        let when = newest ? (model.tr ? "bugün" : "today") : (value.map { date + " · " + Format.number($0, lang) } ?? date)
        HorizonScene(size: size, curve: geo.curve, dots: geo.dots, dotRadius: 2.1, restX: rest ?? geo.right, dragX: dragX,
                     motion: motion) { lens, radius in
            let lx = Double(lens.x), ly = Double(lens.y), width = Double(size.width)
            // The band's name over its left end, and the first day under the trail.
            let centre = SceneGeometry.sample(geo.curve, 40, width: width, channel: 1)
            let half = SceneGeometry.sample(geo.curve, 40, width: width, channel: 2)
            if points.contains(where: { $0.low != nil }) {
                Text(page.bandLabel).font(.system(size: 12)).foregroundStyle(Theme.label.opacity(0.62)).fixedSize()
                    .opacity(min(max((lx - 170) / 45, 0), 1))
                    .offset(x: 20, y: max(centre - half - 24, sceneTop + 4))
                    .allowsHitTesting(false)
            }
            if points.count > 1 {
                Text(Format.dayMonth(page.todayStart - (points.count - 1) * 86_400, lang)).font(.system(size: 12)).monospacedDigit()
                    .foregroundStyle(Theme.label.opacity(0.6)).fixedSize()
                    .offset(x: 20, y: geo.bottom + 14)
                    .allowsHitTesting(false)
            }
            // A touch on the trail brings the lens to that day.
            Color.clear.contentShape(Rectangle())
                .frame(width: size.width, height: max(geo.bottom - 40, 60))
                .position(x: size.width / 2, y: 70 + max(geo.bottom - 40, 60) / 2)
                .onTapGesture(coordinateSpace: .named("training")) { p in rest = min(max(Double(p.x), 14), geo.right) }
                .accessibilityHidden(true)
            LensLabel(text: when, lens: lens, radius: radius, width: width,
                      under: motion.turn(LensLabel.crowded(ly, top: sceneTop - 10)))
            Circle().fill(Color.white.opacity(0.001))
                .frame(width: 96, height: 96)
                .contentShape(Circle())
                .position(lens)
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("training"))
                    .onChanged { g in
                        if dragX == nil { grab = Double(g.startLocation.x) - lx }
                        dragX = min(max(Double(g.location.x) - grab, 14), geo.right)
                    }
                    .onEnded { _ in
                        rest = dragX
                        dragX = nil
                    })
                .accessibilityElement()
                .accessibilityLabel(page.kicker)
                .accessibilityValue(when)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: rest = geo.x(min(i + 1, points.count - 1))
                    case .decrement: rest = geo.x(max(i - 1, 0))
                    @unknown default: break
                    }
                }
        }
        .overlay(alignment: .bottom) {
            HeroWords(kicker: page.kicker, headline: page.headline, sentence: page.sentence, headlineSize: 36)
        }
        .coordinateSpace(.named("training"))
        .clipped()
        .sensoryFeedback(.selection, trigger: i)
    }
}

/// Today in two observations side by side, and what they say together.
struct TodayLineView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let line: TrainingPage.TodayLine

    var body: some View {
        DesignCard {
            Caption(text: line.title)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                                      : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                observation(line.nightLabel, line.nightWord, line.nightSide)
                observation(line.weekLabel, line.weekWord, line.weekSide)
            }
            .padding(.top, 10)
            if let sentence = line.sentence {
                Text(sentence).scaledFont(15).lineSpacing(2).foregroundStyle(Theme.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
        .accessibilityElement(children: .combine)
    }

    func observation(_ label: String, _ word: String, _ side: Int?) -> some View {
        let color = Theme.state(side)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).scaledFont(17, .semibold).foregroundStyle(Theme.label)
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                StateMark(side: side).fill(color).frame(width: 9, height: 9)
                Text(word).scaledFont(14).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The button that opens the log on the day that comes next, and beside it the other days.
struct StartRow: View {
    let start: TrainingPage.Start
    let lang: Language
    let more: Bool
    let open: (String?) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button { open(start.name) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.pencil")
                    Text(start.label).lineLimit(1).minimumScaleFactor(0.75)
                }
                .scaledFont(16, .semibold)
                .foregroundStyle(Theme.night)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.label, in: Capsule())
                .contentShape(Capsule())
            }
            if more {
                Menu {
                    ForEach(start.others, id: \.self) { name in
                        Button(name) { open(name) }
                    }
                    Button { open(nil) } label: { Label(LiftWords.newDay(lang), systemImage: "plus") }
                } label: {
                    Image(systemName: "ellipsis")
                        .scaledFont(17, .medium)
                        .foregroundStyle(Theme.label)
                        .frame(width: 52, height: 52)
                        .background(Color.white.opacity(0.08), in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                        .contentShape(Circle())
                }
                .accessibilityLabel(LiftWords.otherDay(lang))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

struct TrainingRowView: View {
    let row: TrainingPage.Row

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).scaledFont(17, .semibold).foregroundStyle(Theme.label)
                Text(row.meta).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                if let minutes = row.minutes {
                    Text(minutes).scaledFont(17, .light).monospacedDigit().foregroundStyle(Theme.label)
                }
                if let load = row.load {
                    Text(load).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                }
            }
            .fixedSize()
            Image(systemName: "chevron.right").scaledFont(13, .semibold).foregroundStyle(Theme.secondary.opacity(0.7))
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hair).frame(height: 1) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
        .accessibilityAddTraits(.isButton)
    }
}
