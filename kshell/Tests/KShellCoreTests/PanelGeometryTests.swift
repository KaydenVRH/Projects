import XCTest
@testable import KShellCore

final class PanelGeometryTests: XCTestCase {
    private func elements(_ path: CGPath) -> [CGPathElementType] {
        var types: [CGPathElementType] = []
        path.applyWithBlock { types.append($0.pointee.type) }
        return types
    }

    /// Neon's outline is all straight lines: cut corners, and flanges where
    /// the rounded panel has fillets.
    func testCutOutlineIsStraight() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let style = PanelStyle(radius: 22, filletRadius: 22, attachment: .bottom, cut: 26)
        let path = PanelGeometry.path(in: rect, style: style)
        let types = elements(path)
        XCTAssertFalse(types.contains(.addCurveToPoint))
        XCTAssertFalse(types.contains(.addQuadCurveToPoint))
        // the same footprint as the rounded outline, flanges included
        let rounded = PanelGeometry.path(in: rect, style: PanelStyle(radius: 22, filletRadius: 22, attachment: .bottom))
        XCTAssertEqual(path.boundingBox.minX, rounded.boundingBox.minX, accuracy: 0.001)
        XCTAssertEqual(path.boundingBox.maxX, rounded.boundingBox.maxX, accuracy: 0.001)
        XCTAssertEqual(path.boundingBox.minY, rounded.boundingBox.minY, accuracy: 0.001)
        XCTAssertEqual(path.boundingBox.maxY, rounded.boundingBox.maxY, accuracy: 0.001)
    }

    /// The big cut on the corner away from the frame's leading side, the small
    /// one on the other free corner; attached corners stay square.
    func testCutSizes() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let style = PanelStyle(radius: 22, filletRadius: 0, attachment: .bottom, cut: 30)
        let path = PanelGeometry.path(in: rect, style: style)
        XCTAssertFalse(path.contains(CGPoint(x: 2, y: 298)), "top-leading: the big cut")
        XCTAssertTrue(path.contains(CGPoint(x: 398, y: 285)), "top-trailing: a small cut misses this")
        XCTAssertFalse(path.contains(CGPoint(x: 398, y: 298)))
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 1)), "attached corners stay square")
        XCTAssertTrue(path.contains(CGPoint(x: 399, y: 1)))
    }

    /// A panel squashed to a line (a Neon close) still gets a sane outline.
    func testTinyRectangles() {
        let style = PanelStyle(radius: 22, filletRadius: 0, attachment: .none, cut: 26)
        let path = PanelGeometry.path(in: CGRect(x: 0, y: 0, width: 300, height: 2), style: style)
        XCTAssertFalse(path.boundingBox.isEmpty)
        XCTAssertLessThanOrEqual(path.boundingBox.height, 2)
    }

    /// Arcane's corners are scooped: the corner point itself is outside the
    /// panel, the edge beside it isn't, and the attached corners stay square.
    func testNotchedCorners() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let style = PanelStyle(radius: 22, filletRadius: 0, attachment: .bottom, notch: 18)
        let path = PanelGeometry.path(in: rect, style: style)
        XCTAssertFalse(path.contains(CGPoint(x: 3, y: 297)), "inside the top-leading scoop")
        XCTAssertFalse(path.contains(CGPoint(x: 397, y: 297)), "inside the top-trailing scoop")
        XCTAssertTrue(path.contains(CGPoint(x: 15, y: 290)), "a scoop is a quarter circle, not a cut")
        XCTAssertTrue(path.contains(CGPoint(x: 200, y: 299)))
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 1)), "attached corners stay square")
    }

    /// Stark's readout: even chamfers on the free corners and a raised tab in
    /// the middle of the far edge — the rest of that edge sits a little lower.
    func testHudOutline() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let style = PanelStyle(radius: 22, filletRadius: 0, attachment: .bottom, hud: 12)
        let path = PanelGeometry.path(in: rect, style: style)
        XCTAssertTrue(path.contains(CGPoint(x: 200, y: 299)), "the tab reaches the far edge")
        XCTAssertFalse(path.contains(CGPoint(x: 60, y: 298)), "beside the tab the edge is lower")
        XCTAssertFalse(path.contains(CGPoint(x: 2, y: 292)), "chamfered corner")
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 1)), "attached corners stay square")

        // turned for a panel on the right: the tab is on its left edge
        let side = PanelStyle(radius: 22, filletRadius: 0, attachment: .trailing, hud: 12)
        let turned = PanelGeometry.path(in: rect, style: side)
        XCTAssertTrue(turned.contains(CGPoint(x: 1, y: 150)))
        XCTAssertFalse(turned.contains(CGPoint(x: 1, y: 40)))
    }

    /// Interlaced, the outline is bands: solid at 1, gone at 0, striped between.
    func testInterlace() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 100)
        var style = PanelStyle(radius: 0, filletRadius: 0, attachment: .none)
        style.interlace = 0.4
        let striped = PanelGeometry.path(in: rect, style: style)
        XCTAssertTrue(striped.contains(CGPoint(x: 100, y: 0.5)), "a band")
        XCTAssertFalse(striped.contains(CGPoint(x: 100, y: 3.5)), "a gap")
        style.interlace = 0
        XCTAssertTrue(PanelGeometry.path(in: rect, style: style).isEmpty)
        style.interlace = 1
        XCTAssertTrue(PanelGeometry.path(in: rect, style: style).contains(CGPoint(x: 100, y: 3.5)))
    }

    /// Eclipse's bite: a crescent out of the big free corner only — the moon's
    /// edge, not a quarter circle on the corner — and the attached corners stay.
    func testBittenCorner() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let style = PanelStyle(radius: 22, filletRadius: 0, attachment: .bottom, bite: 30)
        let path = PanelGeometry.path(in: rect, style: style)
        XCTAssertFalse(path.contains(CGPoint(x: 8, y: 292)), "inside the bite at top-leading")
        // well past where the rounding alone would have cut the corner
        XCTAssertTrue(PanelGeometry.path(in: rect, style: PanelStyle(radius: 22, filletRadius: 0, attachment: .bottom))
            .contains(CGPoint(x: 13, y: 287)))
        XCTAssertFalse(path.contains(CGPoint(x: 13, y: 287)), "a crescent, not just a rounder corner")
        XCTAssertTrue(path.contains(CGPoint(x: 392, y: 285)), "top-trailing is only rounded")
        XCTAssertTrue(path.contains(CGPoint(x: 60, y: 296)), "the bite is local to its corner")
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 1)), "attached corners stay square")
        // on a panel hanging from the top, the far corner is bottom-trailing
        let hanging = PanelGeometry.path(in: rect, style: PanelStyle(radius: 22, filletRadius: 0, attachment: .top, bite: 30))
        XCTAssertFalse(hanging.contains(CGPoint(x: 392, y: 8)))
        XCTAssertTrue(hanging.contains(CGPoint(x: 8, y: 8)))
    }

    /// The moon across a panel: all of it at 1, none at 0, and on the way it
    /// leaves from the bitten corner's side last.
    func testShade() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        var style = PanelStyle(radius: 22, filletRadius: 0, attachment: .bottom, bite: 30)
        style.shade = 1
        XCTAssertTrue(PanelGeometry.path(in: rect, style: style).boundingBox.isEmpty)
        style.shade = 0
        XCTAssertTrue(PanelGeometry.path(in: rect, style: style).contains(CGPoint(x: 200, y: 150)))
        style.shade = 0.5
        let half = PanelGeometry.path(in: rect, style: style)
        XCTAssertTrue(half.contains(CGPoint(x: 380, y: 20)), "the far side waxes first")
        XCTAssertFalse(half.contains(CGPoint(x: 40, y: 260)), "the bitten corner is still covered")
    }

    /// Abyss's far edge rolls; the near edge, and the corners against the
    /// frame, stay put.
    func testRippledEdge() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let style = PanelStyle(radius: 22, filletRadius: 0, attachment: .bottom, ripple: 8)
        let path = PanelGeometry.path(in: rect, style: style)
        let box = path.boundingBox
        XCTAssertEqual(box.maxY, 300, accuracy: 0.5, "the crests reach the far edge")
        XCTAssertTrue(path.contains(CGPoint(x: 200, y: 1)), "the near edge is straight")
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 1)), "attached corners stay square")
        // somewhere along the far edge it dips into the panel
        let dips = stride(from: 40.0, through: 360.0, by: 4).contains { !path.contains(CGPoint(x: $0, y: 296)) }
        XCTAssertTrue(dips)
        XCTAssertFalse(path.contains(CGPoint(x: 2, y: 298)), "free corners are rounded")
    }

    /// Forge's free corners are cut in two steps; the attached side keeps
    /// square corners and the near edge stays straight.
    func testSteppedCorners() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let floating = PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, attachment: .none, step: 10))
        XCTAssertFalse(floating.contains(CGPoint(x: 2, y: 2)), "the corner's outer step is cut")
        XCTAssertFalse(floating.contains(CGPoint(x: 7, y: 2)), "and its inner step")
        XCTAssertTrue(floating.contains(CGPoint(x: 7, y: 7)), "the step's inside corner is solid")
        XCTAssertFalse(floating.contains(CGPoint(x: 398, y: 298)))
        let attached = PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, attachment: .bottom, step: 10))
        XCTAssertTrue(attached.contains(CGPoint(x: 1, y: 1)), "attached corners stay square")
        XCTAssertFalse(attached.contains(CGPoint(x: 2, y: 298)), "free corners are stepped")
    }

    /// Melting, Forge's far edge slumps into the panel but never past it.
    func testMoltenEdge() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let path = PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, attachment: .bottom, step: 10,
                                                                   molten: 40, moltenPhase: 1))
        XCTAssertLessThanOrEqual(path.boundingBox.maxY, 300.5)
        XCTAssertTrue(path.contains(CGPoint(x: 200, y: 2)), "the near edge holds")
        let slumped = stride(from: 40.0, through: 360.0, by: 4).contains { !path.contains(CGPoint(x: $0, y: 280)) }
        XCTAssertTrue(slumped, "somewhere along the far edge it has run")
    }

    /// Frost's free corners are faceted.
    func testFacetedCorners() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let path = PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, attachment: .none, facet: 18))
        XCTAssertFalse(path.contains(CGPoint(x: 2, y: 2)))
        XCTAssertFalse(path.contains(CGPoint(x: 398, y: 298)))
        XCTAssertTrue(path.contains(CGPoint(x: 12, y: 12)))
        XCTAssertTrue(path.contains(CGPoint(x: 200, y: 150)))
    }

    /// Freezing, only what the ice has reached from the big corner is there.
    func testFreezeFront() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let style = PanelStyle(filletRadius: 0, attachment: .none, facet: 18, freeze: 0.3)
        let path = PanelGeometry.path(in: rect, style: style)
        // a floating panel's big corner is its top leading one
        XCTAssertTrue(path.contains(CGPoint(x: 40, y: 260)), "near the seed it has frozen")
        XCTAssertFalse(path.contains(CGPoint(x: 380, y: 20)), "the far corner hasn't yet")
        XCTAssertTrue(PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, freeze: 0)).isEmpty)
    }

    /// Shattering opens gaps along the cracks; the pieces between stay.
    func testShatter() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let path = PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, shatter: 0.5))
        let solid = stride(from: 10.0, through: 390.0, by: 10).filter { path.contains(CGPoint(x: $0, y: 30)) }.count
        XCTAssertGreaterThan(solid, 10, "most of the panel is still there")
        // the impact point, where every crack starts, is a gap
        XCTAssertFalse(path.contains(CGPoint(x: 248, y: 174)))
        XCTAssertTrue(PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, shatter: 1)).isEmpty)
    }

    /// Phosphor's free edges bow out to touch the rectangle at their middles
    /// and come in at the corners.
    func testBulgingTube() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let path = PanelGeometry.path(in: rect, style: PanelStyle(radius: 12, filletRadius: 0, attachment: .none, bulge: 6))
        let box = path.boundingBox
        XCTAssertEqual(box.maxY, 300, accuracy: 0.5)
        XCTAssertEqual(box.minX, 0, accuracy: 0.5)
        XCTAssertTrue(path.contains(CGPoint(x: 200, y: 298)), "the far edge's middle reaches the edge")
        XCTAssertFalse(path.contains(CGPoint(x: 30, y: 298)), "but not near its ends")
        XCTAssertFalse(path.contains(CGPoint(x: 3, y: 3)))
    }

    /// Sakura's far edge has a petal's cleft in its middle.
    func testPetalCleft() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let path = PanelGeometry.path(in: rect, style: PanelStyle(radius: 20, filletRadius: 0, attachment: .bottom, petal: 8))
        XCTAssertFalse(path.contains(CGPoint(x: 200, y: 296)), "the cleft")
        XCTAssertTrue(path.contains(CGPoint(x: 120, y: 298)), "the edge either side")
        XCTAssertTrue(path.contains(CGPoint(x: 1, y: 1)))
    }

    /// Tempest's far edge is fractured by a bolt toward its big corner.
    func testBoltFracture() {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 300)
        let path = PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, attachment: .none, bolt: 10))
        let along = stride(from: 64.0, through: 150.0, by: 2)
        XCTAssertTrue(along.contains { !path.contains(CGPoint(x: $0, y: 296)) }, "the bolt bites the leading side")
        XCTAssertTrue(path.contains(CGPoint(x: 320, y: 298)), "the trailing side is whole")
        let hanging = PanelGeometry.path(in: rect, style: PanelStyle(filletRadius: 0, attachment: .top, bolt: 10))
        XCTAssertTrue(stride(from: 240.0, through: 330.0, by: 2).contains { !hanging.contains(CGPoint(x: $0, y: 4)) },
                      "hanging from the top, it moves to the other end of the far edge")
    }
}
