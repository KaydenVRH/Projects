import AppKit
import QuartzCore

/// How an Eclipse panel comes and goes: a whole eclipse each way.
///
/// Opening: totality first. Where the panel will be, a black moon swells into
/// place with the corona blazing round it, turning. Baily's beads flicker on
/// its edge, the diamond ring bursts out with a lens streak across the screen
/// and a shock of light rings outward, and the moon slides off toward the
/// bitten corner, the panel waxing in behind its gold limb as the corona dies.
///
/// Closing: the moon slides back across, the last beads and a smaller diamond
/// flash on its edge, and at totality the corona blooms round it once more,
/// spins up, and the whole eclipse collapses into a burst of stars.
///
/// The moon across the panel is `PanelStyle.shade`: the outline itself has the
/// disc taken out of it, so the glass, the content and the chrome all wax and
/// wane together. The moon's dark body and everything round it are drawn in a
/// window over the screen (`EclipsePanelLights`), since they reach far past
/// the panel.
final class EclipsePanelMotion: PanelTimeline {
    struct Frame: Equatable {
        /// The moon across the panel, 1 covering it, 0 gone.
        var shade: CGFloat = 1
        /// The panel's size, about its centre.
        var size: CGFloat = 0.6
        /// The diamond ring's flash, 0…1.
        var flash: CGFloat = 0
        /// The moon's lit edge as it slides, 0…1.
        var limb: CGFloat = 0
        /// The moon's dark body, drawn over the screen at totality, 0…1.
        var disc: CGFloat = 0
        /// The corona round it, 0…1, its size, and how far it has turned.
        var corona: CGFloat = 0
        var coronaScale: CGFloat = 0.8
        var spin: CGFloat = 0
        /// Baily's beads on the moon's edge, 0…1.
        var beads: CGFloat = 0
        var bloom: CGFloat = 0
        var latched = false
        var closing = false
        /// Bumped each time the stars should burst, or the shock ring out.
        var bursts = 0
        var shocks = 0
    }

    static let swell = Spring(response: 0.42, damping: 0.68)
    static let closeDuration: Double = 1.0
    /// The light is drawn over the screen, so the window needs little room.
    static let slack: (out: CGFloat, side: CGFloat) = (36, 36)
    var slack: (out: CGFloat, side: CGFloat) { Self.slack }

    private(set) var frame = Frame()
    var onStep: (() -> Void)?
    var onSettle: ((Bool) -> Void)?
    private let eclipseLights = EclipsePanelLights()
    var lights: CALayer { eclipseLights.layer }

    private var clock: FrameClock?
    private var opening = false
    private var t: Double = 0
    private var size = SpringValue(0.6)
    private var closeFrom = Frame()
    private var style = PanelStyle()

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
        eclipseLights.clear()
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func easeOut(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }
    private static func easeIn(_ x: Double) -> Double { pow(clamp(x), 3) }
    private static func smooth(_ x: Double) -> Double { let c = clamp(x); return c * c * (3 - 2 * c) }
    private static func bell(_ x: Double) -> Double { sin(.pi * clamp(x)) }

