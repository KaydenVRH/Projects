import AppKit
import CoreText
import QuartzCore
import SwiftUI

/// The Phosphor theme: a green-screen terminal in a dark machine room.
///
/// P1 phosphor green and its pale afterglow on a black tube, the amber of a
/// warning lamp. Panels print onto the screen — a raster line at a time from
/// the edge they hang from, a bright scan head riding the newest line — and
/// settle with a degauss wobble; closing, they clear line by line back to the
/// edge and leave a cursor blinking where they were. Everything wears
/// scanlines; the frame glows like a bezel with hex dumps streaming up behind
/// the windows; the pointer leaves glyphs behind it; and switching to the
/// theme boots the machine.
///
/// The always-on pieces move together on the wall clock (`gustPeriod`) and are
/// still in between, so the displays rest.
public enum Phosphor {
    public private(set) static var active = false
    /// P1 phosphor green (the theme's accent).
    static var green = NSColor(red: 0.22, green: 1, blue: 0.48, alpha: 1)
    /// The pale afterglow (the highlight).
    static var pale = NSColor(red: 0.78, green: 1, blue: 0.85, alpha: 1)
    /// The amber warning lamp (the theme's `mid`).
    static var amber = NSColor(red: 1, green: 0.69, blue: 0, alpha: 1)
    /// The tube, switched off.
    static let tube = NSColor(red: 0.004, green: 0.04, blue: 0.016, alpha: 1)

    /// How far a resting panel's edges bow out (see `PanelStyle.bulge`).
    static let panelBulge: CGFloat = 5
    /// The height of one raster line as a panel prints.
    static let line: CGFloat = 11
    /// How often the machine stirs; shared so every display rests at once.
    static let gustPeriod: TimeInterval = 20

    public static func isPhosphor(_ theme: Theme) -> Bool {
        theme.effects == "phosphor" || theme.name?.lowercased() == "phosphor"
    }

    /// Follow the theme; true when the machine has just been switched on.
    @discardableResult
    static func update(for theme: Theme) -> Bool {
        let was = active
        active = isPhosphor(theme)
        if let colour = theme.accent?.nsColor { green = colour }
        if let colour = theme.highlight?.nsColor { pale = colour }
        if let colour = theme.mid?.nsColor { amber = colour }
        return active && !was
    }

    // MARK: images

    /// One character in a bold terminal face, white on clear, for tinting.
    static func glyph(_ text: String, size: CGFloat = 20) -> CGImage {
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let font = CTFontCreateWithName("Menlo-Bold" as CFString, size * 0.78, nil)
        let attributed = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): NSColor.white.cgColor,
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        ctx.textPosition = CGPoint(x: (size - CGFloat(width)) / 2, y: size * 0.22)
        CTLineDraw(line, ctx)
        return ctx.makeImage()!
    }

    static let glyphImages: [CGImage] = ["0", "1", "7", "A", "F", "#", ">", "$", "%", "x"].map { glyph($0) }

    /// A lit phosphor dot: a square pixel with a soft bloom.
    static let pixel: CGImage = {
        let size: CGFloat = 12
        let ctx = CGContext(
            data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        let c = CGPoint(x: size / 2, y: size / 2)
        let bloom = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [NSColor.white.withAlphaComponent(0.5).cgColor, NSColor.clear.cgColor] as CFArray,
                               locations: [0, 1])!
        ctx.drawRadialGradient(bloom, startCenter: c, startRadius: 0, endCenter: c, endRadius: size / 2, options: [])
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: c.x - 1.5, y: c.y - 1.5, width: 3, height: 3))
        return ctx.makeImage()!
    }()

    /// Glyphs, lit and fading, drifting a little: what the pointer leaves.
    static func glyphs(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        glyphImages.enumerated().map { index, image in
            let colour = index % 4 == 0 ? pale : green
            let cell = Arcane.cell(image, colour: colour, birthRate: rate / Float(glyphImages.count),
                                   lifetime: lifetime, velocity: velocity, scale: scale)
            cell.emissionRange = .pi * 2
            cell.yAcceleration = -velocity * 0.5
            cell.spin = 0
            cell.spinRange = 0
            cell.scaleSpeed = 0
            cell.alphaSpeed = -1 / lifetime
            cell.redRange = 0
            cell.blueRange = 0
            return cell
        }
    }

    /// Pixels: single lit dots, for sprays.
    static func pixels(rate: Float, velocity: CGFloat, lifetime: Float, scale: CGFloat) -> [CAEmitterCell] {
        [(green, Float(1)), (pale, Float(0.4)), (amber, Float(0.1))].map { colour, share in
            let cell = Arcane.cell(pixel, colour: colour, birthRate: rate * share, lifetime: lifetime,
                                   velocity: velocity, scale: scale)
            cell.emissionRange = .pi * 2
            cell.yAcceleration = 0
            cell.spin = 0
            cell.spinRange = 0
            return cell
        }
    }

    /// A line of a hex dump: an address and eight words, deterministic for
    /// a seed.
    static func hexLine(_ seed: Int) -> String {
        var k = UInt32(truncatingIfNeeded: seed &* 2_654_435_761)
        func next() -> UInt32 {
            k ^= k << 13
            k ^= k >> 17
            k ^= k << 5
            return k
        }
        let address = String(format: "%04X", (seed &* 16) & 0xffff)
        let words = (0..<4).map { _ in String(format: "%04X", next() & 0xffff) }
        return address + "  " + words.joined(separator: " ")
    }

    /// A page of hex dump, `count` lines from `start`.
    static func hexPage(from start: Int, count: Int) -> String {
        (0..<count).map { hexLine(start + $0) }.joined(separator: "\n")
    }
}

