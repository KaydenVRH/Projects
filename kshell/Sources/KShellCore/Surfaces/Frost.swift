import AppKit
import QuartzCore
import SwiftUI

/// The Frost theme: the polar night, under the aurora.
///
/// Glacier blue and starlight on the long dark, the aurora's green, and its
/// rarer pink. Panels freeze into being — a front of ice crystals grows out of
/// one corner until the whole pane has frozen, and a glint runs across it —
/// and when they close they crack from a point and shatter, the shards
/// dropping away and glittering out. Frost ferns grow in the frame's corners
/// and snow sifts down behind the windows; the pointer trails glitter and the
/// odd snowflake; and switching to the theme freezes the screen in from its
/// edges while the aurora unrolls across the top.
///
/// The always-on pieces move together on the wall clock (`gustPeriod`) and are
/// still in between, so the displays rest.
public enum Frost {
    public private(set) static var active = false
    /// Glacier blue (the theme's accent).
    static var ice = NSColor(red: 0.65, green: 0.88, blue: 1, alpha: 1)
    /// The aurora's green (the highlight).
    static var aurora = NSColor(red: 0.45, green: 0.97, blue: 0.71, alpha: 1)
    /// The aurora's pink fringe (the theme's `mid`).
    static var pink = NSColor(red: 1, green: 0.47, blue: 0.78, alpha: 1)
    /// The polar night.
    static let night = NSColor(red: 0.02, green: 0.05, blue: 0.09, alpha: 1)

    /// How big a resting panel's faceted corners are (see `PanelStyle.facet`).
    static let panelFacet: CGFloat = 18
    /// How often the snow sifts; shared so every display rests at once.
    static let gustPeriod: TimeInterval = 20

    public static func isFrost(_ theme: Theme) -> Bool {
        theme.effects == "frost" || theme.name?.lowercased() == "frost"
    }

    /// Follow the theme; true when the freeze has just begun.
    @discardableResult
    static func update(for theme: Theme) -> Bool {
        let was = active
        active = isFrost(theme)
        if let colour = theme.accent?.nsColor { ice = colour }
        if let colour = theme.highlight?.nsColor { aurora = colour }
        if let colour = theme.mid?.nsColor { pink = colour }
        return active && !was
    }

    // MARK: images

    /// A snowflake: six arms, each with two pairs of side branches.
    static let flake: CGImage = {
        let size: CGFloat = 36
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        ctx.addPath(snowflakePath(centre: CGPoint(x: size / 2, y: size / 2), radius: size / 2 - 2))
        ctx.strokePath()
        return ctx.makeImage()!
    }()

    /// A shard of ice: a long thin sliver, bright along one edge.
    static let shard: CGImage = {
        let size: CGFloat = 24
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.45).cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 3, y: 2))
        ctx.addLine(to: CGPoint(x: 21, y: 9))
        ctx.addLine(to: CGPoint(x: 13, y: 22))
        ctx.closePath()
        ctx.fillPath()
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1.2)
        ctx.move(to: CGPoint(x: 3, y: 2))
        ctx.addLine(to: CGPoint(x: 13, y: 22))
        ctx.strokePath()
        return ctx.makeImage()!
    }()

    /// The six arms of a snowflake, as one path to stroke.
    static func snowflakePath(centre c: CGPoint, radius r: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for arm in 0..<6 {
            let a = CGFloat(arm) * .pi / 3 + .pi / 2
            let tip = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
            path.move(to: c)
            path.addLine(to: tip)
            for (along, reach) in [(CGFloat(0.45), CGFloat(0.28)), (CGFloat(0.72), CGFloat(0.2))] {
                let base = CGPoint(x: c.x + r * along * cos(a), y: c.y + r * along * sin(a))
                for side in [CGFloat(-1), 1] {
                    let b = a + side * .pi / 3.2
                    path.move(to: base)
                    path.addLine(to: CGPoint(x: base.x + r * reach * cos(b), y: base.y + r * reach * sin(b)))
                }
            }
        }
        return path
    }

    /// A frost fern: a wandering stem with side shoots at the ice's own 60°,
    /// uneven in length and spacing, each shooting again, `depth` times —
    /// the dendrites that grow across a cold window. Deterministic for a
    /// `seed`.
    static func fern(from origin: CGPoint, angle: CGFloat, length: CGFloat, depth: Int, seed: Int) -> CGPath {
        let path = CGMutablePath()
        func grow(_ p: CGPoint, _ a: CGFloat, _ l: CGFloat, _ d: Int, _ k: Int) {
            guard d >= 0, l > 3 else { return }
            var dice = Tempest.Dice(k)
            // the stem, in a few kinked steps
            var at = p
            var heading = a
            var points = [p]
            let steps = 4
            for _ in 0..<steps {
                heading += (dice.next() - 0.5) * 0.35
                at = CGPoint(x: at.x + l / CGFloat(steps) * cos(heading), y: at.y + l / CGFloat(steps) * sin(heading))
                points.append(at)
            }
            path.addLines(between: points)
            guard d > 0 else { return }
            // shoots off it at 60°, longest near the base, not quite paired
            let shoots = 2 + Int(dice.next() * 3)
            for i in 0..<shoots {
                let u = 0.2 + 0.7 * (CGFloat(i) + dice.next() * 0.6) / CGFloat(shoots)
                let index = min(points.count - 2, Int(u * CGFloat(points.count - 1)))
                let base = points[index]
                let side: CGFloat = (i + k) % 2 == 0 ? 1 : -1
                let reach = l * (0.55 - 0.35 * u) * (0.7 + 0.6 * dice.next())
                grow(base, a + side * (.pi / 3) + (dice.next() - 0.5) * 0.2, reach, d - 1, k &* 31 &+ i &* 7 &+ 3)
                if dice.next() > 0.45 {
                    grow(base, a - side * (.pi / 3) + (dice.next() - 0.5) * 0.2, reach * 0.7, d - 1, k &* 17 &+ i &* 5 &+ 11)
                }
            }
        }
        grow(origin, angle, length, depth, seed)
        return path
    }

    /// Snow: flakes drifting down, turning slowly.
    static func snow(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(NSColor.white, Float(1)), (ice, Float(0.6))].map { colour, share in
            let cell = Arcane.cell(flake, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.emissionLongitude = -.pi / 2
            cell.emissionRange = .pi / 6
            cell.yAcceleration = -velocity * 0.3
            cell.xAcceleration = 4
            cell.spin = 0.4
            cell.spinRange = 1.2
            cell.scaleSpeed = 0
            cell.alphaRange = 0.4
            return cell
        }
    }

    /// Glitter: twinkles of ice and aurora light.
    static func glitter(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(NSColor.white, Float(1)), (ice, Float(0.8)), (aurora, Float(0.4)), (pink, Float(0.2))].map { colour, share in
            let cell = Arcane.cell(Arcane.twinkle, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.yAcceleration = -velocity * 0.4
            cell.emissionRange = .pi * 2
            cell.spin = 1.2
            return cell
        }
    }

    /// Shards: slivers of ice dropping away and tumbling.
    static func shards(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(NSColor.white, Float(1)), (ice, Float(1))].map { colour, share in
            let cell = Arcane.cell(shard, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.emissionRange = .pi * 2
            cell.yAcceleration = -velocity * 3.2
            cell.spin = 3
            cell.spinRange = 9
            cell.scaleSpeed = -scale * 0.3
            return cell
        }
    }
}

