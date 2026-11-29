import AppKit
import QuartzCore
import SwiftUI

/// The Forge theme: a smithy at night, everything lit by hot metal.
///
/// Where Abyss is cold light under water, Forge is heat: molten orange and
/// white-gold on soot, an ember red. Panels are hammered out of a white-hot
/// slab — two blows, a shower of sparks off each — and cool to their colour as
/// they settle; closing, they heat up again and melt away into a glowing pool,
/// embers lifting off it. The frame's foot glows like a bed of coals and now
/// and then a pour of molten metal runs round the rim; the pointer throws
/// sparks that fall; and switching to the theme splits the screen with a
/// molten crack that erupts.
///
/// The always-on pieces move together on the wall clock (`gustPeriod`) and are
/// still in between, so the displays rest.
public enum Forge {
    public private(set) static var active = false
    /// Molten orange (the theme's accent).
    static var molten = NSColor(red: 1, green: 0.48, blue: 0.1, alpha: 1)
    /// White-gold, the hottest metal (the highlight).
    static var gold = NSColor(red: 1, green: 0.82, blue: 0.48, alpha: 1)
    /// Ember red (the theme's `mid`).
    static var ember = NSColor(red: 1, green: 0.23, blue: 0.18, alpha: 1)
    /// Soot.
    static let soot = NSColor(red: 0.07, green: 0.04, blue: 0.03, alpha: 1)

    /// How big a resting panel's stepped corners are (see `PanelStyle.step`).
    static let panelStep: CGFloat = 10
    /// How often the coals stir; shared so every display rests at once.
    static let gustPeriod: TimeInterval = 20

    public static func isForge(_ theme: Theme) -> Bool {
        theme.effects == "forge" || theme.name?.lowercased() == "forge"
    }

    /// Follow the theme; true when the forge has just been lit.
    @discardableResult
    static func update(for theme: Theme) -> Bool {
        let was = active
        active = isForge(theme)
        if let colour = theme.accent?.nsColor { molten = colour }
        if let colour = theme.highlight?.nsColor { gold = colour }
        if let colour = theme.mid?.nsColor { ember = colour }
        return active && !was
    }

    // MARK: images

    /// A spark: a hot white point with a short orange halo.
    static let spark: CGImage = {
        let size: CGFloat = 16
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let c = CGPoint(x: size / 2, y: size / 2)
        let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [NSColor.white.cgColor,
                                       NSColor.white.withAlphaComponent(0.55).cgColor,
                                       NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
                              locations: [0, 0.18, 1])!
        ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: size / 2, options: [])
        return ctx.makeImage()!
    }()

    /// A flake of slag: an irregular little shard, for the hammer's spray.
    static let flake: CGImage = {
        let size: CGFloat = 14
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 2, y: 6))
        ctx.addLine(to: CGPoint(x: 7, y: 12))
        ctx.addLine(to: CGPoint(x: 12, y: 8))
        ctx.addLine(to: CGPoint(x: 9, y: 2))
        ctx.addLine(to: CGPoint(x: 4, y: 3))
        ctx.closePath()
        ctx.fillPath()
        return ctx.makeImage()!
    }()

    /// Sparks: flung up and out, then falling — gold, white and orange.
    static func sparks(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(gold, Float(1)), (NSColor.white, Float(0.45)), (molten, Float(0.7))].map { colour, share in
            let cell = Arcane.cell(spark, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.emissionLongitude = .pi / 2
            cell.emissionRange = .pi / 2.4
            cell.yAcceleration = -velocity * 2.6
            cell.xAcceleration = 0
            cell.spin = 0
            cell.spinRange = 0
            cell.scaleSpeed = -scale * 0.6
            cell.alphaSpeed = -0.9 / lifetime
            cell.redRange = 0
            cell.blueRange = 0
            cell.greenRange = 0.12
            return cell
        }
    }

    /// Embers: soft red-orange specks lifting slowly on the heat, flickering.
    static func embers(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(molten, Float(1)), (ember, Float(0.7)), (gold, Float(0.35))].map { colour, share in
            let cell = Arcane.cell(Arcane.mote, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.yAcceleration = velocity * 0.4
            cell.xAcceleration = 3
            cell.emissionRange = .pi / 4
            cell.spin = 0
            cell.alphaRange = 0.4
            cell.scaleSpeed = -scale * 0.12
            return cell
        }
    }

    /// The hammer's spray: sparks and flakes of slag in every direction.
    static func spray(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        let hot = sparks(rate: rate, velocity: velocity, lifetime: lifetime, scale: scale)
        for cell in hot { cell.emissionRange = .pi * 2 }
        let slag = Arcane.cell(flake, colour: ember, birthRate: rate * 0.3, lifetime: lifetime * 1.2,
                               velocity: velocity * 0.7, scale: scale * 0.6)
        slag.emissionRange = .pi * 2
        slag.yAcceleration = -velocity * 2.2
        slag.spin = 4
        slag.spinRange = 8
        return hot + [slag]
    }

    /// The frame's opening traced from the middle of its bottom edge, heading
    /// left (up the left side first) or right — so a stroke can run up either
    /// side from the same place.
    static func rim(_ rect: CGRect, radius: CGFloat, leftward: Bool) -> CGPath {
        let r = min(radius, rect.width / 2, rect.height / 2)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        if leftward {
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: r)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: r)
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: r)
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: r)
        } else {
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: r)
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: r)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: r)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: r)
        }
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        return path
    }

    /// A jagged crack across `width`, wandering about `y`, for the ignition.
    static func crack(width: CGFloat, y: CGFloat, seed: Int) -> CGPath {
        let path = CGMutablePath()
        var x: CGFloat = -20
        var cy = y
        var k = seed
        path.move(to: CGPoint(x: x, y: cy))
        while x < width + 20 {
            k = (k &* 1_103_515_245 &+ 12345) & 0x7fffffff
            let r = CGFloat(k % 1000) / 1000
            x += 18 + 40 * r
            cy = y + (cy - y) * 0.5 + (r - 0.5) * 34
            path.addLine(to: CGPoint(x: x, y: cy))
        }
        return path
    }
}

