import XCTest
@testable import KShellCore

final class WorkspacesTests: XCTestCase {
    func testParseSplitsFocusedAndOccupied() {
        let snapshot = WorkspacesMonitor.parse("""
        F:3
        1
        3
        3
        7
        """)
        XCTAssertEqual(snapshot.focused, "3")
        XCTAssertEqual(snapshot.occupied, ["1", "3", "7"])
    }

    func testUnknownOutputShowsEverything() {
        let snapshot = WorkspacesMonitor.parse("")
        XCTAssertTrue(snapshot.isUnknown)
        // aerospace unavailable → don't blank the bar.
        XCTAssertTrue(snapshot.shows("5"))
    }

    func testShowsFocusedWorkspaceEvenWhenEmpty() {
        let snapshot = WorkspacesMonitor.parse("F:2\n1")
        XCTAssertTrue(snapshot.shows("1"))
        XCTAssertTrue(snapshot.shows("2"))
        XCTAssertFalse(snapshot.shows("3"))
    }

    func testSnapshotIgnoresWorkspaceOrder() {
        XCTAssertEqual(WorkspacesMonitor.parse("F:1\n1\n2"), WorkspacesMonitor.parse("F:1\n2\n1"))
    }

    // MARK: - Animated switches

    private let nine = AeroSpace.parseWorkspaces((1...9).map { n in
        "\(n)|1|\(n == 3)|\(n == 3)"
    }.joined(separator: "\n"))

    func testParseWorkspaces() {
        let parsed = AeroSpace.parseWorkspaces("1|1|false|false\n2|2|true|true\njunk\n")
        XCTAssertEqual(parsed, [
            .init(name: "1", screen: 1, visible: false, focused: false),
            .init(name: "2", screen: 2, visible: true, focused: true),
        ])
    }

    func testPlanSlidesTowardsTheTarget() {
        XCTAssertEqual(WorkspaceMove.plan("7", workspaces: nine, previous: nil),
                       WorkspaceMove(from: "3", to: "7", screen: 1, direction: 1))
        XCTAssertEqual(WorkspaceMove.plan("1", workspaces: nine, previous: nil)?.direction, -1)
    }

    func testPlanNothingForTheFocusedOrUnknownWorkspace() {
        XCTAssertNil(WorkspaceMove.plan("3", workspaces: nine, previous: nil))
        XCTAssertNil(WorkspaceMove.plan("42", workspaces: nine, previous: nil))
        XCTAssertNil(WorkspaceMove.plan("back-and-forth", workspaces: nine, previous: nil))
    }

    func testNextAndPrevWrapButKeepTheirDirection() {
        let atNine = AeroSpace.parseWorkspaces((1...9).map { n in
            "\(n)|1|\(n == 9)|\(n == 9)"
        }.joined(separator: "\n"))
        XCTAssertEqual(WorkspaceMove.plan("next", workspaces: atNine, previous: nil),
                       WorkspaceMove(from: "9", to: "1", screen: 1, direction: 1))
        XCTAssertEqual(WorkspaceMove.plan("prev", workspaces: nine, previous: nil),
                       WorkspaceMove(from: "3", to: "2", screen: 1, direction: -1))
    }

    func testBackAndForthUsesThePreviousWorkspace() {
        XCTAssertEqual(WorkspaceMove.plan("back-and-forth", workspaces: nine, previous: "5"),
                       WorkspaceMove(from: "3", to: "5", screen: 1, direction: 1))
    }

    func testWorkspaceOnAnotherDisplayAnimatesThere() {
        let two = AeroSpace.parseWorkspaces("""
        1|1|true|true
        2|1|false|false
        3|2|true|false
        4|2|false|false
        """)
        // Already showing on the other display: switching only moves focus.
        XCTAssertNil(WorkspaceMove.plan("3", workspaces: two, previous: nil))
        XCTAssertEqual(WorkspaceMove.plan("4", workspaces: two, previous: nil),
                       WorkspaceMove(from: "3", to: "4", screen: 2, direction: 1))
    }

    func testRequestsMapToAerospaceCommands() {
        XCTAssertEqual(AeroSpace.command(for: "4"), ["workspace", "4"])
        XCTAssertEqual(AeroSpace.command(for: "next"), ["workspace", "--wrap-around", "next"])
        XCTAssertEqual(AeroSpace.command(for: "back-and-forth"), ["workspace-back-and-forth"])
    }
}
