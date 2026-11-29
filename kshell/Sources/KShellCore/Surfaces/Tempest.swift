import AppKit
import QuartzCore
import SwiftUI

/// The Tempest theme: a thunderstorm over a black sea.
///
/// Storm blue and the white-violet of a lightning flash on slate, bolt yellow
/// for the strike itself. Panels arrive by lightning — a bolt comes down onto
/// the spot, the flash leaves the panel there with its edges still crackling
/// — and leave by discharging: the charge builds, arcs climb its edges, and
/// it goes back up as a bolt in a flicker. The frame hums with current that
/// now and then crawls round its rim; rain streaks down behind the windows
/// and the sky behind them flashes; the pointer crackles; and switching to
/// the theme brings the storm in with a downpour and two great strikes.
///
/// The always-on pieces move together on the wall clock (`gustPeriod`) and are
/// still in between, so the displays rest.
public enum Tempest {
    public private(set) static var active = false
    /// Storm blue, the colour of the charge (the theme's accent).
    static var volt = NSColor(red: 0.56, green: 0.64, blue: 1, alpha: 1)
    /// The flash: white with a violet cast (the highlight).
    static var flash = NSColor(red: 0.9, green: 0.92, blue: 1, alpha: 1)
    /// Bolt yellow (the theme's `mid`).
    static var bolt = NSColor(red: 1, green: 0.89, blue: 0.36, alpha: 1)
    /// The storm, at night.
    static let slate = NSColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 1)

    /// How deep a resting panel's bolt fracture is (see `PanelStyle.bolt`).
    static let panelBolt: CGFloat = 10
    /// How often the storm stirs; shared so every display rests at once.
    static let gustPeriod: TimeInterval = 20

    public static func isTempest(_ theme: Theme) -> Bool {
        theme.effects == "tempest" || theme.name?.lowercased() == "tempest"
    }

    /// Follow the theme; true when the storm has just broken.
    @discardableResult
    static func update(for theme: Theme) -> Bool {
        let was = active
        active = isTempest(theme)
        if let colour = theme.accent?.nsColor { volt = colour }
        if let colour = theme.highlight?.nsColor { flash = colour }
        if let colour = theme.mid?.nsColor { bolt = colour }
        return active && !was
    }

    // MARK: lightning

    /// A small deterministic random source, so a seed draws the same bolt.
    struct Dice {
        private var state: UInt64
        init(_ seed: Int) { state = UInt64(truncatingIfNeeded: seed) &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407 }
        mutating func next() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) & 0xffffff) / CGFloat(0xffffff)
        }
    }

    /// The points of a jagged run from `a` to `b`: the midpoint of every
    /// segment pushed sideways, again and again.
    static func jag(from a: CGPoint, to b: CGPoint, roughness: CGFloat, depth: Int, dice: inout Dice) -> [CGPoint] {
        var points = [a, b]
        var spread = hypot(b.x - a.x, b.y - a.y) * roughness
        for _ in 0..<depth {
            var next: [CGPoint] = [points[0]]
            for i in 1..<points.count {
                let p = points[i - 1], q = points[i]
                let length = max(0.001, hypot(q.x - p.x, q.y - p.y))
                let normal = CGPoint(x: -(q.y - p.y) / length, y: (q.x - p.x) / length)
                let push = (dice.next() - 0.5) * spread
                next.append(CGPoint(x: (p.x + q.x) / 2 + normal.x * push, y: (p.y + q.y) / 2 + normal.y * push))
                next.append(q)
            }
            points = next
            spread *= 0.55
        }
        return points
    }

    /// A bolt of lightning from `a` to `b`, with forks off it.
    static func lightning(from a: CGPoint, to b: CGPoint, seed: Int, roughness: CGFloat = 0.32,
                          forks: Int = 3) -> CGPath {
        var dice = Dice(seed)
        let path = CGMutablePath()
        let main = jag(from: a, to: b, roughness: roughness, depth: 6, dice: &dice)
        path.addLines(between: main)
        let length = hypot(b.x - a.x, b.y - a.y)
        let heading = atan2(b.y - a.y, b.x - a.x)
        for _ in 0..<forks {
            let at = main[Int(dice.next() * CGFloat(main.count - 8)) + 2]
            let turn = (dice.next() > 0.5 ? 1 : -1) * (0.4 + dice.next() * 0.5)
            let reach = length * (0.12 + dice.next() * 0.2)
            let end = CGPoint(x: at.x + reach * cos(heading + turn), y: at.y + reach * sin(heading + turn))
            path.addLines(between: jag(from: at, to: end, roughness: roughness * 1.1, depth: 4, dice: &dice))
        }
        return path
    }

    /// Arcs of current crawling over part of an outline: the outline's points
    /// jittered sideways, a few separate runs of it. In `rect`'s space.
    static func arcs(round rect: CGRect, seed: Int, runs: Int, amplitude: CGFloat) -> CGPath {
        var dice = Dice(seed)
        let path = CGMutablePath()
        let perimeter = 2 * (rect.width + rect.height)
        guard perimeter > 0 else { return path }
        func point(at s: CGFloat) -> (CGPoint, CGPoint) {
            var d = s.truncatingRemainder(dividingBy: perimeter)
            if d < 0 { d += perimeter }
            if d < rect.width { return (CGPoint(x: rect.minX + d, y: rect.minY), CGPoint(x: 0, y: -1)) }
            d -= rect.width
            if d < rect.height { return (CGPoint(x: rect.maxX, y: rect.minY + d), CGPoint(x: 1, y: 0)) }
            d -= rect.height
            if d < rect.width { return (CGPoint(x: rect.maxX - d, y: rect.maxY), CGPoint(x: 0, y: 1)) }
            d -= rect.width
            return (CGPoint(x: rect.minX, y: rect.maxY - d), CGPoint(x: -1, y: 0))
        }
        for _ in 0..<runs {
            let start = dice.next() * perimeter
            let length = 40 + dice.next() * 90
            var s: CGFloat = 0
            var first = true
            while s <= length {
                let (p, normal) = point(at: start + s)
                let push = (dice.next() - 0.35) * amplitude
                let q = CGPoint(x: p.x + normal.x * push, y: p.y + normal.y * push)
                if first { path.move(to: q); first = false } else { path.addLine(to: q) }
                s += 5 + dice.next() * 7
            }
        }
        return path
    }

    // MARK: images

    /// A spark: a hard white point with four short rays.
    static let spark: CGImage = {
        let size: CGFloat = 18
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let c = size / 2
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1.2)
        ctx.setLineCap(.round)
        for a in stride(from: CGFloat(0.3), to: .pi * 2, by: .pi / 2) {
            ctx.move(to: CGPoint(x: c + 2 * cos(a), y: c + 2 * sin(a)))
            ctx.addLine(to: CGPoint(x: c + 7 * cos(a + 0.25), y: c + 7 * sin(a + 0.25)))
        }
        ctx.strokePath()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: c - 2, y: c - 2, width: 4, height: 4))
        return ctx.makeImage()!
    }()

    /// A raindrop's streak.
    static let streak: CGImage = {
        let width: CGFloat = 4, height: CGFloat = 40
        let ctx = CGContext(
            data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let fall = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
                              locations: [0, 1])!
        ctx.clip(to: CGRect(x: 1.4, y: 0, width: 1.2, height: height))
        ctx.drawLinearGradient(fall, start: CGPoint(x: 2, y: 0), end: CGPoint(x: 2, y: height), options: [])
        return ctx.makeImage()!
    }()

    /// Crackle: sparks spitting out every way, gone in a blink.
    static func crackle(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(flash, Float(1)), (volt, Float(0.8)), (bolt, Float(0.3))].map { colour, share in
            let cell = Arcane.cell(spark, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.emissionRange = .pi * 2
            cell.yAcceleration = -velocity * 0.6
            cell.spin = 6
            cell.spinRange = 12
            cell.scaleSpeed = -scale * 0.8
            return cell
        }
    }

    /// Rain: streaks driven down and a little sideways.
    static func rain(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(flash, Float(1)), (volt, Float(0.6))].map { colour, share in
            let cell = Arcane.cell(streak, colour: colour.withAlphaComponent(0.55), birthRate: rate * share,
                                   lifetime: lifetime, velocity: velocity, scale: scale)
            cell.emissionLongitude = -.pi / 2 - 0.12
            cell.emissionRange = 0.02
            cell.velocityRange = velocity * 0.2
            cell.yAcceleration = -velocity * 0.5
            cell.xAcceleration = 0
            cell.spin = 0
            cell.spinRange = 0
            cell.scaleRange = scale * 0.3
            cell.scaleSpeed = 0
            cell.alphaSpeed = 0
            return cell
        }
    }

    /// Two layers for a bolt: a wide glow and a hot core.
    static func boltLayers(in bounds: CGRect, glow: CGFloat = 12, core: CGFloat = 2.2) -> (glow: CAShapeLayer, core: CAShapeLayer) {
        let halo = CAShapeLayer()
        let hot = CAShapeLayer()
        for (shape, width, colour) in [(halo, glow, volt.withAlphaComponent(0.35)), (hot, core, NSColor.white)] {
            shape.frame = bounds
            shape.fillColor = nil
            shape.strokeColor = colour.cgColor
            shape.lineWidth = width
            shape.lineJoin = .bevel
            shape.lineCap = .round
            shape.opacity = 0
        }
        hot.shadowColor = flash.cgColor
        hot.shadowRadius = 6
        hot.shadowOpacity = 1
        hot.shadowOffset = .zero
        return (halo, hot)
    }
}