// MARK: - menus

/// Over a Forge menu: a rim glowing like metal just out of the fire and
/// breathing with the heat, rivets at its corners, a glow of coals along its
/// foot with embers lifting off, a shimmer of heat rising through it, and a
/// spray of sparks off its edge as it opens.
final class ForgeChromeView: NSView, ThemeChrome {
    private let rim = CAShapeLayer()
    private let coals = CAGradientLayer()
    private let shimmer = CAGradientLayer()
    private let embers = CAEmitterLayer()
    private let spray = CAEmitterLayer()
    private let rivets = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        coals.colors = [
            Forge.molten.withAlphaComponent(0.16).cgColor,
            Forge.ember.withAlphaComponent(0.05).cgColor,
            NSColor.clear.cgColor,
        ]
        coals.locations = [0, 0.18, 0.45]
        coals.startPoint = CGPoint(x: 0.5, y: 0)
        coals.endPoint = CGPoint(x: 0.5, y: 1)
        layer?.addSublayer(coals)

        shimmer.colors = [
            NSColor.clear.cgColor,
            Forge.gold.withAlphaComponent(0.06).cgColor,
            NSColor.clear.cgColor,
        ]
        shimmer.locations = [-0.3, -0.15, 0]
        shimmer.startPoint = CGPoint(x: 0.5, y: 0)
        shimmer.endPoint = CGPoint(x: 0.5, y: 1)
        layer?.addSublayer(shimmer)

        embers.emitterShape = .line
        embers.renderMode = .additive
        embers.emitterCells = Forge.embers(rate: 2.4, velocity: 16, lifetime: 4.5, scale: 0.22)
        layer?.addSublayer(embers)

        spray.emitterShape = .rectangle
        spray.emitterMode = .outline
        spray.renderMode = .additive
        spray.birthRate = 0
        spray.emitterCells = Forge.spray(rate: 60, velocity: 90, lifetime: 0.9, scale: 0.22)
        layer?.addSublayer(spray)

        rivets.fillColor = Forge.gold.withAlphaComponent(0.55).cgColor
        rivets.strokeColor = Forge.soot.cgColor
        rivets.lineWidth = 0.6
        rivets.shadowColor = Forge.molten.cgColor
        rivets.shadowRadius = 3
        rivets.shadowOpacity = 0.9
        rivets.shadowOffset = .zero
        layer?.addSublayer(rivets)

        rim.fillColor = nil
        rim.strokeColor = Forge.molten.withAlphaComponent(0.6).cgColor
        rim.lineWidth = 1.3
        rim.shadowColor = Forge.molten.cgColor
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
            ?? CGPath(roundedRect: bounds.insetBy(dx: 0.6, dy: 0.6), cornerWidth: 12, cornerHeight: 12, transform: nil)
        rim.bakeGlow(shape: rim.path, width: rim.lineWidth)
        // a rivet in from each corner, past the steps
        let rivetPath = CGMutablePath()
        let inset = Forge.panelStep + 7
        if size.width > inset * 3, size.height > inset * 3 {
            for corner in [CGPoint(x: inset, y: inset), CGPoint(x: size.width - inset, y: inset),
                           CGPoint(x: inset, y: size.height - inset), CGPoint(x: size.width - inset, y: size.height - inset)] {
                rivetPath.addEllipse(in: CGRect(x: corner.x - 2.2, y: corner.y - 2.2, width: 4.4, height: 4.4))
            }
        }
        rivets.frame = bounds
        rivets.path = rivetPath
        rivets.shadowPath = rivetPath
        coals.frame = bounds
        shimmer.frame = bounds
        embers.frame = bounds
        embers.emitterPosition = CGPoint(x: size.width / 2, y: 0)
        embers.emitterSize = CGSize(width: size.width * 0.9, height: 1)
        spray.frame = bounds
        spray.emitterPosition = CGPoint(x: size.width / 2, y: size.height / 2)
        spray.emitterSize = size
        CATransaction.commit()
    }

    func powerOn() {
        Arcane.burst(spray, strength: 1, for: 0.2)
        rim.add(breathing(from: 0.55, period: 1.9), forKey: "breathe")
        // heat rising: a band of shimmer drifting up through the menu, now and then
        let rise = CABasicAnimation(keyPath: "locations")
        rise.fromValue = [-0.3, -0.15, 0]
        rise.toValue = [1.0, 1.15, 1.3]
        rise.duration = 2.6
        rise.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let group = CAAnimationGroup()
        group.animations = [rise]
        group.duration = 6.5
        group.repeatCount = .infinity
        shimmer.add(group, forKey: "rise")
        coals.add(breathing(from: 0.6, period: 2.7), forKey: "glow")
    }

    func powerOff() {
        Arcane.burst(spray, strength: 0.6, for: 0.12)
    }
}

