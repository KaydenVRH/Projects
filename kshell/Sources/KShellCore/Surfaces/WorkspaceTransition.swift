import AppKit
import QuartzCore

/// Animated workspace switches over aerospace.
///
/// aerospace switches a workspace by teleporting windows: the old ones to a
/// corner, the new ones into place, all in one frame. The shell covers the
/// display with a picture of it first, has aerospace switch underneath, takes a
/// picture of the result, and slides one set of windows out and the other in
/// over the unchanged wallpaper. When the overlay goes the real windows are
/// exactly where the last frame drew them.
///
/// Anything that can't be animated — no Screen Recording permission, a
/// workspace that is already on screen, Reduce Motion — just switches.
public final class WorkspaceTransition {
    private var config: WorkspacesConfig
    private var colors: (exit: NSColor, enter: NSColor)
    /// aerospace commands run one at a time in the order they were asked for,
    /// so a quick alt-1 alt-2 always ends on 2.
    private let queue = DispatchQueue(label: "kshell.workspace", qos: .userInteractive)
    /// Bumped by every request; a request that has been overtaken stops
    /// animating and only switches.
    private var generation = 0
    private var overlay: WorkspaceOverlay?
    /// The last two focused workspaces, for `back-and-forth`.
    private var focused: String?
    private var previous: String?
    private var token: NSObjectProtocol?

    public init(config: WorkspacesConfig, theme: Theme) {
        self.config = config
        self.colors = Self.colors(theme)
    }

    public func update(config: WorkspacesConfig, theme: Theme) {
        self.config = config
        self.colors = Self.colors(theme)
    }

    private static func colors(_ theme: Theme) -> (exit: NSColor, enter: NSColor) {
        (theme.highlight?.nsColor ?? .systemTeal, theme.accent?.nsColor ?? .systemPink)
    }

    public func start() {
        guard token == nil else { return }
        token = EventBus.observe("aerospace_workspace_change") { [weak self] payload in
            guard let self else { return }
            let name = payload.split(separator: "=").last.map(String.init) ?? payload
            guard !name.isEmpty, name != self.focused else { return }
            self.previous = self.focused
            self.focused = name
        }
    }

    public func stop() {
        if let token { EventBus.unobserve(token) }
        token = nil
        overlay?.finishNow()
        overlay = nil
    }

    /// Switch as `kshell workspace <request>` asks: a workspace name, `next`,
    /// `prev` or `back-and-forth`.
    public func request(_ request: String) {
        let request = request.trimmingCharacters(in: .whitespaces)
        guard !request.isEmpty else { return }
        let command = AeroSpace.command(for: request)

        generation += 1
        let generation = generation
        // A switch in the middle of another cuts the first one short: the
        // real windows under it are already where it was heading.
        overlay?.finishNow()
        overlay = nil

        guard config.animated, !Motion.reduced, WindowCapture.authorised() else {
            queue.async { AeroSpace.run(command) }
            return
        }

        let screens = NSScreen.screens.map { (id: $0.displayID, scale: $0.backingScaleFactor) }
        // The display the switch will most likely happen on: the focused one.
        let likely = NSScreen.main.map { (id: $0.displayID, scale: $0.backingScaleFactor) }
        let previous = previous
        queue.async { [weak self] in
            guard let self else { return }
            // Taking the picture and asking aerospace what the switch will do
            // each take a few dozen milliseconds; side by side they cost one.
            let early = likely.flatMap { likely in
                likely.id.map { id in Pending { await WindowCapture.scene(displayID: id, scale: likely.scale, background: true) } }
            }
            let move = WorkspaceMove.plan(request, workspaces: AeroSpace.workspaces(), previous: previous)
            guard let move, screens.indices.contains(move.screen - 1),
                  let displayID = screens[move.screen - 1].id else {
                AeroSpace.run(command)
                return
            }
            let scale = screens[move.screen - 1].scale

            // What the new workspace holds, to know when it has arrived.
            let arriving = AeroSpace.windows(on: move.to)

            // Before: the windows as they are, and the desktop behind them.
            let pending = likely?.id == displayID ? early
                : Pending { await WindowCapture.scene(displayID: displayID, scale: scale, background: true) }
            guard let before = pending?.value(), before.background != nil else {
                AeroSpace.run(command)
                return
            }
            let overlay: WorkspaceOverlay? = DispatchQueue.main.sync {
                guard generation == self.generation,
                      let screen = NSScreen.screens.first(where: { $0.displayID == displayID }) else { return nil }
                let overlay = WorkspaceOverlay(screen: screen, scale: scale, scene: before,
                                               direction: move.direction, config: self.config, colors: self.colors)
                self.overlay = overlay
                overlay.onFinish = { [weak self, weak overlay] in
                    if let self, self.overlay === overlay { self.overlay = nil }
                }
                overlay.begin()
                return overlay
            }
            // Let the overlay reach the screen before anything moves under it.
            if overlay != nil { usleep(12_000) }

            AeroSpace.run(command)
            guard let overlay else { return }

            // After: the windows aerospace has just put in place, once the
            // slowest of them has landed.
            WindowCapture.waitUntilPlaced(arriving, on: displayID)
            let after = Pending { await WindowCapture.scene(displayID: displayID, scale: scale, background: false) }.value()
            DispatchQueue.main.async {
                if let after { overlay.enter(after.windows) } else { overlay.abandon() }
            }
        }
    }

