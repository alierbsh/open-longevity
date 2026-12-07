import XCTest
@testable import Engine

/// End-to-end parity with the Python Engine on synthetic profiles, one module at a time.
final class EngineParityTests: XCTestCase {
    /// standard; defects: two sources, no motion flag, clock change, no weight; sparse: short unstaged
    /// sleep, sparse HRV and workout heart rate, early resting value, no step records; thin: no HRV,
    /// vitals, motion flag or steps; missing: no sleep, VO2 max or workouts; long: 186 days, shifting
    /// sleep times, dense HRV.
    static let profiles = ["standard", "defects", "sparse", "thin", "missing", "long"]

    func testNights() throws {
        for name in Self.profiles {
            let f = try EngineFixture.load(name)
            let n = Nights.build(f.raw)
            XCTAssertEqual(n.boundary, f.expected.boundary, accuracy: 1e-9, name)
            let onset = f.column("N.onset"), wake = f.column("N.wake"), tst = f.column("N.tst"), tst24 = f.column("N.tst24")
            let awake = f.column("N.awake"), span = f.column("N.span"), nExtra = f.column("N.n_extra")
            XCTAssertEqual(n.main.compactMap { $0 }.count, onset.compactMap { $0 }.count, name)
            for d in 0..<f.input.days {
                let at = "\(name) day \(d)"
                assertClose(n.main[d].map { Double($0.onset) }, onset[d], "\(at) onset")
                assertClose(n.main[d].map { Double($0.wake) }, wake[d], "\(at) wake")
                assertClose(n.main[d]?.tst, tst[d], "\(at) tst")
                assertClose(n.tst24[d], tst24[d], "\(at) tst24")
                assertClose(n.main[d]?.awake, awake[d], "\(at) awake")
                assertClose(n.main[d]?.span, span[d], "\(at) span")
                assertClose(n.nExtra[d].map(Double.init), nExtra[d], "\(at) n_extra")
            }
            XCTAssertEqual(n.extra.map(\.onset), f.expected.extra.onset.compactMap { $0 }, "\(name) extra onsets")
        }
    }
}

extension EngineParityTests {
    func testNightAndDaySummaries() throws {
        for name in Self.profiles {
            let f = try EngineFixture.load(name)
            let raw = f.raw
            let n = Nights.build(raw)
            let t = Summaries.nights(raw, n)
            for (key, path) in [("T.hr_trim", \Summaries.Night.hrTrim), ("T.hr_mean", \.hrMean), ("T.resp", \.resp),
                                ("T.spo2", \.spo2), ("T.wtemp", \.wtemp), ("T.ln_norm", \.lnNorm)] {
                let exp = f.column(key)
                for d in 0..<raw.days { assertClose(t[d]?[keyPath: path], exp[d], "\(name) day \(d) \(key)") }
            }
            let valid = f.column("T.hrv_valid")
            for d in 0..<raw.days { assertClose(t[d].map { Double($0.hrvValid) }, valid[d], "\(name) day \(d) hrv_valid") }
            guard f.expected.stillKind != "steps_proxy" else { continue }   // rebuilt from the step proxy in the daytime step
            let days = Summaries.days(raw, n)
            let hasNights = n.main.contains { $0 != nil }
            let p10 = f.column("D.sed_p10"), sn = f.column("D.sed_n"), rhr = f.column("D.rhr_apple"), steps = f.column("D.steps")
            for d in 0..<raw.days {
                assertClose(days[d]?.sedP10, p10[d], "\(name) day \(d) sed_p10")
                assertClose(days[d]?.sedCount.map(Double.init), sn[d], "\(name) day \(d) sed_n")
                if hasNights { assertClose(days[d]?.rhrApple, rhr[d], "\(name) day \(d) rhr_apple") }   // else filled in the daytime step
                assertClose(days[d]?.steps, steps[d], "\(name) day \(d) steps")
            }
        }
    }
}

extension EngineParityTests {
    func testDaytimeLoadAndAnchor() throws {
        for name in Self.profiles {
            let f = try EngineFixture.load(name)
            let raw = f.raw
            let n = Nights.build(raw)
            let r = Daytime.compute(raw, nights: n, nightTable: Summaries.nights(raw, n), dayTable: Summaries.days(raw, n),
                                    age: f.input.age, female: f.input.female)
            XCTAssertEqual(r.stillKind.rawValue, f.expected.stillKind, name)
            XCTAssertEqual(r.hrMax, f.expected.hrmax, accuracy: 1e-9, name)
            let anchor = f.column("anchor"), p10 = f.column("D.sed_p10"), sn = f.column("D.sed_n")
            let load = f.column("L.load"), week = f.column("L.week_load"), lo = f.column("L.band_lo"), hi = f.column("L.band_hi")
            let label = f.column("L.label"), tlo = f.column("L.today_lo"), thi = f.column("L.today_hi"), lstate = f.strings("L.state")
            let rhr = f.column("Y.day_rhr"), strip = f.column("Y.strip_episodes"), z = f.column("Y.day_rhr_z"), ystate = f.strings("Y.state")
            let evening = f.column("R.evening_z")
            for d in 0..<raw.days {
                let at = "\(name) day \(d)"
                assertClose(r.anchor[d], anchor[d], "\(at) anchor")
                assertClose(r.rhrApple[d], f.column("D.rhr_apple")[d], "\(at) rhr_apple")
                assertClose(r.sedP10[d], p10[d], "\(at) sed_p10")
                assertClose(r.sedCount[d].map(Double.init), sn[d], "\(at) sed_n")
                let l = r.load[d]
                assertClose(l.load, load[d], "\(at) load")
                assertClose(l.week, week[d], "\(at) week")
                assertClose(l.bandLow, lo[d], "\(at) band low")
                assertClose(l.bandHigh, hi[d], "\(at) band high")
                assertClose(l.label.map(Double.init), label[d], "\(at) label")
                assertClose(l.todayLow, tlo[d], "\(at) today low")
                assertClose(l.todayHigh, thi[d], "\(at) today high")
                XCTAssertEqual(l.status.rawValue, lstate[d], "\(at) load state")
                assertClose(r.dayRHR[d], rhr[d], "\(at) day_rhr")
                assertClose(r.stripEpisodes[d].map(Double.init), strip[d], "\(at) strip")
                assertClose(r.dayRHRZ[d], z[d], "\(at) day_rhr_z")
                XCTAssertEqual(r.status[d].rawValue, ystate[d], "\(at) day state")
                assertClose(r.eveningZ[d], evening[d], "\(at) evening_z")
            }
        }
    }
}

