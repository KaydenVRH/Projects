import AppKit
import QuartzCore

/// The Eclipse wallpaper's sky of slates, followed from outside.
///
/// lwp's `eclipse` shader hangs tablets of slate glass at three depths, each
/// placed, sized, tilted and drifting by a fixed formula of its cell and the
/// shader's clock. lwp publishes that clock (`/tmp/lwp/clock`), so the same
/// formula here says where every slate is on screen at any moment — which is
/// what lets a menu be pulled out of the sky: kshell picks a real slate, asks
/// lwp to lift it out of the picture (`/tmp/lwp/pull`), and flies a copy of
/// it forward until it is the menu. The arithmetic below mirrors the shader's
/// line for line, in 32-bit floats as the GPU does it.
enum SlateSky {
    struct Clock {
        let epoch: Double
        let name: String
    }

    /// A slate, as it is on screen at one moment.
    struct Slate {
        let layer: Int
        /// Its cell in the layer's grid: what identifies it to the shader.
        let cell: (x: Float, y: Float)
        /// Centre and half-size in screen points; the tilt as it looks (anticlockwise).
        let centre: CGPoint
        let half: CGSize
        let tilt: CGFloat
        /// Points per unit of the slate's own drawing space.
        let unit: CGFloat
        /// Its half-size in its own units.
        let b: (x: CGFloat, y: CGFloat)
        /// Which corner the crescent is bitten from (±1 each way, y up).
        let bite: (x: CGFloat, y: CGFloat)
        /// A list (< 0.55), a calendar (< 0.8) or a player.
        let kind: Float
        /// The seed its contents are drawn from.
        let seed: (x: Float, y: Float)

        var frame: CGRect {
            CGRect(x: centre.x - half.width, y: centre.y - half.height, width: half.width * 2, height: half.height * 2)
        }
    }

    static let clockFile = "/tmp/lwp/clock"
    static let pullFile = "/tmp/lwp/pull"

    /// The Eclipse wallpaper's clock, when it is the one running.
    static func clock() -> Clock? {
        guard let text = try? String(contentsOfFile: clockFile, encoding: .utf8) else { return nil }
        let parts = text.split(whereSeparator: \.isWhitespace)
        guard parts.count >= 3, let epoch = Double(parts[0]), let pid = Int32(parts[2]) else { return nil }
        let name = String(parts[1])
        guard name == "eclipse" || name == "solar-slate", kill(pid, 0) == 0 else { return nil }
        return Clock(epoch: epoch, name: name)
    }

    static func time(_ clock: Clock, at date: Date = Date()) -> Float {
        Float(date.timeIntervalSince1970 - clock.epoch)
    }

    // MARK: the shader's arithmetic

    private static func fract(_ v: Float) -> Float { v - v.rounded(.down) }

    static func hash(_ x: Float, _ y: Float) -> Float {
        var px = fract(x * 234.34)
        var py = fract(y * 435.345)
        let d = px * (px + 34.23) + py * (py + 34.23)
        px += d
        py += d
        return fract(px * py)
    }

    private static func scale(_ layer: Int) -> Float { 3.0 - Float(layer) * 0.85 }

    private static func offset(_ layer: Int, _ t: Float) -> (Float, Float) {
        let l = Float(layer)
        return (t * 0.006 * (l + 1) + l * 7.31, t * 0.012 * (l + 1) + l * 7.31)
    }