    /// Async work started now and waited on from the switching queue, which
    /// has to hold its place in line until the switch is done.
    private final class Pending<T>: @unchecked Sendable {
        private var result: T?
        private let done = DispatchSemaphore(value: 0)

        init(_ work: @escaping () async -> T?) {
            Task.detached(priority: .userInitiated) { [self] in
                result = await work()
                done.signal()
            }
        }

        /// The result, or nil when it isn't ready in time.
        func value(timeout: TimeInterval = 0.6) -> T? {
            guard done.wait(timeout: .now() + timeout) == .success else { return nil }
            return result
        }
    }
}

/// One display's worth of windows sliding: the old workspace out, the new one
/// in, over a still picture of the desktop.
final class WorkspaceOverlay: NSPanel {
    var onFinish: (() -> Void)?

    private let root = CALayer()
    private let width: CGFloat
    private let scale: CGFloat
    private let direction: CGFloat
    private let config: WorkspacesConfig
    private let colors: (exit: NSColor, enter: NSColor)
    private var slides: [Slide] = []
    private var clock: FrameClock?
    private var elapsed: Double = 0
    /// Whether the new workspace's windows have arrived.
    private var entered = false
    private var finished = false
    private var fading = false

    init(screen: NSScreen, scale: CGFloat, scene: WindowCapture.Scene, direction: Int,
         config: WorkspacesConfig, colors: (exit: NSColor, enter: NSColor)) {
        self.width = screen.frame.width
        self.scale = scale
        self.direction = CGFloat(direction)
        self.config = config
        self.colors = colors
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        // Over every ordinary window, under the bar and the frame — which stay
        // live on top, and were left out of the pictures.
        level = WindowLevel.transition
        isOpaque = true
        backgroundColor = .black
        hasShadow = false
        ignoresMouseEvents = true
        isMovable = false
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        // Layer-hosting: the view draws nothing of its own.
        view.layer = root
        view.wantsLayer = true
        root.contentsScale = scale
        root.backgroundColor = NSColor.black.cgColor
        contentView = view

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let background = CALayer()
        background.frame = view.bounds
        background.contents = scene.background
        background.contentsGravity = .resize
        root.addSublayer(background)

        let order = Self.leadingFirst(scene.windows, direction: self.direction)
        for shot in scene.windows {
            let slide = Slide(shot: shot, in: view.bounds, scale: scale, glow: colors.exit, config: config)
            slide.travel = (0, -self.direction * width)
            slide.delay = Double(order[shot.id] ?? 0) * Self.stagger
            root.addSublayer(slide.layer)
            slides.append(slide)
        }
        CATransaction.commit()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Seconds between one window setting off and the next.
    private static let stagger = 0.022
    /// How long the new workspace's pictures may take before the overlay gives
    /// up and simply reveals the switch.
    private static let patience = 1.0

    /// Windows nearest the side they leave by go first, so the set peels away
    /// rather than moving as a slab.
    private static func leadingFirst(_ shots: [WindowCapture.Shot], direction: CGFloat) -> [CGWindowID: Int] {
        let sorted = shots.sorted { direction > 0 ? $0.frame.minX < $1.frame.minX : $0.frame.maxX > $1.frame.maxX }
        return Dictionary(uniqueKeysWithValues: sorted.enumerated().map { ($1.id, $0) })
    }

    func begin() {
        orderFrontRegardless()
        CATransaction.flush()
        let clock = FrameClock(screen: screen ?? NSScreen.main!) { [weak self] dt in
            self?.step(dt) ?? false
        }
        self.clock = clock
        clock.start()
    }

    /// The new workspace's windows: in from the side the old ones left by,
    /// beneath any still on their way out.
    func enter(_ shots: [WindowCapture.Shot]) {
        guard !finished, !entered else { return }
        entered = true
        let order = Self.leadingFirst(shots, direction: direction)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for shot in shots {
            let slide = Slide(shot: shot, in: root.bounds, scale: scale, glow: colors.enter, config: config)
            slide.travel = (direction * width, 0)
            slide.delay = elapsed + Double(order[shot.id] ?? 0) * Self.stagger
            slide.apply(offset: direction * width, speed: 0, width: width)
            root.insertSublayer(slide.layer, at: 1)
            slides.append(slide)
        }
        CATransaction.commit()
    }

    /// No picture of the new workspace: fade to the real thing.
    func abandon() {
        fade(over: 0.14)
    }

    /// Hand over to the real windows. A fade rather than a cut: an app that
    /// redraws as it comes back on screen (a terminal repainting its status
    /// line) would otherwise jump the moment the picture goes.
    private func fade(over duration: TimeInterval) {
        guard !finished, !fading else { return }
        fading = true
        clock?.stop()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in self?.finishNow() })
    }

    func finishNow() {
        guard !finished else { return }
        finished = true
        clock?.stop()
        clock = nil
        orderOut(nil)
        slides.removeAll()
        root.sublayers = nil
        onFinish?()
    }

    private func step(_ dt: Double) -> Bool {
        guard !finished, !fading else { return false }
        elapsed += dt
        // Damped enough to overshoot by under a point: a window that swung past
        // its place would have to creep back before the hand-over, or jump.
        let spring = Spring(response: config.duration, damping: 0.92)
        var moving = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for slide in slides {
            guard elapsed >= slide.delay else {
                moving = true
                continue
            }
            slide.progress.target = 1
            slide.progress.advance(by: dt, spring: spring)
            let span = slide.travel.to - slide.travel.from
            // Settled by the screen, not the spring: within a couple of points
            // and slow, which the fade out covers. The overlay is a still
            // picture, so every frame it lingers after the windows have landed
            // is a frame of frozen apps — and a spring's tail is long.
            if abs(span * CGFloat(1 - slide.progress.value)) < 2, abs(span * CGFloat(slide.progress.velocity)) < 120 {
                slide.progress.settle()
            } else {
                moving = true
            }
            slide.apply(offset: slide.travel.from + span * CGFloat(slide.progress.value),
                        speed: span * CGFloat(slide.progress.velocity), width: width)
        }
        CATransaction.commit()

        if !entered {
            if elapsed > Self.patience { abandon() }
            return true
        }
        if !moving { fade(over: 0.12) }
        return moving
    }
}