// MARK: - menus

/// Over a Tempest menu: a rim charged storm blue, current crawling over it in
/// short arcs every few seconds, faint rain running down behind the content,
/// and a flash as it opens.
final class TempestChromeView: NSView, ThemeChrome {
    private let rim = CAShapeLayer()
    private let arcs = CAShapeLayer()
    private let rain = CAEmitterLayer()
    private let flashLayer = CALayer()
    private let crackle = CAEmitterLayer()
    private var crawl: Recurring?
    private var seed = 1

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        rain.emitterShape = .line
        rain.renderMode = .additive
        let drops = Tempest.rain(rate: 14, velocity: 260, lifetime: 1.4, scale: 0.4)
        for cell in drops { cell.color = Tempest.volt.withAlphaComponent(0.12).cgColor }
        rain.emitterCells = drops
        layer?.addSublayer(rain)

        flashLayer.backgroundColor = Tempest.flash.cgColor
        flashLayer.opacity = 0
        layer?.addSublayer(flashLayer)

        crackle.emitterShape = .rectangle
        crackle.emitterMode = .outline
        crackle.renderMode = .additive
        crackle.birthRate = 0
        crackle.emitterCells = Tempest.crackle(rate: 50, velocity: 60, lifetime: 0.35, scale: 0.3)
        layer?.addSublayer(crackle)