// MARK: - menus

/// Over a Frost menu: an icy rim glinting cold, frost ferns grown into its
/// two far corners, a ribbon of aurora wandering along its top, snow sifting
/// down through it, and a glint sweeping across as it opens.
final class FrostChromeView: NSView, ThemeChrome {
    private let rim = CAShapeLayer()
    private let ferns = CAShapeLayer()
    private let aurora = CAGradientLayer()
    private let auroraMask = CAGradientLayer()
    private let snow = CAEmitterLayer()
    private let glint = CAGradientLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        aurora.colors = [
            Frost.aurora.withAlphaComponent(0).cgColor,
            Frost.aurora.withAlphaComponent(0.16).cgColor,
            Frost.ice.withAlphaComponent(0.06).cgColor,
            Frost.pink.withAlphaComponent(0.12).cgColor,
            Frost.aurora.withAlphaComponent(0).cgColor,
        ]
        aurora.locations = [0, 0.25, 0.5, 0.72, 1]
        aurora.startPoint = CGPoint(x: 0, y: 0.5)
        aurora.endPoint = CGPoint(x: 1, y: 0.5)
        auroraMask.colors = [NSColor.clear.cgColor, NSColor.black.cgColor]
        auroraMask.startPoint = CGPoint(x: 0.5, y: 0.55)
        auroraMask.endPoint = CGPoint(x: 0.5, y: 1)
        aurora.mask = auroraMask
        layer?.addSublayer(aurora)

        snow.emitterShape = .line
        snow.renderMode = .additive
        snow.emitterCells = Frost.snow(rate: 1.6, velocity: 14, lifetime: 7, scale: 0.18)
        layer?.addSublayer(snow)

        ferns.fillColor = nil
        ferns.strokeColor = Frost.ice.withAlphaComponent(0.28).cgColor
        ferns.lineWidth = 0.8
        ferns.lineCap = .round
        layer?.addSublayer(ferns)

        glint.colors = [NSColor.clear.cgColor, NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.clear.cgColor]
        glint.locations = [-0.3, -0.2, -0.1]
        glint.startPoint = CGPoint(x: 0, y: 1)
        glint.endPoint = CGPoint(x: 1, y: 0)
        layer?.addSublayer(glint)

