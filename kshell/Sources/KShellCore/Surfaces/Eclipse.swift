import AppKit
import QuartzCore
import SwiftUI

/// The Eclipse theme: the sky at totality.
///
/// Where Arcane is spellwork — circles, runes, sparks — Eclipse is the sky
/// itself: midnight, moonlight silver and the sun's gold. Every panel has a
/// crescent bitten out of a corner by a passing moon; panels open waxing and
/// close waning, flaring a corona at totality; the frame is starlit, with an
/// eclipse low in one corner and the odd shooting star; the pointer sheds star
/// dust; and switching to the theme plays a total eclipse across every display.
///
/// Like the other flagships, everything always-on is still between moments: the
/// stars twinkle, the corona flares and the shooting stars fall together on the
/// wall clock (`gustPeriod`), so the displays rest in between.
public enum Eclipse {
    public private(set) static var active = false
    /// The sun's gold (the theme's accent).
    static var gold = NSColor(red: 0.91, green: 0.77, blue: 0.42, alpha: 1)
    /// Moonlight (the highlight).
    static var silver = NSColor(red: 0.78, green: 0.83, blue: 0.96, alpha: 1)
    /// The corona's warm fringe (the theme's `mid`).
    static var corona = NSColor(red: 1, green: 0.62, blue: 0.37, alpha: 1)
    /// The night (the moon's face).
    static let night = NSColor(red: 0.02, green: 0.03, blue: 0.08, alpha: 1)

    /// The radius of the moon that bites a panel's corner (see `PanelStyle.bite`).
    static let panelBite: CGFloat = 32
    /// How often the sky stirs. Shared with the other surfaces so every display
    /// rests at once.
    static let gustPeriod: TimeInterval = 20

    public static func isEclipse(_ theme: Theme) -> Bool {
        theme.effects == "eclipse" || theme.name?.lowercased() == "eclipse"
    }

    /// Follow the theme; true when the eclipse has just come on.
    @discardableResult
    static func update(for theme: Theme) -> Bool {
        let was = active
        active = isEclipse(theme)
        if let colour = theme.accent?.nsColor { gold = colour }
        if let colour = theme.highlight?.nsColor { silver = colour }
        if let colour = theme.mid?.nsColor { corona = colour }
        coronaCache = nil
        wideCoronaCache = nil
        return active && !was
    }

    // MARK: images

    private static var coronaCache: CGImage?
    private static var wideCoronaCache: CGImage?

    /// The corona: a thin ring of white-gold light round a dark hole, its
    /// streamers fraying outward. The ring sits at `coronaRing` of the image's
    /// size, so a layer `r / coronaRing` across puts the ring at radius `r`.
    static var coronaImage: CGImage {
        if let coronaCache { return coronaCache }
        let image = makeCorona(size: 360, ring: coronaRing, gold: gold, fringe: corona)
        coronaCache = image
        return image
    }

    /// Where the ring sits in `coronaImage`, as a fraction of its width.
    static let coronaRing: CGFloat = 0.3

    /// A larger corona with shorter streamers, for the moon that covers a
    /// whole panel as it opens and closes: its ring sits at `wideCoronaRing`.
    static var wideCoronaImage: CGImage {
        if let wideCoronaCache { return wideCoronaCache }
        let image = makeCorona(size: 720, ring: wideCoronaRing, gold: gold, fringe: corona, rays: 120)
        wideCoronaCache = image
        return image
    }

    static let wideCoronaRing: CGFloat = 0.38

    private static func makeCorona(size: CGFloat, ring fraction: CGFloat, gold: NSColor, fringe: NSColor,
                                   rays: Int = 72) -> CGImage {
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let c = CGPoint(x: size / 2, y: size / 2)
        let ring = size * fraction
        // as far as a streamer can reach inside the image
        let reach = 0.49 / fraction

        // streamers: thin rays of uneven length, brightest at the ring
        ctx.setLineCap(.round)
        for index in 0..<rays {
            // a cheap, repeatable scatter
            let hash = Double((index * 7919 + 104_729) % 1000) / 1000
            let angle = Double(index) / Double(rays) * 2 * .pi + hash * 0.06
            let length = ring * (1.1 + (reach - 1.1) * CGFloat(hash * hash))
            let from = CGPoint(x: c.x + cos(angle) * ring * 0.98, y: c.y + sin(angle) * ring * 0.98)
            let to = CGPoint(x: c.x + cos(angle) * length, y: c.y + sin(angle) * length)
            let colours = [fringe.withAlphaComponent(0.55).cgColor, fringe.withAlphaComponent(0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours, locations: [0, 1])!
            ctx.saveGState()
            ctx.setLineWidth(index % 3 == 0 ? 2.2 : 1.1)
            ctx.move(to: from)
            ctx.addLine(to: to)
            ctx.replacePathWithStrokedPath()
            ctx.clip()
            ctx.drawLinearGradient(gradient, start: from, end: to, options: [])
            ctx.restoreGState()
        }

        // the ring itself: white at its inner edge, gold, then a long soft fall
        let colours = [
            NSColor.clear.cgColor,
            NSColor.white.cgColor,
            gold.cgColor,
            gold.withAlphaComponent(0.35).cgColor,
            fringe.withAlphaComponent(0.1).cgColor,
            NSColor.clear.cgColor,
        ] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours,
                                  locations: [0, 0.035, 0.09, 0.22, 0.5, 1])!
        ctx.drawRadialGradient(gradient, startCenter: c, startRadius: ring * 0.96,
                               endCenter: c, endRadius: size / 2, options: [])
        return ctx.makeImage()!
    }