// MARK: - menus

/// Over a Phosphor menu: the tube's scanlines across everything, the glass
/// darkening into its corners, a bezel of green glow, and the refresh bar
/// rolling down the screen now and then. Switching on, it flickers.
final class PhosphorChromeView: NSView, ThemeChrome {
    private let rim = CAShapeLayer()
    private let scanlines = CAReplicatorLayer()
    private let scanline = CALayer()
    private let vignette = CAGradientLayer()
    private let refresh = CAGradientLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        scanline.backgroundColor = NSColor.black.withAlphaComponent(0.22).cgColor
        scanlines.addSublayer(scanline)
        scanlines.instanceTransform = CATransform3DMakeTranslation(0, 3, 0)
        layer?.addSublayer(scanlines)

        refresh.colors = [Phosphor.green.withAlphaComponent(0).cgColor,
                          Phosphor.green.withAlphaComponent(0.09).cgColor,
                          Phosphor.pale.withAlphaComponent(0.04).cgColor,
                          Phosphor.green.withAlphaComponent(0).cgColor]
        refresh.locations = [0, 0.6, 0.9, 1]
        refresh.startPoint = CGPoint(x: 0.5, y: 0)
        refresh.endPoint = CGPoint(x: 0.5, y: 1)
        layer?.addSublayer(refresh)

        vignette.type = .radial
        vignette.colors = [NSColor.clear.cgColor, NSColor.clear.cgColor, NSColor.black.withAlphaComponent(0.28).cgColor]
        vignette.locations = [0, 0.7, 1]
        vignette.startPoint = CGPoint(x: 0.5, y: 0.5)
        vignette.endPoint = CGPoint(x: 1.1, y: 1.1)
        layer?.addSublayer(vignette)

        rim.fillColor = nil
        rim.strokeColor = Phosphor.green.withAlphaComponent(0.6).cgColor
        rim.lineWidth = 1.2
        rim.shadowColor = Phosphor.green.cgColor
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
        scanlines.frame = bounds
        scanline.frame = CGRect(x: 0, y: 0, width: size.width, height: 1)
        scanlines.instanceCount = Int(size.height / 3) + 1
        vignette.frame = bounds
        refresh.frame = CGRect(x: 0, y: size.height, width: size.width, height: 70)
        CATransaction.commit()
    }

    func powerOn() {
        // the tube catching: a few hard flickers
        let flicker = CAKeyframeAnimation(keyPath: "opacity")
        flicker.values = [0.2, 1, 0.4, 1, 0.75, 1]
        flicker.keyTimes = [0, 0.15, 0.3, 0.5, 0.7, 1]
        flicker.duration = 0.32
        flicker.calculationMode = .discrete
        layer?.add(flicker, forKey: "flicker")
        rim.add(breathing(from: 0.7, period: 0.09).withRepeat(4), forKey: "hum")

        let roll = CABasicAnimation(keyPath: "position.y")
        roll.fromValue = bounds.height + 35
        roll.toValue = -35
        roll.duration = 1.8
        let group = CAAnimationGroup()
        group.animations = [roll]
        group.duration = 7
        group.repeatCount = .infinity
        refresh.add(group, forKey: "roll")
    }
}