/// One window's picture and where it is going.
private final class Slide {
    let layer = CALayer()
    private let ring = CALayer()
    private let config: WorkspacesConfig
    /// Horizontal offsets from where the window really is: where it sets off
    /// from and where it comes to rest.
    var travel: (from: CGFloat, to: CGFloat) = (0, 0)
    var delay: Double = 0
    var progress = SpringValue(0)

    /// Roughly a macOS window's corner.
    private static let radius: CGFloat = 16

    init(shot: WindowCapture.Shot, in bounds: CGRect, scale: CGFloat, glow: NSColor, config: WorkspacesConfig) {
        self.config = config
        // Shots are measured from the display's top; layers from its bottom.
        // (A layer-hosting view's root ignores `isGeometryFlipped`: set there,
        // every window drew mirrored about the middle — up under the bar by
        // the difference between its top and bottom gaps.)
        layer.frame = CGRect(x: shot.frame.minX, y: bounds.height - shot.frame.maxY,
                             width: shot.frame.width, height: shot.frame.height)

        // The picture is cut square out of the display; rounding it off leaves
        // the wallpaper that was in its corners behind.
        let picture = CALayer()
        picture.frame = CGRect(origin: .zero, size: shot.frame.size)
        picture.contents = shot.image
        picture.contentsScale = scale
        picture.contentsGravity = .resize
        picture.cornerRadius = Self.radius
        picture.cornerCurve = .continuous
        picture.masksToBounds = true
        layer.addSublayer(picture)

        // The cut-out stops at the window's edge; this stands in for its shadow.
        let path = CGPath(roundedRect: CGRect(origin: .zero, size: shot.frame.size),
                          cornerWidth: Self.radius, cornerHeight: Self.radius, transform: nil)
        layer.shadowPath = path
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 16
        layer.shadowOffset = .zero

        // A neon edge that lights up with speed and is gone at rest.
        ring.frame = CGRect(origin: .zero, size: shot.frame.size)
        ring.cornerRadius = Self.radius
        ring.cornerCurve = .continuous
        ring.borderWidth = 1.5
        ring.borderColor = glow.cgColor
        ring.shadowColor = glow.cgColor
        ring.shadowRadius = 14
        ring.shadowOpacity = 1
        ring.shadowOffset = .zero
        ring.opacity = 0
        layer.addSublayer(ring)
    }

    /// Place the window `offset` points along, moving at `speed` points a
    /// second across a display `width` wide.
    func apply(offset: CGFloat, speed: CGFloat, width: CGFloat) {
        // Speed in screen-widths a second: about 4 at the fastest.
        let pace = speed / max(width, 1)
        var transform = CATransform3DMakeTranslation(offset, 0, 0)
        if config.slant {
            // Lean into the motion, the top running ahead of the bottom.
            transform.m21 = max(-0.07, min(0.07, pace * 0.016))
        }
        // A little lift off the desktop on the way.
        let lift = 1 - min(0.035, abs(pace) * 0.009)
        transform = CATransform3DScale(transform, lift, lift, 1)
        layer.transform = transform
        ring.opacity = config.glow ? Float(min(1, abs(pace) * 0.45)) : 0
    }
}