        rim.fillColor = nil
        rim.strokeColor = Frost.ice.withAlphaComponent(0.65).cgColor
        rim.lineWidth = 1.1
        rim.shadowColor = Frost.ice.cgColor
        rim.shadowRadius = 7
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
            ?? CGPath(roundedRect: bounds.insetBy(dx: 0.6, dy: 0.6), cornerWidth: 14, cornerHeight: 14, transform: nil)
        rim.bakeGlow(shape: rim.path, width: rim.lineWidth)
        ferns.frame = bounds
        if size.width > 80, size.height > 80 {
            let grown = CGMutablePath()
            let reach = min(46, size.height * 0.22)
            grown.addPath(Frost.fern(from: CGPoint(x: 2, y: size.height - 2), angle: -.pi / 4, length: reach, depth: 2, seed: 3))
            grown.addPath(Frost.fern(from: CGPoint(x: size.width - 2, y: size.height - 2), angle: -.pi * 3 / 4,
                                     length: reach * 0.8, depth: 2, seed: 11))
            ferns.path = grown
        }
        aurora.frame = bounds
        auroraMask.frame = bounds
        snow.frame = bounds
        snow.emitterPosition = CGPoint(x: size.width / 2, y: size.height + 4)
        snow.emitterSize = CGSize(width: size.width, height: 1)
        glint.frame = bounds
        CATransaction.commit()
    }

    func powerOn() {
        let sweep = CABasicAnimation(keyPath: "locations")
        sweep.fromValue = [-0.3, -0.2, -0.1]
        sweep.toValue = [1.1, 1.2, 1.3]
        sweep.duration = 0.9
        sweep.beginTime = CACurrentMediaTime() + 0.35
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        glint.add(sweep, forKey: "glint")
        let wander = CABasicAnimation(keyPath: "locations")
        wander.fromValue = [0, 0.25, 0.5, 0.72, 1]
        wander.toValue = [0, 0.4, 0.62, 0.8, 1]
        wander.duration = 7
        wander.autoreverses = true
        wander.repeatCount = .infinity
        wander.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        aurora.add(wander, forKey: "wander")
        rim.add(breathing(from: 0.6, period: 3.6), forKey: "breathe")
        let grow = CABasicAnimation(keyPath: "strokeEnd")
        grow.fromValue = 0
        grow.toValue = 1
        grow.duration = 0.8
        grow.timingFunction = CAMediaTimingFunction(name: .easeOut)
        ferns.add(grow, forKey: "grow")
    }
}

// MARK: - the frame

/// Over the frame, per display: a rim of glacier ice, frost ferns grown into
/// each corner of the opening, baked and still; behind the windows, a low
/// aurora along the top and snow sifting down. When the snow sifts, a glint
/// runs once round the rim and the ferns catch the light.
final class FrostFramePanel: FrameOverlayPanel {
    private var recurring: [Recurring] = []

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
        edge.strokeColor = Frost.ice.withAlphaComponent(0.6).cgColor
        edge.lineWidth = 1.1
        edge.shadowColor = Frost.ice.cgColor
        edge.shadowRadius = 9
        edge.shadowOpacity = 1
        edge.shadowOffset = .zero
        edge.bakeGlow(shape: path, width: 1.1)
        root.layer?.addSublayer(edge)

        // ferns in the corners of the opening, growing inward
        let grown = CGMutablePath()
        let corners: [(CGPoint, CGFloat)] = [
            (CGPoint(x: opening.minX + 3, y: opening.minY + 3), .pi / 4),
            (CGPoint(x: opening.maxX - 3, y: opening.minY + 3), .pi * 3 / 4),
            (CGPoint(x: opening.minX + 3, y: opening.maxY - 3), -.pi / 4),
            (CGPoint(x: opening.maxX - 3, y: opening.maxY - 3), -.pi * 3 / 4),
        ]
        for (index, (corner, angle)) in corners.enumerated() {
            grown.addPath(Frost.fern(from: corner, angle: angle, length: 70, depth: 2, seed: 5 + index * 13))
            grown.addPath(Frost.fern(from: corner, angle: angle + 0.5, length: 40, depth: 1, seed: 9 + index * 7))
            grown.addPath(Frost.fern(from: corner, angle: angle - 0.5, length: 44, depth: 1, seed: 2 + index * 17))
        }
        let ferns = CAShapeLayer()
        ferns.frame = bounds
        ferns.path = grown
        ferns.fillColor = nil
        ferns.strokeColor = Frost.ice.withAlphaComponent(0.34).cgColor
        ferns.lineWidth = 0.8
        ferns.lineCap = .round
        ferns.shadowColor = Frost.ice.cgColor
        ferns.shadowRadius = 3
        ferns.shadowOpacity = 0.6
        ferns.shadowOffset = .zero
        ferns.bakeGlow(shape: grown, width: 0.8)
        root.layer?.addSublayer(ferns)

        // the glint: a short run of white light going once round the rim
        let glint = CAShapeLayer()
        glint.frame = bounds
        glint.path = path
        glint.fillColor = nil
        glint.strokeColor = NSColor.white.cgColor
        glint.lineWidth = 1.8
        glint.lineCap = .round
        glint.strokeStart = 0
        glint.strokeEnd = 0
        glint.shadowColor = Frost.ice.cgColor
        glint.shadowRadius = 6
        glint.shadowOpacity = 1
        glint.shadowOffset = .zero
        root.layer?.addSublayer(glint)

