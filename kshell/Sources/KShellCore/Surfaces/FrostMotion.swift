import AppKit
import QuartzCore

/// How a Frost panel comes and goes: it freezes over, and it shatters.
///
/// Opening: the pane freezes into being — a spiky front of ice crystals grows
/// out of its big free corner until the whole of it has frozen, glitter
/// flickering along the front as it goes — then it settles with a faint chill
/// and a glint runs across it. Closing: it cracks from a point near its
/// middle, the cracks run out to its edges in a flash, then open into gaps as
/// the pieces drop away, the shards tumbling and glittering out.
final class FrostPanelMotion: PanelTimeline {
    struct Frame: Equatable {
        /// 0…1 frozen over.
        var freeze: CGFloat = 0
        /// The cracks running out, 0…1, and opening, 0…1.
        var crack: CGFloat = 0
        var shatter: CGFloat = 0
        /// How far the pieces have dropped, in points.
        var drop: CGFloat = 0
        /// The glint crossing it once it has frozen, 0…1 (0 none).
        var glint: CGFloat = 0
        var chill: CGFloat = 0
        /// Bursts of shards so far.
        var bursts = 0
        var closing = false
    }

    static let freezeDuration: Double = 0.55
    static let closeDuration: Double = 0.75
    static let slack: (out: CGFloat, side: CGFloat) = (40, 40)
    var slack: (out: CGFloat, side: CGFloat) { Self.slack }

    private(set) var frame = Frame()
    var onStep: (() -> Void)?
    var onSettle: ((Bool) -> Void)?
    private let frostLights = FrostPanelLights()
    var lights: CALayer { frostLights.layer }

    private var clock: FrameClock?
    private var opening = false
    private var t: Double = 0
    private var closeFrom = Frame()

    init(screen: NSScreen) {
        clock = FrameClock(screen: screen) { [weak self] dt in self?.step(dt) ?? false }
    }

    deinit { clock?.stop() }

    func open() {
        opening = true
        // freezing on from wherever it had got to
        t = Double(frame.freeze) * Self.freezeDuration
        frame = Frame(freeze: frame.freeze)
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
        frostLights.clear()
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func easeOut(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 2.6) }
    private static func easeIn(_ x: Double) -> Double { pow(clamp(x), 2) }
    private static func smooth(_ x: Double) -> Double { let c = clamp(x); return c * c * (3 - 2 * c) }

    private func step(_ dt: Double) -> Bool {
        t += dt
        var f = frame
        var done = false
        if opening {
            f.closing = false
            f.crack = 0
            f.shatter = 0
            f.drop = 0
            f.freeze = CGFloat(Self.easeOut(t / Self.freezeDuration))
            f.chill = CGFloat(0.5 * (1 - Self.smooth((t - 0.2) / 0.6)))
            f.glint = CGFloat(Self.clamp((t - Self.freezeDuration + 0.05) / 0.45))
            done = t >= Self.freezeDuration + 0.42
            if done { f = Frame(freeze: 1) }
        } else {
            f = closeFrom
            f.closing = true
            f.glint = 0
            f.freeze = max(closeFrom.freeze, 0.001)
            f.crack = CGFloat(Self.easeOut(t / 0.12))
            f.shatter = CGFloat(Self.easeIn((t - 0.14) / 0.45))
            f.drop = CGFloat(Self.easeIn((t - 0.14) / 0.6)) * 30
            f.chill = CGFloat(0.45 * sin(.pi * Self.clamp(t / 0.25)))
            f.bursts = closeFrom.bursts + (t >= 0.14 ? 1 : 0)
            done = t >= Self.closeDuration
            if done { f = Frame() }
        }
        frame = f
        onStep?()
        if done { onSettle?(opening) }
        return !done
    }

    func layout(full: NSRect, edge: OverlayEdge, style: PanelStyle) -> PanelTimelineLayout {
        var rect = full
        if frame.closing {
            // a hair smaller as it breaks, then falling
            let shrink = 1 - 0.04 * frame.shatter
            rect = NSRect(x: full.midX - full.width * shrink / 2, y: full.midY - full.height * shrink / 2 - frame.drop,
                          width: full.width * shrink, height: full.height * shrink)
        }
        var outline = style
        outline.filletRadius = 0
        outline.freeze = frame.closing ? 1 : frame.freeze
        outline.shatter = frame.shatter
        let gone = frame.closing ? CGFloat(1 - Self.smooth((Double(frame.shatter) - 0.3) / 0.7)) : 1
        return PanelTimelineLayout(
            rect: rect,
            style: outline,
            squash: false,
            hostAlpha: frame.closing ? gone : Motion.ramp(frame.freeze, from: 0.25, to: 0.85),
            glassFade: frame.closing ? gone : 1,
            chromeAlpha: frame.closing ? gone : Motion.ramp(frame.freeze, from: 0.4, to: 1),
            bloom: frame.chill,
            bloomColour: Frost.ice
        )
    }

    func placeLights(rect: CGRect, edge: OverlayEdge) {
        frostLights.place(frame, rect: rect, attachment: .none)
    }
}

