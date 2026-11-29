import AppKit
import QuartzCore

/// How a Forge panel comes and goes: hammered out of a white-hot slab, and
/// melted down.
///
/// Opening: a slab of white-hot metal swells in where the panel will rest and
/// is struck twice — each blow squashes it flat for an instant, rings a shock
/// out round it and throws a spray of sparks off its edges — and between the
/// blows it cools, from white through gold and orange to its own colours.
/// Closing: it heats up again, its top edge slumps molten into it, and it
/// sinks into a glowing pool that spreads and cools, embers lifting away.
final class ForgePanelMotion: PanelTimeline {
    struct Frame: Equatable {
        /// Its size, about its centre.
        var size: CGFloat = 0.6
        /// The hammer's squash: flatter and wider while positive.
        var squash: CGFloat = 0
        /// How hot it is, 0…1 (1 white-hot).
        var heat: CGFloat = 1
        /// Closing: how far it has melted, 0…1.
        var melt: CGFloat = 0
        var phase: CGFloat = 0
        /// Blows struck so far, for the lights to answer each one.
        var blows = 0
        /// How long since the last blow, for its shock ring.
        var sinceBlow: CGFloat = 9
        var closing = false
    }

    static let swell = Spring(response: 0.34, damping: 0.62)
    /// When the blows land, and how hard.
    static let blows: [(at: Double, strength: CGFloat)] = [(0.14, 1), (0.4, 0.55)]
    static let closeDuration: Double = 0.95
    static let slack: (out: CGFloat, side: CGFloat) = (44, 44)
    var slack: (out: CGFloat, side: CGFloat) { Self.slack }

    private(set) var frame = Frame()
    var onStep: (() -> Void)?
    var onSettle: ((Bool) -> Void)?
    private let forgeLights = ForgePanelLights()
    var lights: CALayer { forgeLights.layer }

    private var clock: FrameClock?
    private var opening = false
    private var t: Double = 0
    private var size = SpringValue(0.6)
    private var closeFrom = Frame()

    init(screen: NSScreen) {
        clock = FrameClock(screen: screen) { [weak self] dt in self?.step(dt) ?? false }
    }

    deinit { clock?.stop() }

    func open() {
        opening = true
        t = 0
        size = SpringValue(0.6)
        size.target = 1
        frame = Frame()
        clock?.start()
    }

    func close() {
        opening = false
        t = 0
        closeFrom = frame
        clock?.start()
    }

    func reset() {
        clock?.stop()
        frame = Frame()
        forgeLights.clear()
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func easeIn(_ x: Double) -> Double { pow(clamp(x), 2.2) }
    private static func smooth(_ x: Double) -> Double { let c = clamp(x); return c * c * (3 - 2 * c) }
    private static func bell(_ x: Double) -> Double { sin(.pi * clamp(x)) }

    private func step(_ dt: Double) -> Bool {
        t += dt
        var f = frame
        var done = false
        if opening {
            f.closing = false
            f.melt = 0
            size.advance(by: dt, spring: Self.swell)
            f.size = CGFloat(size.value)
            // each blow flattens it for an instant, then it springs back
            var squash: CGFloat = 0
            var struck = 0
            var since: CGFloat = 9
            for blow in Self.blows where t >= blow.at {
                struck += 1
                let after = t - blow.at
                since = CGFloat(after)
                squash += blow.strength * CGFloat(exp(-after / 0.045) * cos(after * 38))
            }
            f.squash = squash * 0.11
            f.blows = struck
            f.sinceBlow = since
            // it cools from white-hot, a little faster after each blow
            f.heat = CGFloat(exp(-t / 0.32))
            done = t > 0.95 && size.isSettled
            if done {
                size.settle()
                f = Frame(size: 1, squash: 0, heat: 0, blows: f.blows, sinceBlow: 9)
            }
        } else {
            f = closeFrom
            f.closing = true
            f.squash = 0
            f.sinceBlow = 9
            f.heat = CGFloat(Self.smooth(t / 0.28) * 0.75)
            f.melt = CGFloat(Self.easeIn((t - 0.08) / 0.72))
            f.phase = closeFrom.phase + CGFloat(t * 7)
            done = t >= Self.closeDuration
            if done { f = Frame() }
        }
        frame = f
        onStep?()
        if done { onSettle?(opening) }
        return !done
    }

    func layout(full: NSRect, edge: OverlayEdge, style: PanelStyle) -> PanelTimelineLayout {
        let s = max(0.02, frame.size)
        var width = full.width * s * (1 + frame.squash * 0.5)
        var height = full.height * s * (1 - frame.squash)
        var rect = NSRect(x: full.midX - width / 2, y: full.midY - height / 2, width: width, height: height)
        var outline = style
        outline.filletRadius = 0
        if frame.closing {
            // slumping into a pool: shorter from the top, spreading at the foot
            let m = frame.melt
            height = full.height * (1 - 0.88 * m)
            width = full.width * (1 + 0.1 * m)
            rect = NSRect(x: full.midX - width / 2, y: full.minY - 6 * m, width: width, height: max(2, height))
            outline.molten = (8 + 0.4 * height) * min(1, m * 2.2)
            outline.moltenPhase = frame.phase
        }
        let fade = frame.closing ? CGFloat(1 - Self.smooth((Double(frame.melt) - 0.45) / 0.5)) : 1
        // white-hot, through gold, to orange
        let h = frame.heat
        let colour = h > 0.5
            ? (Forge.gold.blended(withFraction: (h - 0.5) * 2, of: .white) ?? .white)
            : (Forge.molten.blended(withFraction: h * 2, of: Forge.gold) ?? Forge.molten)
        return PanelTimelineLayout(
            rect: rect,
            style: outline,
            squash: true,
            hostAlpha: frame.closing ? fade : Motion.ramp(1 - h, from: 0.05, to: 0.55),
            glassFade: frame.closing ? fade : Motion.ramp(frame.size, from: 0.7, to: 0.95),
            chromeAlpha: frame.closing ? fade : Motion.ramp(1 - h, from: 0.2, to: 0.8),
            bloom: frame.closing ? h * 0.55 : h * 0.95,
            bloomColour: frame.closing ? Forge.molten : colour
        )
    }

    func placeLights(rect: CGRect, edge: OverlayEdge) {
        forgeLights.place(frame, rect: rect)
    }
}

/// The light of a Forge panel's making and unmaking: the glow of the hot
/// slab round it, a shock ring and a spray of sparks with each blow, and the
/// pool's glow and the embers as it melts.
final class ForgePanelLights {
    let layer = CALayer()
    private let halo = CAShapeLayer()
    private let ring = CAShapeLayer()
    private let spray = CAEmitterLayer()
    private let embers = CAEmitterLayer()
    private let pool = CAGradientLayer()
    private var lastBlows = 0
    private var meltStarted = false