    /// Star dust: Arcane's twinkle and mote, in moonlight and gold.
    static func stars(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [
            Arcane.cell(Arcane.twinkle, colour: silver, birthRate: rate, lifetime: lifetime, velocity: velocity, scale: scale),
            Arcane.cell(Arcane.twinkle, colour: gold, birthRate: rate * 0.5, lifetime: lifetime * 0.8,
                        velocity: velocity, scale: scale * 0.8),
            Arcane.cell(Arcane.mote, colour: .white, birthRate: rate * 0.6, lifetime: lifetime * 0.6,
                        velocity: velocity * 0.5, scale: scale * 0.5),
        ].map { cell in
            cell.yAcceleration = 0
            cell.spin = 0.2
            cell.spinRange = 0.6
            return cell
        }
    }

    /// A layer showing the corona with its ring at `radius`, centred on `centre`.
    static func coronaLayer(radius: CGFloat, centre: CGPoint) -> CALayer {
        let layer = CALayer()
        layer.contents = coronaImage
        let side = radius / coronaRing
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        layer.position = centre
        return layer
    }
}

// MARK: - menus

/// Over an Eclipse menu: a moonlit hairline outline with a gold glow; the
/// corona peeking round the moon that bit its corner; and a small
/// constellation beside it that draws itself in as the menu opens, one of its
/// stars catching the light now and then.
///
/// And the sky keeps happening while it is open: a string of lens-flare
/// ghosts runs across it as it opens; now and then a bead of sunlight races
/// round its edge, a shooting star streaks across it, or the corona
/// flares and the diamond ring flashes on the moon's limb. Each is a one-shot
/// on a timer, so between them the screen is left alone.
final class EclipseChromeView: NSView, ThemeChrome {
    private let outline = CAShapeLayer()
    private let corona = CALayer()
    private let lines = CAShapeLayer()
    private let dots = CAShapeLayer()
    private let glint = CALayer()
    private let bead = CAShapeLayer()
    private let meteor = CAGradientLayer()
    private let diamond = CALayer()
    private var ghosts: [CAShapeLayer] = []
    private var points: [CGPoint] = []
    private var twinkling: Recurring?
    private var beading: Recurring?
    private var meteors: Recurring?
    private var flaring: Recurring?
    private var size: CGSize = .zero
    /// The bitten corner, and the moon that bit it (when there is one).
    private var corner: CGPoint = .zero
    private var moon: (centre: CGPoint, radius: CGFloat)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        corona.contents = Eclipse.coronaImage
        corona.opacity = 0
        layer?.addSublayer(corona)

        lines.fillColor = nil
        lines.strokeColor = Eclipse.silver.withAlphaComponent(0.18).cgColor
        lines.lineWidth = 0.7
        lines.strokeEnd = 0
        layer?.addSublayer(lines)

        dots.fillColor = Eclipse.silver.withAlphaComponent(0.6).cgColor
        dots.shadowColor = Eclipse.silver.cgColor
        dots.shadowRadius = 3
        dots.shadowOpacity = 1
        dots.shadowOffset = .zero
        dots.opacity = 0
        layer?.addSublayer(dots)

        glint.contents = Arcane.twinkle
        glint.bounds = CGRect(x: 0, y: 0, width: 18, height: 18)
        glint.opacity = 0
        layer?.addSublayer(glint)

        // the flare ghosts: soft discs with brighter rims, gold, rose, silver
        let tints = [Eclipse.gold, NSColor(red: 1, green: 0.45, blue: 0.6, alpha: 1), Eclipse.silver, Eclipse.gold]
        for tint in tints {
            let ghost = CAShapeLayer()
            ghost.fillColor = tint.withAlphaComponent(0.09).cgColor
            ghost.strokeColor = tint.withAlphaComponent(0.35).cgColor
            ghost.lineWidth = 1
            ghost.opacity = 0
            layer?.addSublayer(ghost)
            ghosts.append(ghost)
        }

        meteor.colors = [NSColor.clear.cgColor, Eclipse.silver.withAlphaComponent(0.5).cgColor, NSColor.white.cgColor]
        meteor.locations = [0, 0.7, 1]
        meteor.startPoint = CGPoint(x: 0, y: 0.5)
        meteor.endPoint = CGPoint(x: 1, y: 0.5)
        meteor.bounds = CGRect(x: 0, y: 0, width: 170, height: 1.8)
        meteor.cornerRadius = 0.8
        meteor.opacity = 0
        layer?.addSublayer(meteor)

        diamond.contents = Arcane.twinkle
        diamond.bounds = CGRect(x: 0, y: 0, width: 64, height: 64)
        diamond.opacity = 0
        layer?.addSublayer(diamond)

        outline.fillColor = nil
        outline.strokeColor = Eclipse.silver.withAlphaComponent(0.45).cgColor
        outline.lineWidth = 1
        outline.shadowColor = Eclipse.gold.cgColor
        outline.shadowRadius = 6
        outline.shadowOpacity = 0.9
        outline.shadowOffset = .zero
        layer?.addSublayer(outline)