    private func step(_ dt: Double) -> Bool {
        t += dt
        var f = frame
        var done = false
        if opening {
            f.closing = false
            // totality: the moon swells into place, the corona blazing round it
            size.advance(by: dt, spring: Self.swell)
            f.size = CGFloat(size.value)
            f.disc = CGFloat(Self.clamp(t / 0.08) * (1 - Self.smooth((t - 0.24) / 0.12)))
            f.corona = CGFloat(Self.easeOut(t / 0.18) * (1 - Self.smooth((t - 0.26) / 0.3)))
            f.coronaScale = CGFloat(0.8 + 0.3 * Self.easeOut(t / 0.5))
            f.spin += CGFloat(dt * 0.5)
            // third contact: beads, then the diamond, and its shock
            f.beads = CGFloat(Self.bell((t - 0.12) / 0.12))
            f.flash = CGFloat(Self.bell((t - 0.17) / 0.2))
            f.shocks = t >= 0.2 ? 1 : 0
            // the moon slides off, the panel waxing in behind it
            let reveal = Self.easeOut((t - 0.21) / 0.48)
            f.shade = CGFloat(1 - reveal)
            f.limb = CGFloat(Self.bell(reveal * 0.98 + 0.02) * Self.clamp((t - 0.19) / 0.06))
            f.bloom = f.flash * 0.3
            f.latched = f.shade < 0.01
            done = f.latched && t > 0.72 && size.isSettled
            if done {
                size.settle()
                f = Frame(shade: 0, size: 1, coronaScale: 1, latched: true)
            }
        } else {
            f = closeFrom
            f.closing = true
            f.latched = false
            // second contact: the moon slides back over it
            let cover = Self.easeIn(t / 0.3)
            f.shade = CGFloat(max(Double(closeFrom.shade), cover))
            f.limb = CGFloat(Self.bell(cover))
            f.beads = CGFloat(Self.bell((t - 0.2) / 0.1))
            f.flash = CGFloat(Self.bell((t - 0.23) / 0.16) * 0.7)
            // totality, and the collapse
            f.disc = CGFloat(Self.clamp((t - 0.26) / 0.08) * (1 - Self.clamp((t - 0.7) / 0.1)))
            f.corona = CGFloat(Self.easeOut((t - 0.27) / 0.2) * (1 - Self.smooth((t - 0.55) / 0.25)))
            f.coronaScale = CGFloat(0.9 + 0.35 * Self.easeOut((t - 0.27) / 0.5))
            f.spin += CGFloat(dt * (0.6 + 5 * Self.clamp((t - 0.45) / 0.3)))
            let collapse = Self.easeIn((t - 0.48) / 0.3)
            f.size = closeFrom.size * CGFloat((1 - 0.06 * cover) * (1 - 0.75 * collapse))
            f.bloom = CGFloat(Self.bell(t / 0.3) * 0.35)
            f.bursts = closeFrom.bursts + (t >= 0.72 ? 1 : 0)
            done = t >= Self.closeDuration
            if done { f = Frame() }
        }
        frame = f
        onStep?()
        if done { onSettle?(opening) }
        return !done
    }

    func layout(full: NSRect, edge: OverlayEdge, style: PanelStyle) -> PanelTimelineLayout {
        let s = max(0.01, frame.size)
        let rect = NSRect(x: full.midX - full.width * s / 2, y: full.midY - full.height * s / 2,
                          width: full.width * s, height: full.height * s)
        var outline = style
        outline.shade = frame.shade
        // Fillets only once whole and fastened; the attachment stays, so the
        // moon keeps one direction all the way through.
        if !frame.latched { outline.filletRadius = 0 }
        self.style = outline
        let shown = 1 - frame.shade
        let gone = frame.closing ? CGFloat(1 - Self.clamp((t - 0.3) / 0.06)) : 1
        return PanelTimelineLayout(
            rect: rect,
            style: outline,
            squash: false,
            hostAlpha: frame.closing ? gone : Motion.ramp(shown, from: 0.02, to: 0.5),
            glassFade: frame.closing ? gone : Motion.ramp(shown, from: 0, to: 0.12),
            chromeAlpha: frame.closing ? gone : Motion.ramp(shown, from: 0.2, to: 0.8),
            bloom: frame.bloom,
            bloomColour: Eclipse.gold
        )
    }

    func placeLights(rect: CGRect, edge: OverlayEdge) {
        eclipseLights.place(frame, rect: rect, style: style)
    }
}

/// The light of an Eclipse panel's coming and going: the moon's dark body and
/// the corona round it, Baily's beads, the diamond ring and its lens streak,
/// the shock of light, the gold limb of the moon crossing the panel, and the
/// stars it bursts into.
///
/// The limb stays inside the panel, so it rides in the panel's window. The rest
/// reaches far past the panel, and its window only has a little slack round
/// it, so it is drawn in a click-through window over the whole screen instead,
/// ordered in only while there is light in it.
final class EclipsePanelLights {
    let layer = CALayer()
    private var sky: NSPanel?
    private let skyLayer = CALayer()
    /// Bumped whenever the sky is wanted again, so a pending put-away of an
    /// earlier one knows to stand down.
    private var skyStamp = 0
    private var puttingAway = false
    /// Totality: the corona (twice, one mirrored and turning the other way, so
    /// the streamers shimmer), the pink ring of the chromosphere, the moon.
    private let corona = CALayer()
    private let counter = CALayer()
    private let chromosphere = CAShapeLayer()
    private let disc = CAShapeLayer()
    private let beads = CAShapeLayer()
    private let diamond = CALayer()
    private let streak = CAGradientLayer()
    private let haze = CAGradientLayer()
    private let shock = CAShapeLayer()
    /// The limb, kept to the panel's own outline.
    private let limbBox = CALayer()
    private let limbMask = CAShapeLayer()
    private let limb = CAShapeLayer()
    private let limbGlow = CAShapeLayer()
    private let burst = CAEmitterLayer()
    private var lastBursts = 0
    private var lastShocks = 0
    private var moonRadius: CGFloat = 0
    private var discRadius: CGFloat = 0

