import AppKit
import QuartzCore
import SwiftUI

/// The Sakura theme: a garden at dusk in cherry-blossom season.
///
/// Petal pink and paper-lantern gold on a plum dusk, wisteria for the rarer
/// note. Panels unroll like hanging scrolls — two gilt rollers part from the
/// middle and the picture opens between them, petals shaken loose as they go
/// — and roll up again when they close, a gust carrying the petals off. The
/// frame's lower corners grow flowering branches and petals drift behind the
/// windows; the pointer leaves petals tumbling in its wake; and switching to
/// the theme brings a gust of a thousand petals across under a rising moon.
///
/// The always-on pieces move together on the wall clock (`gustPeriod`) and are
/// still in between, so the displays rest.
public enum Sakura {
    public private(set) static var active = false
    /// Petal pink (the theme's accent).
    static var petal = NSColor(red: 1, green: 0.56, blue: 0.72, alpha: 1)
    /// Lantern gold (the highlight).
    static var lantern = NSColor(red: 1, green: 0.8, blue: 0.48, alpha: 1)
    /// Wisteria (the theme's `mid`).
    static var wisteria = NSColor(red: 0.66, green: 0.55, blue: 1, alpha: 1)
    /// Dusk, deepening to plum.
    static let dusk = NSColor(red: 0.08, green: 0.04, blue: 0.07, alpha: 1)
    /// The bark of the branches.
    static let bark = NSColor(red: 0.18, green: 0.09, blue: 0.13, alpha: 1)

    /// How deep the cleft in a resting panel's far edge is (see `PanelStyle.petal`).
    static let panelPetal: CGFloat = 7
    /// How often the breeze stirs; shared so every display rests at once.
    static let gustPeriod: TimeInterval = 20

    public static func isSakura(_ theme: Theme) -> Bool {
        theme.effects == "sakura" || theme.name?.lowercased() == "sakura"
    }

    /// Follow the theme; true when the blossom has just come out.
    @discardableResult
    static func update(for theme: Theme) -> Bool {
        let was = active
        active = isSakura(theme)
        if let colour = theme.accent?.nsColor { petal = colour }
        if let colour = theme.highlight?.nsColor { lantern = colour }
        if let colour = theme.mid?.nsColor { wisteria = colour }
        return active && !was
    }

    // MARK: images

    /// One cherry petal, as a path in a unit box: a soft oval narrowing to
    /// its base, with the cleft at its tip.
    static func petalPath(in rect: CGRect) -> CGPath {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        let path = CGMutablePath()
        path.move(to: p(0.5, 0))
        path.addCurve(to: p(0.08, 0.72), control1: p(0.3, 0.12), control2: p(0.0, 0.42))
        path.addCurve(to: p(0.42, 1), control1: p(0.14, 0.9), control2: p(0.3, 1))
        path.addLine(to: p(0.5, 0.88))
        path.addLine(to: p(0.58, 1))
        path.addCurve(to: p(0.92, 0.72), control1: p(0.7, 1), control2: p(0.86, 0.9))
        path.addCurve(to: p(0.5, 0), control1: p(1.0, 0.42), control2: p(0.7, 0.12))
        path.closeSubpath()
        return path
    }