        // the bead of sunlight, a short bright stretch of the outline
        bead.fillColor = nil
        bead.strokeColor = NSColor(red: 1, green: 0.95, blue: 0.8, alpha: 1).cgColor
        bead.lineWidth = 2.6
        bead.lineCap = .round
        bead.shadowColor = Eclipse.gold.cgColor
        bead.shadowRadius = 9
        bead.shadowOpacity = 1
        bead.shadowOffset = .zero
        bead.strokeStart = 0
        bead.strokeEnd = 0
        bead.opacity = 0
        layer?.addSublayer(bead)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func fit(size: NSSize, style: PanelStyle?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let bounds = CGRect(origin: .zero, size: size)
        outline.frame = bounds
        outline.path = style.map { PanelGeometry.path(in: bounds.insetBy(dx: 0.5, dy: 0.5), style: $0) }
            ?? CGPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 16, cornerHeight: 16, transform: nil)
        outline.bakeGlow(shape: outline.path, width: outline.lineWidth)
        bead.frame = bounds
        bead.path = outline.path
        self.size = bounds.size

        // The constellation sits by the bitten corner (or the top-leading one).
        let bitten = style?.bigCut ?? .topLeading
        let origin = PanelGeometry.cornerPoint(bitten, in: bounds)
        corner = origin
        let sx: CGFloat = origin.x <= bounds.midX ? 1 : -1
        let sy: CGFloat = origin.y >= bounds.midY ? -1 : 1
        let pattern: [(CGFloat, CGFloat)] = [(58, 16), (88, 34), (124, 24), (150, 48), (118, 62), (176, 30)]
        points = pattern
            .map { CGPoint(x: origin.x + sx * $0.0, y: origin.y + sy * $0.1) }
            .filter { bounds.insetBy(dx: 6, dy: 6).contains($0) }
        let path = CGMutablePath()
        if points.count >= 2 {
            path.addLines(between: Array(points.prefix(5)))
            if points.count == 6 { path.move(to: points[2]); path.addLine(to: points[5]) }
        }
        lines.frame = bounds
        lines.path = path
        let dotPath = CGMutablePath()
        for (index, point) in points.enumerated() {
            let r: CGFloat = index % 2 == 0 ? 1.5 : 1.1
            dotPath.addEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
        }
        dots.frame = bounds
        dots.path = dotPath
        dots.shadowPath = dotPath

        // the corona round the moon that bit the corner
        if let style, let moon = PanelGeometry.biteMoon(in: bounds, style: style) {
            let side = moon.radius * 1.04 / Eclipse.coronaRing
            corona.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            corona.position = moon.centre
            corona.isHidden = false
            self.moon = (moon.centre, moon.radius)
        } else {
            corona.isHidden = true
            self.moon = nil
        }