        arcs.fillColor = nil
        arcs.strokeColor = Tempest.flash.cgColor
        arcs.lineWidth = 1.2
        arcs.lineJoin = .bevel
        arcs.shadowColor = Tempest.volt.cgColor
        arcs.shadowRadius = 6
        arcs.shadowOpacity = 1
        arcs.shadowOffset = .zero
        arcs.opacity = 0
        layer?.addSublayer(arcs)

        rim.fillColor = nil
        rim.strokeColor = Tempest.volt.withAlphaComponent(0.6).cgColor
        rim.lineWidth = 1.2
        rim.shadowColor = Tempest.volt.cgColor
        rim.shadowRadius = 8
        rim.shadowOpacity = 1
        rim.shadowOffset = .zero
        layer?.addSublayer(rim)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func fit(size: NSSize, style: PanelStyle?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let bounds = CGRect(origin: .zero, size: size)
        rim.frame = bounds
        rim.path = style.map { PanelGeometry.path(in: bounds.insetBy(dx: 0.6, dy: 0.6), style: $0) }
            ?? CGPath(roundedRect: bounds.insetBy(dx: 0.6, dy: 0.6), cornerWidth: 10, cornerHeight: 10, transform: nil)
        rim.bakeGlow(shape: rim.path, width: rim.lineWidth)
        arcs.frame = bounds
        rain.frame = bounds
        rain.emitterPosition = CGPoint(x: size.width / 2 + 20, y: size.height + 30)
        rain.emitterSize = CGSize(width: size.width * 1.2, height: 1)
        flashLayer.frame = bounds
        crackle.frame = bounds
        crackle.emitterPosition = CGPoint(x: size.width / 2, y: size.height / 2)
        crackle.emitterSize = size
        CATransaction.commit()
    }

    func powerOn() {
        let flash = CAKeyframeAnimation(keyPath: "opacity")
        flash.values = [0.5, 0, 0.25, 0]
        flash.keyTimes = [0, 0.3, 0.45, 1]
        flash.duration = 0.4
        flashLayer.add(flash, forKey: "flash")
        rim.add(breathing(from: 0.6, period: 1.4), forKey: "hum")
        strike()
        crawl = Recurring(every: 3.7, after: 1.2) { [weak self] in self?.strike() }
    }

    func powerOff() {
        crawl?.cancel()
        strike()
    }

    /// Current crawling over the rim for a moment, flickering.
    private func strike() {
        seed += 1
        let bounds = CGRect(origin: .zero, size: self.bounds.size).insetBy(dx: 1, dy: 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arcs.path = Tempest.arcs(round: bounds, seed: seed, runs: 2, amplitude: 5)
        CATransaction.commit()
        let flicker = CAKeyframeAnimation(keyPath: "opacity")
        flicker.values = [0, 1, 0.2, 0.9, 0, 0.6, 0]
        flicker.keyTimes = [0, 0.1, 0.25, 0.4, 0.55, 0.7, 1]
        flicker.calculationMode = .discrete
        flicker.duration = 0.42
        arcs.add(flicker, forKey: "flicker")
        Arcane.burst(crackle, strength: 0.6, for: 0.08)
    }
}

// MARK: - the frame

/// Over the frame, per display: a rim humming with charge, baked and still;
/// behind the windows, rain streaking down the sides and a sky that can
/// flash. When the storm stirs, current crawls round a stretch of the rim in
/// a jagged flicker and the sky behind the windows lights up twice.
final class TempestFramePanel: FrameOverlayPanel {
    private var recurring: [Recurring] = []
    private var strikes = 0