// MARK: - the frame

/// Over the frame, per display: a rim of hot metal, glowing from coals along
/// the bottom and cooling to a dull red up the sides, baked and still; behind
/// the windows, embers lifting off the foot. When the coals stir, a pour of
/// molten metal runs both ways round the rim from the bottom's middle and the
/// embers gust.
final class ForgeFramePanel: FrameOverlayPanel {
    private var recurring: [Recurring] = []

    init(screen: NSScreen, inset: CGFloat, radius: CGFloat) {
        super.init(screen: screen)

        let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        contentView = root
        let bounds = root.bounds
        let opening = bounds.insetBy(dx: inset, dy: inset)
        let path = CGPath(roundedRect: opening, cornerWidth: radius, cornerHeight: radius, transform: nil)

        // the rim: dull red everywhere, molten along the bottom
        for (index, colour) in [Forge.ember, Forge.molten].enumerated() {
            let edge = CAShapeLayer()
            edge.frame = bounds
            edge.path = path
            edge.fillColor = nil
            edge.strokeColor = colour.withAlphaComponent(index == 0 ? 0.4 : 0.75).cgColor
            edge.lineWidth = 1.2
            edge.shadowColor = colour.cgColor
            edge.shadowRadius = index == 0 ? 6 : 12
            edge.shadowOpacity = 1
            edge.shadowOffset = .zero
            edge.bakeGlow(shape: path, width: 1.2)
            if index == 1 {
                let fade = CAGradientLayer()
                fade.frame = bounds
                fade.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
                fade.startPoint = CGPoint(x: 0.5, y: 0)
                fade.endPoint = CGPoint(x: 0.5, y: 0.35)
                edge.mask = fade
            }
            root.layer?.addSublayer(edge)
        }

        // the pour: two runs of white-hot metal, from the bottom's middle up
        // each side
        for leftward in [true, false] {
            let pour = CAShapeLayer()
            let glow = CAShapeLayer()
            let run = Forge.rim(opening, radius: radius, leftward: leftward)
            for (shape, width, colour) in [(glow, CGFloat(9), Forge.molten.withAlphaComponent(0.3)),
                                           (pour, CGFloat(2.2), Forge.gold)] {
                shape.frame = bounds
                shape.path = run
                shape.fillColor = nil
                shape.strokeColor = colour.cgColor
                shape.lineWidth = width
                shape.lineCap = .round
                shape.strokeStart = 0
                shape.strokeEnd = 0
                root.layer?.addSublayer(shape)
            }
            let period = Forge.gustPeriod
            recurring.append(Recurring(every: period, after: Recurring.untilNext(period)) { [weak pour, weak glow] in
                let head = CAKeyframeAnimation(keyPath: "strokeEnd")
                head.values = [0, 0.46]
                let tail = CAKeyframeAnimation(keyPath: "strokeStart")
                tail.values = [0, 0.34]
                let fade = CAKeyframeAnimation(keyPath: "opacity")
                fade.values = [0, 1, 1, 0]
                fade.keyTimes = [0, 0.06, 0.7, 1]
                let group = CAAnimationGroup()
                group.animations = [head, tail, fade]
                group.duration = 3.6
                group.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.7, 0.4, 1)
                pour?.add(group, forKey: "pour")
                glow?.add(group, forKey: "pour")
            })
        }

        // the coals: embers lifting off the foot, and a few up the sides
        let floor = CAEmitterLayer()
        floor.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 320)
        floor.masksToBounds = true
        floor.emitterShape = .line
        floor.emitterPosition = CGPoint(x: bounds.midX, y: inset)
        floor.emitterSize = CGSize(width: opening.width, height: 1)
        floor.renderMode = .additive
        floor.emitterCells = Forge.embers(rate: 3, velocity: 22, lifetime: 5, scale: 0.26)
        backdrop.root.layer?.addSublayer(floor)
        recurring.append(floor.gusting(every: Forge.gustPeriod, for: 4))

        // a low glow over the coals, behind the windows
        let heat = CAGradientLayer()
        heat.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 140)
        heat.colors = [Forge.molten.withAlphaComponent(0.16).cgColor, NSColor.clear.cgColor]
        heat.startPoint = CGPoint(x: 0.5, y: 0)
        heat.endPoint = CGPoint(x: 0.5, y: 1)
        backdrop.root.layer?.addSublayer(heat)

        for x in [opening.minX, opening.maxX] {
            let side = CAEmitterLayer()
            let strip: CGFloat = 80
            side.frame = CGRect(x: x - strip / 2, y: 0, width: strip, height: bounds.height * 0.6)
            side.masksToBounds = true
            side.emitterShape = .rectangle
            side.emitterPosition = CGPoint(x: strip / 2, y: bounds.height * 0.2)
            side.emitterSize = CGSize(width: 1, height: bounds.height * 0.35)
            side.renderMode = .additive
            side.emitterCells = Forge.embers(rate: 1, velocity: 18, lifetime: 4, scale: 0.2)
            backdrop.root.layer?.addSublayer(side)
            recurring.append(side.gusting(every: Forge.gustPeriod, for: 3))
        }
    }
}