        // the ghosts lie on the line from the bitten corner through the middle
        let centre = CGPoint(x: bounds.midX, y: bounds.midY)
        let span = min(bounds.width, bounds.height)
        for (index, ghost) in ghosts.enumerated() {
            let along = 0.45 + CGFloat(index) * 0.38
            let at = CGPoint(x: origin.x + (centre.x - origin.x) * along, y: origin.y + (centre.y - origin.y) * along)
            let r = span * (0.035 + 0.02 * CGFloat((index * 5) % 3))
            ghost.frame = bounds
            ghost.path = CGPath(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2), transform: nil)
        }
    }

    func powerOn() {
        let reduced = Motion.reduced
        corona.opacity = 0.85
        dots.opacity = 1
        lines.strokeEnd = 1
        guard !reduced else { return }

        let rise = CABasicAnimation(keyPath: "opacity")
        rise.fromValue = 0
        rise.toValue = 0.85
        rise.duration = 0.9
        rise.timingFunction = CAMediaTimingFunction(name: .easeOut)
        corona.add(rise, forKey: "rise")
        let swell = CABasicAnimation(keyPath: "transform.scale")
        swell.fromValue = 0.7
        swell.toValue = 1
        swell.duration = 0.9
        swell.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
        corona.add(swell, forKey: "swell")

        let draw = CABasicAnimation(keyPath: "strokeEnd")
        draw.fromValue = 0
        draw.toValue = 1
        draw.beginTime = CACurrentMediaTime() + 0.25
        draw.duration = 0.9
        draw.fillMode = .backwards
        draw.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        lines.add(draw, forKey: "draw")
        let appear = CABasicAnimation(keyPath: "opacity")
        appear.fromValue = 0
        appear.toValue = 1
        appear.beginTime = CACurrentMediaTime() + 0.2
        appear.duration = 0.5
        appear.fillMode = .backwards
        dots.add(appear, forKey: "appear")

        // the corona turns, slowly, for as long as the menu is open
        let turn = CABasicAnimation(keyPath: "transform.rotation")
        turn.fromValue = 0
        turn.toValue = CGFloat.pi * 2
        turn.duration = 90
        turn.repeatCount = .infinity
        corona.add(turn, forKey: "turn")

        // now and then one star catches the light
        twinkling = Recurring(every: 4.5, after: 1.4) { [weak self] in self?.twinkle() }

        // As it opens, sunrise: the ghosts the diamond throws, then a bead of
        // sunlight racing round the edge. After that the sky keeps happening.
        flareGhosts()
        beading = Recurring(every: 7, after: 0.35) { [weak self] in self?.runBead() }
        meteors = Recurring(every: 9, after: 3.6) { [weak self] in self?.shootStar() }
        flaring = Recurring(every: 12, after: 6.2) { [weak self] in self?.flareCorona() }
    }

    func powerOff() {
        twinkling = nil
        beading = nil
        meteors = nil
        flaring = nil
    }

    /// As the menu opens, the string of flare ghosts the light throws across it.
    private func flareGhosts() {
        let now = CACurrentMediaTime()
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let drift = CGPoint(x: (centre.x - corner.x) * 0.12, y: (centre.y - corner.y) * 0.12)
        for (index, ghost) in ghosts.enumerated() {
            let show = CAKeyframeAnimation(keyPath: "opacity")
            show.values = [0, 1, 0.7, 0]
            show.keyTimes = [0, 0.25, 0.6, 1]
            let move = CABasicAnimation(keyPath: "transform.translation")
            move.fromValue = NSValue(size: .zero)
            move.toValue = NSValue(size: CGSize(width: drift.x, height: drift.y))
            let group = CAAnimationGroup()
            group.animations = [show, move]
            group.duration = 1.4
            group.beginTime = now + 0.2 + Double(index) * 0.05
            group.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ghost.add(group, forKey: "flare")
        }
    }

    /// A bead of sunlight racing once round the edge.
    private func runBead() {
        let length: CGFloat = 0.1
        let start = CAKeyframeAnimation(keyPath: "strokeStart")
        start.values = [0, 1 - length]
        let end = CAKeyframeAnimation(keyPath: "strokeEnd")
        end.values = [length, 1]
        let show = CAKeyframeAnimation(keyPath: "opacity")
        show.values = [0, 1, 1, 0]
        show.keyTimes = [0, 0.08, 0.85, 1]
        let group = CAAnimationGroup()
        group.animations = [start, end, show]
        group.duration = 1.5
        group.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.3, 1)
        bead.add(group, forKey: "bead")
    }

    /// A shooting star across the panel: faint and quick, since it crosses
    /// over the content.
    private func shootStar() {
        guard size.width > 80, size.height > 80 else { return }
        let fromLeft = Bool.random()
        let y0 = size.height * CGFloat.random(in: 0.55...0.95)
        let fall = size.height * CGFloat.random(in: 0.25...0.4)
        let a = CGPoint(x: fromLeft ? -60 : size.width + 60, y: y0)
        let b = CGPoint(x: fromLeft ? size.width * 0.75 : size.width * 0.25, y: y0 - fall)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        meteor.position = b
        // the head (the gradient's bright end) leads
        meteor.setAffineTransform(CGAffineTransform(rotationAngle: atan2(b.y - a.y, b.x - a.x)))
        CATransaction.commit()
        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(point: a)
        move.toValue = NSValue(point: b)
        let show = CAKeyframeAnimation(keyPath: "opacity")
        show.values = [0, 0.85, 0.85, 0]
        show.keyTimes = [0, 0.15, 0.7, 1]
        let group = CAAnimationGroup()
        group.animations = [move, show]
        group.duration = 0.75
        group.timingFunction = CAMediaTimingFunction(name: .easeIn)
        meteor.add(group, forKey: "meteor")
    }

    /// The corona swells at the bitten corner, and the diamond ring flashes
    /// on the moon's edge where it faces the menu.
    private func flareCorona() {
        guard let moon, !corona.isHidden else { return }
        let swell = CAKeyframeAnimation(keyPath: "transform.scale")
        swell.values = [1, 1.14, 1]
        swell.keyTimes = [0, 0.3, 1]
        let brighten = CAKeyframeAnimation(keyPath: "opacity")
        brighten.values = [0.85, 1, 0.85]
        brighten.keyTimes = [0, 0.3, 1]
        let group = CAAnimationGroup()
        group.animations = [swell, brighten]
        group.duration = 1.6
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        corona.add(group, forKey: "flare")

        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let dx = centre.x - moon.centre.x, dy = centre.y - moon.centre.y
        let d = max(hypot(dx, dy), 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        diamond.position = CGPoint(x: moon.centre.x + dx / d * moon.radius, y: moon.centre.y + dy / d * moon.radius)
        CATransaction.commit()
        let flash = CAKeyframeAnimation(keyPath: "opacity")
        flash.values = [0, 1, 0.4, 0]
        flash.keyTimes = [0, 0.18, 0.5, 1]
        let grow = CAKeyframeAnimation(keyPath: "transform.scale")
        grow.values = [0.3, 1.2, 0.8]
        let turn = CABasicAnimation(keyPath: "transform.rotation")
        turn.fromValue = 0
        turn.toValue = CGFloat.pi / 4
        let burst = CAAnimationGroup()
        burst.animations = [flash, grow, turn]
        burst.duration = 1.1
        burst.beginTime = CACurrentMediaTime() + 0.25
        burst.fillMode = .backwards
        diamond.add(burst, forKey: "diamond")
    }

    private func twinkle() {
        guard !points.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glint.position = points[Int.random(in: 0..<points.count)]
        CATransaction.commit()
        let flash = CAKeyframeAnimation(keyPath: "opacity")
        flash.values = [0, 1, 0.3, 0.9, 0]
        flash.keyTimes = [0, 0.2, 0.45, 0.6, 1]
        flash.duration = 0.9
        glint.add(flash, forKey: "twinkle")
        let turn = CABasicAnimation(keyPath: "transform.rotation")
        turn.fromValue = 0
        turn.toValue = CGFloat.pi / 2
        turn.duration = 0.9
        glint.add(turn, forKey: "turn")
    }
}

// MARK: - the frame

/// Over the frame, per display: a moonlit edge with a gold glow, baked and
/// still; behind the windows, stars scattered along the edges of the opening,
/// an eclipse low in the trailing corner, and now and then a shooting star.
/// The stars twinkle, the corona flares and the star falls together, every
/// `gustPeriod`, and nothing moves in between.
final class EclipseFramePanel: FrameOverlayPanel {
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
        edge.strokeColor = Eclipse.silver.withAlphaComponent(0.5).cgColor
        edge.lineWidth = 1
        edge.shadowColor = Eclipse.gold.cgColor
        edge.shadowRadius = 8
        edge.shadowOpacity = 0.9
        edge.shadowOffset = .zero
        edge.bakeGlow(shape: path, width: 1)
        root.layer?.addSublayer(edge)