    /// A blossom: five petals round a gold heart, in a unit box.
    static func blossomPath(centre c: CGPoint, radius r: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0..<5 {
            let a = CGFloat(i) * 2 * .pi / 5 + .pi / 2
            let petal = petalPath(in: CGRect(x: -r * 0.32, y: 0, width: r * 0.64, height: r))
            var turn = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: a - .pi / 2)
            if let rotated = petal.copy(using: &turn) { path.addPath(rotated) }
        }
        return path
    }

    static let petalImage: CGImage = {
        let size: CGFloat = 28
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let shape = petalPath(in: CGRect(x: 6, y: 2, width: 16, height: 24))
        ctx.addPath(shape)
        ctx.clip()
        let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [NSColor.white.withAlphaComponent(0.65).cgColor, NSColor.white.cgColor] as CFArray,
                               locations: [0, 1])!
        ctx.drawLinearGradient(shade, start: CGPoint(x: 14, y: 2), end: CGPoint(x: 14, y: 26), options: [])
        return ctx.makeImage()!
    }()

    static let blossomImage: CGImage = {
        let size: CGFloat = 30
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.85).cgColor)
        ctx.addPath(blossomPath(centre: CGPoint(x: size / 2, y: size / 2), radius: size / 2 - 1))
        ctx.fillPath()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: size / 2 - 2.5, y: size / 2 - 2.5, width: 5, height: 5))
        return ctx.makeImage()!
    }()

    /// Petals: tumbling as they fall, carried along by the breeze.
    static func petals(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat, wind: CGFloat = 12) -> [CAEmitterCell] {
        let blush = petal.blended(withFraction: 0.5, of: .white) ?? petal
        return [(petal, Float(1)), (blush, Float(0.7)), (NSColor.white, Float(0.25))].map { colour, share in
            let cell = Arcane.cell(petalImage, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.emissionLongitude = -.pi / 2
            cell.emissionRange = .pi / 3
            cell.yAcceleration = -velocity * 0.35
            cell.xAcceleration = wind
            cell.spin = 1.4
            cell.spinRange = 3.5
            cell.scaleSpeed = 0
            cell.alphaSpeed = -0.6 / lifetime
            cell.redRange = 0.04
            cell.blueRange = 0.06
            return cell
        }
    }

    /// A flowering branch: a tapering bough forking `depth` times, with the
    /// points where blossoms open along it. Deterministic for a `seed`.
    static func branch(from origin: CGPoint, angle: CGFloat, length: CGFloat, depth: Int,
                       seed: Int) -> (bough: CGPath, blossoms: [CGPoint]) {
        let bough = CGMutablePath()
        var blossoms: [CGPoint] = []
        func grow(_ p: CGPoint, _ a: CGFloat, _ l: CGFloat, _ d: Int, _ k: Int) {
            // a bough in two kinked halves, the way cherry wood grows
            let kink = CGFloat((k * 7919) % 100) / 100 * 0.6 - 0.3
            let mid = CGPoint(x: p.x + l * 0.5 * cos(a + kink), y: p.y + l * 0.5 * sin(a + kink))
            let tip = CGPoint(x: mid.x + l * 0.5 * cos(a - kink * 0.6), y: mid.y + l * 0.5 * sin(a - kink * 0.6))
            bough.move(to: p)
            bough.addLine(to: mid)
            bough.addLine(to: tip)
            blossoms.append(tip)
            if (k % 3) != 0 { blossoms.append(mid) }
            guard d > 0 else {
                blossoms.append(CGPoint(x: tip.x + 6 * cos(a + 0.8), y: tip.y + 6 * sin(a + 0.8)))
                return
            }
            grow(mid, a + kink + 0.7, l * 0.55, d - 1, k * 13 + 1)
            grow(tip, a - 0.35, l * 0.7, d - 1, k * 17 + 2)
            if d > 1 { grow(tip, a + 0.55, l * 0.5, d - 1, k * 19 + 3) }
        }
        grow(origin, angle, length, depth, seed)
        return (bough, blossoms)
    }

    /// Layers for a flowering branch: the bough, and its blossoms glowing.
    static func branchLayers(from origin: CGPoint, angle: CGFloat, length: CGFloat, depth: Int, seed: Int,
                             in bounds: CGRect, width: CGFloat = 2.2) -> (bough: CAShapeLayer, blossoms: CAShapeLayer) {
        let grown = branch(from: origin, angle: angle, length: length, depth: depth, seed: seed)
        let bough = CAShapeLayer()
        bough.frame = bounds
        bough.path = grown.bough
        bough.fillColor = nil
        bough.strokeColor = bark.blended(withFraction: 0.25, of: petal)?.cgColor ?? bark.cgColor
        bough.lineWidth = width
        bough.lineCap = .round
        bough.lineJoin = .round
        let flowers = CGMutablePath()
        for (i, point) in grown.blossoms.enumerated() {
            let r: CGFloat = 4 + CGFloat((i * 7) % 4)
            flowers.addPath(blossomPath(centre: point, radius: r))
        }
        let blossoms = CAShapeLayer()
        blossoms.frame = bounds
        blossoms.path = flowers
        blossoms.fillColor = petal.withAlphaComponent(0.85).cgColor
        blossoms.shadowColor = petal.cgColor
        blossoms.shadowRadius = 6
        blossoms.shadowOpacity = 0.9
        blossoms.shadowOffset = .zero
        blossoms.shadowPath = flowers
        blossoms.shouldRasterize = true
        blossoms.rasterizationScale = NSScreen.main?.backingScaleFactor ?? 2
        return (bough, blossoms)
    }
}

// MARK: - menus