// MARK: - the bar

/// A seam of hot metal along the bar's foot; when the coals stir a pour runs
/// along it shedding sparks, and embers lift off it.
struct ForgeBarTrim: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ForgeBarTrimView() }
    func updateNSView(_ view: NSView, context: Context) {}
}

final class ForgeBarTrimView: NSView {
    private let seam = CAGradientLayer()
    private let pour = CAGradientLayer()
    private let sparks = CAEmitterLayer()
    private let embers = CAEmitterLayer()
    private var recurring: [Recurring] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        seam.colors = [
            Forge.ember.withAlphaComponent(0).cgColor,
            Forge.ember.withAlphaComponent(0.8).cgColor,
            Forge.molten.cgColor,
            Forge.ember.withAlphaComponent(0.8).cgColor,
            Forge.ember.withAlphaComponent(0).cgColor,
        ]
        seam.locations = [0, 0.2, 0.5, 0.8, 1]
        seam.startPoint = CGPoint(x: 0, y: 0.5)
        seam.endPoint = CGPoint(x: 1, y: 0.5)
        seam.shadowColor = Forge.molten.cgColor
        seam.shadowRadius = 5
        seam.shadowOpacity = 1
        seam.shadowOffset = .zero
        layer?.addSublayer(seam)

        pour.colors = [
            Forge.gold.withAlphaComponent(0).cgColor,
            NSColor.white.cgColor,
            Forge.gold.cgColor,
            Forge.molten.withAlphaComponent(0).cgColor,
        ]
        pour.locations = [0, 0.55, 0.75, 1]
        pour.startPoint = CGPoint(x: 1, y: 0.5)
        pour.endPoint = CGPoint(x: 0, y: 0.5)
        pour.opacity = 0
        layer?.addSublayer(pour)

        sparks.emitterShape = .point
        sparks.renderMode = .additive
        sparks.birthRate = 0
        sparks.emitterCells = Forge.sparks(rate: 50, velocity: 30, lifetime: 0.6, scale: 0.14)
        layer?.addSublayer(sparks)

        embers.emitterShape = .line
        embers.renderMode = .additive
        embers.emitterCells = Forge.embers(rate: 1.6, velocity: 8, lifetime: 2.4, scale: 0.16)
        layer?.addSublayer(embers)

        let period = Forge.gustPeriod
        recurring = [
            embers.gusting(every: period, for: 2.5),
            Recurring(every: period, after: Recurring.untilNext(period) + 0.3) { [weak self] in self?.run() },
        ]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        seam.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1.2)
        seam.shadowPath = CGPath(rect: seam.bounds, transform: nil)
        pour.frame = CGRect(x: -120, y: 0, width: 120, height: 2)
        sparks.frame = bounds
        embers.frame = bounds
        embers.emitterPosition = CGPoint(x: bounds.midX, y: 1)
        embers.emitterSize = CGSize(width: bounds.width * 0.95, height: 1)
        CATransaction.commit()
    }

    /// The pour: a run of white-hot metal along the seam, spitting sparks.
    private func run() {
        let duration = 2.4
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = -60
        move.toValue = bounds.width + 60
        move.duration = duration
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.08, 0.9, 1]
        fade.duration = duration
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = duration
        pour.add(group, forKey: "pour")

        // the sparks follow the pour's head
        let follow = CABasicAnimation(keyPath: "emitterPosition")
        follow.fromValue = NSValue(point: CGPoint(x: 0, y: 1))
        follow.toValue = NSValue(point: CGPoint(x: bounds.width, y: 1))
        follow.duration = duration
        follow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        sparks.add(follow, forKey: "follow")
        sparks.beginTime = CACurrentMediaTime()
        sparks.birthRate = 1
        DispatchQueue.main.asyncAfter(deadline: .now() + duration * 0.9) { [weak self] in self?.sparks.birthRate = 0 }
    }
}

// MARK: - the ignition

/// Switching to Forge lights it: the screen darkens, a crack of molten metal
/// splits it from side to side, white-hot at first and widening as the light
/// floods out of it, a fountain of sparks erupts all along it, the heat
/// washes everything orange — and then it cools, through red to nothing.
enum ForgeIgnite {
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
            let y = bounds.height * 0.46