    /// The slate in `cell` of `layer` at shader time `t`, on `screen` — or nil
    /// when that cell is empty sky. Its position is defined whether or not it
    /// is on screen, so a slate can be followed as it drifts.
    static func slate(layer: Int, cell: (x: Float, y: Float), at t: Float, on screen: NSScreen) -> Slate? {
        let l = Float(layer)
        let (ix, iy) = cell
        let h = hash(ix + l * 13, iy + l * 13)
        guard h >= 0.64 - l * 0.03 else { return nil }
        let h2 = hash(ix + 5.3 + l, iy + 5.3 + l)
        let h3 = hash(ix + 9.1 + l, iy + 9.1 + l)
        let bx = 0.16 + (0.33 - 0.16) * h2
        let by = 0.2 + (0.36 - 0.2) * h3
        var cx = (hash(ix + 2.2, iy + 2.2) - 0.5) * (0.9 - 2 * bx)
        var cy = (hash(ix + 4.4, iy + 4.4) - 0.5) * (0.9 - 2 * by)
        cy += 0.015 * sin(t * 0.35 + h * 6.28)
        cx += ix + 0.5
        cy += iy + 0.5
        let s = scale(layer)
        let (ox, oy) = offset(layer, t)
        // back from the layer's grid to the screen's centred space (y up, the
        // height spanning -1…1), then to points
        let px = (cx - ox) / s
        let py = (cy - oy) / s
        let frame = screen.frame
        let aspect = frame.width / max(frame.height, 1)
        let unitP = frame.height / 2
        let centre = CGPoint(x: frame.minX + (CGFloat(px) / (2 * aspect) + 0.5) * frame.width,
                             y: frame.minY + (CGFloat(py) / 2 + 0.5) * frame.height)
        let unit = unitP / CGFloat(s)
        // the shader samples the slate rotated by `a`, so it looks turned by -a
        let a = (h3 - 0.5) * 0.09 + 0.012 * sin(t * 0.21 + h * 9)
        return Slate(layer: layer, cell: cell, centre: centre,
                     half: CGSize(width: CGFloat(bx) * unit, height: CGFloat(by) * unit),
                     tilt: -CGFloat(a), unit: unit, b: (CGFloat(bx), CGFloat(by)),
                     bite: (h2 > 0.5 ? 1 : -1, h3 > 0.5 ? 1 : -1),
                     kind: hash(ix + 17.1 + l, iy + 17.1 + l),
                     seed: (ix + l, iy + l))
    }

    /// Every slate of `layer` wholly on `screen` at time `t`.
    static func slates(layer: Int, at t: Float, on screen: NSScreen) -> [Slate] {
        let frame = screen.frame
        let aspect = Float(frame.width / max(frame.height, 1))
        let s = scale(layer)
        let (ox, oy) = offset(layer, t)
        let x0 = (-aspect * s + ox).rounded(.down) - 1, x1 = (aspect * s + ox).rounded(.down) + 1
        let y0 = (-s + oy).rounded(.down) - 1, y1 = (s + oy).rounded(.down) + 1
        var found: [Slate] = []
        var y = y0
        while y <= y1 {
            var x = x0
            while x <= x1 {
                if let slate = slate(layer: layer, cell: (x, y), at: t, on: screen),
                   frame.insetBy(dx: 24, dy: 24).contains(slate.frame),
                   slate.frame.maxY < frame.maxY - 60 {
                    found.append(slate)
                }
                x += 1
            }
            y += 1
        }
        return found
    }

    /// The slate that makes the best menu for `target`: one of the nearest
    /// ones, bitten at its top leading corner as an Eclipse menu is, near the
    /// menu's own shape, and not the same one every time.
    static func pick(for target: CGRect, at t: Float, on screen: NSScreen) -> Slate? {
        let aspect = target.width / max(target.height, 1)
        let candidates = slates(layer: 2, at: t, on: screen) + slates(layer: 1, at: t, on: screen)
        let scored = candidates.map { slate -> (Slate, CGFloat) in
            var score: CGFloat = 0
            if !(slate.bite.x < 0 && slate.bite.y > 0) { score += 3 }
            if slate.layer != 2 { score += 1 }
            score += abs(log((slate.half.width / slate.half.height) / aspect))
            // a little way off from where the menu will be, so it is seen to travel
            let distance = hypot(slate.centre.x - target.midX, slate.centre.y - target.midY) / screen.frame.width
            score += abs(distance - 0.3)
            score += CGFloat(hash(slate.cell.x + Float(t.rounded()), slate.cell.y)) * 0.6
            return (slate, score)
        }
        return scored.min { $0.1 < $1.1 }?.0
    }

    // MARK: lifting it out of the picture

    /// Ask lwp to take a slate out of the picture from `hide` (shader time),
    /// and to put it back at `show`.
    static func pull(_ slate: Slate, hide: Float, show: Float = 1e9) {
        let text = "\(slate.layer) \(Int(slate.cell.x)) \(Int(slate.cell.y)) \(hide) \(show)\n"
        try? text.write(toFile: pullFile, atomically: true, encoding: .utf8)
    }
}

// MARK: - the slate, flying

