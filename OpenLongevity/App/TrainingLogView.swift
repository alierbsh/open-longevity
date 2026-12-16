import Engine
import Presentation
import SwiftUI

/// The lifting log for one day: each lift a card with one weight and a tile for each set. The open card shows a
/// strip of numbers; a touch writes the reps of the set being written and moves to the next. Last time's weight
/// and reps are there before anything is touched.
struct LogView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lifts: LiftStore
    @Environment(\.dismiss) private var dismiss
    @State var draft: LogDraft
    /// The lift whose card is open; nil: the first with a set still to write.
    @State private var open: Int?
    @State private var adding = false
    @State private var asking = false
    @State private var leaving = false
    /// The session as it was opened: leaving with something changed asks first.
    @State private var opened: LogDraft?
    @FocusState private var naming: Bool

    var body: some View {
        let lang = model.lang
        let shown = open ?? draft.items.first(where: { $0.active != nil })?.id ?? draft.items.first?.id
        VStack(spacing: 0) {
            HStack {
                Button(LiftWords.cancel(lang)) {
                    if let opened, opened != draft, draft.hasReps { leaving = true } else { dismiss() }
                }
                .scaledFont(16).foregroundStyle(Theme.soft)
                .frame(minHeight: 44)
                Spacer()
                if !draft.isNew {
                    Button { asking = true } label: {
                        Image(systemName: "trash").scaledFont(16).foregroundStyle(Theme.soft).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(LiftWords.deleteSession(lang))
                }
                Button(LiftWords.done(lang)) { finish() }
                    .scaledFont(16, .semibold).foregroundStyle(Theme.accentText)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField(LiftWords.dayName(lang), text: $draft.name, prompt: Text(LiftWords.dayName(lang)).foregroundStyle(Theme.secondary))
                            .scaledFont(30, design: .serif)
                            .foregroundStyle(Theme.label)
                            .focused($naming)
                            .submitLabel(.done)
                            .onSubmit { pick(draft.name) }
                            .accessibilityLabel(LiftWords.dayName(lang))
                        Text(LiftWords.logDate(draft.time, last: draft.lastTime, lang))
                            .scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    if draft.items.isEmpty {
                        // A day that is new: the days already in use, to take one over, and what to do.
                        let days = lifts.log.rotation(now: draft.time)
                        if draft.isNew, !days.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(days, id: \.self) { name in
                                        Button(name) { pick(name) }
                                            .scaledFont(14, .semibold).foregroundStyle(Theme.label)
                                            .padding(.horizontal, 14)
                                            .frame(minHeight: 40)
                                            .background(Color.white.opacity(0.08), in: Capsule())
                                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                                    }
                                }
                            }
                        }
                        Note(text: LiftWords.emptyDay(lang))
                    }
                    ForEach(draft.items) { item in
                        if item.id == shown {
                            LiftCard(item: item, lang: lang, change: { changed in
                                guard let i = draft.items.firstIndex(where: { $0.id == changed.id }) else { return }
                                draft.items[i] = changed
                                // Every set written: on to the next lift with one left.
                                if changed.active == nil, item.active != nil {
                                    open = draft.items.first(where: { $0.active != nil })?.id ?? changed.id
                                }
                            }, remove: {
                                open = nil
                                draft.remove(item.id)
                            })
                        } else {
                            ClosedLift(item: item, lang: lang) {
                                naming = false
                                withAnimation(.easeInOut(duration: 0.2)) { open = item.id }
                            }
                        }
                    }
                    Button { adding = true } label: {
                        Label(LiftWords.addLift(lang), systemImage: "plus")
                            .scaledFont(16).foregroundStyle(Theme.soft)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                    }
                    Note(text: LiftWords.linkNote(lang)).padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .buttonStyle(.plain)
        .safeAreaInset(edge: .bottom) {
            Button { finish() } label: {
                Text(LiftWords.done(lang))
                    .scaledFont(16, .semibold).foregroundStyle(Theme.night)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.label, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Theme.night)
        }
        .background(Theme.night.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sheet(isPresented: $adding) {
            LiftForm(lift: nil, taken: draft.items.map(\.id)) { lift in
                draft.add(lift, log: lifts.log)
                open = lift.id
            }
            .environmentObject(model).environmentObject(lifts)
            .presentationDetents([.medium, .large])
        }
        .onAppear { if opened == nil { opened = draft } }
        .confirmationDialog(LiftWords.leaveAsk(lang), isPresented: $leaving, titleVisibility: .visible) {
            Button(LiftWords.leave(lang), role: .destructive) { dismiss() }
            Button(LiftWords.stay(lang), role: .cancel) {}
        }
        .confirmationDialog(LiftWords.deleteAsk(lang), isPresented: $asking, titleVisibility: .visible) {
            Button(LiftWords.delete(lang), role: .destructive) {
                lifts.update { $0.remove(session: draft.id) }
                dismiss()
            }
            Button(LiftWords.cancel(lang), role: .cancel) {}
        }
    }

    /// A day's name given while the day is still empty: that day's lifts come with it.
    func pick(_ name: String) {
        naming = false
        guard draft.isNew, draft.items.isEmpty else { return }
        var next = LogDraft(new: name, log: lifts.log, now: draft.time)
        next.id = draft.id
        draft = next
    }

    /// Kept when something was written (a session opened to change is kept as it is now).
    func finish() {
        if draft.hasReps || !draft.isNew { lifts.update { $0.save(draft.session) } }
        dismiss()
    }
}

