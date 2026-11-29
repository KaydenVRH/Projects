import AppKit
import QuartzCore

/// How a Phosphor panel comes and goes: printed onto the tube a raster line at
/// a time, and cleared.
///
/// Opening: the panel draws out from the edge it hangs from in hard steps, one
/// raster line at a time, a bright scan head on the newest line and each line
/// landing a hair off true; when the last one is down the tube degausses — a
/// quick sideways shudder that dies away — and the picture settles. Closing:
/// it clears back to the edge line by line, faster, and leaves a cursor that
/// blinks twice where it was and goes out.
final class PhosphorPanelMotion: PanelTimeline {
    struct Frame: Equatable {
        /// 0…1 out from the edge, in whole raster lines.
        var depth: CGFloat = 0
        /// The newest line's sideways error, in points.
        var jitter: CGFloat = 0
        /// The degauss shudder, in points.
        var shudder: CGFloat = 0
        /// The scan head's brightness, 0…1.
        var head: CGFloat = 0
        /// The cursor left behind, 0…1 lit.
        var cursor: CGFloat = 0
        var bloom: CGFloat = 0
        var closing = false
    }

    static let printDuration: Double = 0.34
    static let clearDuration: Double = 0.2
    static let closeDuration: Double = 0.62
    static let slack: (out: CGFloat, side: CGFloat) = (12, 16)
    var slack: (out: CGFloat, side: CGFloat) { Self.slack }

    private(set) var frame = Frame()
    var onStep: (() -> Void)?
    var onSettle: ((Bool) -> Void)?
    private let phosphorLights = PhosphorPanelLights()
    var lights: CALayer { phosphorLights.layer }

    private var clock: FrameClock?
    private var opening = false
    private var t: Double = 0
    private var closeFrom = Frame()
    /// Raster lines in the panel, known once it has been laid out.
    private var lines = 30

    init(screen: NSScreen) {
        clock = FrameClock(screen: screen) { [weak self] dt in self?.step(dt) ?? false }
    }

    deinit { clock?.stop() }

    func open() {
        opening = true
        t = Double(frame.depth) * Self.printDuration
        frame = Frame(depth: frame.depth)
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
        phosphorLights.clear()
    }

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }

    /// `fraction` of the panel, snapped down to whole raster lines (never
    /// less than one).
    private func whole(_ fraction: Double) -> CGFloat {
        let n = max(1, Double(lines))
        return CGFloat(min(n, max(1, floor(fraction * n + 0.0001))) / n)
    }

    private func step(_ dt: Double) -> Bool {
        t += dt
        var f = frame
        var done = false
        if opening {
            f.closing = false
            f.cursor = 0
            let p = Self.clamp(t / Self.printDuration)
            f.depth = whole(p)
            // each new line lands a little off true, less as it goes
            let line = Int(Double(f.depth) * Double(lines))
            f.jitter = p < 1 ? CGFloat(((line * 7919) % 5) - 2) * CGFloat(1 - p) : 0
            f.head = p < 1 ? 1 : CGFloat(max(0, 1 - (t - Self.printDuration) / 0.12))
            let since = t - Self.printDuration
            if since > 0 {
                f.shudder = CGFloat(6 * sin(since * 75) * exp(-since * 14))
                f.bloom = CGFloat(0.35 * exp(-since * 9))
            } else {
                f.bloom = 0.12
            }
            done = since > 0.32
            if done { f = Frame(depth: 1) }
        } else {
            f = closeFrom
            f.closing = true
            f.jitter = 0
            f.shudder = 0
            f.bloom = 0
            let p = Self.clamp(t / Self.clearDuration)
            f.depth = p < 1 ? whole(Double(closeFrom.depth) * (1 - p)) : 0
            f.head = p < 1 ? 0.8 : 0
            // the cursor: on, off, on, off, then out
            let since = t - Self.clearDuration
            if since > 0 {
                let blink = Int(since / 0.1)
                f.cursor = blink % 2 == 0 && blink < 4 ? CGFloat(1 - since / 0.5) : 0
            }
            done = t >= Self.closeDuration
            if done { f = Frame() }
        }
        frame = f
        onStep?()
        if done { onSettle?(opening) }
        return !done
    }

    func layout(full: NSRect, edge: OverlayEdge, style: PanelStyle) -> PanelTimelineLayout {
        let alongX = edge == .top || edge == .bottom
        let fullDepth = alongX ? full.height : full.width
        lines = max(4, Int(fullDepth / Phosphor.line))
        let depth = max(0, fullDepth * frame.depth)
        var rect: NSRect
        switch edge {
        case .bottom: rect = NSRect(x: full.minX, y: full.minY, width: full.width, height: depth)
        case .top: rect = NSRect(x: full.minX, y: full.maxY - depth, width: full.width, height: depth)
        case .leading: rect = NSRect(x: full.minX, y: full.minY, width: depth, height: full.height)
        case .trailing: rect = NSRect(x: full.maxX - depth, y: full.minY, width: depth, height: full.height)
        }
        let sideways = frame.jitter + frame.shudder
        if alongX { rect.origin.x += sideways } else { rect.origin.y += sideways }
        return PanelTimelineLayout(
            rect: rect,
            style: style,
            squash: false,
            hostAlpha: frame.closing ? 1 : (frame.depth > 0.05 ? 1 : 0),
            glassFade: 1,
            chromeAlpha: 1,
            bloom: frame.bloom,
            bloomColour: Phosphor.green
        )
    }

    func placeLights(rect: CGRect, edge: OverlayEdge) {
        phosphorLights.place(frame, rect: rect, edge: edge)
    }
}