/// Over a Sakura menu: a soft rim of lantern light, a warm glow rising from
/// its foot as if a lantern stood below it, petals drifting across it on the
/// breeze, and a flurry of petals off its edge as it opens.
final class SakuraChromeView: NSView, ThemeChrome {
    private let rim = CAShapeLayer()
    private let glow = CAGradientLayer()
    private let drift = CAEmitterLayer()
    private let flurry = CAEmitterLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        glow.colors = [Sakura.lantern.withAlphaComponent(0.12).cgColor, Sakura.petal.withAlphaComponent(0.04).cgColor,
                       NSColor.clear.cgColor]
        glow.locations = [0, 0.3, 0.6]
        glow.startPoint = CGPoint(x: 0.5, y: 0)
        glow.endPoint = CGPoint(x: 0.5, y: 1)
        layer?.addSublayer(glow)

        drift.emitterShape = .line
        drift.renderMode = .unordered
        drift.emitterCells = Sakura.petals(rate: 1.2, velocity: 16, lifetime: 9, scale: 0.3, wind: 7)
        layer?.addSublayer(drift)

        flurry.emitterShape = .rectangle
        flurry.emitterMode = .outline
        flurry.renderMode = .unordered
        flurry.birthRate = 0
        let cells = Sakura.petals(rate: 40, velocity: 70, lifetime: 1.6, scale: 0.36, wind: 20)
        for cell in cells { cell.emissionRange = .pi * 2 }
        flurry.emitterCells = cells
        layer?.addSublayer(flurry)

        rim.fillColor = nil
        rim.strokeColor = Sakura.lantern.withAlphaComponent(0.5).cgColor
        rim.lineWidth = 1.1
        rim.shadowColor = Sakura.petal.cgColor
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
            ?? CGPath(roundedRect: bounds.insetBy(dx: 0.6, dy: 0.6), cornerWidth: 24, cornerHeight: 24, transform: nil)
        rim.bakeGlow(shape: rim.path, width: rim.lineWidth)
        glow.frame = bounds
        drift.frame = bounds
        drift.emitterPosition = CGPoint(x: size.width * 0.3, y: size.height + 6)
        drift.emitterSize = CGSize(width: size.width * 0.8, height: 1)
        flurry.frame = bounds
        flurry.emitterPosition = CGPoint(x: size.width / 2, y: size.height / 2)
        flurry.emitterSize = size
        CATransaction.commit()
    }

    func powerOn() {
        Arcane.burst(flurry, strength: 1, for: 0.3)
        rim.add(breathing(from: 0.55, period: 3.2), forKey: "breathe")
        glow.add(breathing(from: 0.65, period: 2.4), forKey: "flicker")
    }

    func powerOff() {
        Arcane.burst(flurry, strength: 0.7, for: 0.15)
    }
}

// MARK: - the frame

/// Over the frame, per display: a rim of petal pink warming to lantern gold
/// along the bottom, and a flowering branch reaching up from each lower
/// corner, baked and still; behind the windows, petals drifting across and a
/// lantern's glow along the foot. When the breeze stirs, the petals gust, a
/// few blow off the branches, and the blossoms brighten.
final class SakuraFramePanel: FrameOverlayPanel {
    private var recurring: [Recurring] = []

