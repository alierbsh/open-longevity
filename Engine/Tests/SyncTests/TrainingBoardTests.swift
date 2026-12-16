import XCTest
@testable import Engine
@testable import Presentation
@testable import Sync
import SyntheticHealth

final class TrainingBoardTests: XCTestCase {
    func testBoardCarriesTrainingAndOlderBoardsStillOpen() throws {
        let person = SyntheticHealth(days: 120, seed: 2)
        let p = Pipeline(person.raw, age: 30, female: false)
        let board = Board(p, workouts: person.raw.workouts, firstDay: person.raw.firstDay, day: 119, updatedAt: nil, shifts: 20, .tr)
        let training = try XCTUnwrap(board.training)
        XCTAssertEqual(training.points.count, 56)
        XCTAssertEqual(training.todayStart, person.raw.firstDay + 119 * 86_400)
        let data = try JSONEncoder().encode(board)
        let back = try JSONDecoder().decode(Board.self, from: data)
        XCTAssertEqual(back.training?.workouts, training.workouts)
        XCTAssertEqual(back.training?.today, training.today)
        XCTAssertEqual(back.trail, board.trail)
        // A board saved by the version before: no training, no meaning under the hero.
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old["training"] = nil
        var trail = try XCTUnwrap(old["trail"] as? [String: Any])
        trail["meaning"] = nil
        old["trail"] = trail
        let earlier = try JSONDecoder().decode(Board.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(earlier.training)
        XCTAssertNil(earlier.trail?.meaning)
        XCTAssertEqual(earlier.today.sentence, board.today.sentence)
    }
}