/// The open lift: its weight with a step either way, a tile for each set, and the numbers to write a set with.
struct LiftCard: View {
    let item: LogDraft.Item
    let lang: Language
    /// The lift as it is after a touch.
    let change: (LogDraft.Item) -> Void
    let remove: () -> Void
    @State private var typing = false
    @State private var typed = ""

    /// The reps the strip offers.
    static let choices = Array(1...40)

    var body: some View {
        let active = item.active
        let hint = active.flatMap { item.hints.indices.contains($0) ? item.hints[$0] : nil }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.lift.name).scaledFont(17).foregroundStyle(Theme.label)
                Spacer(minLength: 8)
                Text(LiftWords.range(item.lift, lang)).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
                Menu {
                    Button(role: .destructive) { remove() } label: { Label(LiftWords.removeLift(lang), systemImage: "minus.circle") }
                } label: {
                    Image(systemName: "ellipsis").scaledFont(15, .semibold).foregroundStyle(Theme.secondary)
                        .frame(width: 36, height: 30).contentShape(Rectangle())
                }
                .accessibilityLabel(LiftWords.removeLift(lang))
            }
            if item.raised {
                Text(LiftWords.raised(lang)).scaledFont(13).foregroundStyle(Theme.accentText).padding(.top, 4)
            }
            HStack(alignment: .center) {
                Button {
                    typed = LiftWords.weight(item.weight, lang)
                    typing = true
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(LiftWords.weight(item.weight, lang)).scaledFont(40, .light).monospacedDigit().foregroundStyle(Theme.label)
                            .contentTransition(.numericText())
                        Text("kg").scaledFont(15).foregroundStyle(Theme.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(lang == .tr ? "Ağırlık" : "Weight")
                .accessibilityValue("\(LiftWords.weight(item.weight, lang)) kg")
                .accessibilityHint(lang == .tr ? "Yazmak için dokun" : "Tap to type it")
                Spacer(minLength: 8)
                HStack(spacing: 10) {
                    stepButton("minus", lang == .tr ? "\(LiftWords.weight(item.lift.step, lang)) kg azalt" : "\(LiftWords.weight(item.lift.step, lang)) kg less") {
                        edit { $0.step(-1) }
                    }
                    stepButton("plus", lang == .tr ? "\(LiftWords.weight(item.lift.step, lang)) kg artır" : "\(LiftWords.weight(item.lift.step, lang)) kg more") {
                        edit { $0.step(1) }
                    }
                }
            }
            .padding(.top, 12)
            HStack(spacing: 8) {
                ForEach(item.reps.indices, id: \.self) { i in
                    let written = item.reps[i]
                    Button { edit { $0.reopen(i) } } label: {
                        VStack(spacing: 2) {
                            Text(LiftWords.set(i + 1, lang)).scaledFont(11).foregroundStyle(Theme.secondary)
                            Text("\(written ?? (item.hints.indices.contains(i) ? item.hints[i] : item.lift.low))")
                                .scaledFont(24, .light).monospacedDigit()
                                .foregroundStyle(written == nil ? Theme.secondary.opacity(0.75) : Theme.label)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(written == nil ? Color.clear : Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(i == active ? Theme.label : (written == nil ? Color.white.opacity(0.16) : Color.clear), lineWidth: 1.5))
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(LiftWords.set(i + 1, lang))
                    .accessibilityValue(written.map { "\($0)" } ?? (lang == .tr ? "yazılmadı" : "not written"))
                }
            }
            .padding(.top, 14)
            HStack(alignment: .firstTextBaseline) {
                Text(LiftWords.ask(active: active, lang)).scaledFont(13).foregroundStyle(Theme.soft)
                Spacer(minLength: 8)
                Text(LiftWords.hint(active: active, last: hint, lang)).scaledFont(13).monospacedDigit().foregroundStyle(Theme.secondary)
            }
            .padding(.top, 14)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Self.choices, id: \.self) { n in
                            Button {
                                guard item.active != nil else { return }
                                edit { $0.write(n) }
                            } label: {
                                Text("\(n)").scaledFont(18).monospacedDigit().foregroundStyle(Theme.label)
                                    .frame(width: 48, height: 46)
                                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(n == hint ? Color.white.opacity(0.45) : Color.clear, lineWidth: 1.5))
                                    .contentShape(Rectangle())
                            }
                            .id(n)
                            .accessibilityLabel(lang == .tr ? "\(n) tekrar" : "\(n) reps")
                        }
                    }
                }
                .opacity(active == nil ? 0.35 : 1)
                .disabled(active == nil)
                // The strip rests on what the set did last time.
                .onAppear { proxy.scrollTo(hint ?? item.lift.low, anchor: .center) }
                .onChange(of: active) { _, _ in
                    withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(hint ?? item.lift.low, anchor: .center) }
                }
            }
            .padding(.top, 8)
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
        .sensoryFeedback(.selection, trigger: item.reps)
        .alert(lang == .tr ? "Ağırlık, kg" : "Weight, kg", isPresented: $typing) {
            TextField("kg", text: $typed).keyboardType(.decimalPad)
            Button(lang == .tr ? "Tamam" : "OK") {
                if let kg = Double(typed.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)), kg.isFinite {
                    edit { $0.weight = min(max((kg * 100).rounded() / 100, 0), 1000) }
                }
            }
            Button(LiftWords.cancel(lang), role: .cancel) {}
        }
    }

    /// A touch: the lift changed and handed back.
    func edit(_ touch: (inout LogDraft.Item) -> Void) {
        var next = item
        touch(&next)
        change(next)
    }

    func stepButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).scaledFont(17, .medium).foregroundStyle(Theme.label)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.08), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}