        let sky = backdrop.root.layer
        let period = Eclipse.gustPeriod
        let next = Recurring.untilNext(period)

        // a scatter of faint stars along the edges, baked into one layer
        let field = CAShapeLayer()
        field.frame = bounds
        let dots = CGMutablePath()
        var bright: [CGPoint] = []
        for index in 0..<46 {
            let a = Double((index * 7919 + 31) % 997) / 997
            let b = Double((index * 104_729 + 17) % 991) / 991
            // which edge, and how far in from it
            let band = 70.0 * b * b
            let point: CGPoint
            switch index % 4 {
            case 0: point = CGPoint(x: opening.minX + opening.width * a, y: opening.maxY - 40 - band)
            case 1: point = CGPoint(x: opening.minX + opening.width * a, y: opening.minY + 14 + band)
            case 2: point = CGPoint(x: opening.minX + 14 + band, y: opening.minY + opening.height * a)
            default: point = CGPoint(x: opening.maxX - 14 - band, y: opening.minY + opening.height * a)
            }
            let r: CGFloat = index % 7 == 0 ? 1.4 : (index % 3 == 0 ? 1 : 0.7)
            dots.addEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
            if index % 7 == 0 { bright.append(point) }
        }
        field.path = dots
        field.fillColor = Eclipse.silver.withAlphaComponent(0.7).cgColor
        field.shadowColor = Eclipse.silver.cgColor
        field.shadowRadius = 2
        field.shadowOpacity = 0.8
        field.shadowOffset = .zero
        field.shadowPath = dots
        field.shouldRasterize = true
        field.rasterizationScale = screen.backingScaleFactor
        sky?.addSublayer(field)

        // the brightest few twinkle, one after another, when the sky stirs
        for (index, point) in bright.enumerated() {
            let star = CALayer()
            star.contents = Arcane.twinkle
            star.bounds = CGRect(x: 0, y: 0, width: 16, height: 16)
            star.position = point
            star.opacity = 0.35
            sky?.addSublayer(star)
            recurring.append(Recurring(every: period, after: next + Double(index) * 0.45) { [weak star] in
                let flash = CAKeyframeAnimation(keyPath: "opacity")
                flash.values = [0.35, 1, 0.5, 0.9, 0.35]
                flash.keyTimes = [0, 0.25, 0.5, 0.7, 1]
                flash.duration = 1.4
                star?.add(flash, forKey: "twinkle")
            })
        }

        // the eclipse, low in the trailing corner
        let centre = CGPoint(x: opening.maxX - 96, y: opening.minY + 96)
        let disc: CGFloat = 30
        let corona = Eclipse.coronaLayer(radius: disc + 1, centre: centre)
        corona.opacity = 0.75
        sky?.addSublayer(corona)
        let moon = CAShapeLayer()
        let moonPath = CGPath(ellipseIn: CGRect(x: centre.x - disc, y: centre.y - disc, width: disc * 2, height: disc * 2),
                              transform: nil)
        moon.frame = bounds
        moon.path = moonPath
        moon.fillColor = Eclipse.night.cgColor
        moon.strokeColor = Eclipse.silver.withAlphaComponent(0.25).cgColor
        moon.lineWidth = 0.8
        sky?.addSublayer(moon)
        recurring.append(Recurring(every: period, after: next) { [weak corona] in
            let flare = CAKeyframeAnimation(keyPath: "opacity")
            flare.values = [0.75, 1, 0.75]
            flare.keyTimes = [0, 0.3, 1]
            flare.duration = 2.6
            corona?.add(flare, forKey: "flare")
            let swell = CAKeyframeAnimation(keyPath: "transform.scale")
            swell.values = [1, 1.12, 1]
            swell.keyTimes = [0, 0.3, 1]
            swell.duration = 2.6
            swell.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            corona?.add(swell, forKey: "swell")
        })

        // a shooting star across the top every other stir
        let streak = CAGradientLayer()
        streak.colors = [NSColor.white.withAlphaComponent(0).cgColor, Eclipse.silver.withAlphaComponent(0.6).cgColor,
                         NSColor.white.cgColor]
        streak.locations = [0, 0.8, 1]
        streak.startPoint = CGPoint(x: 0, y: 0.5)
        streak.endPoint = CGPoint(x: 1, y: 0.5)
        streak.bounds = CGRect(x: 0, y: 0, width: 150, height: 1.6)
        streak.cornerRadius = 0.8
        streak.opacity = 0
        streak.setAffineTransform(CGAffineTransform(rotationAngle: -0.32))
        sky?.addSublayer(streak)
        let from = CGPoint(x: opening.minX + opening.width * 0.25, y: opening.maxY - 70)
        let to = CGPoint(x: from.x + 420, y: from.y - 140)
        recurring.append(Recurring(every: period * 2, after: Recurring.untilNext(period * 2) + 0.8) { [weak streak] in
            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(point: from)
            move.toValue = NSValue(point: to)
            move.duration = 0.85
            move.timingFunction = CAMediaTimingFunction(name: .easeIn)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 1, 0.8, 0]
            fade.keyTimes = [0, 0.15, 0.7, 1]
            fade.duration = 0.85
            let group = CAAnimationGroup()
            group.animations = [move, fade]
            group.duration = 0.85
            streak?.add(group, forKey: "fall")
        })
    }
}

// MARK: - the bar

/// A moonlit hairline along the bar's foot, warming to gold in the middle,
/// with a star sliding along it when the sky stirs.
struct EclipseBarTrim: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { EclipseBarTrimView() }
    func updateNSView(_ view: NSView, context: Context) {}
}

