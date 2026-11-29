import AppKit
import QuartzCore

/// How a Tempest panel comes and goes: struck in by lightning, and
/// discharged.
///
/// Opening: a bolt comes down out of the storm onto the panel's middle; where
/// it lands there is a white flash, and the panel is there — a touch too big,
/// snapping to size — flickering as the light dies, its edges crackling with
/// what's left of the charge. Closing: the charge builds, arcs climb all over
/// its edges and it glows white, then it flickers out and the bolt goes back
/// up into the storm with a spit of sparks.
final class TempestPanelMotion: PanelTimeline {
    struct Frame: Equatable {
        /// The bolt drawn so far, 0…1 (down onto the panel opening, up off it
        /// closing).
        var bolt: CGFloat = 0
        var boltLight: CGFloat = 0
        /// The panel's presence, flickering.
        var presence: CGFloat = 0
        /// Its size about its centre.
        var size: CGFloat = 1
        /// Arcs over its edges, 0…1.
        var arcs: CGFloat = 0
        var flash: CGFloat = 0
        /// Strikes so far, for the bolt's shape and the sparks.
        var strikes = 0
        var closing = false
    }

    static let snap = Spring(response: 0.22, damping: 0.55)
    static let descend: Double = 0.09
    static let closeDuration: Double = 0.5
    static let slack: (out: CGFloat, side: CGFloat) = (60, 40)
    var slack: (out: CGFloat, side: CGFloat) { Self.slack }

    private(set) var frame = Frame()
    var onStep: (() -> Void)?
    var onSettle: ((Bool) -> Void)?
    private let tempestLights = TempestPanelLights()
    var lights: CALayer { tempestLights.layer }

    private var clock: FrameClock?
    private var opening = false
    private var t: Double = 0
    private var size = SpringValue(1.05)
    private var closeFrom = Frame()

    init(screen: NSScreen) {
        clock = FrameClock(screen: screen) { [weak self] dt in self?.step(dt) ?? false }
    }

    deinit { clock?.stop() }

    func open() {
        opening = true
        t = 0
        size = SpringValue(1.06)
        size.target = 1
        frame = Frame(strikes: frame.strikes + 1)
        clock?.start()
    }

    func close() {
        opening = false
        t = 0
        closeFrom = frame
        closeFrom.strikes += 1
        clock?.start()
    }

    func reset() {
        clock?.stop()
        frame = Frame()
        tempestLights.clear()
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

    /// A light failing and catching: hard steps between `levels` over `span`.
    private static func flicker(_ x: Double, levels: [Double]) -> Double {
        let i = min(levels.count - 1, max(0, Int(clamp(x) * Double(levels.count))))
        return levels[i]
    }

    private func step(_ dt: Double) -> Bool {
        t += dt
        var f = frame
        var done = false
        if opening {
            f.closing = false
            f.bolt = CGFloat(Self.clamp(t / Self.descend))
            let since = t - Self.descend
            if since < 0 {
                f.presence = 0
                f.boltLight = 1
                f.flash = 0
                f.size = 1.06
            } else {
                size.advance(by: dt, spring: Self.snap)
                f.size = CGFloat(size.value)
                f.flash = CGFloat(max(0, 1 - since / 0.22))
                f.boltLight = CGFloat(Self.flicker(since / 0.3, levels: [1, 0.2, 0.9, 0.1, 0.6, 0]))
                f.presence = CGFloat(Self.flicker(since / 0.28, levels: [1, 0.35, 1, 0.6, 1, 1]))
                f.arcs = CGFloat(max(0, 1 - since / 0.55))
            }
            done = since > 0.6 && size.isSettled
            if done {
                size.settle()
                f = Frame(bolt: 0, boltLight: 0, presence: 1, size: 1, strikes: f.strikes)
            }
        } else {
            f = closeFrom
            f.closing = true
            // charging up
            f.arcs = CGFloat(Self.clamp(t / 0.18))
            f.flash = CGFloat(0.55 * Self.clamp(t / 0.2))
            f.size = 1 + 0.015 * sin(CGFloat(t) * 90) * CGFloat(Self.clamp(t / 0.2))
            // then out, and the bolt goes up
            let after = t - 0.2
            if after > 0 {
                f.presence = CGFloat(Self.flicker(after / 0.14, levels: [0.3, 1, 0.15, 0.7, 0]))
                f.flash = CGFloat(max(0, 0.9 - after / 0.18))
                f.bolt = CGFloat(Self.clamp(after / 0.07))
                f.boltLight = CGFloat(Self.flicker(after / 0.25, levels: [1, 0.3, 1, 0.1, 0]))
                f.arcs = CGFloat(max(0, 1 - after / 0.12))
            } else {
                f.presence = 1
            }
            done = t >= Self.closeDuration
            if done { f = Frame(strikes: f.strikes) }
        }
        frame = f
        onStep?()
        if done { onSettle?(opening) }
        return !done
    }

    func layout(full: NSRect, edge: OverlayEdge, style: PanelStyle) -> PanelTimelineLayout {
        let s = max(0.02, frame.size)
        let rect = NSRect(x: full.midX - full.width * s / 2, y: full.midY - full.height * s / 2,
                          width: full.width * s, height: full.height * s)
        var outline = style
        outline.filletRadius = 0
        let p = frame.presence
        return PanelTimelineLayout(
            rect: rect,
            style: outline,
            squash: true,
            hostAlpha: p,
            glassFade: p,
            chromeAlpha: p,
            bloom: frame.flash * 0.85,
            bloomColour: Tempest.flash
        )
    }

    func placeLights(rect: CGRect, edge: OverlayEdge) {
        tempestLights.place(frame, rect: rect, edge: edge)
    }
}

/// The light of a Tempest panel's strike and discharge: the bolt, the arcs
/// over its edges, and the sparks where the bolt meets it.
final class TempestPanelLights {
    let layer = CALayer()
    private let boltGlow: CAShapeLayer
    private let boltCore: CAShapeLayer
    private let arcs = CAShapeLayer()
    private let sparks = CAEmitterLayer()
    private var lastStrikes = -1
    private var sparked = false
    private var arcSeed = 0