private extension CABasicAnimation {
    /// The same animation repeated a few times rather than forever.
    func withRepeat(_ count: Float) -> CABasicAnimation {
        repeatCount = count
        return self
    }
}

// MARK: - the frame

/// Over the frame, per display: a bezel of green glow round the opening,
/// baked and still, and a cursor in its lower corner; behind the windows,
/// hex dumps up both sides. When the machine stirs, the dumps scroll on a
/// page, the cursor blinks, and a refresh sweep runs round the bezel.
final class PhosphorFramePanel: FrameOverlayPanel {
    private var recurring: [Recurring] = []
    private var page = 0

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
        edge.strokeColor = Phosphor.green.withAlphaComponent(0.55).cgColor
        edge.lineWidth = 1.2
        edge.shadowColor = Phosphor.green.cgColor
        edge.shadowRadius = 10
        edge.shadowOpacity = 1
        edge.shadowOffset = .zero
        edge.bakeGlow(shape: path, width: 1.2)
        root.layer?.addSublayer(edge)

        let sweep = CAShapeLayer()
        sweep.frame = bounds
        sweep.path = path
        sweep.fillColor = nil
        sweep.strokeColor = Phosphor.pale.cgColor
        sweep.lineWidth = 2
        sweep.lineCap = .square
        sweep.strokeStart = 0
        sweep.strokeEnd = 0
        root.layer?.addSublayer(sweep)

        // the cursor, in the opening's lower leading corner
        let cursor = CALayer()
        cursor.frame = CGRect(x: opening.minX + radius + 6, y: opening.minY + 8, width: 9, height: 15)
        cursor.backgroundColor = Phosphor.green.cgColor
        cursor.shadowColor = Phosphor.green.cgColor
        cursor.shadowRadius = 5
        cursor.shadowOpacity = 1
        cursor.shadowOffset = .zero
        cursor.opacity = 0
        root.layer?.addSublayer(cursor)

        // hex dumps up both sides, behind the windows
        var dumps: [CATextLayer] = []
        let font = NSFont.monospacedSystemFont(ofSize: 10, weight: .medium)
        let lines = Int(bounds.height / 13) + 4
        for (index, x) in [opening.minX + 10, opening.maxX - 190].enumerated() {
            let dump = CATextLayer()
            dump.frame = CGRect(x: x, y: 0, width: 180, height: CGFloat(lines) * 13)
            dump.font = font
            dump.fontSize = 10
            dump.foregroundColor = Phosphor.green.withAlphaComponent(0.16).cgColor
            dump.alignmentMode = index == 0 ? .left : .right
            dump.contentsScale = screen.backingScaleFactor
            dump.string = Phosphor.hexPage(from: index * 4096, count: lines)
            backdrop.root.layer?.addSublayer(dump)
            dumps.append(dump)
        }

        let period = Phosphor.gustPeriod
        recurring.append(Recurring(every: period, after: Recurring.untilNext(period)) { [weak self, weak sweep, weak cursor] in
            guard let self else { return }
            self.page += 1
            for (index, dump) in dumps.enumerated() {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                dump.string = Phosphor.hexPage(from: index * 4096 + self.page * 7, count: lines)
                CATransaction.commit()
                let scroll = CABasicAnimation(keyPath: "position.y")
                scroll.fromValue = dump.position.y - 13 * 7
                scroll.toValue = dump.position.y
                scroll.duration = 0.9
                scroll.timingFunction = CAMediaTimingFunction(name: .easeOut)
                dump.add(scroll, forKey: "scroll")
            }
            let run = CAKeyframeAnimation(keyPath: "strokeStart")
            run.values = [0, 0.97]
            let runEnd = CAKeyframeAnimation(keyPath: "strokeEnd")
            runEnd.values = [0.03, 1]
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.9, 0.9, 0]
            fade.keyTimes = [0, 0.05, 0.9, 1]
            let group = CAAnimationGroup()
            group.animations = [run, runEnd, fade]
            group.duration = 2.2
            sweep?.add(group, forKey: "sweep")
            let blink = CAKeyframeAnimation(keyPath: "opacity")
            blink.values = [1, 0, 1, 0, 1, 0]
            blink.keyTimes = [0, 0.17, 0.34, 0.51, 0.68, 1]
            blink.calculationMode = .discrete
            blink.duration = 3
            cursor?.add(blink, forKey: "blink")
        })
    }
}