final class EclipseBarTrimView: NSView {
    private let line = CAGradientLayer()
    private let star = CALayer()
    private var gliding: Recurring?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        line.colors = [
            Eclipse.silver.withAlphaComponent(0).cgColor,
            Eclipse.silver.withAlphaComponent(0.55).cgColor,
            Eclipse.gold.withAlphaComponent(0.9).cgColor,
            Eclipse.silver.withAlphaComponent(0.55).cgColor,
            Eclipse.silver.withAlphaComponent(0).cgColor,
        ]
        line.locations = [0, 0.25, 0.5, 0.75, 1]
        line.startPoint = CGPoint(x: 0, y: 0.5)
        line.endPoint = CGPoint(x: 1, y: 0.5)
        line.shadowColor = Eclipse.gold.cgColor
        line.shadowRadius = 4
        line.shadowOpacity = 0.8
        line.shadowOffset = .zero
        layer?.addSublayer(line)

        star.contents = Arcane.twinkle
        star.bounds = CGRect(x: 0, y: 0, width: 12, height: 12)
        star.opacity = 0
        layer?.addSublayer(star)
        gliding = Recurring(every: Eclipse.gustPeriod, after: Recurring.untilNext(Eclipse.gustPeriod) + 0.3) { [weak self] in
            self?.glide()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        line.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
        line.shadowPath = CGPath(rect: line.bounds, transform: nil)
        star.position = CGPoint(x: -10, y: 0.5)
        CATransaction.commit()
    }

    private func glide() {
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = bounds.width * 0.1
        move.toValue = bounds.width * 0.9
        move.duration = 2.4
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.15, 0.85, 1]
        fade.duration = 2.4
        let turn = CABasicAnimation(keyPath: "transform.rotation")
        turn.fromValue = 0
        turn.toValue = -CGFloat.pi
        turn.duration = 2.4
        let group = CAAnimationGroup()
        group.animations = [move, fade, turn]
        group.duration = 2.4
        star.add(group, forKey: "glide")
    }
}

// MARK: - totality

/// Switching to Eclipse plays a total eclipse across every display. The
/// screen dims under a blazing sun and the moon slides across it; Baily's
/// beads flicker on its last edge and the diamond ring bursts with a lens
/// streak across the whole screen; at totality the sky goes dark, the corona
/// blooms and turns round a pink chromosphere, a shock of light rings out and
/// the stars come out. Then the diamond flashes on the other edge, and the
/// light floods back.
enum EclipseTotality {
    private static var panels: [NSPanel] = []
    static let duration: Double = 4.6

    static func play() {
        guard panels.isEmpty, !Motion.reduced else { return }
        let corona = Eclipse.coronaImage
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.level = WindowLevel.overlay
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            let host = NSHostingView(rootView: EclipseTotalityView(
                gold: Color(nsColor: Eclipse.gold),
                silver: Color(nsColor: Eclipse.silver),
                fringe: Color(nsColor: Eclipse.corona),
                corona: corona,
                width: screen.frame.width
            ))
            host.frame = NSRect(origin: .zero, size: screen.frame.size)
            panel.contentView = host
            panel.orderFrontRegardless()
            return panel
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
            for panel in panels { panel.orderOut(nil) }
            panels.removeAll()
        }
    }
}

private struct EclipseTotalityView: View {
    let gold: Color
    let silver: Color
    let fringe: Color
    let corona: CGImage
    let width: CGFloat

    private enum Phase: Int, Comparable {
        case dawn, sun, beads, second, total, third, day
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }

    @State private var phase = Phase.dawn
    /// The moon's way across: 0 off to the left, 1 covering, 2 off to the right.
    @State private var moon: CGFloat = 0
    @State private var flash = false
    @State private var shock = false
    @State private var spin: Double = 0

    private let sun: CGFloat = 230
    private var rose: Color { Color(red: 1, green: 0.42, blue: 0.55) }