/// A copy of a slate, drawn over everything in a click-through window, that
/// flies from its place in the sky to a menu's rectangle — and back.
final class SlateFlight {
    private let panel: NSPanel
    private let screen: NSScreen
    private let clock: SlateSky.Clock
    let slate: SlateSky.Slate
    private let body = CALayer()
    /// The glass and the flare, under the slate's outline: one mask for both.
    private let face = CALayer()
    private let glass = CAGradientLayer()
    private let shape = CAShapeLayer()
    private let rim = CAShapeLayer()
    private let limb = CAShapeLayer()
    private let ink = CAShapeLayer()
    private let inkGold = CAShapeLayer()
    private let flare = CAGradientLayer()

    /// How long the journey takes, either way.
    static let flight: Double = 0.62

    init(slate: SlateSky.Slate, screen: NSScreen, clock: SlateSky.Clock) {
        self.slate = slate
        self.screen = screen
        self.clock = clock
        panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.level = WindowLevel.overlay
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        panel.contentView = root
        build(in: root.layer!)
    }

    private func local(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - screen.frame.minX, y: point.y - screen.frame.minY)
    }

    // MARK: drawing

    private func build(in root: CALayer) {
        let size = CGSize(width: slate.half.width * 2, height: slate.half.height * 2)
        let k = slate.unit
        let bx = slate.b.x, by = slate.b.y
        // the slate's own space (centred, y up) to the layer's points
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x + bx) * k, y: (y + by) * k) }

        body.bounds = CGRect(origin: .zero, size: size)
        body.position = local(slate.centre)
        body.transform = CATransform3DMakeRotation(slate.tilt, 0, 0, 1)
        body.shadowColor = NSColor.black.cgColor
        body.shadowOpacity = 0.0
        body.shadowRadius = 10
        body.shadowOffset = CGSize(width: 0, height: -6)
        root.addSublayer(body)

        // the outline: a rounded box with a crescent bitten from one corner
        let outline = CGMutablePath()
        let box = CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: 0.035 * k,
                         cornerHeight: 0.035 * k, transform: nil)
        let rb = min(bx, by) * 0.42
        let biteCentre = pt(slate.bite.x * bx * 1.04, slate.bite.y * by * 1.04)
        let disc = CGPath(ellipseIn: CGRect(x: biteCentre.x - rb * k, y: biteCentre.y - rb * k,
                                            width: rb * k * 2, height: rb * k * 2), transform: nil)
        outline.addPath(box.subtracting(disc))
        body.shadowPath = outline

        // Masks cost a pass of their own every frame the slate moves: one, for
        // the glass and the flare together, and nothing else masked.
        face.frame = body.bounds
        shape.path = outline
        face.mask = shape
        body.addSublayer(face)

        glass.frame = body.bounds
        glass.colors = [NSColor(red: 0.034, green: 0.042, blue: 0.074, alpha: 0.92).cgColor,
                        NSColor(red: 0.085, green: 0.094, blue: 0.135, alpha: 0.92).cgColor]
        glass.startPoint = CGPoint(x: 0.5, y: 0)
        glass.endPoint = CGPoint(x: 0.5, y: 1)
        face.addSublayer(glass)

        // what's on it, faint behind the glass
        let (lines, golds) = inkPaths(k: k, pt: pt)
        for (layer, path, colour, width) in [(ink, lines, NSColor(red: 0.78, green: 0.83, blue: 0.96, alpha: 0.32), 1.0),
                                             (inkGold, golds, Eclipse.gold.withAlphaComponent(0.7), 1.2)] {
            layer.frame = body.bounds
            layer.path = path
            layer.fillColor = nil
            layer.strokeColor = colour.cgColor
            layer.lineWidth = width
            layer.lineCap = .round
            body.addSublayer(layer)
        }

        rim.frame = body.bounds
        rim.path = outline
        rim.fillColor = nil
        rim.strokeColor = NSColor(red: 0.75, green: 0.72, blue: 0.62, alpha: 0.75).cgColor
        rim.lineWidth = 1
        rim.shadowColor = Eclipse.gold.cgColor
        rim.shadowRadius = 4
        rim.shadowOpacity = 0.7
        rim.shadowOffset = .zero
        // its glow from the line's own shape, not worked out from its pixels
        // every frame
        rim.shadowPath = outline.copy(strokingWithWidth: 1, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
        body.addSublayer(rim)

        // the bite's edge is the moon's limb: gold — the circle's line, cut to
        // the box as a shape rather than masked
        let arc = CGMutablePath()
        arc.addEllipse(in: CGRect(x: biteCentre.x - rb * k, y: biteCentre.y - rb * k, width: rb * k * 2, height: rb * k * 2))
        limb.frame = body.bounds
        limb.path = arc.copy(strokingWithWidth: 1.3, lineCap: .butt, lineJoin: .miter, miterLimit: 10).intersection(box)
        limb.fillColor = Eclipse.gold.cgColor
        limb.strokeColor = nil
        body.addSublayer(limb)

        // a wash of gold light across it as it arrives
        flare.frame = body.bounds
        flare.colors = [Eclipse.gold.withAlphaComponent(0).cgColor, Eclipse.gold.withAlphaComponent(0.55).cgColor,
                        NSColor.white.withAlphaComponent(0.7).cgColor, Eclipse.gold.withAlphaComponent(0).cgColor]
        flare.locations = [0, 0.45, 0.5, 1]
        flare.startPoint = CGPoint(x: 0, y: 1)
        flare.endPoint = CGPoint(x: 1, y: 0)
        flare.opacity = 0
        face.addSublayer(flare)
    }

    /// The slate's contents, as the shader draws them: a header with a gold
    /// mark, then a list with toggles, a calendar with today ringed, or a
    /// player — as two paths, silver and gold.
    private func inkPaths(k: CGFloat, pt: (CGFloat, CGFloat) -> CGPoint) -> (CGPath, CGPath) {
        let lines = CGMutablePath()
        let golds = CGMutablePath()
        let bx = slate.b.x, by = slate.b.y
        let top = by - 0.045, left = -bx + 0.045
        let (sx, sy) = slate.seed
        func h(_ dx: Float) -> CGFloat { CGFloat(SlateSky.hash(sx + dx, sy + dx)) }
        func line(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), into path: CGMutablePath) {
            path.move(to: pt(a.0, a.1))
            path.addLine(to: pt(b.0, b.1))
        }
        func dot(_ c: (CGFloat, CGFloat), _ r: CGFloat, into path: CGMutablePath) {
            let p = pt(c.0, c.1)
            path.addEllipse(in: CGRect(x: p.x - r * k, y: p.y - r * k, width: r * k * 2, height: r * k * 2))
        }

        if slate.kind > 0.8 {
            // a player: the art, a title, a bar, the controls
            let side = min(bx * 1.1, by * 0.9)
            let art = CGRect(origin: pt(left - 0.015, top + 0.01 - side), size: CGSize(width: side * k, height: side * k))
            golds.addEllipse(in: art.insetBy(dx: art.width * 0.28, dy: art.height * 0.28))
            lines.addRoundedRect(in: art, cornerWidth: 0.02 * k, cornerHeight: 0.02 * k)
            let below = top - side - 0.03
            if below > -by + 0.12 {
                line((left, below), (left + bx * 0.9, below), into: lines)
                line((left, below - 0.028), (left + bx * 0.55, below - 0.028), into: lines)
            }
            let barY = -by + 0.05
            line((left, barY), (bx - 0.045, barY), into: lines)
            line((left, barY), (left + (bx * 2 - 0.09) * 0.4, barY), into: golds)
            dot((-0.06, barY + 0.045), 0.008, into: lines)
            dot((0.06, barY + 0.045), 0.008, into: lines)
            dot((0, barY + 0.045), 0.012, into: golds)
            return (lines, golds)
        }

        // a header: a gold mark, a title, a rule
        dot((left, top), 0.012, into: golds)
        line((left + 0.04, top), (left + 0.04 + 0.08 + 0.12 * h(3.3), top), into: lines)
        let ruleY = top - 0.04
        line((-bx + 0.03, ruleY), (bx - 0.03, ruleY), into: lines)

        if slate.kind > 0.55 {
            // a calendar: a month of days, today ringed
            let w = (2 * bx - 0.07) / 7
            let hr = min(w, 0.055)
            let today = Int(h(8.8) * 30)
            for row in 0..<5 {
                for col in 0..<7 {
                    let n = row * 7 + col
                    let centre = (-bx + 0.035 + (CGFloat(col) + 0.5) * w, ruleY - 0.02 - (CGFloat(row) + 0.5) * hr)
                    guard ruleY - 0.02 - CGFloat(row + 1) * hr > -by + 0.02, n < 31 else { continue }
                    dot(centre, 0.0055, into: lines)
                    if n == today { dot(centre, min(w, hr) * 0.36, into: golds) }
                }
            }
            return (lines, golds)
        }

        // a list: rows with a toggle and a line of text
        for row in 0..<4 {
            let y = top - 0.1 - CGFloat(row) * 0.075
            if y < -by + 0.05 { break }
            let hk = CGFloat(SlateSky.hash(sx + Float(row) * 3.7, sy + Float(row) * 3.7))
            let knob = (left + 0.02, y)
            let on = hk >= 0.45
            let track = CGRect(origin: pt(knob.0 - 0.022, knob.1 - 0.011), size: CGSize(width: 0.044 * k, height: 0.022 * k))
            (on ? golds : lines).addRoundedRect(in: track, cornerWidth: 0.011 * k, cornerHeight: 0.011 * k)
            let length = 0.07 + (bx * 1.2 - 0.07) * hk
            line((left + 0.065, y + 0.006), (min(left + 0.065 + length, bx - 0.04), y + 0.006), into: lines)
        }
        return (lines, golds)
    }

    // MARK: flying

    /// The transform that puts the slate over `rect` (screen points), flat.
    private func pose(over rect: CGRect) -> (CGPoint, CATransform3D) {
        let sx = rect.width / max(slate.half.width * 2, 1)
        let sy = rect.height / max(slate.half.height * 2, 1)
        return (local(CGPoint(x: rect.midX, y: rect.midY)), CATransform3DMakeScale(sx, sy, 1))
    }

    private func animate(_ layer: CALayer, _ key: String, values: [Any], times: [NSNumber],
                         duration: Double, begin: CFTimeInterval = 0) {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.keyTimes = times
        a.duration = duration
        a.beginTime = begin
        a.fillMode = .both
        a.isRemovedOnCompletion = false
        layer.add(a, forKey: key)
    }

    /// One leg of a journey's keyframes. Motion passes through its middle
    /// values without stopping at them (`cubic`); fades go straight.
    private func track(_ key: String, _ values: [Any], _ times: [NSNumber], cubic: Bool = true) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: key)
        a.values = values
        a.keyTimes = times
        a.calculationMode = cubic ? .cubic : .linear
        return a
    }

    /// The way it goes: a curve from `from` to `to`, at an even pace along it.
    private func route(_ from: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ to: CGPoint) -> CAKeyframeAnimation {
        let path = CGMutablePath()
        path.move(to: from)
        path.addCurve(to: to, control1: c1, control2: c2)
        let a = CAKeyframeAnimation(keyPath: "position")
        a.path = path
        a.calculationMode = .paced
        return a
    }

    /// The tracks as one journey on a single curve of speed, `timing`: they
    /// share its clock, so the slate never slows to a stop at a keyframe and
    /// sets off again.
    private func journey(_ tracks: [CAKeyframeAnimation], duration: Double, begin: CFTimeInterval,
                         timing: CAMediaTimingFunction, on layer: CALayer, key: String) {
        for track in tracks { track.duration = duration }
        let group = CAAnimationGroup()
        group.animations = tracks
        group.duration = duration
        group.beginTime = begin
        group.timingFunction = timing
        group.fillMode = .both
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: key)
    }

    /// The copy's window takes a frame or two to come up the first time; the
    /// flight starts after that, not during it.
    static let lead: Double = 0.034

    /// Lift the slate out of the sky and fly it forward until it covers
    /// `rect` — the menu, about to show beneath it.
    func pullForward(to rect: CGRect) {
        let t = SlateSky.time(clock)
        let lead = Self.lead
        // the copy is up before the wallpaper lets go of it, so the slate is
        // never missing for a frame (nor dimmed, half faded in)
        SlateSky.pull(slate, hide: t + Float(lead) + 0.03)
        panel.orderFrontRegardless()
        let now = CACurrentMediaTime()
        let begin = now + lead

        let start = body.position
        let tilt = slate.tilt
        let (end, _) = pose(over: rect)
        let sx = rect.width / max(slate.half.width * 2, 1)
        let sy = rect.height / max(slate.half.height * 2, 1)
        let total = Self.flight
        // It lifts off the sky — a touch bigger, turning toward us — and
        // sweeps up to the front, all one movement: gentle away, long and
        // soft into place.
        let times: [NSNumber] = [0, 0.22, 1]
        let rise = CGPoint(x: start.x, y: start.y + 34)
        let approach = CGPoint(x: end.x - (end.x - start.x) * 0.18, y: end.y - (end.y - start.y) * 0.18)
        journey([
            route(start, rise, approach, end),
            track("transform.rotation.z", [tilt, tilt * 0.4, 0], times),
            track("transform.scale.x", [1, 1.12, sx], times),
            track("transform.scale.y", [1, 1.12, sy], times),
            track("shadowOpacity", [0, 0.35, 0.6], times),
            track("shadowRadius", [6, 14, 30], times),
        ], duration: total, begin: begin, timing: CAMediaTimingFunction(controlPoints: 0.42, 0, 0.12, 1),
           on: body, key: "flight")
        // the contents stretch with the flight; they go first, so what's left
        // to cross into the menu is clean glass and light
        for layer in [ink, inkGold] {
            journey([track("opacity", [1, 1, 0], [0, 0.4, 0.75], cubic: false)], duration: total, begin: begin,
                    timing: CAMediaTimingFunction(name: .linear), on: layer, key: "flight")
        }
        // in at once as it comes up; as it arrives the light rolls over it,
        // and it gives way to the menu
        animate(body, "opacity", values: [0, 1], times: [0, 1], duration: 0.03, begin: begin)
        animate(flare, "opacity", values: [0, 0, 1, 0], times: [0, 0.7, 0.85, 1], duration: total + 0.18, begin: begin)
        animate(flare, "locations", values: [[-0.3, -0.05, 0, 0.3], [-0.3, -0.05, 0, 0.3], [0.7, 0.95, 1, 1.3]],
                times: [0, 0.7, 1], duration: total + 0.18, begin: begin)
        // added now, timed by the render server: a busy main thread (the menu
        // being built) can't make it late
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.beginTime = begin + total - 0.04
        fade.duration = 0.2
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        body.add(fade, forKey: "giveWay")
        // a screen-sized window, even an empty one, costs a composite whenever
        // anything under it moves: off screen until the slate is needed again
        DispatchQueue.main.asyncAfter(deadline: .now() + lead + total + 0.3) { [weak self] in
            guard let self, self.body.animation(forKey: "giveWay") != nil else { return }
            self.panel.orderOut(nil)
        }
    }

    /// Become the slate again over `rect`, and fly back to wherever it has
    /// drifted to; the wallpaper takes it back as it lands. `done` runs once
    /// it has.
    func throwBack(from rect: CGRect, done: @escaping () -> Void) {
        let total = Self.flight
        let t = SlateSky.time(clock)
        let landing = t + Float(total)
        // where it will be in the sky by the time it gets there
        let home = SlateSky.slate(layer: slate.layer, cell: slate.cell, at: landing, on: screen) ?? slate
        SlateSky.pull(slate, hide: t - 10, show: landing - 0.08)
        panel.orderFrontRegardless()

        body.removeAllAnimations()
        flare.removeAllAnimations()
        for layer in [ink, inkGold] { layer.removeAllAnimations() }
        let (start, _) = pose(over: rect)
        let end = local(home.centre)
        let sx = rect.width / max(slate.half.width * 2, 1)
        let sy = rect.height / max(slate.half.height * 2, 1)
        let now = CACurrentMediaTime()
        // It waits over the menu while the menu fades into it, then goes back
        // in one movement: quick away, dipping a little as it drops into the
        // sky, and settling where its place has drifted to.
        let hold = total * 0.12
        let times: [NSNumber] = [0, 0.8, 1]
        let away = CGPoint(x: start.x + (end.x - start.x) * 0.3, y: start.y + (end.y - start.y) * 0.3)
        let above = CGPoint(x: end.x, y: end.y + 22)
        journey([
            route(start, away, above, end),
            track("transform.rotation.z", [0, home.tilt * 0.5, home.tilt], times),
            track("transform.scale.x", [sx, 1.1, 1], times),
            track("transform.scale.y", [sy, 1.1, 1], times),
            track("shadowOpacity", [0.6, 0.2, 0], times),
            track("shadowRadius", [30, 10, 6], times),
        ], duration: total - hold, begin: now + hold, timing: CAMediaTimingFunction(controlPoints: 0.5, 0, 0.2, 1),
           on: body, key: "flight")
        // the menu goes as the slate's glass comes up under it, and the slate
        // melts back into the sky as it lands
        animate(body, "opacity", values: [0, 1, 1, 0], times: [0, 0.12, 0.88, 1], duration: total + 0.12, begin: now)
        for layer in [ink, inkGold] {
            animate(layer, "opacity", values: [0, 0, 1, 1], times: [0, 0.3, 0.7, 1], duration: total, begin: now)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + total + 0.14) { [weak self] in
            self?.panel.orderOut(nil)
            done()
        }
    }

    /// Gone at once, the sky whole again.
    func dismiss() {
        if let clock = SlateSky.clock() {
            let t = SlateSky.time(clock)
            SlateSky.pull(slate, hide: t - 10, show: t)
        }
        panel.orderOut(nil)
    }
}