    init(screen: NSScreen, inset: CGFloat, radius: CGFloat) {
        super.init(screen: screen)

        let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        contentView = root
        let bounds = root.bounds
        let opening = bounds.insetBy(dx: inset, dy: inset)
        let path = CGPath(roundedRect: opening, cornerWidth: radius, cornerHeight: radius, transform: nil)

        for (index, colour) in [Sakura.petal, Sakura.lantern].enumerated() {
            let edge = CAShapeLayer()
            edge.frame = bounds
            edge.path = path
            edge.fillColor = nil
            edge.strokeColor = colour.withAlphaComponent(0.5).cgColor
            edge.lineWidth = 1.1
            edge.shadowColor = colour.cgColor
            edge.shadowRadius = 9
            edge.shadowOpacity = 1
            edge.shadowOffset = .zero
            edge.bakeGlow(shape: path, width: 1.1)
            if index == 1 {
                let fade = CAGradientLayer()
                fade.frame = bounds
                fade.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
                fade.startPoint = CGPoint(x: 0.5, y: 0)
                fade.endPoint = CGPoint(x: 0.5, y: 0.3)
                edge.mask = fade
            }
            root.layer?.addSublayer(edge)
        }

        // a flowering branch reaching up out of each lower corner
        var blossomLayers: [CAShapeLayer] = []
        var tips: [CGPoint] = []
        for (index, (corner, angle)) in [(CGPoint(x: opening.minX + 2, y: opening.minY + 2), CGFloat.pi * 0.36),
                                         (CGPoint(x: opening.maxX - 2, y: opening.minY + 2), CGFloat.pi * 0.64)].enumerated() {
            let layers = Sakura.branchLayers(from: corner, angle: angle, length: 150, depth: 3, seed: 3 + index * 11,
                                             in: bounds)
            root.layer?.addSublayer(layers.bough)
            root.layer?.addSublayer(layers.blossoms)
            blossomLayers.append(layers.blossoms)
            let grown = Sakura.branch(from: corner, angle: angle, length: 150, depth: 3, seed: 3 + index * 11)
            tips += grown.blossoms.prefix(6)
        }

        // petals blowing off the branches when the breeze stirs
        for tip in tips.enumerated().filter({ $0.offset % 2 == 0 }).map(\.element) {
            let shed = CAEmitterLayer()
            shed.frame = bounds
            shed.emitterShape = .point
            shed.emitterPosition = tip
            shed.renderMode = .unordered
            shed.emitterCells = Sakura.petals(rate: 1.5, velocity: 20, lifetime: 5, scale: 0.3, wind: 10)
            root.layer?.addSublayer(shed)
            recurring.append(shed.gusting(every: Sakura.gustPeriod, for: 1.4))
        }

        let period = Sakura.gustPeriod
        recurring.append(Recurring(every: period, after: Recurring.untilNext(period)) {
            for blossoms in blossomLayers {
                let bright = CAKeyframeAnimation(keyPath: "shadowRadius")
                bright.values = [6, 12, 6]
                bright.keyTimes = [0, 0.3, 1]
                bright.duration = 3
                blossoms.add(bright, forKey: "bloom")
            }
        })

        // petals drifting across behind the windows, and a lantern's glow
        let drift = CAEmitterLayer()
        drift.frame = bounds
        drift.emitterShape = .line
        drift.emitterPosition = CGPoint(x: bounds.midX - bounds.width * 0.2, y: bounds.height + 20)
        drift.emitterSize = CGSize(width: bounds.width, height: 1)
        drift.renderMode = .unordered
        drift.emitterCells = Sakura.petals(rate: 5, velocity: 40, lifetime: 16, scale: 0.32, wind: 14)
        backdrop.root.layer?.addSublayer(drift)
        recurring.append(drift.gusting(every: period, for: 5))

        let lantern = CAGradientLayer()
        lantern.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 120)
        lantern.colors = [Sakura.lantern.withAlphaComponent(0.12).cgColor, NSColor.clear.cgColor]
        lantern.startPoint = CGPoint(x: 0.5, y: 0)
        lantern.endPoint = CGPoint(x: 0.5, y: 1)
        backdrop.root.layer?.addSublayer(lantern)
    }
}

// MARK: - the bar

/// A gold hairline along the bar's foot with blossoms open along it; when
/// the breeze stirs, petals drop off them and a warm light runs along.
struct SakuraBarTrim: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { SakuraBarTrimView() }
    func updateNSView(_ view: NSView, context: Context) {}
}

final class SakuraBarTrimView: NSView {
    private let line = CAGradientLayer()
    private let blossoms = CAShapeLayer()
    private let light = CAGradientLayer()
    private let shed = CAEmitterLayer()
    private var recurring: [Recurring] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        line.colors = [Sakura.lantern.withAlphaComponent(0).cgColor, Sakura.lantern.withAlphaComponent(0.7).cgColor,
                       Sakura.petal.withAlphaComponent(0.7).cgColor, Sakura.lantern.withAlphaComponent(0.7).cgColor,
                       Sakura.lantern.withAlphaComponent(0).cgColor]
        line.locations = [0, 0.15, 0.5, 0.85, 1]
        line.startPoint = CGPoint(x: 0, y: 0.5)
        line.endPoint = CGPoint(x: 1, y: 0.5)
        line.shadowColor = Sakura.petal.cgColor
        line.shadowRadius = 4
        line.shadowOpacity = 1
        line.shadowOffset = .zero
        layer?.addSublayer(line)

        blossoms.fillColor = Sakura.petal.withAlphaComponent(0.75).cgColor
        blossoms.shadowColor = Sakura.petal.cgColor
        blossoms.shadowRadius = 3
        blossoms.shadowOpacity = 0.9
        blossoms.shadowOffset = .zero
        layer?.addSublayer(blossoms)

        light.colors = [NSColor.clear.cgColor, Sakura.lantern.cgColor, NSColor.clear.cgColor]
        light.startPoint = CGPoint(x: 0, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 0.5)
        light.opacity = 0
        layer?.addSublayer(light)