    var body: some View {
        ZStack {
            // the sky: dimming as the sun goes, dark at totality
            Color(red: 0.01, green: 0.02, blue: 0.06)
                .opacity(phase == .dawn ? 0 : phase == .day ? 0 : phase >= .total ? 0.8 : 0.4)
            if phase >= .total && phase < .day {
                Twinkles(colours: [silver, gold, .white], count: 46)
                    .opacity(0.95)
                    .transition(.opacity)
            }

            ZStack {
                // the corona: two, turning against each other
                ForEach(0..<2, id: \.self) { index in
                    Image(decorative: corona, scale: 1)
                        .resizable()
                        .frame(width: coronaSide, height: coronaSide)
                        .scaleEffect(x: index == 0 ? 1 : -1.07, y: index == 0 ? 1 : 1.07)
                        .rotationEffect(.degrees(index == 0 ? spin : -spin * 0.7 + 20))
                        .scaleEffect(phase == .total ? 1.3 : 0.85)
                        .opacity(phase == .total ? (index == 0 ? 1 : 0.6) : 0)
                        .blendMode(.screen)
                }
                // the sun
                Circle()
                    .fill(RadialGradient(colors: [.white, gold, fringe.opacity(0.9)], center: .center,
                                         startRadius: 4, endRadius: sun / 2))
                    .frame(width: sun, height: sun)
                    .shadow(color: gold, radius: 50)
                    .shadow(color: fringe.opacity(0.6), radius: 120)
                    .opacity(phase >= .sun && (phase < .total || phase == .day) ? 1 : 0)
                    .scaleEffect(phase == .dawn ? 0.5 : 1)
                // the chromosphere, a thin pink ring round the moon at totality
                Circle()
                    .stroke(rose.opacity(0.85), lineWidth: 2.5)
                    .frame(width: sun + 6, height: sun + 6)
                    .shadow(color: rose, radius: 8)
                    .opacity(phase == .total ? 1 : 0)
                // the moon
                Circle()
                    .fill(Color(nsColor: Eclipse.night))
                    .overlay(Circle().stroke(silver.opacity(phase == .total ? 0.35 : 0), lineWidth: 1))
                    .frame(width: sun + 4, height: sun + 4)
                    .offset(x: (moon - 1) * (sun + 80), y: (moon - 1) * -26)
                    .opacity(phase == .dawn ? 0 : 1)
                // Baily's beads, on the edge the light is leaving by
                ForEach(0..<7, id: \.self) { index in
                    let angle = Double(index - 3) * 0.17
                    let side: CGFloat = phase >= .third ? -1 : 1
                    Circle()
                        .fill(Color.white)
                        .frame(width: [5, 8, 4, 10, 5, 7, 4][index], height: [5, 8, 4, 10, 5, 7, 4][index])
                        .shadow(color: gold, radius: 6)
                        .offset(x: side * cos(angle) * (sun / 2 + 1), y: sin(angle) * (sun / 2 + 1))
                        .opacity(phase == .beads ? 1 : 0)
                }
                // the diamond ring, and the streak it throws across the lens
                let side: CGFloat = phase >= .third ? -1 : 1
                ZStack {
                    Capsule()
                        .fill(LinearGradient(colors: [.clear, gold.opacity(0.25), fringe.opacity(0.12), .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: width * 0.9, height: 40)
                        .blur(radius: 8)
                    Capsule()
                        .fill(LinearGradient(colors: [.clear, gold.opacity(0.6), .white, gold.opacity(0.6), .clear],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: width * 1.1, height: 3)
                    Capsule()
                        .fill(LinearGradient(colors: [.clear, .white.opacity(0.7), .clear],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 2, height: 260)
                    Image(systemName: "sparkle")
                        .font(.system(size: 70, weight: .ultraLight))
                        .foregroundColor(.white)
                        .shadow(color: gold, radius: 18)
                        .shadow(color: .white, radius: 36)
                }
                .scaleEffect(x: flash ? 1 : 0.1, y: flash ? 1 : 0.3)
                .opacity(flash ? 1 : 0)
                .offset(x: side * (sun / 2 - 4), y: -side * 14)
                // the shock of light at second contact
                Circle()
                    .stroke(gold.opacity(0.8), lineWidth: shock ? 0.5 : 4)
                    .frame(width: sun + 6, height: sun + 6)
                    .shadow(color: gold, radius: 10)
                    .scaleEffect(shock ? 5.5 : 1)
                    .opacity(shock ? 0 : (phase >= .second ? 0.9 : 0))
            }
            .scaleEffect(phase == .day ? 1.3 : 1)
            .opacity(phase == .day ? 0 : 1)
            .blur(radius: phase == .day ? 14 : 0)

            // the light flooding back
            Color(red: 1, green: 0.95, blue: 0.85)
                .opacity(phase == .day ? 0 : flash ? 0.14 : 0)
                .blendMode(.screen)
        }
        .ignoresSafeArea()
        .onAppear(perform: run)
    }

    private var coronaSide: CGFloat { (sun / 2 + 2) / Eclipse.coronaRing }

    private func at(_ time: Double, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + time, execute: action)
    }

    private func run() {
        withAnimation(.easeOut(duration: 0.5)) { phase = .sun }
        withAnimation(.timingCurve(0.25, 0.1, 0.35, 1, duration: 1.6)) { moon = 1 }
        at(1.2) { withAnimation(.easeOut(duration: 0.12)) { phase = .beads } }
        at(1.5) {
            withAnimation(.easeOut(duration: 0.14)) { flash = true; phase = .second }
            at(0.24) { withAnimation(.easeIn(duration: 0.3)) { flash = false } }
        }
        at(1.62) {
            withAnimation(.easeOut(duration: 0.9)) { phase = .total }
            withAnimation(.timingCurve(0.1, 0.7, 0.3, 1, duration: 1.1)) { shock = true }
            withAnimation(.linear(duration: 1.6)) { spin = 24 }
        }
        at(3.05) {
            withAnimation(.easeInOut(duration: 0.5)) { moon = 1.35 }
            withAnimation(.easeOut(duration: 0.1)) { phase = .third }
            withAnimation(.easeOut(duration: 0.14)) { flash = true }
            at(0.22) { withAnimation(.easeIn(duration: 0.35)) { flash = false } }
        }
        at(3.4) { withAnimation(.easeIn(duration: 1.1)) { phase = .day } }
    }
}

// MARK: - SwiftUI pieces

/// The corona as a SwiftUI image, its ring at `radius`.
struct CoronaGlow: View {
    var radius: CGFloat

    var body: some View {
        Image(decorative: Eclipse.coronaImage, scale: 1)
            .resizable()
            .frame(width: radius / Eclipse.coronaRing, height: radius / Eclipse.coronaRing)
            .allowsHitTesting(false)
    }
}

/// An eclipse: the moon's dark face, rimmed in moonlight, with the corona
/// blazing round it.
struct EclipseDisc: View {
    let size: CGFloat
    let silver: Color

    var body: some View {
        ZStack {
            CoronaGlow(radius: size / 2 + 1)
            Circle()
                .fill(Color(nsColor: Eclipse.night))
                .overlay(Circle().stroke(silver.opacity(0.35), lineWidth: 0.8))
                .frame(width: size, height: size)
        }
    }
}

/// A thin orbit with a planet going round it.
struct OrbitRing: View {
    let colour: Color
    let planet: Color
    var period: Double = 9

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .stroke(colour.opacity(0.35), style: StrokeStyle(lineWidth: 0.8, dash: [1, 3]))
                Spinning(period: period) {
                    Circle()
                        .fill(planet)
                        .frame(width: 4.5, height: 4.5)
                        .shadow(color: planet, radius: 3)
                        .offset(y: -side / 2)
                }
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

/// The moon in a phase: lit `silver`, with the night slid across it. 0 is
/// full, 1 is new.
struct MoonPhase: View {
    let silver: Color
    var shadow: CGFloat = 0.55

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(silver)
                Circle()
                    .fill(Color(nsColor: Eclipse.night).opacity(0.92))
                    .offset(x: side * (1 - shadow) * 0.95)
            }
            .frame(width: side, height: side)
            .clipShape(Circle())
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

// MARK: - the kit

/// Eclipse's versions of the kit's pieces (see `Kit.swift`).
enum EclipseKit {
    /// The title: tracked serif capitals in moonlight warming to gold.
    static func title(_ text: String, palette: KitPalette) -> some View {
        Text(text.uppercased())
            .font(.system(size: 15, weight: .medium, design: .serif))
            .tracking(3)
            .foregroundStyle(LinearGradient(colors: [palette.foreground, palette.accent],
                                            startPoint: .leading, endPoint: .trailing))
            .shadow(color: palette.accent.opacity(0.55), radius: 7)
    }
}

/// The header: the icon at the centre of an orbit, the title emerging from
/// behind the moon (a shadow sliding off it), a hairline that warms to gold.
struct EclipseHeader<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    let palette: KitPalette
    let trailing: Trailing

    @State private var arrived = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                OrbitRing(colour: palette.highlight, planet: palette.accent, period: 9)
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(LinearGradient(colors: [palette.accent, palette.highlight],
                                                    startPoint: .top, endPoint: .bottom))
                    .shadow(color: palette.accent, radius: 5)
                    .symbolEffect(.bounce, value: arrived)
            }
            .frame(width: 44, height: 44)
            .scaleEffect(arrived ? 1 : 0.4)
            .opacity(arrived ? 1 : 0)

            VStack(alignment: .leading, spacing: 3) {
                EclipseKit.title(title, palette: palette)
                    .modifier(Waxing(revealed: arrived))
                if let subtitle {
                    Text("☾  " + subtitle)
                        .font(.system(size: 10.5, design: .serif).italic())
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
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, palette.accent.opacity(0.8), palette.highlight.opacity(0.45), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 1)
                .shadow(color: palette.accent.opacity(0.7), radius: 3)
                .padding(.horizontal, 18)
                .scaleEffect(x: arrived ? 1 : 0.1)
                .opacity(arrived ? 1 : 0)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.8).delay(0.1)) { arrived = true }
        }
    }
}