        let period = Frost.gustPeriod
        recurring.append(Recurring(every: period, after: Recurring.untilNext(period)) { [weak glint, weak ferns] in
            let run = CAKeyframeAnimation(keyPath: "strokeStart")
            run.values = [0, 0.95]
            let runEnd = CAKeyframeAnimation(keyPath: "strokeEnd")
            runEnd.values = [0.05, 1]
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 1, 1, 0]
            fade.keyTimes = [0, 0.06, 0.9, 1]
            let group = CAAnimationGroup()
            group.animations = [run, runEnd, fade]
            group.duration = 5
            group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            glint?.add(group, forKey: "glint")
            let catch_ = CAKeyframeAnimation(keyPath: "opacity")
            catch_.values = [1, 1.6, 1]
            catch_.keyTimes = [0, 0.3, 1]
            catch_.duration = 3
            ferns?.add(catch_, forKey: "catch")
        })

        // the aurora, low along the top, behind the windows
        let curtain = CAGradientLayer()
        let band: CGFloat = 260
        curtain.frame = CGRect(x: 0, y: bounds.height - band, width: bounds.width, height: band)
        curtain.colors = [
            Frost.aurora.withAlphaComponent(0).cgColor,
            Frost.aurora.withAlphaComponent(0.14).cgColor,
            Frost.ice.withAlphaComponent(0.05).cgColor,
            Frost.pink.withAlphaComponent(0.1).cgColor,
            Frost.aurora.withAlphaComponent(0.12).cgColor,
            Frost.aurora.withAlphaComponent(0).cgColor,
        ]
        curtain.locations = [0, 0.2, 0.42, 0.6, 0.82, 1]
        curtain.startPoint = CGPoint(x: 0, y: 0.5)
        curtain.endPoint = CGPoint(x: 1, y: 0.5)
        let fall = CAGradientLayer()
        fall.frame = curtain.bounds
        fall.colors = [NSColor.clear.cgColor, NSColor.black.cgColor]
        fall.startPoint = CGPoint(x: 0.5, y: 0)
        fall.endPoint = CGPoint(x: 0.5, y: 0.8)
        curtain.mask = fall
        backdrop.root.layer?.addSublayer(curtain)
        recurring.append(Recurring(every: period, after: Recurring.untilNext(period)) { [weak curtain] in
            let wander = CABasicAnimation(keyPath: "locations")
            wander.fromValue = [0, 0.2, 0.42, 0.6, 0.82, 1]
            wander.toValue = [0, 0.32, 0.5, 0.7, 0.88, 1]
            wander.duration = 3
            wander.autoreverses = true
            wander.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            curtain?.add(wander, forKey: "wander")
        })

        // snow, sifting down across the whole display
        let snow = CAEmitterLayer()
        snow.frame = bounds
        snow.emitterShape = .line
        snow.emitterPosition = CGPoint(x: bounds.midX, y: bounds.height + 10)
        snow.emitterSize = CGSize(width: bounds.width, height: 1)
        snow.renderMode = .additive
        snow.emitterCells = Frost.snow(rate: 6, velocity: 40, lifetime: 14, scale: 0.22)
        backdrop.root.layer?.addSublayer(snow)
        recurring.append(snow.gusting(every: period, for: 5))
    }
}

// MARK: - the bar

/// Rime along the bar's foot: a frosted line with ice crystals standing up
/// off it; when the snow sifts a glint runs along it and glitter rises.
struct FrostBarTrim: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { FrostBarTrimView() }
    func updateNSView(_ view: NSView, context: Context) {}
}

final class FrostBarTrimView: NSView {
    private let line = CAGradientLayer()
    private let rime = CAShapeLayer()
    private let glint = CAGradientLayer()
    private let glitter = CAEmitterLayer()
    private var recurring: [Recurring] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        line.colors = [
            Frost.ice.withAlphaComponent(0).cgColor,
            Frost.ice.withAlphaComponent(0.75).cgColor,
            Frost.aurora.withAlphaComponent(0.6).cgColor,
            Frost.ice.withAlphaComponent(0.75).cgColor,
            Frost.ice.withAlphaComponent(0).cgColor,
        ]
        line.locations = [0, 0.2, 0.5, 0.8, 1]
        line.startPoint = CGPoint(x: 0, y: 0.5)
        line.endPoint = CGPoint(x: 1, y: 0.5)
        line.shadowColor = Frost.ice.cgColor
        line.shadowRadius = 4
        line.shadowOpacity = 1
        line.shadowOffset = .zero
        layer?.addSublayer(line)

        rime.fillColor = Frost.ice.withAlphaComponent(0.4).cgColor
        rime.strokeColor = nil
        layer?.addSublayer(rime)

        glint.colors = [NSColor.clear.cgColor, NSColor.white.cgColor, NSColor.clear.cgColor]
        glint.startPoint = CGPoint(x: 0, y: 0.5)
        glint.endPoint = CGPoint(x: 1, y: 0.5)
        glint.opacity = 0
        layer?.addSublayer(glint)

        glitter.emitterShape = .line
        glitter.renderMode = .additive
        let rising = Frost.glitter(rate: 2.5, velocity: 6, lifetime: 1.8, scale: 0.14)
        for cell in rising { cell.yAcceleration = 4; cell.emissionLongitude = .pi / 2; cell.emissionRange = .pi / 6 }
        glitter.emitterCells = rising
        layer?.addSublayer(glitter)