        shed.emitterShape = .line
        shed.renderMode = .unordered
        shed.emitterCells = Sakura.petals(rate: 2, velocity: 6, lifetime: 2.2, scale: 0.2, wind: 8)
        layer?.addSublayer(shed)

        let period = Sakura.gustPeriod
        recurring = [
            shed.gusting(every: period, for: 2),
            Recurring(every: period, after: Recurring.untilNext(period) + 0.3) { [weak self] in self?.run() },
        ]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        line.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
        line.shadowPath = CGPath(rect: line.bounds, transform: nil)
        let flowers = CGMutablePath()
        var x: CGFloat = 40
        var k = 0
        while x < bounds.width - 40 {
            flowers.addPath(Sakura.blossomPath(centre: CGPoint(x: x, y: 1.5), radius: 3.2 + CGFloat(k % 2)))
            x += CGFloat(90 + (k * 53) % 120)
            k += 1
        }
        blossoms.frame = bounds
        blossoms.path = flowers
        blossoms.shadowPath = flowers
        light.frame = CGRect(x: -70, y: 0, width: 140, height: 1.5)
        shed.frame = bounds
        shed.emitterPosition = CGPoint(x: bounds.midX, y: 3)
        shed.emitterSize = CGSize(width: bounds.width * 0.9, height: 1)
        CATransaction.commit()
    }

    private func run() {
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = -70
        move.toValue = bounds.width + 70
        move.duration = 3
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0.9, 0.9, 0]
        fade.keyTimes = [0, 0.1, 0.9, 1]
        fade.duration = 3
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = 3
        light.add(group, forKey: "light")
    }
}

// MARK: - the gust

/// Switching to Sakura: the dusk deepens, a full moon rises in the corner
/// behind a flowering branch, and a gust carries a thousand petals across
/// every display — then the breeze drops and the dusk lifts.
enum SakuraGust {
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

            let dusk = CAGradientLayer()
            dusk.frame = bounds
            dusk.colors = [Sakura.wisteria.withAlphaComponent(0.25).cgColor, Sakura.dusk.withAlphaComponent(0.55).cgColor]
            dusk.startPoint = CGPoint(x: 0.5, y: 1)
            dusk.endPoint = CGPoint(x: 0.5, y: 0)
            dusk.opacity = 0
            root.layer?.addSublayer(dusk)

            // the moon, rising behind the branch
            let moonSize = min(bounds.width, bounds.height) * 0.26
            let moon = CAGradientLayer()
            moon.type = .radial
            moon.frame = CGRect(x: bounds.width * 0.7 - moonSize, y: bounds.height * 0.5, width: moonSize * 2, height: moonSize * 2)
            moon.colors = [NSColor(red: 1, green: 0.96, blue: 0.9, alpha: 0.95).cgColor,
                           NSColor(red: 1, green: 0.92, blue: 0.85, alpha: 0.9).cgColor,
                           Sakura.lantern.withAlphaComponent(0.25).cgColor, NSColor.clear.cgColor]
            moon.locations = [0, 0.48, 0.52, 1]
            moon.startPoint = CGPoint(x: 0.5, y: 0.5)
            moon.endPoint = CGPoint(x: 1, y: 1)
            moon.opacity = 0
            root.layer?.addSublayer(moon)

            let branch = Sakura.branchLayers(from: CGPoint(x: bounds.width + 10, y: bounds.height * 0.92),
                                             angle: .pi * 1.06, length: bounds.width * 0.32, depth: 4,
                                             seed: 21 + index, in: bounds, width: 4)
            branch.bough.strokeColor = Sakura.dusk.cgColor
            branch.bough.opacity = 0
            branch.blossoms.opacity = 0
            root.layer?.addSublayer(branch.bough)
            root.layer?.addSublayer(branch.blossoms)

            // the gust: petals blown in from the left edge
            let gust = CAEmitterLayer()
            gust.frame = bounds
            // a rectangle one point wide: a line emitter only runs along x
            gust.emitterShape = .rectangle
            gust.emitterPosition = CGPoint(x: -20, y: bounds.midY)
            gust.emitterSize = CGSize(width: 1, height: bounds.height * 1.1)
            gust.renderMode = .unordered
            gust.birthRate = 0
            let cells = Sakura.petals(rate: 260, velocity: 420, lifetime: 4.5, scale: 0.5, wind: 30)
            for cell in cells {
                cell.emissionLongitude = 0
                cell.emissionRange = .pi / 7
                cell.yAcceleration = -40
            }
            gust.emitterCells = cells
            root.layer?.addSublayer(gust)

