import AppKit
import QuartzCore

/// How a Sakura panel comes and goes: unrolled like a hanging scroll, and
/// rolled up again.
///
/// Opening: two gilt rollers stand together where the panel's middle will
/// be and part, unrolling the picture between them on an easy spring,
/// petals shaken loose off them as they travel; at full width they fade and
/// a soft blush of pink settles over the panel. Closing: the rollers come
/// back at its edges and roll it up to the middle, then a gust carries a
/// flurry of petals away from where it was.
final class SakuraPanelMotion: PanelTimeline {
    struct Frame: Equatable {
        /// 0…1 of its width unrolled.
        var width: CGFloat = 0.04
        /// The rollers' presence, 0…1.
        var rollers: CGFloat = 1
        /// How fast the rollers are moving, for the petals they shed.
        var shedding = false
        var blush: CGFloat = 0
        var bursts = 0
        var closing = false
    }

    static let unroll = Spring(response: 0.5, damping: 0.8)
    static let closeDuration: Double = 0.7
    static let slack: (out: CGFloat, side: CGFloat) = (30, 36)
    var slack: (out: CGFloat, side: CGFloat) { Self.slack }

    private(set) var frame = Frame()
    var onStep: (() -> Void)?
    var onSettle: ((Bool) -> Void)?
    private let sakuraLights = SakuraPanelLights()
    var lights: CALayer { sakuraLights.layer }

    private var clock: FrameClock?
    private var opening = false
    private var t: Double = 0
    private var width = SpringValue(0.04)
    private var arrivedAt: Double?
    private var closeFrom = Frame()

    init(screen: NSScreen) {
        clock = FrameClock(screen: screen) { [weak self] dt in self?.step(dt) ?? false }
    }

    deinit { clock?.stop() }

    func open() {
        opening = true
        t = 0
        arrivedAt = nil
        width = SpringValue(Double(frame.width))
        width.target = 1
        frame = Frame(width: frame.width)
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
        sakuraLights.clear()
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func easeIn(_ x: Double) -> Double { pow(clamp(x), 2.2) }
    private static func smooth(_ x: Double) -> Double { let c = clamp(x); return c * c * (3 - 2 * c) }

    private func step(_ dt: Double) -> Bool {
        t += dt
        var f = frame
        var done = false
        if opening {
            f.closing = false
            // a beat with the rollers together before they part
            if t > 0.08 { width.advance(by: dt, spring: Self.unroll) }
            f.width = CGFloat(max(0.04, width.value))
            f.shedding = abs(width.velocity) > 0.4
            if arrivedAt == nil, width.value > 0.985 { arrivedAt = t }
            if let arrived = arrivedAt {
                let since = t - arrived
                f.rollers = CGFloat(1 - Self.smooth(since / 0.3))
                f.blush = CGFloat(0.22 * sin(.pi * Self.clamp(since / 0.6)))
                done = since > 0.6 && width.isSettled
            } else {
                f.rollers = CGFloat(Self.smooth(t / 0.08))
            }
            if done {
                width.settle()
                f = Frame(width: 1, rollers: 0, bursts: f.bursts)
            }
        } else {
            f = closeFrom
            f.closing = true
            f.blush = 0
            f.rollers = CGFloat(Self.smooth(t / 0.1))
            let roll = Self.easeIn((t - 0.06) / 0.42)
            f.width = max(0.02, closeFrom.width * CGFloat(1 - roll))
            f.shedding = roll > 0.05 && roll < 0.98
            if t > 0.48 {
                f.rollers = CGFloat(1 - Self.smooth((t - 0.48) / 0.16))
                f.bursts = closeFrom.bursts + 1
            }
            done = t >= Self.closeDuration
            if done { f = Frame(width: 0.04, rollers: 0, bursts: f.bursts) }
        }
        frame = f
        onStep?()
        if done { onSettle?(opening) }
        return !done
    }

    func layout(full: NSRect, edge: OverlayEdge, style: PanelStyle) -> PanelTimelineLayout {
        let width = max(4, full.width * frame.width)
        let rect = NSRect(x: full.midX - width / 2, y: full.minY, width: width, height: full.height)
        var outline = style
        outline.filletRadius = 0
        let gone = frame.closing ? CGFloat(1 - Self.smooth((Double(1 - frame.width / max(0.01, closeFrom.width)) - 0.7) / 0.3)) : 1
        return PanelTimelineLayout(
            rect: rect,
            style: outline,
            squash: false,
            hostAlpha: frame.closing ? gone : Motion.ramp(frame.width, from: 0.08, to: 0.6),
            glassFade: frame.closing ? gone : 1,
            chromeAlpha: frame.closing ? gone : Motion.ramp(frame.width, from: 0.3, to: 0.9),
            bloom: frame.blush,
            bloomColour: Sakura.petal
        )
    }

    func placeLights(rect: CGRect, edge: OverlayEdge) {
        sakuraLights.place(frame, rect: rect)
    }
}

/// The rollers of a Sakura panel's scroll, and the petals they shed.
final class SakuraPanelLights {
    let layer = CALayer()
    private var rollers: [CAGradientLayer] = []
    private var knobs: [CALayer] = []
    private var sheds: [CAEmitterLayer] = []
    private let flurry = CAEmitterLayer()
    private var lastBursts = 0