        let period = Frost.gustPeriod
        recurring = [
            glitter.gusting(every: period, for: 2.5),
            Recurring(every: period, after: Recurring.untilNext(period) + 0.4) { [weak self] in self?.run() },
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
        // little crystals standing up off the line, unevenly
        let crystals = CGMutablePath()
        var x: CGFloat = 14
        var k = 0
        while x < bounds.width - 14 {
            let tall = CGFloat(2 + (k * 7) % 4)
            let wide: CGFloat = 1.4
            crystals.move(to: CGPoint(x: x - wide, y: 1))
            crystals.addLine(to: CGPoint(x: x, y: 1 + tall))
            crystals.addLine(to: CGPoint(x: x + wide, y: 1))
            crystals.closeSubpath()
            x += CGFloat(9 + (k * 13) % 17)
            k += 1
        }
        rime.frame = bounds
        rime.path = crystals
        glint.frame = CGRect(x: -50, y: 0, width: 100, height: 1.6)
        glitter.frame = bounds
        glitter.emitterPosition = CGPoint(x: bounds.midX, y: 2)
        glitter.emitterSize = CGSize(width: bounds.width * 0.95, height: 1)
        CATransaction.commit()
    }

    private func run() {
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = -50
        move.toValue = bounds.width + 50
        move.duration = 2.2
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.1, 0.9, 1]
        fade.duration = 2.2
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = 2.2
        glint.add(group, forKey: "glint")
    }
}

// MARK: - the freeze

/// Switching to Frost freezes the screen: frost ferns creep in from every
/// edge on a cold blue vignette, the aurora unrolls across the top in green
/// and pink, a burst of snow and glitter comes off the middle — then it all
/// thaws away.
enum FrostFreeze {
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

            // the cold closing in
            let vignette = CAGradientLayer()
            vignette.type = .radial
            vignette.frame = bounds
            vignette.colors = [NSColor.clear.cgColor, NSColor.clear.cgColor,
                               Frost.ice.withAlphaComponent(0.35).cgColor, NSColor.white.withAlphaComponent(0.55).cgColor]
            vignette.locations = [0, 0.55, 0.85, 1]
            vignette.startPoint = CGPoint(x: 0.5, y: 0.5)
            vignette.endPoint = CGPoint(x: 1.05, y: 1.05)
            vignette.opacity = 0
            root.layer?.addSublayer(vignette)

            // ferns creeping in from all four edges
            let creep = CGMutablePath()
            var k = index * 101
            func seedAlong(_ from: CGPoint, _ to: CGPoint, inward: CGFloat, count: Int) {
                for i in 0..<count {
                    let u = (CGFloat(i) + 0.5) / CGFloat(count)
                    let p = CGPoint(x: from.x + (to.x - from.x) * u, y: from.y + (to.y - from.y) * u)
                    k += 1
                    let tilt = CGFloat((k * 37) % 60 - 30) / 100
                    creep.addPath(Frost.fern(from: p, angle: inward + tilt, length: 110 + CGFloat((k * 53) % 120),
                                             depth: 3, seed: k))
                }
            }
            seedAlong(CGPoint(x: 0, y: 0), CGPoint(x: bounds.width, y: 0), inward: .pi / 2, count: 7)
            seedAlong(CGPoint(x: 0, y: bounds.height), CGPoint(x: bounds.width, y: bounds.height), inward: -.pi / 2, count: 7)
            seedAlong(CGPoint(x: 0, y: 0), CGPoint(x: 0, y: bounds.height), inward: 0, count: 5)
            seedAlong(CGPoint(x: bounds.width, y: 0), CGPoint(x: bounds.width, y: bounds.height), inward: .pi, count: 5)
            let ferns = CAShapeLayer()
            ferns.frame = bounds
            ferns.path = creep
            ferns.fillColor = nil
            ferns.strokeColor = NSColor.white.withAlphaComponent(0.6).cgColor
            ferns.lineWidth = 0.9
            ferns.lineCap = .round
            ferns.shadowColor = Frost.ice.cgColor
            ferns.shadowRadius = 5
            ferns.shadowOpacity = 1
            ferns.shadowOffset = .zero
            ferns.strokeEnd = 0
            root.layer?.addSublayer(ferns)