    init(screen: NSScreen, inset: CGFloat, radius: CGFloat) {
        super.init(screen: screen)

        let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        contentView = root
        let bounds = root.bounds
        let opening = bounds.insetBy(dx: inset, dy: inset)
        let path = CGPath(roundedRect: opening, cornerWidth: radius, cornerHeight: radius, transform: nil)

        let edge = CAShapeLayer()
        edge.frame = bounds
        edge.path = path
        edge.fillColor = nil
        edge.strokeColor = Tempest.volt.withAlphaComponent(0.55).cgColor
        edge.lineWidth = 1.2
        edge.shadowColor = Tempest.volt.cgColor
        edge.shadowRadius = 10
        edge.shadowOpacity = 1
        edge.shadowOffset = .zero
        edge.bakeGlow(shape: path, width: 1.2)
        root.layer?.addSublayer(edge)

        let crawl = CAShapeLayer()
        crawl.frame = bounds
        crawl.fillColor = nil
        crawl.strokeColor = Tempest.flash.cgColor
        crawl.lineWidth = 1.6
        crawl.lineJoin = .bevel
        crawl.shadowColor = Tempest.volt.cgColor
        crawl.shadowRadius = 8
        crawl.shadowOpacity = 1
        crawl.shadowOffset = .zero
        crawl.opacity = 0
        root.layer?.addSublayer(crawl)

        // the sky behind the windows, ready to flash
        let sky = CAGradientLayer()
        sky.frame = bounds
        sky.colors = [Tempest.flash.withAlphaComponent(0.2).cgColor, Tempest.volt.withAlphaComponent(0.08).cgColor,
                      NSColor.clear.cgColor]
        sky.locations = [0, 0.4, 1]
        sky.startPoint = CGPoint(x: 0.5, y: 1)
        sky.endPoint = CGPoint(x: 0.5, y: 0)
        sky.opacity = 0
        backdrop.root.layer?.addSublayer(sky)

        for x in [opening.minX, opening.maxX] {
            let side = CAEmitterLayer()
            let strip: CGFloat = 120
            side.frame = CGRect(x: x - strip / 2, y: 0, width: strip, height: bounds.height)
            side.masksToBounds = true
            side.emitterShape = .line
            side.emitterPosition = CGPoint(x: strip / 2 + 30, y: bounds.height + 20)
            side.emitterSize = CGSize(width: strip, height: 1)
            side.renderMode = .additive
            side.emitterCells = Tempest.rain(rate: 10, velocity: 420, lifetime: 2.6, scale: 0.45)
            backdrop.root.layer?.addSublayer(side)
            recurring.append(side.gusting(every: Tempest.gustPeriod, for: 5))
        }

        let period = Tempest.gustPeriod
        recurring.append(Recurring(every: period, after: Recurring.untilNext(period) + 0.6) { [weak self, weak crawl, weak sky] in
            guard let self else { return }
            self.strikes += 1
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            crawl?.path = Tempest.arcs(round: opening, seed: self.strikes * 7 + Int(bounds.width), runs: 3, amplitude: 7)
            CATransaction.commit()
            let flicker = CAKeyframeAnimation(keyPath: "opacity")
            flicker.values = [0, 1, 0.1, 1, 0.3, 0.8, 0]
            flicker.keyTimes = [0, 0.08, 0.2, 0.32, 0.5, 0.66, 1]
            flicker.calculationMode = .discrete
            flicker.duration = 0.6
            crawl?.add(flicker, forKey: "flicker")
            let lightning = CAKeyframeAnimation(keyPath: "opacity")
            lightning.values = [0, 1, 0.1, 0.8, 0]
            lightning.keyTimes = [0, 0.05, 0.15, 0.25, 1]
            lightning.duration = 1.6
            sky?.add(lightning, forKey: "flash")
        })
    }
}

// MARK: - the bar

/// Current along the bar's foot: a jagged line that hums, redrawn and
/// flickering when the storm stirs, sparks spitting off its ends.
struct TempestBarTrim: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { TempestBarTrimView() }
    func updateNSView(_ view: NSView, context: Context) {}
}

final class TempestBarTrimView: NSView {
    private let base = CAGradientLayer()
    private let current = CAShapeLayer()
    private let sparks = CAEmitterLayer()
    private var recurring: [Recurring] = []
    private var seed = 3

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        base.colors = [Tempest.volt.withAlphaComponent(0).cgColor, Tempest.volt.withAlphaComponent(0.7).cgColor,
                       Tempest.flash.withAlphaComponent(0.6).cgColor, Tempest.volt.withAlphaComponent(0.7).cgColor,
                       Tempest.volt.withAlphaComponent(0).cgColor]
        base.locations = [0, 0.2, 0.5, 0.8, 1]
        base.startPoint = CGPoint(x: 0, y: 0.5)
        base.endPoint = CGPoint(x: 1, y: 0.5)
        base.shadowColor = Tempest.volt.cgColor
        base.shadowRadius = 4
        base.shadowOpacity = 1
        base.shadowOffset = .zero
        layer?.addSublayer(base)