/// The light of a Phosphor panel's printing and clearing: the scan head on
/// the newest raster line, and the cursor left behind.
final class PhosphorPanelLights {
    let layer = CALayer()
    private let head = CAGradientLayer()
    private let cursor = CALayer()

    init() {
        layer.masksToBounds = false
        head.colors = [Phosphor.green.withAlphaComponent(0).cgColor, Phosphor.pale.cgColor, NSColor.white.cgColor,
                       Phosphor.pale.cgColor, Phosphor.green.withAlphaComponent(0).cgColor]
        head.locations = [0, 0.1, 0.5, 0.9, 1]
        head.shadowColor = Phosphor.green.cgColor
        head.shadowRadius = 7
        head.shadowOpacity = 1
        head.shadowOffset = .zero
        head.opacity = 0
        layer.addSublayer(head)

        cursor.backgroundColor = Phosphor.green.cgColor
        cursor.shadowColor = Phosphor.green.cgColor
        cursor.shadowRadius = 6
        cursor.shadowOpacity = 1
        cursor.shadowOffset = .zero
        cursor.opacity = 0
        layer.addSublayer(cursor)
    }

    func place(_ frame: PhosphorPanelMotion.Frame, rect: CGRect, edge: OverlayEdge) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        head.opacity = Float(frame.head)
        if frame.head > 0, rect.width > 0, rect.height > 0 {
            let thickness: CGFloat = 2
            let vertical = edge == .leading || edge == .trailing
            switch edge {
            case .bottom: head.frame = CGRect(x: rect.minX - 6, y: rect.maxY - thickness, width: rect.width + 12, height: thickness)
            case .top: head.frame = CGRect(x: rect.minX - 6, y: rect.minY, width: rect.width + 12, height: thickness)
            case .leading: head.frame = CGRect(x: rect.maxX - thickness, y: rect.minY - 6, width: thickness, height: rect.height + 12)
            case .trailing: head.frame = CGRect(x: rect.minX, y: rect.minY - 6, width: thickness, height: rect.height + 12)
            }
            head.startPoint = vertical ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0, y: 0.5)
            head.endPoint = vertical ? CGPoint(x: 0.5, y: 1) : CGPoint(x: 1, y: 0.5)
            head.shadowPath = CGPath(rect: head.bounds, transform: nil)
        }

        cursor.opacity = Float(frame.cursor)
        if frame.cursor > 0 {
            // at the leading end of the edge it cleared back to
            let size = CGSize(width: 9, height: 15)
            switch edge {
            case .bottom: cursor.frame = CGRect(x: rect.minX + 18, y: rect.minY + 3, width: size.width, height: size.height)
            case .top: cursor.frame = CGRect(x: rect.minX + 18, y: rect.maxY - size.height - 3, width: size.width, height: size.height)
            case .leading: cursor.frame = CGRect(x: rect.minX + 3, y: rect.maxY - 30, width: size.width, height: size.height)
            case .trailing: cursor.frame = CGRect(x: rect.maxX - size.width - 3, y: rect.maxY - 30, width: size.width, height: size.height)
            }
        }
    }

    func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        head.opacity = 0
        cursor.opacity = 0
        CATransaction.commit()
    }
}