            panel.contentView = root
            panel.orderFrontRegardless()

            func animate(_ layer: CALayer, _ key: String, values: [Any], times: [NSNumber], duration: Double) {
                let a = CAKeyframeAnimation(keyPath: key)
                a.values = values
                a.keyTimes = times
                a.duration = duration
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                a.fillMode = .forwards
                a.isRemovedOnCompletion = false
                layer.add(a, forKey: key)
            }
            let total = 4.2
            animate(dusk, "opacity", values: [0, 1, 1, 0], times: [0, 0.18, 0.7, 1], duration: total)
            animate(moon, "opacity", values: [0, 1, 1, 0], times: [0, 0.3, 0.72, 1], duration: total)
            animate(moon, "position.y", values: [moon.position.y - moonSize * 0.8, moon.position.y, moon.position.y + moonSize * 0.1],
                    times: [0, 0.4, 1], duration: total)
            for layer in [branch.bough, branch.blossoms] {
                animate(layer, "opacity", values: [0, 1, 1, 0], times: [0, 0.2, 0.75, 1], duration: total)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Arcane.burst(gust, strength: 1, for: 1.3)
            }
            return panel
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.4) {
            for panel in panels { panel.orderOut(nil) }
            panels.removeAll()
        }
    }
}

// MARK: - SwiftUI pieces

/// A cherry petal, its cleft at the top.
struct PetalShape: Shape {
    func path(in rect: CGRect) -> Path {
        let flip = CGAffineTransform(1, 0, 0, -1, 0, rect.minY * 2 + rect.height)
        let path = Sakura.petalPath(in: rect)
        return Path(path.copy(using: [flip]) ?? path)
    }
}

/// A five-petal blossom.
struct BlossomShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(Sakura.blossomPath(centre: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2))
    }
}

/// A blossom with its gold heart, opening (`open`) or folded.
struct Blossom: View {
    let colour: Color
    let heart: Color
    var open = true

    var body: some View {
        ZStack {
            BlossomShape()
                .fill(RadialGradient(colors: [colour.opacity(0.7), colour], center: .center, startRadius: 1, endRadius: 14))
                .scaleEffect(open ? 1 : 0.35)
                .rotationEffect(.degrees(open ? 0 : -50))
            Circle().fill(heart).frame(width: 4, height: 4)
                .shadow(color: heart, radius: 2)
        }
    }
}

/// Petals drifting down across their parent, tumbling, over and over.
struct DriftingPetals: View {
    let colours: [Color]
    var count = 6