        current.fillColor = nil
        current.strokeColor = Tempest.flash.cgColor
        current.lineWidth = 1
        current.lineJoin = .bevel
        current.shadowColor = Tempest.volt.cgColor
        current.shadowRadius = 4
        current.shadowOpacity = 1
        current.shadowOffset = .zero
        current.opacity = 0
        layer?.addSublayer(current)

        sparks.emitterShape = .point
        sparks.renderMode = .additive
        sparks.birthRate = 0
        sparks.emitterCells = Tempest.crackle(rate: 60, velocity: 40, lifetime: 0.3, scale: 0.22)
        layer?.addSublayer(sparks)

        let period = Tempest.gustPeriod
        recurring = [Recurring(every: period, after: Recurring.untilNext(period) + 0.7) { [weak self] in self?.zap() }]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
        base.shadowPath = CGPath(rect: base.bounds, transform: nil)
        current.frame = bounds
        sparks.frame = bounds
        CATransaction.commit()
    }

    private func zap() {
        seed += 1
        var dice = Tempest.Dice(seed)
        let from = bounds.width * (0.1 + 0.3 * dice.next())
        let to = from + bounds.width * (0.25 + 0.3 * dice.next())
        let points = Tempest.jag(from: CGPoint(x: from, y: 1.5), to: CGPoint(x: to, y: 1.5), roughness: 0.02, depth: 6, dice: &dice)
        let path = CGMutablePath()
        path.addLines(between: points.map { CGPoint(x: $0.x, y: max(0.5, min(5, $0.y))) })
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        current.path = path
        sparks.emitterPosition = CGPoint(x: to, y: 2)
        CATransaction.commit()
        let flicker = CAKeyframeAnimation(keyPath: "opacity")
        flicker.values = [0, 1, 0.2, 1, 0.4, 1, 0]
        flicker.keyTimes = [0, 0.1, 0.2, 0.35, 0.5, 0.7, 1]
        flicker.calculationMode = .discrete
        flicker.duration = 0.7
        current.add(flicker, forKey: "flicker")
        Arcane.burst(sparks, strength: 1, for: 0.12)
    }
}

// MARK: - the storm breaking

/// Switching to Tempest: the light drops, a downpour sweeps in, and two great
/// bolts strike — each with a white flash across the whole display and a
/// shower of sparks where it lands — then the storm passes on.
enum TempestStrike {
    private static var panels: [NSPanel] = []

    static func play() {
        guard panels.isEmpty, !Motion.reduced else { return }
        panels = NSScreen.screens.enumerated().map { index, screen in
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.level = WindowLevel.overlay
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            root.wantsLayer = true
            let bounds = root.bounds

            let dark = CAGradientLayer()
            dark.frame = bounds
            dark.colors = [Tempest.slate.withAlphaComponent(0.75).cgColor, Tempest.slate.withAlphaComponent(0.45).cgColor]
            dark.startPoint = CGPoint(x: 0.5, y: 1)
            dark.endPoint = CGPoint(x: 0.5, y: 0)
            dark.opacity = 0
            root.layer?.addSublayer(dark)

            let rain = CAEmitterLayer()
            rain.frame = bounds
            rain.emitterShape = .line
            rain.emitterPosition = CGPoint(x: bounds.midX + 80, y: bounds.height + 40)
            rain.emitterSize = CGSize(width: bounds.width * 1.2, height: 1)
            rain.renderMode = .additive
            rain.birthRate = 0
            rain.emitterCells = Tempest.rain(rate: 600, velocity: 1100, lifetime: 1.2, scale: 0.7)
            root.layer?.addSublayer(rain)

            let flash = CALayer()
            flash.frame = bounds
            flash.backgroundColor = Tempest.flash.cgColor
            flash.opacity = 0
            root.layer?.addSublayer(flash)

            var bolts: [(CAShapeLayer, CAShapeLayer, CAEmitterLayer, Double)] = []
            for (i, (x, at)) in [(CGFloat(0.32), 0.55), (CGFloat(0.71), 1.25)].enumerated() {
                let top = CGPoint(x: bounds.width * x + 60, y: bounds.height + 10)
                let ground = CGPoint(x: bounds.width * x - 40, y: bounds.height * 0.12)
                let layers = Tempest.boltLayers(in: bounds, glow: 26, core: 4)
                let path = Tempest.lightning(from: top, to: ground, seed: 11 + i * 17 + index * 5, forks: 5)
                layers.glow.path = path
                layers.core.path = path
                root.layer?.addSublayer(layers.glow)
                root.layer?.addSublayer(layers.core)
                let impact = CAEmitterLayer()
                impact.frame = bounds
                impact.emitterShape = .point
                impact.emitterPosition = ground
                impact.renderMode = .additive
                impact.birthRate = 0
                impact.emitterCells = Tempest.crackle(rate: 400, velocity: 320, lifetime: 0.6, scale: 0.5)
                root.layer?.addSublayer(impact)
                bolts.append((layers.glow, layers.core, impact, at))
            }

            panel.contentView = root
            panel.orderFrontRegardless()

            func animate(_ layer: CALayer, _ key: String, values: [Any], times: [NSNumber], duration: Double,
                         begin: Double = 0, discrete: Bool = false) {
                let a = CAKeyframeAnimation(keyPath: key)
                a.values = values
                a.keyTimes = times
                a.duration = duration
                a.beginTime = CACurrentMediaTime() + begin
                a.fillMode = .both
                a.isRemovedOnCompletion = false
                if discrete { a.calculationMode = .discrete }
                layer.add(a, forKey: key)
            }
            let total = 3.4
            animate(dark, "opacity", values: [0, 1, 1, 0], times: [0, 0.12, 0.72, 1], duration: total)
            Arcane.burst(rain, strength: 1, for: 2.4)
            for (glow, core, impact, at) in bolts {
                for layer in [glow, core] {
                    animate(layer, "opacity", values: [0, 1, 0.15, 1, 0.5, 0], times: [0, 0.04, 0.12, 0.2, 0.4, 1],
                            duration: 0.9, begin: at, discrete: false)
                }
                animate(flash, "opacity", values: [0, 0.75, 0.05, 0.5, 0], times: [0, 0.05, 0.18, 0.3, 1],
                        duration: 0.7, begin: at)
                DispatchQueue.main.asyncAfter(deadline: .now() + at + 0.03) {
                    Arcane.burst(impact, strength: 1, for: 0.1)
                }
            }
            return panel
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) {
            for panel in panels { panel.orderOut(nil) }
            panels.removeAll()
        }
    }
}

