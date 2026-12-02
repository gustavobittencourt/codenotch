import XCTest
@testable import Codenotch

/// O resumo que vai para o log a cada leitura: é o que permite comparar, no
/// mesmo minuto, o número do anel com o `ccauth status --json`.
final class UsageReadingSummaryTests: XCTestCase {
    private func date(_ text: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: text))
    }

    func testSummaryListsEachWindowWithPercentAndReset() throws {
        let snapshot = ProviderSnapshot(
            id: "antigravity", displayName: "Antigravity", glyph: .antigravity, fidelity: .official, status: .ok,
            windows: [
                LimitWindow(id: "gemini-5h", group: "Gemini Models", label: "5-hour Limit",
                            usedFraction: 0.433, resetsAt: try date("2026-12-01T22:18:41Z")),
                LimitWindow(id: "3p-5h", group: "Claude and GPT models", label: "5-hour Limit",
                            usedFraction: 0, resetsAt: nil),
            ],
            headlineID: "gemini-5h")
        XCTAssertEqual(UsageStore.readingSummary(snapshot),
                       "antigravity gemini-5h=43.3% reset=2026-12-01T22:18:41Z 3p-5h=0.0% reset=-")
    }

    func testWindowWithoutFractionIsMarkedAsCountOnly() {
        let snapshot = ProviderSnapshot(
            id: "x", displayName: "X", glyph: .antigravity, fidelity: .derived, status: .ok,
            windows: [LimitWindow(id: "requests", label: "Requests", used: 7)],
            headlineID: "requests")
        XCTAssertEqual(UsageStore.readingSummary(snapshot), "x requests=- reset=-")
    }

    func testSnapshotWithoutWindows() {
        let snapshot = ProviderSnapshot(
            id: "y", displayName: "Y", glyph: .antigravity, fidelity: .official, status: .ok,
            windows: [], headlineID: nil)
        XCTAssertEqual(UsageStore.readingSummary(snapshot), "y (sem janelas)")
    }
}