    var body: some View {
        GeometryReader { geo in
            ForEach(0..<count, id: \.self) { index in
                DriftingPetal(colour: colours[index % colours.count], delay: Double(index) * 0.66,
                              size: CGFloat(6 + (index * 3) % 4), travel: geo.size,
                              start: geo.size.width * CGFloat((index * 31 + 7) % 100) / 100)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct DriftingPetal: View {
    let colour: Color
    let delay: Double
    let size: CGFloat
    let travel: CGSize
    let start: CGFloat

    @State private var fallen = false

    var body: some View {
        PetalShape()
            .fill(colour)
            .frame(width: size * 0.7, height: size)
            .rotation3DEffect(.degrees(fallen ? 300 : 0), axis: (x: 1, y: 0.4, z: 0.2))
            .rotationEffect(.degrees(fallen ? 140 : 0))
            .position(x: start + (fallen ? 36 : 0), y: fallen ? travel.height + 4 : -6)
            .opacity(fallen ? 0 : 0.95)
            .onAppear {
                guard !Motion.reduced else { return }
                withAnimation(.linear(duration: 3.8).repeatForever(autoreverses: false).delay(delay)) { fallen = true }
            }
    }
}

/// A brush stroke: thin where the brush lands, swelling, then tapering off
/// dry.
struct BrushStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let mid = rect.midY
        let steps = 40
        var top: [CGPoint] = []
        var bottom: [CGPoint] = []
        for i in 0...steps {
            let u = CGFloat(i) / CGFloat(steps)
            let x = rect.minX + u * rect.width
            // the swell of the stroke: quick to land, long to tail off
            let weight = rect.height / 2 * pow(sin(.pi * pow(u, 0.6)), 0.8) * (1 - 0.3 * u)
            let wave = sin(u * .pi * 1.4) * rect.height * 0.12
            top.append(CGPoint(x: x, y: mid - weight + wave))
            bottom.append(CGPoint(x: x, y: mid + weight * 0.7 + wave))
        }
        path.addLines(top + bottom.reversed())
        path.closeSubpath()
        return path
    }
}

// MARK: - the kit

/// The header: the icon on a gilt crest with a blossom turning slowly behind
/// it; the title in a calm serif washing from paper white to petal pink; a
/// brush stroke drawn in under it; petals drifting behind.
struct SakuraHeader<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    let palette: KitPalette
    let trailing: Trailing

    @State private var arrived = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Spinning(period: 30) {
                    BlossomShape()
                        .fill(palette.accent.opacity(0.35))
                        .frame(width: 46, height: 46)
                }
                Circle()
                    .fill(Color(nsColor: Sakura.dusk))
                    .overlay(Circle().stroke(palette.highlight, lineWidth: 1.2))
                    .shadow(color: palette.highlight.opacity(0.7), radius: 6)
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(palette.accent)
                    .symbolEffect(.bounce, value: arrived)
            }
            .frame(width: 46, height: 46)
            .scaleEffect(arrived ? 1 : 0.3)
            .rotationEffect(.degrees(arrived ? 0 : -72))
            .opacity(arrived ? 1 : 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 19, weight: .regular, design: .serif))
                    .foregroundStyle(LinearGradient(colors: [palette.foreground, palette.accent],
                                                    startPoint: .leading, endPoint: .trailing))
                    .shadow(color: palette.accent.opacity(0.55), radius: 6)
                    .offset(x: arrived ? 0 : -10)
                    .opacity(arrived ? 1 : 0)
                if let subtitle {
                    Text("❀ " + subtitle)
                        .font(.system(size: 11, design: .serif).italic())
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
        .background(DriftingPetals(colours: [palette.accent, palette.accent.opacity(0.6), .white.opacity(0.8)], count: 6)
            .opacity(0.8))
        .overlay(alignment: .bottomLeading) {
            BrushStroke()
                .fill(LinearGradient(colors: [palette.accent, palette.highlight.opacity(0.6)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 150, height: 4)
                .shadow(color: palette.accent.opacity(0.7), radius: 4)
                .mask(alignment: .leading) {
                    Rectangle().frame(width: arrived ? 150 : 0)
                }
                .padding(.leading, 18)
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.75).delay(0.08)) { arrived = true }
        }
    }
}

/// The armed row: lit as if by a paper lantern — warm gold to petal pink —
/// with a blossom opening at its trailing corner.
struct SakuraCard: ViewModifier {
    let selected: Bool
    let hovered: Bool
    let palette: KitPalette
    let highlight: Namespace.ID

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(palette.accent.opacity(hovered ? 0.09 : 0.03))
                    if selected {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [palette.highlight.opacity(0.24), palette.accent.opacity(0.22)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(LinearGradient(colors: [palette.highlight.opacity(0.8), palette.accent],
                                                           startPoint: .leading, endPoint: .trailing),
                                            lineWidth: 1)
                            )
                            .shadow(color: palette.accent.opacity(0.55), radius: 12)
                            .overlay(alignment: .topTrailing) {
                                Blossom(colour: palette.accent, heart: palette.highlight, open: selected)
                                    .frame(width: 13, height: 13)
                                    .offset(x: 4, y: -5)
                            }
                            .matchedGeometryEffect(id: "kit-armed", in: highlight)
                    }
                }
            }
            .scaleEffect(selected ? 1.014 : (hovered ? 1.007 : 1))
            .animation(.spring(response: 0.45, dampingFraction: 0.7), value: selected)
            .animation(.kHover, value: hovered)
    }
}

/// The icon blossom: closed and pale at rest; open, pink and shedding petals
/// while live.
struct SakuraIconBubble: View {
    let symbol: String
    let active: Bool
    let palette: KitPalette
    let size: CGFloat