            // the dark, and the heat that washes over it
            let dark = CALayer()
            dark.frame = bounds
            dark.backgroundColor = NSColor.black.withAlphaComponent(0.6).cgColor
            dark.opacity = 0
            root.layer?.addSublayer(dark)
            let wash = CAGradientLayer()
            wash.type = .radial
            wash.frame = bounds
            wash.colors = [Forge.gold.withAlphaComponent(0.55).cgColor,
                           Forge.molten.withAlphaComponent(0.25).cgColor,
                           NSColor.clear.cgColor]
            wash.locations = [0, 0.35, 1]
            wash.startPoint = CGPoint(x: 0.5, y: y / bounds.height)
            wash.endPoint = CGPoint(x: 1.2, y: 1.3)
            wash.opacity = 0
            root.layer?.addSublayer(wash)

            // the crack: a wide glow, a molten body and a white-hot core
            let crack = Forge.crack(width: bounds.width, y: y, seed: 7 + index * 31)
            var strokes: [CAShapeLayer] = []
            for (width, colour) in [(CGFloat(26), Forge.molten.withAlphaComponent(0.35)),
                                    (CGFloat(7), Forge.molten),
                                    (CGFloat(2.4), NSColor.white)] {
                let line = CAShapeLayer()
                line.frame = bounds
                line.path = crack
                line.fillColor = nil
                line.strokeColor = colour.cgColor
                line.lineWidth = width
                line.lineJoin = .round
                line.lineCap = .round
                line.strokeEnd = 0
                root.layer?.addSublayer(line)
                strokes.append(line)
            }

            // the eruption, all along the crack
            let fountain = CAEmitterLayer()
            fountain.frame = bounds
            fountain.emitterShape = .line
            fountain.emitterPosition = CGPoint(x: bounds.midX, y: y)
            fountain.emitterSize = CGSize(width: bounds.width, height: 1)
            fountain.renderMode = .additive
            fountain.birthRate = 0
            let cells = Forge.sparks(rate: 260, velocity: 520, lifetime: 2.2, scale: 0.3)
            for cell in cells { cell.emissionRange = .pi / 3 }
            fountain.emitterCells = cells + Forge.embers(rate: 60, velocity: 60, lifetime: 3.5, scale: 0.4)
            root.layer?.addSublayer(fountain)

            panel.contentView = root
            panel.orderFrontRegardless()

            func animate(_ layer: CALayer, _ key: String, values: [Any], times: [NSNumber], duration: Double) {
                let a = CAKeyframeAnimation(keyPath: key)
                a.values = values
                a.keyTimes = times
                a.duration = duration
                a.fillMode = .forwards
                a.isRemovedOnCompletion = false
                layer.add(a, forKey: key)
            }
            let total = 3.6
            animate(dark, "opacity", values: [0, 1, 1, 0], times: [0, 0.08, 0.7, 1], duration: total)
            animate(wash, "opacity", values: [0, 0, 1, 0.6, 0], times: [0, 0.16, 0.28, 0.6, 1], duration: total)
            for (i, line) in strokes.enumerated() {
                animate(line, "strokeEnd", values: [0, 0, 1, 1], times: [0, 0.06, 0.2, 1], duration: total)
                // white-hot, then cooling: the core fades first, the glow last
                let lastLit: NSNumber = [0.85, 0.7, 0.5][i] as NSNumber
                animate(line, "opacity", values: [1, 1, 1, 0], times: [0, 0.3, lastLit, 1], duration: total)
            }
            // the crack widens as the light floods out
            animate(strokes[1], "lineWidth", values: [7, 7, 18, 9], times: [0, 0.18, 0.32, 1], duration: total)
            animate(strokes[0], "lineWidth", values: [26, 26, 90, 40], times: [0, 0.18, 0.32, 1], duration: total)
            DispatchQueue.main.asyncAfter(deadline: .now() + total * 0.2) {
                Arcane.burst(fountain, strength: 1, for: 0.7)
            }
            return panel
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.8) {
            for panel in panels { panel.orderOut(nil) }
            panels.removeAll()
        }
    }
}

// MARK: - SwiftUI pieces

/// A plate with each corner cut in a two-step notch.
struct StepShape: Shape {
    var step: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        let s = min(step, min(rect.width, rect.height) / 4)
        let h = s / 2
        var path = Path()
        path.addLines([
            CGPoint(x: rect.minX + s, y: rect.minY),
            CGPoint(x: rect.maxX - s, y: rect.minY),
            CGPoint(x: rect.maxX - s, y: rect.minY + h),
            CGPoint(x: rect.maxX - h, y: rect.minY + h),
            CGPoint(x: rect.maxX - h, y: rect.minY + s),
            CGPoint(x: rect.maxX, y: rect.minY + s),
            CGPoint(x: rect.maxX, y: rect.maxY - s),
            CGPoint(x: rect.maxX - h, y: rect.maxY - s),
            CGPoint(x: rect.maxX - h, y: rect.maxY - h),
            CGPoint(x: rect.maxX - s, y: rect.maxY - h),
            CGPoint(x: rect.maxX - s, y: rect.maxY),
            CGPoint(x: rect.minX + s, y: rect.maxY),
            CGPoint(x: rect.minX + s, y: rect.maxY - h),
            CGPoint(x: rect.minX + h, y: rect.maxY - h),
            CGPoint(x: rect.minX + h, y: rect.maxY - s),
            CGPoint(x: rect.minX, y: rect.maxY - s),
            CGPoint(x: rect.minX, y: rect.minY + s),
            CGPoint(x: rect.minX + h, y: rect.minY + s),
            CGPoint(x: rect.minX + h, y: rect.minY + h),
            CGPoint(x: rect.minX + s, y: rect.minY + h),
        ])
        path.closeSubpath()
        return path
    }
}