/// Reveals its content the way a crescent waxes: a soft shadow edge sliding
/// off it from leading to trailing.
struct Waxing: ViewModifier, Animatable {
    var progress: CGFloat

    init(revealed: Bool) { progress = revealed ? 1 : 0 }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.mask {
            LinearGradient(
                stops: [
                    .init(color: .black, location: max(0, progress * 1.3 - 0.3)),
                    .init(color: .clear, location: min(1, max(0.0001, progress * 1.3))),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }
}

/// The armed row: a gold-lit band in a moonlit hairline, with a crescent
/// marking it.
struct EclipseCard: ViewModifier {
    let selected: Bool
    let hovered: Bool
    let palette: KitPalette
    let highlight: Namespace.ID

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(palette.highlight.opacity(hovered ? 0.07 : 0.025))
                    if selected {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(LinearGradient(colors: [palette.accent.opacity(0.24), palette.highlight.opacity(0.05)],
                                                     startPoint: .leading, endPoint: .trailing))
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(LinearGradient(colors: [palette.accent.opacity(0.95), palette.highlight.opacity(0.2)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                                        lineWidth: 1)
                            HStack {
                                MoonPhase(silver: palette.accent, shadow: 0.55)
                                    .frame(width: 9, height: 9)
                                    .shadow(color: palette.accent, radius: 3)
                                    .offset(x: -11)
                                Spacer()
                            }
                        }
                        .shadow(color: palette.accent.opacity(0.35), radius: 10)
                        .matchedGeometryEffect(id: "kit-armed", in: highlight)
                    }
                }
            }
            .animation(.kSelect, value: selected)
            .animation(.kHover, value: hovered)
    }
}

/// The icon bubble: a moon in its phase at rest; eclipsed and blazing with
/// corona while live.
struct EclipseIconBubble: View {
    let symbol: String
    let active: Bool
    let palette: KitPalette
    let size: CGFloat

    var body: some View {
        ZStack {
            if active {
                EclipseDisc(size: size * 0.86, silver: palette.highlight)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Circle()
                    .fill(palette.highlight.opacity(0.08))
                    .overlay(Circle().stroke(palette.highlight.opacity(0.3), lineWidth: 1))
                    .frame(width: size, height: size)
            }
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .medium))
                .foregroundColor(active ? palette.accent : palette.foreground.opacity(0.75))
                .shadow(color: active ? palette.accent : .clear, radius: 4)
                .symbolEffect(.bounce, value: active)
        }
        .frame(width: size + 10, height: size + 10)
        .animation(.kBouncy, value: active)
    }
}