// MARK: - SwiftUI pieces

/// A lightning bolt glyph: the zigzag of a strike.
struct BoltShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        path.addLines([p(0.62, 0), p(0.18, 0.56), p(0.46, 0.56), p(0.34, 1), p(0.84, 0.4), p(0.54, 0.4), p(0.7, 0)])
        path.closeSubpath()
        return path
    }
}

/// A diamond.
struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines([CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.midY),
                       CGPoint(x: rect.midX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.midY)])
        path.closeSubpath()
        return path
    }
}

/// A line of current across its rectangle, redrawn every few frames while
/// `live`.
struct CurrentLine: View {
    let colour: Color
    var live = true
    var roughness: CGFloat = 0.06

    var body: some View {
        TimelineView(.periodic(from: .now, by: live && !Motion.reduced ? 0.09 : 3600)) { context in
            let seed = Int(context.date.timeIntervalSinceReferenceDate * 11)
            Canvas { ctx, size in
                var dice = Tempest.Dice(seed)
                let points = Tempest.jag(from: CGPoint(x: 0, y: size.height / 2), to: CGPoint(x: size.width, y: size.height / 2),
                                         roughness: roughness, depth: 5, dice: &dice)
                var path = Path()
                path.addLines(points.map { CGPoint(x: $0.x, y: max(0, min(size.height, $0.y))) })
                ctx.stroke(path, with: .color(colour.opacity(0.4)), lineWidth: 3)
                ctx.stroke(path, with: .color(.white), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }
}

/// A ring of current: a jagged circle, redrawn while live.
struct CrackleRing: View {
    let colour: Color
    var live = true

    var body: some View {
        TimelineView(.periodic(from: .now, by: live && !Motion.reduced ? 0.11 : 3600)) { context in
            let seed = Int(context.date.timeIntervalSinceReferenceDate * 9)
            Canvas { ctx, size in
                var dice = Tempest.Dice(seed)
                let r = min(size.width, size.height) / 2 - 3
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                var path = Path()
                let count = 36
                for i in 0...count {
                    let a = CGFloat(i) / CGFloat(count) * 2 * .pi
                    let rr = r + (dice.next() - 0.5) * 5
                    let p = CGPoint(x: c.x + rr * cos(a), y: c.y + rr * sin(a))
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                ctx.stroke(path, with: .color(colour.opacity(0.35)), lineWidth: 3)
                ctx.stroke(path, with: .color(colour), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Rain running down its parent, slanted.
struct RainStreaks: View {
    let colour: Color
    var count = 10

    var body: some View {
        GeometryReader { geo in
            ForEach(0..<count, id: \.self) { index in
                RainDrop(colour: colour, delay: Double(index) * 0.13, travel: geo.size.height,
                         length: CGFloat(8 + (index * 5) % 10))
                    .position(x: geo.size.width * CGFloat((index * 37 + 5) % 100) / 100, y: 0)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct RainDrop: View {
    let colour: Color
    let delay: Double
    let travel: CGFloat
    let length: CGFloat

    @State private var fallen = false

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [colour.opacity(0), colour], startPoint: .top, endPoint: .bottom))
            .frame(width: 1, height: length)
            .rotationEffect(.degrees(12))
            .offset(x: fallen ? -travel * 0.2 : 0, y: fallen ? travel + length : -length)
            .onAppear {
                guard !Motion.reduced else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false).delay(delay)) { fallen = true }
            }
    }
}

/// Lettering that flickers like a light on a failing circuit now and then.
struct FlickeringText: View {
    let text: String
    let font: Font
    let colours: [Color]
    let glow: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: Motion.reduced ? 3600 : 0.1)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate * 10)
            // dark for a tick or two in every few seconds, at uneven times
            let dark = tick % 37 == 0 || tick % 37 == 2 || tick % 53 == 0
            Text(text)
                .font(font)
                .foregroundStyle(LinearGradient(colors: colours, startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: glow.opacity(dark ? 0.1 : 0.85), radius: dark ? 2 : 7)
                .opacity(dark ? 0.55 : 1)
        }
    }
}

// MARK: - the kit

/// The header: the icon in a charged diamond inside a crackling ring; the
/// title in heavy italic capitals that flicker now and then; a line of
/// current under it; rain behind.
struct TempestHeader<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    let palette: KitPalette
    let trailing: Trailing

    @State private var arrived = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                CrackleRing(colour: palette.accent)
                    .frame(width: 46, height: 46)
                DiamondShape()
                    .fill(LinearGradient(colors: [palette.highlight.opacity(0.4), palette.accent.opacity(0.25)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(DiamondShape().stroke(palette.highlight, lineWidth: 1.1))
                    .shadow(color: palette.accent, radius: 7)
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .shadow(color: palette.accent, radius: 4)
                    .symbolEffect(.bounce, value: arrived)
            }
            .frame(width: 46, height: 46)
            .scaleEffect(arrived ? 1 : 1.6)
            .opacity(arrived ? 1 : 0)

            VStack(alignment: .leading, spacing: 2) {
                FlickeringText(text: title.uppercased(), font: .system(size: 18, weight: .heavy).italic().width(.condensed),
                               colours: [.white, palette.highlight, palette.accent], glow: palette.accent)
                    .tracking(1)
                if let subtitle {
                    Text("⚡︎ " + subtitle)
                        .font(.system(size: 10.5, weight: .semibold).width(.condensed))
                        .foregroundColor(palette.foreground.opacity(0.6))
                        .contentTransition(.numericText())
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(RainStreaks(colour: palette.accent.opacity(0.35), count: 10))
        .overlay(alignment: .bottom) {
            CurrentLine(colour: palette.accent, live: arrived)
                .frame(height: 6)
                .padding(.horizontal, 18)
                .opacity(arrived ? 1 : 0)
        }
        .onAppear {
            // a strike: in at once, no easing
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5).delay(0.05)) { arrived = true }
        }
    }
}

/// The armed row: charged — storm blue under a crackling outline, a bolt at
/// its leading edge.
struct TempestCard: ViewModifier {
    let selected: Bool
    let hovered: Bool
    let palette: KitPalette
    let highlight: Namespace.ID

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(palette.accent.opacity(hovered ? 0.1 : 0.035))
                    if selected {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(LinearGradient(colors: [palette.accent.opacity(0.32), palette.highlight.opacity(0.08)],
                                                     startPoint: .leading, endPoint: .trailing))
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(palette.accent.opacity(0.8), lineWidth: 1)
                                .shadow(color: palette.accent, radius: 8)
                            VStack {
                                CurrentLine(colour: palette.highlight, roughness: 0.03).frame(height: 4)
                                Spacer()
                                CurrentLine(colour: palette.accent, roughness: 0.03).frame(height: 4)
                            }
                            .padding(.horizontal, 10)
                            .offset(y: 0)
                            HStack {
                                BoltShape()
                                    .fill(Color(nsColor: Tempest.bolt))
                                    .frame(width: 7, height: 12)
                                    .shadow(color: Color(nsColor: Tempest.bolt), radius: 4)
                                    .offset(x: -10)
                                Spacer()
                            }
                        }
                        .matchedGeometryEffect(id: "kit-armed", in: highlight)
                    }
                }
            }
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: selected)
            .animation(.kHover, value: hovered)
    }
}

