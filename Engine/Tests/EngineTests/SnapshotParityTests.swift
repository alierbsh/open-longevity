import XCTest
@testable import Engine

/// The day snapshot (what every screen, widget and the watch read) against the Python Engine's
/// snapshot on the six synthetic profiles. Python rounds for display; the Swift values are unrounded
/// and must sit within half a display unit.
final class SnapshotParityTests: XCTestCase {
    func near(_ swift: Double?, _ python: Any?, digits: Int, _ what: String) {
        guard let p = python as? Double else { XCTAssertNil(swift, "\(what): swift \(String(describing: swift)) python nil"); return }
        guard let s = swift else { XCTFail("\(what): swift nil python \(p)"); return }
        XCTAssertLessThanOrEqual(abs(s - p), 0.5 * pow(10, Double(-digits)) + 1e-9, "\(what): swift \(s) python \(p)")
    }

    func testSnapshots() throws {
        let recoveryKeys: [String: Recovery.Input] = ["sleep_hr": .sleepHR, "resp": .resp, "wtemp": .wtemp, "hrv": .hrv]
        let vitalKeys: [Monitor.Vital: String] = [.sleepHR: "sleep_hr", .resp: "resp", .wtemp: "wtemp", .spo2: "spo2", .hrv: "hrv", .dayRHR: "day_rhr"]
        var checked = 0
        for name in EngineParityTests.profiles {
            let f = try EngineFixture.load(name)
            let url = try XCTUnwrap(Bundle.module.url(forResource: "engine_\(name)", withExtension: "json", subdirectory: "Fixtures"))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
            let snapshots = try XCTUnwrap((json["expected"] as? [String: Any])?["snapshots"] as? [[String: Any]])
            XCTAssertEqual(snapshots.count, 3, name)
            let p = Pipeline(f.raw, age: f.input.age, female: f.input.female)
            for e in snapshots {
                let d = try XCTUnwrap(e["day"] as? Int)
                let s = p.snapshot(on: d, direction: false)
                let at = "\(name) day \(d)"
                // Codable round trip: the widget and watch read this from disk.
                let back = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(s))
                XCTAssertEqual(back.recovery.value, s.recovery.value, at)
                checked += 1

                let r = try XCTUnwrap(e["recovery"] as? [String: Any])
                XCTAssertEqual(s.recovery.state.rawValue, r["state"] as? String, "\(at) recovery state")
                near(s.recovery.value, r["value"], digits: 2, "\(at) recovery value")
                XCTAssertEqual(s.recovery.level, r["level"] as? Int, "\(at) level")
                XCTAssertEqual(s.recovery.inputs, r["inputs"] as? Int, "\(at) inputs")
                XCTAssertEqual(s.recovery.hrvWindows, r["hrv_windows"] as? Double ?? .nan, accuracy: 1e-9, "\(at) hrv windows")
                XCTAssertEqual(Double(s.recovery.hrvNights), r["hrv_nights"] as? Double ?? .nan, "\(at) hrv nights")
                for (k, v) in try XCTUnwrap(r["inputs_state"] as? [String: String]) {
                    XCTAssertEqual(s.recovery.inputStates[recoveryKeys[k]!]?.rawValue, v, "\(at) input state \(k)")
                }
                XCTAssertEqual(s.recovery.eveningContext, r["evening_context"] as? Bool, "\(at) evening")

                let sl = try XCTUnwrap(e["sleep"] as? [String: Any])
                XCTAssertEqual(s.sleep.state.rawValue, sl["state"] as? String, "\(at) sleep state")
                near(s.sleep.minutesAsleep, (sl["tst_min"] as? NSNumber)?.doubleValue, digits: 0, "\(at) tst")
                near(s.sleep.typicalMinutes, (sl["typical_min"] as? NSNumber)?.doubleValue, digits: 0, "\(at) typical")
                near(s.sleep.targetMinutes, (sl["target_min"] as? NSNumber)?.doubleValue, digits: 0, "\(at) target")
                near(s.sleep.balance7, (sl["balance7_min"] as? NSNumber)?.doubleValue, digits: 0, "\(at) balance")
                near(s.sleep.regularity14, (sl["sri14"] as? NSNumber)?.doubleValue, digits: 1, "\(at) sri")
                near(s.sleep.onsetSpread14, (sl["onset_sd14_min"] as? NSNumber)?.doubleValue, digits: 0, "\(at) onset sd")
                XCTAssertEqual(s.sleep.brokenNight, sl["broken_night"] as? Bool, "\(at) broken")

                let l = try XCTUnwrap(e["load"] as? [String: Any])
                XCTAssertEqual(s.load.state.rawValue, l["state"] as? String, "\(at) load state")
                near(s.load.today, (l["today"] as? NSNumber)?.doubleValue, digits: 1, "\(at) load today")
                near(s.load.week, (l["week"] as? NSNumber)?.doubleValue, digits: 0, "\(at) load week")
                let band = l["band"] as? [Any] ?? []
                near(s.load.bandLow, (band.first as? NSNumber)?.doubleValue, digits: 0, "\(at) band low")
                near(s.load.bandHigh, (band.last as? NSNumber)?.doubleValue, digits: 0, "\(at) band high")
                XCTAssertEqual(s.load.label, l["label"] as? Int, "\(at) label")
                XCTAssertEqual(s.load.maxHR, (l["hrmax"] as? NSNumber)?.doubleValue ?? .nan, accuracy: 1e-9, "\(at) max hr")
                XCTAssertEqual(s.load.maxHRObserved ? "observed" : "formula", l["hrmax_source"] as? String, "\(at) max hr source")

                let y = try XCTUnwrap(e["daytime"] as? [String: Any])
                XCTAssertEqual(s.daytime.state.rawValue, y["state"] as? String, "\(at) daytime state")
                near(s.daytime.restingHR, (y["day_rhr"] as? NSNumber)?.doubleValue, digits: 1, "\(at) day rhr")
                XCTAssertEqual(s.daytime.stripEpisodes, y["strip_episodes"] as? Int, "\(at) strip")
                XCTAssertEqual(s.daytime.still.rawValue, y["still_from"] as? String, "\(at) still")

                let m = try XCTUnwrap(e["monitor"] as? [String: Any])
                XCTAssertEqual(s.monitor.state.rawValue, m["state"] as? String, "\(at) monitor state")
                XCTAssertEqual(s.monitor.vitals, m["vitals"] as? Int, "\(at) vitals")
                XCTAssertEqual(s.monitor.out, m["out"] as? Int, "\(at) out")
                XCTAssertEqual(s.monitor.flag, m["flag"] as? Bool, "\(at) flag")
                XCTAssertEqual(s.monitor.changing.map { vitalKeys[$0]! }, m["changing"] as? [String], "\(at) changing")

                let h = try XCTUnwrap(e["healthspan"] as? [String: Any])
                let a = s.healthspan.assessment
                XCTAssertEqual(a.state.rawValue, h["state"] as? String, "\(at) healthspan state")
                XCTAssertEqual(s.healthspan.historyDays, h["history_days"] as? Int, "\(at) history")
                guard a.state != .calibrating else { continue }
                XCTAssertEqual(s.healthspan.windowDays, h["window_days"] as? Int, "\(at) window")
                near(a.value, (h["value"] as? NSNumber)?.doubleValue, digits: 9, "\(at) healthspan value")
                near(a.low, (h["lo"] as? NSNumber)?.doubleValue, digits: 9, "\(at) healthspan low")
                near(a.high, (h["hi"] as? NSNumber)?.doubleValue, digits: 9, "\(at) healthspan high")
                XCTAssertEqual(a.missing.map(\.rawValue), h["missing"] as? [String], "\(at) missing")
                for (k, v) in try XCTUnwrap(h["contributions"] as? [String: Any]) {
                    near(a.contributions[Healthspan.Input(rawValue: k)!], (v as? NSNumber)?.doubleValue, digits: 3, "\(at) \(k)")
                }
                XCTAssertEqual(a.early, h["early_estimate"] as? Bool, "\(at) early")
                XCTAssertEqual(s.healthspan.ageExtrapolated ? "extrapolated" : "age", h["age_frame"] as? String, "\(at) age frame")
                XCTAssertEqual(s.healthspan.kgDefault, h["kg_default"] as? Bool, "\(at) kg default")
            }
        }
        XCTAssertEqual(checked, 18)
    }
}