    init() {
        layer.masksToBounds = false

        halo.fillColor = nil
        halo.lineWidth = 3
        halo.strokeColor = Forge.gold.cgColor
        halo.shadowColor = Forge.molten.cgColor
        halo.shadowRadius = 14
        halo.shadowOpacity = 1
        halo.shadowOffset = .zero
        halo.opacity = 0
        layer.addSublayer(halo)

        ring.fillColor = nil
        ring.lineWidth = 2
        ring.strokeColor = NSColor.white.withAlphaComponent(0.85).cgColor
        ring.shadowColor = Forge.gold.cgColor
        ring.shadowRadius = 6
        ring.shadowOpacity = 1
        ring.shadowOffset = .zero
        ring.opacity = 0
        layer.addSublayer(ring)

        pool.type = .radial
        pool.colors = [Forge.gold.withAlphaComponent(0.8).cgColor, Forge.molten.withAlphaComponent(0.4).cgColor,
                       NSColor.clear.cgColor]
        pool.locations = [0, 0.4, 1]
        pool.startPoint = CGPoint(x: 0.5, y: 0.5)
        pool.endPoint = CGPoint(x: 1, y: 1)
        pool.opacity = 0
        layer.addSublayer(pool)

        spray.emitterShape = .rectangle
        spray.emitterMode = .outline
        spray.renderMode = .additive
        spray.birthRate = 0
        spray.emitterCells = Forge.spray(rate: 420, velocity: 160, lifetime: 0.9, scale: 0.24)
        layer.addSublayer(spray)

        embers.emitterShape = .line
        embers.renderMode = .additive
        embers.birthRate = 0
        embers.emitterCells = Forge.embers(rate: 90, velocity: 60, lifetime: 1.3, scale: 0.32)
        layer.addSublayer(embers)
    }

    func place(_ frame: ForgePanelMotion.Frame, rect: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        // the slab's own glow, fading as it cools
        halo.path = CGPath(roundedRect: rect.insetBy(dx: -1, dy: -1), cornerWidth: 8, cornerHeight: 8, transform: nil)
        halo.opacity = Float(frame.closing ? frame.heat * (1 - frame.melt) : frame.heat)

        // each blow: a shock ring and a spray of sparks
        spray.emitterPosition = CGPoint(x: rect.midX, y: rect.midY)
        spray.emitterSize = rect.size
        if frame.blows > lastBlows {
            spray.beginTime = CACurrentMediaTime()
            spray.birthRate = frame.blows == 1 ? 1 : 0.6
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [spray] in spray.birthRate = 0 }
        }
        lastBlows = frame.blows
        if frame.sinceBlow < 0.35 {
            let k = frame.sinceBlow / 0.35
            let reach = 34 * k
            ring.path = CGPath(roundedRect: rect.insetBy(dx: -reach, dy: -reach),
                               cornerWidth: 10 + reach, cornerHeight: 10 + reach, transform: nil)
            ring.opacity = Float((1 - k) * 0.9)
        } else {
            ring.opacity = 0
        }

        // melting: a pool spreading under it, embers lifting off
        if frame.closing {
            let poolWidth = rect.width * (1.1 + 0.3 * frame.melt)
            pool.frame = CGRect(x: rect.midX - poolWidth / 2, y: rect.minY - 18, width: poolWidth, height: 44)
            pool.opacity = Float(sin(.pi * min(1, frame.melt * 1.05)))
            embers.emitterPosition = CGPoint(x: rect.midX, y: rect.maxY - 2)
            embers.emitterSize = CGSize(width: rect.width * 0.9, height: 1)
            if !meltStarted, frame.melt > 0.05 {
                meltStarted = true
                embers.beginTime = CACurrentMediaTime()
                embers.birthRate = 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [embers] in embers.birthRate = 0 }
            }
        } else {
            pool.opacity = 0
            meltStarted = false
        }
    }

    func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        halo.opacity = 0
        ring.opacity = 0
        pool.opacity = 0
        spray.birthRate = 0
        embers.birthRate = 0
        CATransaction.commit()
        lastBlows = 0
        meltStarted = false
    }
}