/// A hex nut seen from above: an octagon.
struct NutShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = min(rect.width, rect.height) * 0.29
        var path = Path()
        path.addLines([
            CGPoint(x: rect.minX + c, y: rect.minY), CGPoint(x: rect.maxX - c, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY + c), CGPoint(x: rect.maxX, y: rect.maxY - c),
            CGPoint(x: rect.maxX - c, y: rect.maxY), CGPoint(x: rect.minX + c, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY - c), CGPoint(x: rect.minX, y: rect.minY + c),
        ])
        path.closeSubpath()
        return path
    }
}

/// An anvil in profile: the horn to the left, the face, the heel, the waist
/// and the foot.
struct AnvilShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        path.move(to: p(0, 0.12))
        path.addQuadCurve(to: p(0.3, 0.38), control: p(0.12, 0.36))
        path.addLine(to: p(0.34, 0.38))
        path.addLine(to: p(0.34, 0.0))
        path.addLine(to: p(1, 0.0))
        path.addLine(to: p(1, 0.34))
        path.addLine(to: p(0.78, 0.4))
        path.addQuadCurve(to: p(0.72, 0.72), control: p(0.66, 0.56))
        path.addLine(to: p(0.86, 0.86))
        path.addLine(to: p(0.86, 1))
        path.addLine(to: p(0.24, 1))
        path.addLine(to: p(0.24, 0.86))
        path.addLine(to: p(0.38, 0.72))
        path.addQuadCurve(to: p(0.34, 0.42), control: p(0.42, 0.56))
        path.addQuadCurve(to: p(0, 0.12), control: p(0.1, 0.42))
        path.closeSubpath()
        return path
    }
}

/// Embers lifting through their parent, flickering as they go.
struct RisingEmbers: View {
    let colours: [Color]
    var count = 6

    var body: some View {
        GeometryReader { geo in
            ForEach(0..<count, id: \.self) { index in
                RisingEmber(colour: colours[index % colours.count], delay: Double(index) * 0.41,
                            size: CGFloat(2 + (index * 5) % 3), travel: geo.size.height,
                            drift: CGFloat((index * 13) % 9) - 4)
                    .position(x: geo.size.width * CGFloat((index * 41 + 9) % 100) / 100, y: geo.size.height)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct RisingEmber: View {
    let colour: Color
    let delay: Double
    let size: CGFloat
    let travel: CGFloat
    let drift: CGFloat

    @State private var risen = false

    var body: some View {
        Circle()
            .fill(colour)
            .frame(width: size, height: size)
            .shadow(color: colour, radius: 3)
            .offset(x: risen ? drift : 0, y: risen ? -travel * 0.9 : 0)
            .opacity(risen ? 0 : 1)
            .onAppear {
                guard !Motion.reduced else { return }
                withAnimation(.easeOut(duration: 2.1).repeatForever(autoreverses: false).delay(delay)) { risen = true }
            }
    }
}

/// A short spray of sparks from a point, played once whenever `trigger`
/// changes.
struct SparkSpray: View {
    let colour: Color
    var count = 9
    let trigger: Int

    @State private var flung = false

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let angle = -Double.pi * (0.15 + 0.7 * Double(index) / Double(max(1, count - 1)))
                let reach = 14 + CGFloat((index * 7) % 11)
                Capsule()
                    .fill(index % 3 == 0 ? Color.white : colour)
                    .frame(width: 2.2, height: 1.2)
                    .rotationEffect(.radians(angle))
                    .shadow(color: colour, radius: 2)
                    .offset(x: flung ? cos(angle) * reach : 0,
                            y: flung ? sin(angle) * reach + 10 : 0)
                    .opacity(flung ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear { fling() }
        .onChange(of: trigger) { _, _ in fling() }
    }

    private func fling() {
        guard !Motion.reduced else { return }
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { flung = false }
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.55)) { flung = true }
        }
    }
}

/// Lettering that comes out of the fire white-hot and cools to its colours.
struct CoolingText: View {
    let text: String
    let font: Font
    let hot: Color
    let warm: Color
    let cool: Color

    @State private var cooled = false

    var body: some View {
        ZStack {
            Text(text)
                .font(font)
                .foregroundStyle(LinearGradient(colors: [hot, warm, cool], startPoint: .top, endPoint: .bottom))
                .shadow(color: warm.opacity(0.85), radius: 6)
            Text(text)
                .font(font)
                .foregroundColor(.white)
                .shadow(color: hot, radius: 10)
                .opacity(cooled ? 0 : 1)
        }
        .onAppear {
            guard !Motion.reduced else {
                cooled = true
                return
            }
            withAnimation(.easeOut(duration: 1.1).delay(0.1)) { cooled = true }
        }
    }
}

// MARK: - the kit

/// The header: the icon on a white-hot nut that cools as it settles, a spray
/// of sparks off it; the title in heavy condensed capitals coming out of the
/// fire; a seam drawn in under it with a pour running along; embers rising.
struct ForgeHeader<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    let palette: KitPalette
    let trailing: Trailing