// MARK: - the motion

/// How an Eclipse menu comes and goes when the Solar Slate wallpaper is up:
/// one of the slates in the sky is pulled forward until it is the menu, and
/// thrown back into the sky when the menu closes. The menu itself only
/// fades in under the arriving slate and out under the leaving one; the
/// slate's flight is Core Animation in its own window (`SlateFlight`).
final class EclipseSlateMotion: PanelTimeline {
    var onStep: (() -> Void)?
    var onSettle: ((Bool) -> Void)?
    let lights = CALayer()
    var slack: (out: CGFloat, side: CGFloat) { (0, 0) }

    private let screen: NSScreen
    private var clock: FrameClock?
    private var opening = false
    private var t: Double = 0
    /// How visible the menu is, 0…1.
    private var shown: CGFloat = 0
    private var closeFrom: CGFloat = 0
    private var flight: SlateFlight?
    private var pending = false
    private var lastRect: CGRect = .zero
    private var bloom: CGFloat = 0

    /// Whether menus can be pulled out of the sky right now.
    static var available: Bool { SlateSky.clock() != nil }

    init(screen: NSScreen) {
        self.screen = screen
        clock = FrameClock(screen: screen) { [weak self] dt in self?.step(dt) ?? false }
    }

    deinit {
        clock?.stop()
        flight?.dismiss()
    }