/// A lift that is not being written: its name and what stands for it now.
struct ClosedLift: View {
    let item: LogDraft.Item
    let lang: Language
    let open: () -> Void

    var body: some View {
        let reps = item.written.isEmpty ? item.hints : item.written
        Button(action: open) {
            HStack(spacing: 8) {
                Text(item.lift.name).scaledFont(17).foregroundStyle(Theme.label)
                Spacer(minLength: 8)
                Text("\(LiftWords.weight(item.weight, lang)) kg × \(LiftWords.reps(reps))")
                    .scaledFont(15).monospacedDigit()
                    .foregroundStyle(item.written.isEmpty ? Theme.secondary : Theme.label)
                Image(systemName: item.active == nil ? "checkmark" : "chevron.down")
                    .scaledFont(13, .semibold).foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 64)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .contentShape(Rectangle())
        }
    }
}

/// A lift's name, rep range, sets and weight step: a new lift for the day, or one being changed. Lifts written
/// before are offered by name.
struct LiftForm: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var lifts: LiftStore
    @Environment(\.dismiss) private var dismiss
    /// The lift being changed; nil: a lift to add.
    let lift: LiftLog.Lift?
    /// Lifts already in the day.
    let taken: [Int]
    let done: (LiftLog.Lift) -> Void
    @State private var name = ""
    @State private var low = 8
    @State private var high = 12
    @State private var sets = 3
    @State private var step = LiftLog.defaultStep
    @State private var filled = false

    static let steps = [1.0, 1.25, 2.5, 5.0]

    var body: some View {
        let lang = model.lang
        let earlier = lift == nil ? lifts.log.lifts.filter { !taken.contains($0.id) } : []
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button(LiftWords.cancel(lang)) { dismiss() }
                        .scaledFont(16).foregroundStyle(Theme.soft).frame(minHeight: 44)
                    Spacer()
                    Button(lift == nil ? LiftWords.add(lang) : LiftWords.done(lang)) { save(clean) }
                        .scaledFont(16, .semibold).foregroundStyle(clean.isEmpty ? Theme.secondary : Theme.accentText).frame(minHeight: 44)
                        .disabled(clean.isEmpty)
                }
                if !earlier.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Caption(text: LiftWords.earlier(lang))
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(earlier) { l in
                                    Button(l.name) {
                                        done(l)
                                        dismiss()
                                    }
                                    .scaledFont(14, .semibold).foregroundStyle(Theme.label)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 40)
                                    .background(Color.white.opacity(0.08), in: Capsule())
                                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                                }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Caption(text: LiftWords.liftName(lang))
                    TextField(LiftWords.liftName(lang), text: $name, prompt: Text("Bench press").foregroundStyle(Theme.secondary.opacity(0.6)))
                        .scaledFont(20)
                        .foregroundStyle(Theme.label)
                        .disabled(lift != nil)
                        .submitLabel(.done)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 52)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                }
                VStack(spacing: 0) {
                    Stepper(value: $low, in: 1...max(high, 1)) {
                        row(LiftWords.repRange(lang), lang == .tr ? "en az \(low)" : "from \(low)")
                    }
                    .frame(minHeight: 52)
                    Divider().overlay(Theme.line)
                    Stepper(value: $high, in: max(low, 1)...60) {
                        row("", lang == .tr ? "en çok \(high)" : "to \(high)")
                    }
                    .frame(minHeight: 52)
                    Divider().overlay(Theme.line)
                    Stepper(value: $sets, in: 1...10) {
                        row(LiftWords.sets(lang), "\(sets)")
                    }
                    .frame(minHeight: 52)
                }
                .padding(.horizontal, 14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
                VStack(alignment: .leading, spacing: 8) {
                    Caption(text: LiftWords.step(lang) + ", kg")
                    HStack(spacing: 2) {
                        ForEach(Self.steps, id: \.self) { s in
                            Button { step = s } label: {
                                Text(LiftWords.weight(s, lang))
                                    .scaledFont(14, .semibold).monospacedDigit()
                                    .foregroundStyle(s == step ? Theme.label : Theme.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(s == step ? Color.white.opacity(0.16) : Color.clear, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .accessibilityAddTraits(s == step ? .isSelected : [])
                        }
                    }
                    .padding(4)
                    .background(Color.white.opacity(0.07), in: Capsule())
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .buttonStyle(.plain)
        .tint(Theme.accentLight)
        .background(Theme.night.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            guard !filled, let lift else { return }
            filled = true
            name = lift.name
            low = lift.low
            high = lift.high
            sets = lift.sets
            step = lift.step
        }
    }

    func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).scaledFont(16).foregroundStyle(Theme.label)
            Spacer(minLength: 8)
            Text(value).scaledFont(16, .light).monospacedDigit().foregroundStyle(Theme.label)
        }
    }

    func save(_ clean: String) {
        guard !clean.isEmpty, let made = lifts.lift(named: clean, low: low, high: high, sets: sets, step: step) else { return }
        done(made)
        dismiss()
    }
}