// MARK: - the bar

/// A glowing baseline with a cursor at its end; when the machine stirs a
/// refresh sweeps along it and the cursor blinks.
struct PhosphorBarTrim: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { PhosphorBarTrimView() }
    func updateNSView(_ view: NSView, context: Context) {}
}

final class PhosphorBarTrimView: NSView {
    private let base = CAGradientLayer()
    private let sweep = CAGradientLayer()
    private let cursor = CALayer()
    private var recurring: [Recurring] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        base.colors = [Phosphor.green.withAlphaComponent(0).cgColor, Phosphor.green.withAlphaComponent(0.8).cgColor,
                       Phosphor.green.withAlphaComponent(0.8).cgColor, Phosphor.green.withAlphaComponent(0).cgColor]
        base.locations = [0, 0.08, 0.92, 1]
        base.startPoint = CGPoint(x: 0, y: 0.5)
        base.endPoint = CGPoint(x: 1, y: 0.5)
        base.shadowColor = Phosphor.green.cgColor
        base.shadowRadius = 4
        base.shadowOpacity = 1
        base.shadowOffset = .zero
        layer?.addSublayer(base)

        sweep.colors = [NSColor.clear.cgColor, Phosphor.pale.cgColor, NSColor.clear.cgColor]
        sweep.startPoint = CGPoint(x: 0, y: 0.5)
        sweep.endPoint = CGPoint(x: 1, y: 0.5)
        sweep.opacity = 0
        layer?.addSublayer(sweep)

        cursor.backgroundColor = Phosphor.green.cgColor
        cursor.shadowColor = Phosphor.green.cgColor
        cursor.shadowRadius = 3
        cursor.shadowOpacity = 1
        cursor.shadowOffset = .zero
        cursor.opacity = 0.25
        layer?.addSublayer(cursor)

        let period = Phosphor.gustPeriod
        recurring = [Recurring(every: period, after: Recurring.untilNext(period) + 0.2) { [weak self] in self?.run() }]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
        base.shadowPath = CGPath(rect: base.bounds, transform: nil)
        sweep.frame = CGRect(x: -60, y: 0, width: 120, height: 1.6)
        cursor.frame = CGRect(x: bounds.width - 16, y: 0, width: 7, height: 2.5)
        CATransaction.commit()
    }

    private func run() {
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = -60
        move.toValue = bounds.width + 60
        move.duration = 1.4
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.05, 0.9, 1]
        fade.duration = 1.4
        let group = CAAnimationGroup()
        group.animations = [move, fade]
        group.duration = 1.4
        sweep.add(group, forKey: "sweep")
        let blink = CAKeyframeAnimation(keyPath: "opacity")
        blink.values = [1, 0, 1, 0, 1, 0.25]
        blink.keyTimes = [0, 0.17, 0.34, 0.51, 0.68, 1]
        blink.calculationMode = .discrete
        blink.duration = 3
        cursor.add(blink, forKey: "blink")
    }
}

// MARK: - the boot

/// Switching to Phosphor boots the machine: the screen goes dark, a boot log
/// types itself out in green down the corner of every display, the tube
/// degausses with a shudder and a flash, and the dark lifts.
enum PhosphorBoot {
    private static var panels: [NSPanel] = []

    static func play() {
        guard panels.isEmpty, !Motion.reduced else { return }
        let displays = NSScreen.screens.count
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.level = WindowLevel.overlay
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            let host = NSHostingView(rootView: PhosphorBootView(
                green: Color(nsColor: Phosphor.green),
                pale: Color(nsColor: Phosphor.pale),
                amber: Color(nsColor: Phosphor.amber),
                displays: displays
            ))
            host.frame = NSRect(origin: .zero, size: screen.frame.size)
            panel.contentView = host
            panel.orderFrontRegardless()
            return panel
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.6) {
            for panel in panels { panel.orderOut(nil) }
            panels.removeAll()
        }
    }
}

private struct PhosphorBootView: View {
    let green: Color
    let pale: Color
    let amber: Color
    let displays: Int

    @State private var start = Date()
    @State private var gone = false