            // the aurora unrolling across the top: the curtain fades out
            // downward (its own mask), and its holder is swept open from the
            // left (the holder's mask) — one mask per layer
            let holder = CALayer()
            holder.frame = CGRect(x: 0, y: bounds.height * 0.5, width: bounds.width, height: bounds.height * 0.5)
            let sweep = CAGradientLayer()
            sweep.frame = holder.bounds
            sweep.colors = [NSColor.black.cgColor, NSColor.clear.cgColor]
            sweep.startPoint = CGPoint(x: 0, y: 0.5)
            sweep.endPoint = CGPoint(x: 1, y: 0.5)
            sweep.locations = [-0.25, 0]
            holder.mask = sweep
            let curtain = CAGradientLayer()
            curtain.frame = holder.bounds
            curtain.colors = [Frost.aurora.withAlphaComponent(0).cgColor, Frost.aurora.withAlphaComponent(0.45).cgColor,
                              Frost.ice.withAlphaComponent(0.2).cgColor, Frost.pink.withAlphaComponent(0.4).cgColor,
                              Frost.aurora.withAlphaComponent(0.35).cgColor, Frost.aurora.withAlphaComponent(0).cgColor]
            curtain.locations = [0, 0.18, 0.4, 0.58, 0.8, 1]
            curtain.startPoint = CGPoint(x: 0, y: 0.5)
            curtain.endPoint = CGPoint(x: 1, y: 0.5)
            let fall = CAGradientLayer()
            fall.frame = curtain.bounds
            fall.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.withAlphaComponent(0.25).cgColor]
            fall.locations = [0, 0.45, 1]
            fall.startPoint = CGPoint(x: 0.5, y: 0)
            fall.endPoint = CGPoint(x: 0.5, y: 1)
            curtain.mask = fall
            holder.addSublayer(curtain)
            root.layer?.addSublayer(holder)

            // snow and glitter off the middle
            let burst = CAEmitterLayer()
            burst.frame = bounds
            burst.emitterShape = .circle
            burst.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
            burst.emitterSize = CGSize(width: 40, height: 40)
            burst.renderMode = .additive
            burst.birthRate = 0
            let flakes = Frost.snow(rate: 80, velocity: 260, lifetime: 3, scale: 0.5)
            for cell in flakes { cell.emissionRange = .pi * 2; cell.yAcceleration = -30 }
            burst.emitterCells = flakes + Frost.glitter(rate: 120, velocity: 300, lifetime: 1.6, scale: 0.4)
            root.layer?.addSublayer(burst)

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
            let total = 3.8
            animate(vignette, "opacity", values: [0, 1, 1, 0], times: [0, 0.25, 0.65, 1], duration: total)
            animate(ferns, "strokeEnd", values: [0, 1, 1], times: [0, 0.35, 1], duration: total)
            animate(ferns, "opacity", values: [1, 1, 0], times: [0, 0.62, 1], duration: total)
            animate(sweep, "locations", values: [[-0.25, 0], [-0.25, 0], [1, 1.25], [1, 1.25]],
                    times: [0, 0.12, 0.5, 1], duration: total)
            animate(holder, "opacity", values: [1, 1, 0], times: [0, 0.7, 1], duration: total)
            DispatchQueue.main.asyncAfter(deadline: .now() + total * 0.3) {
                Arcane.burst(burst, strength: 1, for: 0.35)
            }
            return panel
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            for panel in panels { panel.orderOut(nil) }
            panels.removeAll()
        }
    }
}

// MARK: - SwiftUI pieces

/// A snowflake, to stroke.
struct SnowflakeShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path(Frost.snowflakePath(centre: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2))
    }
}