    init() {
        layer.masksToBounds = false

        limbMask.fillColor = NSColor.black.cgColor
        limbBox.mask = limbMask
        for (shape, width, alpha) in [(limbGlow, CGFloat(12), CGFloat(0.25)), (limb, CGFloat(2.2), CGFloat(1))] {
            shape.fillColor = nil
            shape.strokeColor = Eclipse.gold.withAlphaComponent(alpha).cgColor
            shape.lineWidth = width
            limbBox.addSublayer(shape)
        }
        limbBox.opacity = 0
        layer.addSublayer(limbBox)

        let wide = Eclipse.wideCoronaImage
        for (index, layer) in [corona, counter].enumerated() {
            layer.contents = wide
            layer.opacity = 0
            if index == 1 { layer.compositingFilter = "screenBlendMode" }
            skyLayer.addSublayer(layer)
        }

        disc.fillColor = Eclipse.night.withAlphaComponent(0.96).cgColor
        disc.strokeColor = Eclipse.silver.withAlphaComponent(0.3).cgColor
        disc.lineWidth = 1
        disc.opacity = 0
        skyLayer.addSublayer(disc)

        chromosphere.fillColor = nil
        chromosphere.strokeColor = NSColor(red: 1, green: 0.42, blue: 0.55, alpha: 0.8).cgColor
        chromosphere.lineWidth = 2
        chromosphere.shadowColor = NSColor(red: 1, green: 0.35, blue: 0.5, alpha: 1).cgColor
        chromosphere.shadowRadius = 6
        chromosphere.shadowOpacity = 1
        chromosphere.shadowOffset = .zero
        chromosphere.opacity = 0
        skyLayer.addSublayer(chromosphere)

        beads.fillColor = NSColor(red: 1, green: 0.97, blue: 0.88, alpha: 1).cgColor
        beads.shadowColor = Eclipse.gold.cgColor
        beads.shadowRadius = 5
        beads.shadowOpacity = 1
        beads.shadowOffset = .zero
        beads.opacity = 0
        skyLayer.addSublayer(beads)

        shock.fillColor = nil
        shock.strokeColor = Eclipse.gold.withAlphaComponent(0.8).cgColor
        shock.lineWidth = 1.5
        shock.shadowColor = Eclipse.gold.cgColor
        shock.shadowRadius = 6
        shock.shadowOpacity = 1
        shock.shadowOffset = .zero
        shock.opacity = 0
        skyLayer.addSublayer(shock)

        // the lens streak: a soft wide band, and a hard bright line through it
        haze.colors = [NSColor.clear, Eclipse.gold.withAlphaComponent(0.22), Eclipse.corona.withAlphaComponent(0.12),
                       NSColor.clear].map(\.cgColor)
        haze.locations = [0, 0.45, 0.55, 1]
        streak.colors = [NSColor.clear, Eclipse.gold.withAlphaComponent(0.55), NSColor.white,
                         Eclipse.gold.withAlphaComponent(0.55), NSColor.clear].map(\.cgColor)
        streak.locations = [0, 0.3, 0.5, 0.7, 1]
        for band in [haze, streak] {
            band.startPoint = CGPoint(x: 0, y: 0.5)
            band.endPoint = CGPoint(x: 1, y: 0.5)
            band.opacity = 0
            skyLayer.addSublayer(band)
        }
        streak.cornerRadius = 1.2

        diamond.contents = Arcane.twinkle
        diamond.bounds = CGRect(x: 0, y: 0, width: 150, height: 150)
        diamond.opacity = 0
        skyLayer.addSublayer(diamond)

        burst.emitterShape = .circle
        burst.emitterMode = .outline
        burst.renderMode = .additive
        burst.birthRate = 0
        burst.emitterCells = Eclipse.stars(rate: 320, velocity: 190, lifetime: 1.1, scale: 0.42).map { cell in
            cell.emissionRange = .pi * 2
            cell.velocityRange = 120
            return cell
        }
        skyLayer.addSublayer(burst)
    }