    private var log: [(String, Bool)] {
        [
            ("KSHELL PHOSPHOR SYSTEM  V5.1", true),
            ("(C) 2026 KSHELL WORKS. ALL RIGHTS RESERVED.", false),
            ("", false),
            ("MEMORY TEST ............... 65536K OK", false),
            ("DETECTING DISPLAYS ........ \(displays) FOUND", false),
            ("LOADING PHOSPHOR.SYS ...... OK", false),
            ("CALIBRATING BEAM .......... OK", false),
            ("DEGAUSSING ................", true),
            ("", false),
            ("READY.", true),
        ]
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            let typed = Int(t * 150)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.82)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(visibleLines(typed).enumerated()), id: \.offset) { index, line in
                            Text(line.0)
                                .foregroundColor(line.1 ? pale : green)
                                .shadow(color: green, radius: 5)
                        }
                        Text(Int(t * 3) % 2 == 0 ? "> █" : "> ")
                            .foregroundColor(green)
                            .shadow(color: green, radius: 5)
                            .opacity(typed > totalCharacters ? 1 : 0)
                    }
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .padding(.leading, 60)
                    .padding(.top, 70)
                    // the degauss: a shudder sideways, decaying
                    .offset(x: t > 1.9 && t < 2.4 ? 9 * sin(t * 70) * exp(-(t - 1.9) * 8) : 0)
                    // scanlines over the lot
                    Canvas { ctx, size in
                        var y: CGFloat = 0
                        while y < size.height {
                            ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.35)))
                            y += 3
                        }
                    }
                    // the flash as it degausses
                    Rectangle()
                        .fill(pale)
                        .frame(height: max(2, geo.size.height * flashHeight(t)))
                        .frame(maxHeight: .infinity, alignment: .center)
                        .opacity(flashOpacity(t))
                        .blendMode(.plusLighter)
                }
                .opacity(gone ? 0 : 1)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.7) {
                withAnimation(.easeIn(duration: 0.8)) { gone = true }
            }
        }
    }

    private var totalCharacters: Int { log.reduce(0) { $0 + $1.0.count + 6 } }

    /// The lines typed so far, the last one part-way.
    private func visibleLines(_ typed: Int) -> [(String, Bool)] {
        var left = typed
        var lines: [(String, Bool)] = []
        for line in log {
            guard left > 0 else { break }
            let take = min(line.0.count, left)
            lines.append((String(line.0.prefix(take)), line.1))
            left -= line.0.count + 6
        }
        return lines
    }

    private func flashHeight(_ t: Double) -> CGFloat {
        let k = min(1, max(0, (t - 1.95) / 0.25))
        return CGFloat(k * k)
    }

    private func flashOpacity(_ t: Double) -> Double {
        guard t > 1.9 else { return 0 }
        return max(0, 0.55 - (t - 2.1) * 0.9)
    }
}

// MARK: - SwiftUI pieces

/// A picture tube's face: rounded, with every edge bowing outward a little.
struct CRTShape: Shape {
    var bulge: CGFloat = 3

    func path(in rect: CGRect) -> Path {
        let style = PanelStyle(radius: min(rect.width, rect.height) * 0.22, filletRadius: 0, bulge: bulge)
        let path = PanelGeometry.path(in: rect, style: style)
        let flip = CGAffineTransform(1, 0, 0, -1, 0, rect.minY * 2 + rect.height)
        return Path(path.copy(using: [flip]) ?? path)
    }
}

/// Scanlines across their parent.
struct Scanlines: View {
    var opacity: Double = 0.25
    var pitch: CGFloat = 3

    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(opacity)))
                y += pitch
            }
        }
        .allowsHitTesting(false)
    }
}

/// Text in phosphor: a hard glow round it and a fainter persistence trailing
/// a hair below, the way a slow tube smears.
struct PhosphorText: View {
    let text: String
    let font: Font
    let colour: Color

    var body: some View {
        ZStack {
            Text(text)
                .font(font)
                .foregroundColor(colour.opacity(0.28))
                .offset(y: 1.2)
                .blur(radius: 0.8)
            Text(text)
                .font(font)
                .foregroundColor(colour)
                .shadow(color: colour.opacity(0.9), radius: 3)
                .shadow(color: colour.opacity(0.5), radius: 8)
        }
    }
}

/// A prompt that types its text out after it, then leaves a cursor blinking.
struct PromptText: View {
    let text: String
    let font: Font
    let colour: Color
    var prompt = "> "

    @State private var shown = 0
    @State private var timer: Timer?