/// A plate with each corner cut in two facets, like a gem.
struct FacetShape: Shape {
    var facet: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        let f = min(facet, min(rect.width, rect.height) / 3)
        func corner(_ x: CGFloat, _ y: CGFloat, _ sx: CGFloat, _ sy: CGFloat) -> [CGPoint] {
            [CGPoint(x: x, y: y + sy * f), CGPoint(x: x + sx * f * 0.22, y: y + sy * f * 0.42),
             CGPoint(x: x + sx * f * 0.42, y: y + sy * f * 0.22), CGPoint(x: x + sx * f, y: y)]
        }
        var points: [CGPoint] = []
        points += corner(rect.minX, rect.minY, 1, 1)
        points += corner(rect.maxX, rect.minY, -1, 1).reversed()
        points += corner(rect.maxX, rect.maxY, -1, -1)
        points += corner(rect.minX, rect.maxY, 1, -1).reversed()
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// An ice crystal end on: a hexagon with its facets drawn in.
struct IceCrystal: View {
    let tint: Color
    var lit = false

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                HexagonShape()
                    .fill(LinearGradient(colors: [tint.opacity(lit ? 0.55 : 0.1), tint.opacity(lit ? 0.18 : 0.03)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                HexagonShape()
                    .stroke(LinearGradient(colors: [.white.opacity(0.85), tint.opacity(0.4)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                // the facets meeting at the middle
                Path { p in
                    let c = CGPoint(x: side / 2, y: side / 2)
                    for i in 0..<6 {
                        let a = CGFloat(i) * .pi / 3
                        p.move(to: c)
                        p.addLine(to: CGPoint(x: c.x + side * 0.46 * cos(a), y: c.y + side * 0.4 * sin(a)))
                    }
                }
                .stroke(Color.white.opacity(lit ? 0.35 : 0.15), lineWidth: 0.6)
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

/// Snowflakes drifting down through their parent, over and over.
struct FallingSnow: View {
    let colour: Color
    var count = 6

    var body: some View {
        GeometryReader { geo in
            ForEach(0..<count, id: \.self) { index in
                FallingFlake(colour: colour, delay: Double(index) * 0.7, size: CGFloat(5 + (index * 3) % 5),
                             travel: geo.size.height, sway: CGFloat((index * 11) % 7) - 3)
                    .position(x: geo.size.width * CGFloat((index * 29 + 11) % 100) / 100, y: 0)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct FallingFlake: View {
    let colour: Color
    let delay: Double
    let size: CGFloat
    let travel: CGFloat
    let sway: CGFloat

    @State private var fallen = false

    var body: some View {
        SnowflakeShape()
            .stroke(colour, lineWidth: 0.8)
            .frame(width: size, height: size)
            .rotationEffect(.degrees(fallen ? 120 : 0))
            .offset(x: fallen ? sway : -sway, y: fallen ? travel : 0)
            .opacity(fallen ? 0 : 0.9)
            .onAppear {
                guard !Motion.reduced else { return }
                withAnimation(.linear(duration: 4.2).repeatForever(autoreverses: false).delay(delay)) { fallen = true }
            }
    }
}

/// A ribbon of aurora: a soft band, green with a pink fringe, rippling.
struct AuroraRibbon: View {
    let green: Color
    let pink: Color
    var waves: CGFloat = 1.5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: Motion.reduced)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                for (layer, colour, lift) in [(0.0, green, 0.0), (1.3, pink, 5.0)] {
                    var path = Path()
                    let steps = 40
                    for i in 0...steps {
                        let u = CGFloat(i) / CGFloat(steps)
                        let y = size.height * 0.5 + lift
                            + sin(u * .pi * 2 * waves + CGFloat(t) * 0.9 + layer) * size.height * 0.22
                        let p = CGPoint(x: u * size.width, y: y)
                        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                    ctx.stroke(path, with: .linearGradient(Gradient(colors: [colour.opacity(0), colour.opacity(0.75), colour.opacity(0)]),
                                                           startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                               lineWidth: layer == 0 ? 3 : 1.6)
                }
            }
            .blur(radius: 1.4)
        }
        .allowsHitTesting(false)
    }
}

/// Grows its content in out of nothing as a frost front would — clipped to
/// a widening circle from the top leading corner — the first time it shows.
struct FreezingIn: ViewModifier {
    @State private var grown = false

    func body(content: Content) -> some View {
        content
            .mask(alignment: .topLeading) {
                GeometryReader { geo in
                    let reach = hypot(geo.size.width, geo.size.height) * 2.1
                    Circle()
                        .frame(width: grown ? reach : 1, height: grown ? reach : 1)
                        .position(x: 0, y: 0)
                }
            }
            .onAppear {
                guard !Motion.reduced else {
                    grown = true
                    return
                }
                withAnimation(.easeOut(duration: 0.7)) { grown = true }
            }
    }
}

// MARK: - the kit

/// The header: the icon inside a slowly turning snowflake on an ice crystal;
/// the title in light, widely tracked letters that freeze in from the
/// corner; an aurora ribbon rippling under it; snow sifting behind.
struct FrostHeader<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    let palette: KitPalette
    let trailing: Trailing

    @State private var arrived = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Spinning(period: 24) {
                    SnowflakeShape()
                        .stroke(palette.accent.opacity(0.55), lineWidth: 0.9)
                        .frame(width: 44, height: 44)
                }
                IceCrystal(tint: palette.accent, lit: true)
                    .frame(width: 32, height: 32)
                    .shadow(color: palette.accent.opacity(0.8), radius: 7)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .shadow(color: palette.accent, radius: 4)
                    .symbolEffect(.bounce, value: arrived)
            }
            .frame(width: 46, height: 46)
            .scaleEffect(arrived ? 1 : 0.4)
            .rotationEffect(.degrees(arrived ? 0 : 60))
            .opacity(arrived ? 1 : 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 18, weight: .light, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(LinearGradient(colors: [.white, palette.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: palette.accent.opacity(0.7), radius: 6)
                    .modifier(FreezingIn())
                if let subtitle {
                    Text("❄︎ " + subtitle)
                        .font(.system(size: 10.5, weight: .light, design: .rounded))
                        .tracking(0.8)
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
        .background(FallingSnow(colour: palette.accent.opacity(0.7), count: 6))
        .overlay(alignment: .bottom) {
            AuroraRibbon(green: palette.highlight, pink: Color(nsColor: Frost.pink))
                .frame(height: 10)
                .padding(.horizontal, 18)
                .opacity(arrived ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.72).delay(0.08)) { arrived = true }
        }
    }
}

/// The armed row: a pane of clear ice with faceted corners, a glint running
/// across it as it arrives, a little crystal at its trailing corner.
struct FrostCard: ViewModifier {
    let selected: Bool
    let hovered: Bool
    let palette: KitPalette
    let highlight: Namespace.ID

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    FacetShape(facet: 9)
                        .fill(palette.accent.opacity(hovered ? 0.09 : 0.03))
                    if selected {
                        ZStack {
                            FacetShape(facet: 9)
                                .fill(LinearGradient(colors: [palette.accent.opacity(0.26), palette.highlight.opacity(0.08),
                                                              palette.accent.opacity(0.14)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                            FacetShape(facet: 9)
                                .stroke(LinearGradient(colors: [.white.opacity(0.9), palette.accent.opacity(0.5)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                                        lineWidth: 1)
                                .shadow(color: palette.accent.opacity(0.7), radius: 9)
                            CardGlint()
                                .clipShape(FacetShape(facet: 9))
                            HStack {
                                Spacer()
                                SnowflakeShape()
                                    .stroke(Color.white.opacity(0.85), lineWidth: 0.8)
                                    .frame(width: 9, height: 9)
                                    .shadow(color: palette.accent, radius: 3)
                                    .padding(.trailing, 9)
                                    .offset(y: -8)
                            }
                        }
                        .matchedGeometryEffect(id: "kit-armed", in: highlight)
                    }
                }
            }
            .scaleEffect(selected ? 1.012 : (hovered ? 1.006 : 1))
            .animation(.kSelect, value: selected)
            .animation(.kHover, value: hovered)
    }
}

/// A glint crossing its parent once, as it appears.
private struct CardGlint: View {
    @State private var across = false

    var body: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 46)
                .rotationEffect(.degrees(18))
                .offset(x: across ? geo.size.width + 40 : -80)
        }
        .allowsHitTesting(false)
        .onAppear {
            guard !Motion.reduced else { return }
            withAnimation(.easeInOut(duration: 0.7).delay(0.1)) { across = true }
        }
    }
}

/// The icon crystal: clear ice at rest; lit from within and shedding glints
/// while live.
struct FrostIconBubble: View {
    let symbol: String
    let active: Bool
    let palette: KitPalette
    let size: CGFloat

    var body: some View {
        ZStack {
            if active {
                Spinning(period: 16) {
                    SnowflakeShape()
                        .stroke(palette.accent.opacity(0.5), lineWidth: 0.8)
                        .frame(width: size + 10, height: size + 10)
                }
            }
            IceCrystal(tint: palette.accent, lit: active)
                .frame(width: size, height: size)
                .shadow(color: palette.accent.opacity(active ? 0.85 : 0), radius: 8)
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .medium))
                .foregroundColor(active ? .white : palette.foreground.opacity(0.75))
                .symbolEffect(.bounce, value: active)
        }
        .frame(width: size + 10, height: size + 10)
        .animation(.kBouncy, value: active)
    }
}

/// The toggle: a groove in the ice, and a snowflake that slides along it and
/// lights up the aurora behind it when on.
struct FrostToggle: View {
    let isOn: Bool
    let travelling: Bool
    let palette: KitPalette

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule()
                .fill(isOn
                      ? AnyShapeStyle(LinearGradient(colors: [palette.highlight.opacity(0.5), palette.accent.opacity(0.55)],
                                                     startPoint: .leading, endPoint: .trailing))
                      : AnyShapeStyle(palette.accent.opacity(0.08)))
                .overlay(Capsule().stroke(palette.accent.opacity(isOn ? 0.85 : 0.35), lineWidth: 1))
                .shadow(color: isOn ? palette.highlight.opacity(0.7) : .clear, radius: 8)
            ZStack {
                Circle().fill(isOn ? Color.white : palette.accent.opacity(0.25))
                SnowflakeShape()
                    .stroke(isOn ? palette.accent : palette.foreground.opacity(0.6), lineWidth: 0.9)
                    .padding(3)
            }
            .rotationEffect(.degrees(isOn ? 60 : 0))
            .shadow(color: isOn ? palette.accent : .clear, radius: 5)
            .frame(width: travelling ? 22 : 16, height: 16)
            .padding(3)
        }
        .frame(width: 42, height: 22)
        .contentShape(Capsule())
    }
}

/// A status word on a sliver of ice.
struct FrostPill: View {
    let text: String
    let lit: Bool
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 4) {
            SnowflakeShape()
                .stroke(lit ? palette.accent : palette.dim, lineWidth: 0.8)
                .frame(width: 8, height: 8)
            Text(text).font(.system(size: 10, weight: .regular, design: .rounded)).tracking(0.6)
        }
        .foregroundColor(lit ? palette.accent : palette.dim)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            FacetShape(facet: 5)
                .fill(lit ? palette.accent.opacity(0.14) : Color.white.opacity(0.04))
                .overlay(FacetShape(facet: 5).stroke(palette.accent.opacity(lit ? 0.6 : 0.2), lineWidth: 0.8))
        )
        .shadow(color: lit ? palette.accent.opacity(0.5) : .clear, radius: 5)
        .animation(.kBouncy, value: lit)
    }
}

/// Keys frozen into small panes of ice.
struct FrostHints: View {
    let hints: [(key: String, label: String)]
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 5) {
                    Text(hint.key)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.9))
                        .padding(.horizontal, 6)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(
                            FacetShape(facet: 4)
                                .fill(palette.accent.opacity(0.14))
                                .overlay(FacetShape(facet: 4).stroke(LinearGradient(colors: [.white.opacity(0.7), palette.accent.opacity(0.3)],
                                                                                    startPoint: .topLeading, endPoint: .bottomTrailing),
                                                                     lineWidth: 0.8))
                        )
                    Text(hint.label)
                        .font(.system(size: 11, weight: .light, design: .rounded))
                        .tracking(0.4)
                        .foregroundColor(palette.foreground.opacity(0.6))
                }
            }
        }
        .lineLimit(1)
    }
}

/// The empty state: a great snowflake turning slowly over an ice crystal,
/// the aurora rippling behind and snow falling.
struct FrostEmpty: View {
    let palette: KitPalette

    var body: some View {
        ZStack {
            AuroraRibbon(green: palette.highlight, pink: Color(nsColor: Frost.pink), waves: 1)
                .frame(width: 220, height: 60)
                .offset(y: -40)
                .opacity(0.8)
            Spinning(period: 30) {
                SnowflakeShape()
                    .stroke(LinearGradient(colors: [.white, palette.accent], startPoint: .top, endPoint: .bottom), lineWidth: 1.4)
                    .frame(width: 128, height: 128)
                    .shadow(color: palette.accent.opacity(0.8), radius: 6)
            }
            IceCrystal(tint: palette.accent)
                .frame(width: 70, height: 70)
            FallingSnow(colour: .white.opacity(0.8), count: 8)
                .frame(width: 190, height: 160)
        }
    }
}