    init() {
        let bolt = Tempest.boltLayers(in: .zero, glow: 14, core: 2.4)
        boltGlow = bolt.glow
        boltCore = bolt.core
        layer.masksToBounds = false
        layer.addSublayer(boltGlow)
        layer.addSublayer(boltCore)

        arcs.fillColor = nil
        arcs.strokeColor = Tempest.flash.cgColor
        arcs.lineWidth = 1.3
        arcs.lineJoin = .bevel
        arcs.shadowColor = Tempest.volt.cgColor
        arcs.shadowRadius = 6
        arcs.shadowOpacity = 1
        arcs.shadowOffset = .zero
        arcs.opacity = 0
        layer.addSublayer(arcs)

        sparks.emitterShape = .point
        sparks.renderMode = .additive
        sparks.birthRate = 0
        sparks.emitterCells = Tempest.crackle(rate: 500, velocity: 150, lifetime: 0.45, scale: 0.34)
        layer.addSublayer(sparks)
    }

    func place(_ frame: TempestPanelMotion.Frame, rect: CGRect, edge: OverlayEdge) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        // the bolt: from beyond the panel, on the side away from the frame
        // edge it hangs from, down onto (or up off) its middle
        let target = CGPoint(x: rect.midX, y: rect.midY)
        let reach: CGFloat = 54
        let from: CGPoint
        switch edge {
        case .bottom: from = CGPoint(x: rect.midX + 30, y: rect.maxY + reach)
        case .top: from = CGPoint(x: rect.midX - 30, y: rect.minY - reach)
        case .leading: from = CGPoint(x: rect.maxX + reach, y: rect.midY + 30)
        case .trailing: from = CGPoint(x: rect.minX - reach, y: rect.midY + 30)
        }
        if frame.strikes != lastStrikes {
            lastStrikes = frame.strikes
            sparked = false
            let path = Tempest.lightning(from: from, to: target, seed: frame.strikes * 13 + 5, roughness: 0.3, forks: 2)
            boltGlow.path = path
            boltCore.path = path
        }
        for shape in [boltGlow, boltCore] {
            shape.frame = layer.bounds
            if frame.closing {
                // going back up: drawn from the panel outward
                shape.strokeStart = 1 - frame.bolt
                shape.strokeEnd = 1
            } else {
                shape.strokeStart = 0
                shape.strokeEnd = frame.bolt
            }
            shape.opacity = Float(frame.boltLight)
        }

        // sparks where it lands, or where it leaves from
        sparks.emitterPosition = target
        if !sparked, frame.bolt >= 0.99, frame.boltLight > 0.5 {
            sparked = true
            sparks.beginTime = CACurrentMediaTime()
            sparks.birthRate = 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { [sparks] in sparks.birthRate = 0 }
        }

        // arcs over the edges, redrawn every frame they show
        if frame.arcs > 0.02 {
            arcSeed += 1
            arcs.frame = layer.bounds
            arcs.path = Tempest.arcs(round: rect.insetBy(dx: 1, dy: 1), seed: arcSeed,
                                     runs: frame.closing ? 4 : 2, amplitude: 4 + 6 * frame.arcs)
            arcs.opacity = Float(frame.arcs * (arcSeed % 3 == 0 ? 0.4 : 1))
        } else {
            arcs.opacity = 0
        }
    }

    func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        boltGlow.opacity = 0
        boltCore.opacity = 0
        arcs.opacity = 0
        sparks.birthRate = 0
        CATransaction.commit()
        sparked = false
    }
}