extension EngineParityTests {
    func testHealthspanDailyAndReading() throws {
        for name in Self.profiles {
            let f = try EngineFixture.load(name)
            let raw = f.raw
            let n = Nights.build(raw)
            let day = Daytime.compute(raw, nights: n, nightTable: Summaries.nights(raw, n), dayTable: Summaries.days(raw, n),
                                      age: f.input.age, female: f.input.female)
            let daily = Healthspan.daily(raw, nights: n, anchor: day.anchor, hrMax: day.hrMax, dayRHR: day.dayRHR)
            let cols: [(String, KeyPath<Healthspan.DailyInputs, Double?>)] = [
                ("H.mpa", \.mpa), ("H.vpa", \.vpa), ("H.strength", \.strength), ("H.steps", \.steps), ("H.sleep_h", \.sleepHours),
                ("H.sd7_on", \.onsetSD7), ("H.rhr", \.rhr), ("H.vo2", \.vo2), ("H.kg", \.kg),
            ]
            let valid = f.column("H.valid")
            for d in 0..<raw.days {
                XCTAssertEqual(daily[d].valid ? 1 : 0, valid[d], "\(name) day \(d) valid")
                for (key, path) in cols { assertClose(daily[d][keyPath: path], f.column(key)[d], "\(name) day \(d) \(key)") }
            }
            for expected in f.expected.healthspan {
                let r = Healthspan.reading(daily, end: expected.day, age: f.input.age, female: f.input.female, direction: false)
                let at = "\(name) healthspan day \(expected.day)"
                XCTAssertEqual(r.assessment.state.rawValue, expected.state, at)
                XCTAssertEqual(r.historyDays, expected.history_days, at)
                XCTAssertEqual(r.windowDays, expected.window_days, at)
                assertClose(r.assessment.value, expected.value, "\(at) value")
                assertClose(r.assessment.low, expected.lo, "\(at) low")
                assertClose(r.assessment.high, expected.hi, "\(at) high")
                XCTAssertEqual(r.assessment.missing.map(\.rawValue), expected.missing ?? [], at)
                for (key, value) in expected.contributions ?? [:] {
                    let mine = r.assessment.contributions[Healthspan.Input(rawValue: key)!]
                    XCTAssertEqual(mine.map { ($0 * 1000).rounded() / 1000 }, value ?? nil, "\(at) \(key)")
                }
            }
        }
    }
}

extension EngineParityTests {
    /// The whole pipeline from raw streams against every daily table of the Python Engine.
    func testPipeline() throws {
        for name in Self.profiles {
            let f = try EngineFixture.load(name)
            let p = Pipeline(f.raw, age: f.input.age, female: f.input.female)
            let rc = f.column("R.composite"), rl = f.column("R.level"), ri = f.column("R.inputs"), rs = f.strings("R.state")
            let st = f.column("S.typical"), ss = f.column("S.sri14"), so = f.column("S.onset_sd14"), sb = f.column("S.broken")
            let sst = f.strings("S.state")
            let mv = f.column("M.vitals"), mo = f.column("M.out"), mf = f.column("M.flag"), ms = f.strings("M.state")
            for d in 0..<f.input.days {
                let at = "\(name) day \(d)"
                let r = p.recovery[d], s = p.sleep[d], m = p.monitor[d]
                assertClose(r.composite, rc[d], "\(at) composite")
                assertClose(r.level.map(Double.init), rl[d], "\(at) level")
                assertClose(Double(r.inputs), ri[d], "\(at) inputs")
                XCTAssertEqual(r.status.rawValue, rs[d], "\(at) recovery state")
                assertClose(s.typical, st[d], "\(at) typical")
                assertClose(s.sri14, ss[d], "\(at) sri14")
                assertClose(s.onsetSD14, so[d], "\(at) onset sd")
                assertClose(s.broken.map { $0 ? 1 : 0 }, sb[d], "\(at) broken")
                XCTAssertEqual(s.status.rawValue, sst[d], "\(at) sleep state")
                assertClose(Double(m.vitals), mv[d], "\(at) vitals")
                assertClose(m.outCount.map(Double.init), mo[d], "\(at) out")
                assertClose(m.flag.map { $0 ? 1 : 0 }, mf[d], "\(at) flag")
                XCTAssertEqual(m.status.rawValue, ms[d], "\(at) monitor state")
                assertClose(p.daytime.load[d].load, f.column("L.load")[d], "\(at) load")
                assertClose(p.daytime.dayRHR[d], f.column("Y.day_rhr")[d], "\(at) day rhr")
            }
            for expected in f.expected.healthspan {
                let h = p.healthspan(on: expected.day, direction: false)
                XCTAssertEqual(h.assessment.state.rawValue, expected.state, name)
                assertClose(h.assessment.value, expected.value, "\(name) healthspan \(expected.day)")
            }
        }
    }
}
