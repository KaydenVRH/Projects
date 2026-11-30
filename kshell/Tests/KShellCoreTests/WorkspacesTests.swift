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

    func testMovingAWindowHeadsTowardsItsWorkspace() {
        XCTAssertEqual(WorkspaceMove.plan(moving: "7", workspaces: nine),
                       WorkspaceMove(from: "3", to: "7", screen: 1, direction: 1))
        XCTAssertEqual(WorkspaceMove.plan(moving: "1", workspaces: nine)?.direction, -1)
        // A workspace that doesn't exist yet: off to the right.
        XCTAssertEqual(WorkspaceMove.plan(moving: "web", workspaces: nine)?.direction, 1)
        // Nowhere to go.
        XCTAssertNil(WorkspaceMove.plan(moving: "3", workspaces: nine))
    }

    func testRequestsMapToAerospaceCommands() {
        XCTAssertEqual(AeroSpace.command(for: "4"), ["workspace", "4"])
        XCTAssertEqual(AeroSpace.command(for: "next"), ["workspace", "--wrap-around", "next"])
        XCTAssertEqual(AeroSpace.command(for: "back-and-forth"), ["workspace-back-and-forth"])
    }

    // MARK: - Matting

    /// A flat image, premultiplied RGBA.
    private func flat(_ rgba: [UInt8], width: Int = 8, height: Int = 4) -> CGImage {
        Matte.image(from: Array((0..<(width * height)).map { _ in rgba }.joined()), width: width, height: height)!
    }

    private func firstPixel(_ image: CGImage) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 4)
        out.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return out
    }

    func testMatteRecoversAHalfTransparentWindow() {
        // A window of colour (40, 80, 120) at half opacity, over black and
        // over white.
        let black = flat([20, 40, 60, 255])
        let white = flat([148, 168, 188, 255])
        let matte = Matte.extract(black: black, white: white, rect: CGRect(x: 0, y: 0, width: 8, height: 4))!
        XCTAssertTrue(matte.translucent)
        let pixel = firstPixel(matte.image)
        XCTAssertEqual(Int(pixel[3]), 127, accuracy: 2)
        XCTAssertEqual(Int(pixel[0]), 20, accuracy: 2)
        XCTAssertEqual(Int(pixel[2]), 60, accuracy: 2)
    }

    func testMatteKeepsAnOpaqueWindowOpaque() {
        let solid = flat([200, 10, 10, 255])
        let matte = Matte.extract(black: solid, white: solid, rect: CGRect(x: 0, y: 0, width: 8, height: 4))!
        XCTAssertFalse(matte.translucent)
        XCTAssertEqual(firstPixel(matte.image), [200, 10, 10, 255])
    }

    func testMatteBackgroundIsTheWindowsOwnTint() {
        // Half-opaque (60, 80, 100), premultiplied.
        let image = flat([30, 40, 50, 128], width: 200, height: 120)
        let colour = Matte.background(of: image)!
        XCTAssertEqual(colour.alpha, 128.0 / 255, accuracy: 0.01)
        XCTAssertEqual(colour.components![0], 60.0 / 255, accuracy: 0.02)
    }
}