/// The icon diamond: dark at rest; charged, lit, and ringed with crackle
/// while live.
struct TempestIconBubble: View {
    let symbol: String
    let active: Bool
    let palette: KitPalette
    let size: CGFloat

    var body: some View {
        ZStack {
            if active {
                CrackleRing(colour: palette.accent)
                    .frame(width: size + 10, height: size + 10)
            }
            DiamondShape()
                .fill(active
                      ? AnyShapeStyle(LinearGradient(colors: [palette.highlight, palette.accent],
                                                     startPoint: .top, endPoint: .bottom))
                      : AnyShapeStyle(palette.accent.opacity(0.1)))
                .overlay(DiamondShape().stroke(palette.accent.opacity(active ? 1 : 0.45), lineWidth: 1))
                .shadow(color: palette.accent.opacity(active ? 0.9 : 0), radius: 8)
                .frame(width: size, height: size)
            Image(systemName: symbol)
                .font(.system(size: size * 0.32, weight: .bold))
                .foregroundColor(active ? Color(nsColor: Tempest.slate) : palette.foreground.opacity(0.75))
                .symbolEffect(.bounce, value: active)
        }
        .frame(width: size + 10, height: size + 10)
        .animation(.spring(response: 0.2, dampingFraction: 0.55), value: active)
    }
}