    var body: some View {
        HStack(spacing: 0) {
            PhosphorText(text: prompt + String(text.prefix(shown)), font: font, colour: colour)
            BlinkingCursor(colour: colour)
                .scaleEffect(x: 0.9, y: 0.95)
        }
        .onAppear {
            guard !Motion.reduced else {
                shown = text.count
                return
            }
            shown = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.022, repeats: true) { timer in
                if shown >= text.count { timer.invalidate() } else { shown += 1 }
            }
        }
        .onDisappear { timer?.invalidate() }
    }
}

/// A hex dump scrolling up through its parent.
struct HexScroll: View {
    let colour: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate * 4)
            VStack(alignment: .leading, spacing: 1) {
                ForEach(0..<7, id: \.self) { row in
                    Text(Phosphor.hexLine(tick + row))
                }
            }
            .font(.system(size: 7.5, weight: .medium, design: .monospaced))
            .foregroundColor(colour)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - the kit

/// The header: the icon on a little screen wearing scanlines; the title typed
/// out after a prompt with a cursor blinking at its end; a dashed rule with a
/// sweep running along it.
struct PhosphorHeader<Trailing: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    let palette: KitPalette
    let trailing: Trailing

    @State private var arrived = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                CRTShape(bulge: 2)
                    .fill(palette.accent.opacity(0.16))
                    .overlay(CRTShape(bulge: 2).stroke(palette.accent, lineWidth: 1.2))
                    .shadow(color: palette.accent.opacity(0.8), radius: 6)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(palette.accent)
                    .shadow(color: palette.accent, radius: 4)
                    .symbolEffect(.bounce, value: arrived)
                Scanlines(opacity: 0.35)
                    .clipShape(CRTShape(bulge: 2))
            }
            .frame(width: 40, height: 32)
            // switching on: a line, then the picture
            .scaleEffect(x: 1, y: arrived ? 1 : 0.04)
            .opacity(arrived ? 1 : 0.6)

            VStack(alignment: .leading, spacing: 2) {
                PromptText(text: title.uppercased(), font: .system(size: 15, weight: .bold, design: .monospaced),
                           colour: palette.accent)
                if let subtitle {
                    Text(":: " + subtitle.lowercased())
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundColor(palette.highlight.opacity(0.6))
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
            PhosphorRule(colour: palette.accent, lit: arrived)
                .frame(height: 2)
                .padding(.horizontal, 18)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.18).delay(0.05)) { arrived = true }
        }
    }
}

/// A dashed rule drawn in from the left, a sweep running along it once.
private struct PhosphorRule: View {
    let colour: Color
    let lit: Bool

    @State private var sweep: CGFloat = -0.2

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: 1))
                    p.addLine(to: CGPoint(x: geo.size.width, y: 1))
                }
                .stroke(colour.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                .shadow(color: colour, radius: 3)
                .scaleEffect(x: lit ? 1 : 0, anchor: .leading)
                .animation(.linear(duration: 0.3).delay(0.1), value: lit)
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, colour, .white, .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 50, height: 2)
                    .offset(x: sweep * geo.size.width - 25)
                    .opacity(sweep > -0.1 && sweep < 1.1 ? 1 : 0)
            }
        }
        .onAppear {
            guard !Motion.reduced else { return }
            withAnimation(.linear(duration: 0.6).delay(0.45)) { sweep = 1.2 }
        }
    }
}

/// The armed row: inverse video — a lit block behind it, scanlines across,
/// a dashed outline and a caret blinking at its leading edge.
struct PhosphorCard: ViewModifier {
    let selected: Bool
    let hovered: Bool
    let palette: KitPalette
    let highlight: Namespace.ID

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Rectangle()
                        .fill(palette.accent.opacity(hovered ? 0.08 : 0.025))
                    if selected {
                        ZStack {
                            Rectangle()
                                .fill(LinearGradient(colors: [palette.accent.opacity(0.3), palette.accent.opacity(0.12)],
                                                     startPoint: .leading, endPoint: .trailing))
                            Rectangle()
                                .stroke(palette.accent, style: StrokeStyle(lineWidth: 1, dash: [4, 2]))
                                .shadow(color: palette.accent, radius: 5)
                            Scanlines(opacity: 0.22)
                            HStack {
                                BlinkingCaret(colour: palette.highlight)
                                    .offset(x: -9)
                                Spacer()
                            }
                        }
                        .matchedGeometryEffect(id: "kit-armed", in: highlight)
                    }
                }
            }
            .animation(.linear(duration: 0.06), value: selected)
            .animation(.kHover, value: hovered)
    }
}