    var body: some View {
        ZStack {
            BlossomShape()
                .fill(active
                      ? AnyShapeStyle(RadialGradient(colors: [palette.highlight.opacity(0.9), palette.accent],
                                                     center: .center, startRadius: 1, endRadius: size * 0.55))
                      : AnyShapeStyle(palette.accent.opacity(0.1)))
                .overlay(BlossomShape().stroke(palette.accent.opacity(active ? 0 : 0.4), lineWidth: 0.8))
                .shadow(color: palette.accent.opacity(active ? 0.8 : 0), radius: 8)
                .rotationEffect(.degrees(active ? 36 : 0))
                .frame(width: size + 4, height: size + 4)
            if active {
                DriftingPetals(colours: [palette.accent, .white], count: 3)
                    .frame(width: size + 10, height: size + 14)
            }
            Image(systemName: symbol)
                .font(.system(size: size * 0.34, weight: .medium))
                .foregroundColor(active ? Color(nsColor: Sakura.dusk) : palette.foreground.opacity(0.75))
                .symbolEffect(.bounce, value: active)
        }
        .frame(width: size + 8, height: size + 8)
        .animation(.spring(response: 0.5, dampingFraction: 0.65), value: active)
    }
}

/// The toggle: a lacquered track and a blossom that opens when it's on.
struct SakuraToggle: View {
    let isOn: Bool
    let travelling: Bool
    let palette: KitPalette

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn
                      ? AnyShapeStyle(LinearGradient(colors: [palette.highlight.opacity(0.4), palette.accent.opacity(0.55)],
                                                     startPoint: .leading, endPoint: .trailing))
                      : AnyShapeStyle(palette.accent.opacity(0.08)))
                .overlay(Capsule().stroke(palette.accent.opacity(isOn ? 0.8 : 0.3), lineWidth: 1))
                .shadow(color: isOn ? palette.accent.opacity(0.6) : .clear, radius: 7)
            Blossom(colour: isOn ? palette.accent : palette.dim, heart: palette.highlight, open: isOn)
                .frame(width: travelling ? 20 : 17, height: 17)
                .padding(2.5)
        }
        .frame(width: 42, height: 22)
        .contentShape(Capsule())
    }
}

/// A status word in a seal, the way a name is stamped on a print.
struct SakuraPill: View {
    let text: String
    let lit: Bool
    let palette: KitPalette

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .serif))
            .foregroundColor(lit ? Color(nsColor: Sakura.dusk) : palette.dim)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(lit ? palette.accent : Color.clear)
                    .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(lit ? palette.highlight.opacity(0.7) : palette.dim.opacity(0.5), lineWidth: 0.9))
            )
            .rotationEffect(.degrees(lit ? -2 : 0))
            .shadow(color: lit ? palette.accent.opacity(0.6) : .clear, radius: 5)
            .animation(.kBouncy, value: lit)
    }
}

/// Keys on small gilt crests, labels in italic serif.
struct SakuraHints: View {
    let hints: [(key: String, label: String)]
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 5) {
                    Text(hint.key)
                        .font(.system(size: 10, weight: .medium, design: .serif))
                        .foregroundColor(palette.foreground)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(
                            Capsule()
                                .fill(palette.accent.opacity(0.14))
                                .overlay(Capsule().stroke(palette.highlight.opacity(0.6), lineWidth: 0.8))
                        )
                    Text(hint.label)
                        .font(.system(size: 11, design: .serif).italic())
                        .foregroundColor(palette.foreground.opacity(0.6))
                }
            }
        }
        .lineLimit(1)
    }
}

/// The empty state: a moon, a flowering sprig across it, petals falling.
struct SakuraEmpty: View {
    let palette: KitPalette

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.9), palette.highlight.opacity(0.5), palette.highlight.opacity(0)],
                                     center: .center, startRadius: 2, endRadius: 64))
                .frame(width: 128, height: 128)
                .opacity(0.55)
            Canvas { ctx, size in
                let grown = Sakura.branch(from: CGPoint(x: size.width * 0.05, y: size.height * 0.85), angle: -.pi * 0.18,
                                          length: size.width * 0.55, depth: 3, seed: 4)
                let flip = CGAffineTransform.identity
                ctx.stroke(Path(grown.bough.copy(using: [flip]) ?? grown.bough),
                           with: .color(Color(nsColor: Sakura.bark).opacity(0.9)),
                           style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                for (i, point) in grown.blossoms.enumerated() {
                    let r: CGFloat = 4 + CGFloat(i % 3)
                    ctx.fill(Path(Sakura.blossomPath(centre: point, radius: r)), with: .color(palette.accent))
                    ctx.fill(Path(ellipseIn: CGRect(x: point.x - 1.2, y: point.y - 1.2, width: 2.4, height: 2.4)),
                             with: .color(palette.highlight))
                }
            }
            .frame(width: 180, height: 140)
            .shadow(color: palette.accent.opacity(0.5), radius: 6)
            DriftingPetals(colours: [palette.accent, palette.accent.opacity(0.6), .white], count: 8)
                .frame(width: 190, height: 160)
        }
    }
}