/// The toggle: a dark channel, and a bolt that strikes across it, the
/// channel charging when it's on.
struct TempestToggle: View {
    let isOn: Bool
    let travelling: Bool
    let palette: KitPalette

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            RoundedRectangle(cornerRadius: 5)
                .fill(isOn ? palette.accent.opacity(0.35) : Color.white.opacity(0.05))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(isOn ? palette.accent : palette.dim, lineWidth: 1))
                .shadow(color: isOn ? palette.accent : .clear, radius: 7)
            if isOn {
                CurrentLine(colour: palette.highlight, roughness: 0.08)
                    .frame(height: 10)
                    .padding(.horizontal, 6)
                    .opacity(0.6)
            }
            BoltShape()
                .fill(isOn ? Color(nsColor: Tempest.bolt) : palette.foreground.opacity(0.5))
                .shadow(color: isOn ? Color(nsColor: Tempest.bolt) : .clear, radius: 5)
                .frame(width: travelling ? 16 : 11, height: 16)
                .padding(.horizontal, 5)
        }
        .frame(width: 44, height: 22)
        .contentShape(Rectangle())
    }
}

/// A status word beside a charged diamond.
struct TempestPill: View {
    let text: String
    let lit: Bool
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 5) {
            DiamondShape()
                .fill(lit ? Color(nsColor: Tempest.bolt) : palette.dim.opacity(0.6))
                .frame(width: 7, height: 7)
                .shadow(color: lit ? Color(nsColor: Tempest.bolt) : .clear, radius: 4)
            Text(text.uppercased())
                .font(.system(size: 9.5, weight: .bold).width(.condensed))
                .tracking(0.8)
        }
        .foregroundColor(lit ? palette.highlight : palette.dim)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(lit ? palette.accent.opacity(0.18) : Color.white.opacity(0.04))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(palette.accent.opacity(lit ? 0.7 : 0.2), lineWidth: 0.8))
        )
        .shadow(color: lit ? palette.accent.opacity(0.6) : .clear, radius: 5)
        .animation(.spring(response: 0.2, dampingFraction: 0.55), value: lit)
    }
}

/// Keys on charged plates, labels in condensed capitals.
struct TempestHints: View {
    let hints: [(key: String, label: String)]
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 5) {
                    Text(hint.key.uppercased())
                        .font(.system(size: 10, weight: .heavy).italic().width(.condensed))
                        .foregroundColor(.white)
                        .padding(.horizontal, 7)
                        .frame(minHeight: 18)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(palette.accent.opacity(0.25))
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(palette.accent, lineWidth: 0.9))
                                .shadow(color: palette.accent.opacity(0.7), radius: 4)
                        )
                    Text(hint.label.uppercased())
                        .font(.system(size: 9.5, weight: .semibold).width(.condensed))
                        .tracking(0.8)
                        .foregroundColor(palette.foreground.opacity(0.6))
                }
            }
        }
        .lineLimit(1)
    }
}

/// The empty state: a thundercloud that flashes from inside now and then,
/// rain falling out of it.
struct TempestEmpty: View {
    let palette: KitPalette

    var body: some View {
        TimelineView(.periodic(from: .now, by: Motion.reduced ? 3600 : 0.1)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate * 10)
            let lit = tick % 31 == 0 || tick % 31 == 2
            ZStack {
                RainStreaks(colour: palette.accent.opacity(0.7), count: 12)
                    .frame(width: 130, height: 110)
                    .offset(y: 40)
                Image(systemName: "cloud.fill")
                    .font(.system(size: 96, weight: .regular))
                    .foregroundStyle(LinearGradient(colors: [palette.dim.opacity(0.9), Color(nsColor: Tempest.slate)],
                                                    startPoint: .top, endPoint: .bottom))
                    .shadow(color: palette.accent.opacity(lit ? 0.9 : 0.2), radius: lit ? 26 : 8)
                    .overlay(
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 96, weight: .regular))
                            .foregroundColor(palette.highlight)
                            .opacity(lit ? 0.45 : 0)
                    )
                BoltShape()
                    .fill(Color(nsColor: Tempest.bolt))
                    .frame(width: 26, height: 44)
                    .shadow(color: Color(nsColor: Tempest.bolt), radius: 8)
                    .offset(x: 6, y: 52)
                    .opacity(lit ? 1 : 0)
            }
        }
    }
}