    @State private var arrived = false
    @State private var strikes = 0

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                NutShape()
                    .fill(RadialGradient(colors: [palette.highlight, palette.accent, palette.accent.opacity(0.25)],
                                         center: .center, startRadius: 2, endRadius: 26))
                    .overlay(NutShape().stroke(palette.highlight.opacity(0.8), lineWidth: 1))
                    .shadow(color: palette.accent.opacity(0.9), radius: 9)
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(Color(nsColor: Forge.soot))
                    .symbolEffect(.bounce, value: arrived)
                SparkSpray(colour: palette.highlight, trigger: strikes)
                    .offset(y: -12)
            }
            .frame(width: 44, height: 44)
            .scaleEffect(x: arrived ? 1 : 1.25, y: arrived ? 1 : 0.7)
            .opacity(arrived ? 1 : 0)

            VStack(alignment: .leading, spacing: 2) {
                CoolingText(text: title.uppercased(), font: .system(size: 19, weight: .heavy).width(.condensed),
                            hot: palette.highlight, warm: palette.accent, cool: palette.foreground)
                    .tracking(1.2)
                if let subtitle {
                    Text("⚒︎ " + subtitle.uppercased())
                        .font(.system(size: 9.5, weight: .bold).width(.condensed))
                        .tracking(1.4)
                        .foregroundColor(palette.accent.opacity(0.8))
                        .contentTransition(.numericText())
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(RisingEmbers(colours: [palette.accent, palette.highlight, Color(nsColor: Forge.ember)], count: 6)
            .opacity(0.8))
        .overlay(alignment: .bottom) {
            ForgeSeam(palette: palette, lit: arrived)
                .frame(height: 3)
                .padding(.horizontal, 18)
        }
        .onAppear {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.45).delay(0.06)) { arrived = true }
            strikes += 1
        }
    }
}

/// A seam of hot metal: drawn in from the left, with a bright pour running
/// along it once.
private struct ForgeSeam: View {
    let palette: KitPalette
    let lit: Bool

    @State private var pour: CGFloat = -0.2

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [palette.accent, Color(nsColor: Forge.ember).opacity(0.5)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 1.4)
                    .shadow(color: palette.accent, radius: 4)
                    .scaleEffect(x: lit ? 1 : 0, anchor: .leading)
                LinearGradient(colors: [.clear, .white, palette.highlight, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 60, height: 2.4)
                    .blur(radius: 0.6)
                    .offset(x: pour * geo.size.width - 30)
                    .opacity(pour > -0.1 && pour < 1.1 ? 1 : 0)
            }
            .frame(maxHeight: .infinity)
        }
        .onAppear {
            guard !Motion.reduced else { return }
            withAnimation(.easeInOut(duration: 1).delay(0.35)) { pour = 1.2 }
        }
    }
}

/// The armed row: a bar of glowing metal, hottest at its leading end, riveted
/// at its corners, with embers lifting off its far end.
struct ForgeCard: ViewModifier {
    let selected: Bool
    let hovered: Bool
    let palette: KitPalette
    let highlight: Namespace.ID

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    StepShape(step: 6)
                        .fill(palette.accent.opacity(hovered ? 0.1 : 0.035))
                        .overlay(StepShape(step: 6).stroke(palette.accent.opacity(hovered ? 0.3 : 0.1), lineWidth: 1))
                    if selected {
                        ZStack {
                            StepShape(step: 6)
                                .fill(LinearGradient(colors: [palette.highlight.opacity(0.34), palette.accent.opacity(0.24),
                                                              Color(nsColor: Forge.ember).opacity(0.06)],
                                                     startPoint: .leading, endPoint: .trailing))
                            StepShape(step: 6)
                                .stroke(LinearGradient(colors: [palette.highlight, palette.accent.opacity(0.4)],
                                                       startPoint: .leading, endPoint: .trailing),
                                        lineWidth: 1.2)
                                .shadow(color: palette.accent.opacity(0.9), radius: 8)
                            GeometryReader { geo in
                                ForEach(0..<4, id: \.self) { corner in
                                    Circle()
                                        .fill(palette.highlight)
                                        .frame(width: 3.6, height: 3.6)
                                        .shadow(color: palette.accent, radius: 2)
                                        .position(x: corner % 2 == 0 ? 9 : geo.size.width - 9,
                                                  y: corner < 2 ? 8 : geo.size.height - 8)
                                }
                            }
                            HStack {
                                Spacer()
                                RisingEmbers(colours: [palette.accent, palette.highlight], count: 3)
                                    .frame(width: 24)
                                    .padding(.trailing, 12)
                            }
                        }
                        .matchedGeometryEffect(id: "kit-armed", in: highlight)
                    }
                }
            }
            .offset(x: selected ? 2 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: selected)
            .animation(.kHover, value: hovered)
    }
}

/// The icon nut: cold iron at rest; white-hot and shedding embers while live.
struct ForgeIconBubble: View {
    let symbol: String
    let active: Bool
    let palette: KitPalette
    let size: CGFloat