/// The light of a Frost panel's coming and going: glitter along the frost
/// front as it grows, a glint across it once frozen, and the cracks flashing
/// out and the shards falling as it breaks.
final class FrostPanelLights {
    let layer = CALayer()
    private let front = CAShapeLayer()
    private let frontGlitter = CAEmitterLayer()
    private let glint = CAGradientLayer()
    private let glintMask = CAShapeLayer()
    private let cracks = CAShapeLayer()
    private let shards = CAEmitterLayer()
    private var lastBursts = 0

    init() {
        layer.masksToBounds = false

        front.fillColor = nil
        front.strokeColor = NSColor.white.withAlphaComponent(0.85).cgColor
        front.lineWidth = 1.2
        front.lineJoin = .miter
        front.shadowColor = Frost.ice.cgColor
        front.shadowRadius = 6
        front.shadowOpacity = 1
        front.shadowOffset = .zero
        front.opacity = 0
        layer.addSublayer(front)

        frontGlitter.emitterShape = .circle
        frontGlitter.emitterMode = .outline
        frontGlitter.renderMode = .additive
        frontGlitter.birthRate = 0
        frontGlitter.emitterCells = Frost.glitter(rate: 160, velocity: 20, lifetime: 0.6, scale: 0.22)
        layer.addSublayer(frontGlitter)

        glint.colors = [NSColor.clear.cgColor, NSColor.white.withAlphaComponent(0.5).cgColor, NSColor.clear.cgColor]
        glint.startPoint = CGPoint(x: 0, y: 0.5)
        glint.endPoint = CGPoint(x: 1, y: 0.5)
        glint.mask = glintMask
        glint.opacity = 0
        layer.addSublayer(glint)

        cracks.fillColor = nil
        cracks.strokeColor = NSColor.white.cgColor
        cracks.lineWidth = 1.3
        cracks.lineJoin = .miter
        cracks.shadowColor = Frost.ice.cgColor
        cracks.shadowRadius = 5
        cracks.shadowOpacity = 1
        cracks.shadowOffset = .zero
        cracks.opacity = 0
        layer.addSublayer(cracks)

        shards.emitterShape = .rectangle
        shards.emitterMode = .volume
        shards.renderMode = .additive
        shards.birthRate = 0
        shards.emitterCells = Frost.shards(rate: 260, velocity: 90, lifetime: 1.1, scale: 0.5)
            + Frost.glitter(rate: 200, velocity: 80, lifetime: 0.8, scale: 0.3)
        layer.addSublayer(shards)
    }

    func place(_ frame: FrostPanelMotion.Frame, rect: CGRect, attachment: PanelAttachment) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let local = CGRect(origin: .zero, size: rect.size)
        let style = PanelStyle(attachment: attachment, freeze: frame.freeze)

        // the front, while it grows, and the glitter along it
        if !frame.closing, frame.freeze > 0.01, frame.freeze < 0.995 {
            front.frame = rect
            front.path = PanelGeometry.frostFront(in: local, style: style)
            let clip = CAShapeLayer()
            clip.path = CGPath(rect: local, transform: nil)
            front.mask = clip
            front.opacity = Float(0.9 * (1 - frame.freeze * 0.6))
            let seed = PanelGeometry.frostSeed(in: local, style: style)
            let reach = hypot(rect.width, rect.height) * 1.05 * frame.freeze
            frontGlitter.emitterPosition = CGPoint(x: rect.minX + seed.x, y: rect.minY + seed.y)
            frontGlitter.emitterSize = CGSize(width: reach * 2, height: reach * 2)
            frontGlitter.birthRate = 1
        } else {
            front.opacity = 0
            frontGlitter.birthRate = 0
        }

        // the glint across the frozen pane
        if frame.glint > 0.001, frame.glint < 0.999 {
            glint.frame = rect
            glintMask.frame = CGRect(origin: .zero, size: rect.size)
            glintMask.path = CGPath(rect: glintMask.frame, transform: nil)
            let band: CGFloat = 0.12
            let at = -band + (1 + 2 * band) * frame.glint
            glint.locations = [NSNumber(value: Double(at - band)), NSNumber(value: Double(at)), NSNumber(value: Double(at + band))]
            glint.opacity = Float(sin(.pi * frame.glint))
        } else {
            glint.opacity = 0
        }

        // the cracks flashing out, then the pieces going
        if frame.closing {
            cracks.frame = rect
            cracks.path = PanelGeometry.frostCracks(in: local, style: style)
            let clip = CAShapeLayer()
            clip.path = CGPath(rect: local.insetBy(dx: -2, dy: -2), transform: nil)
            cracks.mask = clip
            cracks.strokeEnd = frame.crack
            cracks.opacity = Float(1 - frame.shatter)
            shards.emitterPosition = CGPoint(x: rect.midX, y: rect.midY)
            shards.emitterSize = rect.size
            if frame.bursts > lastBursts {
                shards.beginTime = CACurrentMediaTime()
                shards.birthRate = 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [shards] in shards.birthRate = 0 }
            }
            lastBursts = frame.bursts
        } else {
            cracks.opacity = 0
            lastBursts = frame.bursts
        }
    }

    func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        front.opacity = 0
        glint.opacity = 0
        cracks.opacity = 0
        frontGlitter.birthRate = 0
        shards.birthRate = 0
        CATransaction.commit()
        lastBursts = 0
    }
}