/// ▶, blinking.
private struct BlinkingCaret: View {
    let colour: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let on = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            Image(systemName: "play.fill")
                .font(.system(size: 7))
                .foregroundColor(colour)
                .shadow(color: colour, radius: 3)
                .opacity(on ? 1 : 0.2)
        }
    }
}

/// The icon tile: a dark little screen; lit up, green, and scanlined while
/// live.
struct PhosphorIconBubble: View {
    let symbol: String
    let active: Bool
    let palette: KitPalette
    let size: CGFloat

    var body: some View {
        ZStack {
            CRTShape(bulge: 2)
                .fill(active ? palette.accent : palette.accent.opacity(0.06))
                .overlay(CRTShape(bulge: 2).stroke(palette.accent.opacity(active ? 1 : 0.4), lineWidth: 1))
                .shadow(color: palette.accent.opacity(active ? 0.9 : 0), radius: 8)
            Image(systemName: symbol)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundColor(active ? Color(nsColor: Phosphor.tube) : palette.accent.opacity(0.8))
                .symbolEffect(.bounce, value: active)
            if active {
                Scanlines(opacity: 0.25).clipShape(CRTShape(bulge: 2))
            }
        }
        .frame(width: size + 4, height: size * 0.86)
        .animation(.linear(duration: 0.08), value: active)
    }
}

/// The toggle: `[ON ]` and `[OFF]`, the live word in inverse video.
struct PhosphorToggle: View {
    let isOn: Bool
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 0) {
            Text("[")
            Text(isOn ? "ON " : "OFF")
                .foregroundColor(isOn ? Color(nsColor: Phosphor.tube) : palette.dim)
                .padding(.horizontal, 1)
                .background(isOn ? palette.accent : Color.clear)
                .shadow(color: isOn ? palette.accent : .clear, radius: 5)
            Text("]")
        }
        .font(.system(size: 11, weight: .bold, design: .monospaced))
        .foregroundColor(palette.accent)
        .frame(width: 46, height: 22)
        .contentShape(Rectangle())
    }
}

/// A status word as `<WORD>`, inverse video when it's good news.
struct PhosphorPill: View {
    let text: String
    let lit: Bool
    let palette: KitPalette

    var body: some View {
        Text("<\(text.uppercased())>")
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundColor(lit ? Color(nsColor: Phosphor.tube) : palette.dim)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(lit ? palette.accent : Color.clear)
            .shadow(color: lit ? palette.accent.opacity(0.9) : .clear, radius: 5)
            .animation(.linear(duration: 0.08), value: lit)
    }
}

/// Keys in inverse video, labels as plain lowercase.
struct PhosphorHints: View {
    let hints: [(key: String, label: String)]
    let palette: KitPalette

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                HStack(spacing: 5) {
                    Text(hint.key.uppercased())
                        .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                        .foregroundColor(Color(nsColor: Phosphor.tube))
                        .padding(.horizontal, 4)
                        .frame(minHeight: 15)
                        .background(palette.accent)
                        .shadow(color: palette.accent.opacity(0.7), radius: 3)
                    Text(hint.label.lowercased())
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundColor(palette.accent.opacity(0.65))
                }
            }
        }
        .lineLimit(1)
    }
}

/// The empty state: a monitor, a hex dump scrolling on its face behind a
/// blinking cursor.
struct PhosphorEmpty: View {
    let palette: KitPalette

    var body: some View {
        ZStack {
            // the case and its foot
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: Phosphor.tube))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.accent.opacity(0.4), lineWidth: 1))
                .frame(width: 150, height: 112)
            Rectangle()
                .fill(palette.accent.opacity(0.25))
                .frame(width: 60, height: 6)
                .offset(y: 64)
            ZStack(alignment: .topLeading) {
                CRTShape(bulge: 3).fill(palette.accent.opacity(0.07))
                HexScroll(colour: palette.accent.opacity(0.55))
                    .padding(8)
                BlinkingCursor(colour: palette.accent)
                    .scaleEffect(0.7)
                    .padding(.leading, 10)
                    .padding(.top, 66)
                Scanlines(opacity: 0.3)
            }
            .frame(width: 128, height: 92)
            .clipShape(CRTShape(bulge: 3))
            .shadow(color: palette.accent.opacity(0.6), radius: 10)
        }
    }
}