    var body: some View {
        ZStack {
            NutShape()
                .fill(active
                      ? AnyShapeStyle(RadialGradient(colors: [palette.highlight, palette.accent, Color(nsColor: Forge.ember)],
                                                     center: .center, startRadius: 1, endRadius: size * 0.7))
                      : AnyShapeStyle(Color(nsColor: Forge.soot).opacity(0.7)))
                .overlay(NutShape().stroke(active ? palette.highlight : palette.accent.opacity(0.35), lineWidth: 1.1))
                .shadow(color: palette.accent.opacity(active ? 0.9 : 0), radius: 8)
                .frame(width: size, height: size)
            if active {
                RisingEmbers(colours: [palette.highlight, palette.accent], count: 3)
                    .frame(width: size, height: size)
            }
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundColor(active ? Color(nsColor: Forge.soot) : palette.foreground.opacity(0.75))
                .symbolEffect(.bounce, value: active)
        }
        .frame(width: size + 6, height: size + 6)
        .animation(.kBouncy, value: active)
    }
}

/// The toggle: an iron slot, and an ingot that heats white when it's on.
struct ForgeToggle: View {
    let isOn: Bool
    let travelling: Bool
    let palette: KitPalette

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            StepShape(step: 4)
                .fill(isOn ? palette.accent.opacity(0.22) : Color(nsColor: Forge.soot).opacity(0.6))
                .overlay(StepShape(step: 4).stroke(isOn ? palette.accent : palette.dim.opacity(0.6), lineWidth: 1))
            RoundedRectangle(cornerRadius: 2.5)
                .fill(isOn
                      ? AnyShapeStyle(LinearGradient(colors: [.white, palette.highlight, palette.accent],
                                                     startPoint: .top, endPoint: .bottom))
                      : AnyShapeStyle(palette.dim))
                .shadow(color: isOn ? palette.accent : .clear, radius: 7)
                .frame(width: travelling ? 24 : 17, height: 13)
                .padding(4)
        }
        .frame(width: 46, height: 22)
        .contentShape(Rectangle())
    }
}

/// A status word stamped into a steel tag; glowing when it's good news.
struct ForgePill: View {
    let text: String
    let lit: Bool
    let palette: KitPalette

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: .heavy).width(.condensed))
            .tracking(1.1)
            .foregroundColor(lit ? Color(nsColor: Forge.soot) : palette.dim)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(
                StepShape(step: 3.5)
                    .fill(lit
                          ? AnyShapeStyle(LinearGradient(colors: [palette.highlight, palette.accent],
                                                         startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(palette.accent.opacity(0.08)))
                    .overlay(StepShape(step: 3.5).stroke(palette.accent.opacity(lit ? 0 : 0.4), lineWidth: 0.8))
            )
            .shadow(color: lit ? palette.accent.opacity(0.8) : .clear, radius: 5)
            .animation(.kBouncy, value: lit)
    }
}

/// Keys on stamped tags, labels in condensed capitals.
struct ForgeHints: View {
    let hints: [(key: String, label: String)]
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 5) {
                    Text(hint.key.uppercased())
                        .font(.system(size: 10, weight: .heavy).width(.condensed))
                        .foregroundColor(palette.highlight)
                        .padding(.horizontal, 7)
                        .frame(minHeight: 18)
                        .background(
                            StepShape(step: 3)
                                .fill(Color(nsColor: Forge.soot).opacity(0.7))
                                .overlay(StepShape(step: 3).stroke(palette.accent.opacity(0.7), lineWidth: 0.9))
                                .shadow(color: palette.accent.opacity(0.5), radius: 3)
                        )
                    Text(hint.label.uppercased())
                        .font(.system(size: 9.5, weight: .semibold).width(.condensed))
                        .tracking(1)
                        .foregroundColor(palette.foreground.opacity(0.6))
                }
            }
        }
        .lineLimit(1)
    }
}

/// The empty state: an anvil glowing from the forge behind it, sparks
/// leaping off its face now and then, embers rising.
struct ForgeEmpty: View {
    let palette: KitPalette

    @State private var strikes = 0
    @State private var timer: Timer?

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [palette.accent.opacity(0.35), palette.accent.opacity(0)],
                                     center: .center, startRadius: 4, endRadius: 80))
                .frame(width: 170, height: 170)
            AnvilShape()
                .fill(LinearGradient(colors: [palette.accent.opacity(0.55), Color(nsColor: Forge.soot)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(AnvilShape().stroke(palette.highlight.opacity(0.7), lineWidth: 1.2))
                .shadow(color: palette.accent.opacity(0.7), radius: 10)
                .frame(width: 104, height: 64)
                .offset(y: 18)
            SparkSpray(colour: palette.highlight, count: 12, trigger: strikes)
                .offset(x: 12, y: -14)
            RisingEmbers(colours: [palette.accent, palette.highlight, Color(nsColor: Forge.ember)], count: 8)
                .frame(width: 170, height: 150)
        }
        .onAppear {
            guard !Motion.reduced else { return }
            timer = Timer.scheduledTimer(withTimeInterval: 2.6, repeats: true) { _ in strikes += 1 }
        }
        .onDisappear { timer?.invalidate() }
    }
}