    init() {
        layer.masksToBounds = false
        for index in 0..<2 {
            let roller = CAGradientLayer()
            // gilt, lit from the left
            roller.colors = [Sakura.lantern.blended(withFraction: 0.5, of: .black)?.cgColor ?? Sakura.lantern.cgColor,
                             NSColor.white.cgColor, Sakura.lantern.cgColor,
                             Sakura.lantern.blended(withFraction: 0.6, of: .black)?.cgColor ?? Sakura.lantern.cgColor]
            roller.locations = [0, 0.3, 0.55, 1]
            roller.startPoint = CGPoint(x: 0, y: 0.5)
            roller.endPoint = CGPoint(x: 1, y: 0.5)
            roller.cornerRadius = 3
            roller.shadowColor = Sakura.lantern.cgColor
            roller.shadowRadius = 8
            roller.shadowOpacity = 0.9
            roller.shadowOffset = .zero
            roller.opacity = 0
            layer.addSublayer(roller)
            rollers.append(roller)
            // a lacquered knob at each end
            for _ in 0..<2 {
                let knob = CALayer()
                knob.backgroundColor = Sakura.petal.cgColor
                knob.cornerRadius = 4.5
                knob.shadowColor = Sakura.petal.cgColor
                knob.shadowRadius = 4
                knob.shadowOpacity = 1
                knob.shadowOffset = .zero
                knob.opacity = 0
                layer.addSublayer(knob)
                knobs.append(knob)
            }
            let shed = CAEmitterLayer()
            // a rectangle one point wide: a line emitter only runs along x
            shed.emitterShape = .rectangle
            shed.renderMode = .unordered
            shed.birthRate = 0
            // shaken off outward, away from the picture
            let cells = Sakura.petals(rate: 40, velocity: 40, lifetime: 1.4, scale: 0.3, wind: 0)
            for cell in cells { cell.emissionLongitude = index == 0 ? .pi : 0 }
            shed.emitterCells = cells
            layer.addSublayer(shed)
            sheds.append(shed)
        }
        flurry.emitterShape = .point
        flurry.renderMode = .unordered
        flurry.birthRate = 0
        let cells = Sakura.petals(rate: 320, velocity: 180, lifetime: 1.5, scale: 0.42, wind: 60)
        for cell in cells { cell.emissionLongitude = 0; cell.emissionRange = .pi * 2 }
        flurry.emitterCells = cells
        layer.addSublayer(flurry)
    }

    func place(_ frame: SakuraPanelMotion.Frame, rect: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let thickness: CGFloat = 7
        let overhang: CGFloat = 7
        for (index, x) in [rect.minX, rect.maxX].enumerated() {
            let roller = rollers[index]
            roller.frame = CGRect(x: x - thickness / 2, y: rect.minY - overhang, width: thickness,
                                  height: rect.height + overhang * 2)
            roller.shadowPath = CGPath(roundedRect: roller.bounds, cornerWidth: 3, cornerHeight: 3, transform: nil)
            roller.opacity = Float(frame.rollers)
            for (end, y) in [rect.minY - overhang - 4, rect.maxY + overhang - 5].enumerated() {
                let knob = knobs[index * 2 + end]
                knob.frame = CGRect(x: x - 4.5, y: y, width: 9, height: 9)
                knob.opacity = Float(frame.rollers)
            }
            let shed = sheds[index]
            shed.emitterPosition = CGPoint(x: x, y: rect.midY)
            shed.emitterSize = CGSize(width: 1, height: rect.height)
            shed.birthRate = frame.shedding && frame.rollers > 0.3 ? 1 : 0
        }

        flurry.emitterPosition = CGPoint(x: rect.midX, y: rect.midY)
        if frame.bursts > lastBursts, frame.closing {
            flurry.beginTime = CACurrentMediaTime()
            flurry.birthRate = 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [flurry] in flurry.birthRate = 0 }
        }
        lastBursts = frame.bursts
    }

    func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for roller in rollers { roller.opacity = 0 }
        for knob in knobs { knob.opacity = 0 }
        for shed in sheds { shed.birthRate = 0 }
        flurry.birthRate = 0
        CATransaction.commit()
        lastBursts = 0
    }
}