    func open() {
        opening = true
        t = 0
        // opened again on its way back: start over with a fresh slate
        flight?.dismiss()
        flight = nil
        pending = true
        clock?.start()
    }

    func close() {
        opening = false
        t = 0
        closeFrom = shown
        if let flight {
            flight.throwBack(from: lastRect) { [weak self] in
                guard self?.opening == false else { return }
                self?.flight = nil
            }
        }
        clock?.start()
    }

    func reset() {
        clock?.stop()
        shown = 0
        flight?.dismiss()
        flight = nil
    }

    private static func smooth(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }

    private func step(_ dt: Double) -> Bool {
        t += dt
        var done = false
        let arrive = flight == nil && !pending ? 0 : SlateFlight.lead + SlateFlight.flight - 0.06
        if opening {
            shown = CGFloat(Self.smooth((t - arrive) / 0.2))
            bloom = CGFloat(0.28 * sin(.pi * min(1, max(0, (t - arrive) / 0.4))))
            done = t > arrive + 0.42
        } else {
            shown = closeFrom * CGFloat(1 - Self.smooth((t - 0.02) / 0.1))
            bloom = 0
            done = t > (flight == nil ? 0.2 : SlateFlight.flight + 0.16)
        }
        onStep?()
        if done { onSettle?(opening) }
        return !done
    }

    func layout(full: NSRect, edge: OverlayEdge, style: PanelStyle) -> PanelTimelineLayout {
        lastRect = full
        if pending {
            pending = false
            // the slate is chosen when the menu's rectangle is first known
            let clock = SlateSky.clock()
            let picked = clock.flatMap { SlateSky.pick(for: full, at: SlateSky.time($0), on: screen) }
            if let clock, let slate = picked {
                let flight = SlateFlight(slate: slate, screen: screen, clock: clock)
                self.flight = flight
                flight.pullForward(to: full)
            }
        }
        var outline = style
        outline.filletRadius = 0
        return PanelTimelineLayout(
            rect: full,
            style: outline,
            squash: false,
            hostAlpha: shown,
            glassFade: shown,
            chromeAlpha: shown,
            bloom: bloom,
            bloomColour: Eclipse.gold
        )
    }

    func placeLights(rect: CGRect, edge: OverlayEdge) {}
}