    /// The window the panel is in, to find where on screen the light goes.
    private var panelWindow: NSWindow? {
        (layer.superlayer?.delegate as? NSView)?.window
    }

    /// The full-screen window for the light, over the panel's screen.
    private func skyPanel(over screen: NSScreen) -> NSPanel {
        if let sky, sky.frame == screen.frame { return sky }
        sky?.orderOut(nil)
        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        // just above the panels, so the flare lies over the panel it leaves
        panel.level = NSWindow.Level(rawValue: WindowLevel.overlay.rawValue + 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        skyLayer.removeFromSuperlayer()
        skyLayer.frame = root.bounds
        root.layer?.addSublayer(skyLayer)
        panel.contentView = root
        sky = panel
        return panel
    }

    /// Show the sky while there's light, and put it away once the last star
    /// has faded.
    private func setSkyLit(_ lit: Bool) {
        guard let sky else { return }
        if lit {
            skyStamp += 1
            puttingAway = false
            if !sky.isVisible { sky.orderFrontRegardless() }
            return
        }
        guard sky.isVisible, !puttingAway else { return }
        puttingAway = true
        let stamp = skyStamp
        // the stars and the shock outlive the frame that set them off; the
        // closure keeps the window alive past this object, too
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, sky] in
            guard self == nil || self?.skyStamp == stamp else { return }
            self?.puttingAway = false
            sky.orderOut(nil)
        }
    }

    private static func circle(_ radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2), transform: nil)
    }

    func place(_ frame: EclipsePanelMotion.Frame, rect: CGRect, style: PanelStyle) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        // where the panel is on the screen, in the sky's coordinates
        var skyRect = rect
        if let window = panelWindow, let screen = window.screen ?? NSScreen.main {
            _ = skyPanel(over: screen)
            skyRect = rect.offsetBy(dx: window.frame.minX - screen.frame.minX,
                                    dy: window.frame.minY - screen.frame.minY)
        }
        let centre = CGPoint(x: skyRect.midX, y: skyRect.midY)
        let out = PanelGeometry.diagonal(of: style.bigCut, in: skyRect)
        // The moon: the one sliding across the panel while it's there; at full
        // cover, centred on the panel and just covering it.
        let moon = PanelGeometry.moon(in: skyRect, style: style)
            ?? (centre: centre, radius: hypot(skyRect.width, skyRect.height) / 2 * 1.08)
        // At totality the dark body is about the panel's width, not the whole
        // moon that shades it (the panel is hidden then anyway): a tall panel's
        // moon would black out half the screen.
        let r = min(moon.radius * 0.82, max(70, min(skyRect.width, skyRect.height) * 0.55))

        // the moon's dark body and the corona round it
        let dark = frame.disc > 0.002
        disc.isHidden = !dark
        chromosphere.isHidden = !dark && frame.corona <= 0.002
        if dark || frame.corona > 0.002 {
            if abs(r - discRadius) > 0.5 {
                discRadius = r
                disc.path = Self.circle(r)
                chromosphere.path = Self.circle(r + 1)
                chromosphere.shadowPath = chromosphere.path?.copy(strokingWithWidth: 3, lineCap: .round,
                                                                  lineJoin: .round, miterLimit: 4)
            }
            disc.position = moon.centre
            chromosphere.position = moon.centre
        }
        disc.opacity = Float(frame.disc)
        chromosphere.opacity = Float(min(frame.disc, frame.corona) * 0.9)
        let side = r / Eclipse.wideCoronaRing
        for (index, layer) in [corona, counter].enumerated() {
            layer.isHidden = frame.corona <= 0.002
            guard !layer.isHidden else { continue }
            layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            layer.position = moon.centre
            let turn = index == 0 ? frame.spin : -frame.spin * 0.7 + 0.4
            var transform = CATransform3DMakeRotation(turn, 0, 0, 1)
            let scale = frame.coronaScale * (index == 0 ? 1 : 1.06)
            transform = CATransform3DScale(transform, index == 0 ? scale : -scale, scale, 1)
            layer.transform = transform
            layer.opacity = Float(frame.corona * (index == 0 ? 1 : 0.55))
        }

        // where the sun breaks out: the moon's edge on the side it leaves
        let point = CGPoint(x: moon.centre.x - out.x * r, y: moon.centre.y - out.y * r)

        // Baily's beads, strung along the limb either side of it
        beads.isHidden = frame.beads <= 0.002
        if !beads.isHidden {
            let path = CGMutablePath()
            let base = atan2(-out.y, -out.x)
            for (index, offset) in [-0.34, -0.22, -0.13, -0.05, 0.07, 0.15, 0.26, 0.38].enumerated() {
                let angle = base + offset
                let size: CGFloat = [1.6, 2.4, 1.4, 3, 2.2, 1.5, 2.6, 1.3][index]
                let at = CGPoint(x: moon.centre.x + cos(angle) * r, y: moon.centre.y + sin(angle) * r)
                path.addEllipse(in: CGRect(x: at.x - size, y: at.y - size, width: size * 2, height: size * 2))
            }
            beads.path = path
            beads.shadowPath = path
            // they flicker as they go, the outer ones first
            beads.opacity = Float(frame.beads * (0.75 + 0.25 * sin(Double(frame.beads) * 40)))
        }

        // the diamond ring, and the streak it throws across the lens
        diamond.position = point
        diamond.opacity = Float(frame.flash)
        let flare = 0.45 + 1.15 * frame.flash
        diamond.transform = CATransform3DRotate(CATransform3DMakeScale(flare, flare, 1), frame.flash * 0.5, 0, 0, 1)
        let reach = 160 + 900 * frame.flash
        streak.bounds = CGRect(x: 0, y: 0, width: reach, height: 2.4)
        haze.bounds = CGRect(x: 0, y: 0, width: reach * 0.8, height: 26)
        for band in [streak, haze] {
            band.position = point
            band.opacity = Float(frame.flash)
        }

        // a shock of light rings out from the diamond's moment
        if frame.shocks > lastShocks {
            shock.path = Self.circle(r)
            shock.position = moon.centre
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 1
            grow.toValue = 1.7
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0.9, 0.5, 0]
            fade.keyTimes = [0, 0.4, 1]
            let thin = CABasicAnimation(keyPath: "lineWidth")
            thin.fromValue = 3
            thin.toValue = 0.4
            let group = CAAnimationGroup()
            group.animations = [grow, fade, thin]
            group.duration = 0.75
            group.timingFunction = CAMediaTimingFunction(controlPoints: 0.15, 0.7, 0.3, 1)
            shock.add(group, forKey: "shock")
        }
        lastShocks = frame.shocks

        // the limb: the moon's edge, lit where it crosses the panel
        if frame.limb > 0.01, let shading = PanelGeometry.moon(in: rect, style: style) {
            // just round the panel: the limb only shows inside it, and a mask
            // the size of the screen would be rendered offscreen every frame
            limbBox.frame = rect.insetBy(dx: -8, dy: -8)
            var clear = style
            clear.shade = 0
            let origin = limbBox.frame.origin
            let local = rect.offsetBy(dx: -origin.x, dy: -origin.y)
            limbMask.frame = limbBox.bounds
            limbMask.path = PanelGeometry.path(in: local, style: clear)
            if abs(shading.radius - moonRadius) > 0.5 {
                moonRadius = shading.radius
                for shape in [limb, limbGlow] {
                    shape.bounds = .zero
                    shape.path = Self.circle(shading.radius)
                }
            }
            let at = CGPoint(x: shading.centre.x - origin.x, y: shading.centre.y - origin.y)
            limb.position = at
            limbGlow.position = at
            limbBox.opacity = Float(frame.limb)
        } else {
            limbBox.opacity = 0
        }

        // the stars it bursts into, from the moon's edge
        burst.emitterPosition = moon.centre
        burst.emitterSize = CGSize(width: r * 2, height: r * 2)
        // A burst is a moment of birth rate (see `ArcanePanelLights`).
        let flinging = frame.bursts > lastBursts
        if flinging {
            burst.birthRate = 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [burst] in burst.birthRate = 0 }
        }
        lastBursts = frame.bursts
        let lit = frame.flash > 0.002 || frame.disc > 0.002 || frame.corona > 0.002 || frame.beads > 0.002
        setSkyLit(flinging || lit)
    }

    func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [diamond, streak, haze, disc, chromosphere, beads, corona, counter] as [CALayer] {
            layer.opacity = 0
        }
        limbBox.opacity = 0
        burst.birthRate = 0
        CATransaction.commit()
        lastBursts = 0
        lastShocks = 0
        setSkyLit(false)
    }
}
