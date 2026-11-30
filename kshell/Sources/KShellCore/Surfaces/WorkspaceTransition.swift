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
        cover.uncover()
    }

    /// Switch as `kshell workspace <request>` asks: a workspace name, `next`,
    /// `prev` or `back-and-forth`.
    public func request(_ request: String) {
        let request = request.trimmingCharacters(in: .whitespaces)
        guard !request.isEmpty else { return }
        let previous = previous
        perform(AeroSpace.command(for: request)) {
            guard let move = WorkspaceMove.plan(request, workspaces: AeroSpace.workspaces(), previous: previous)
            else { return nil }
            // What the new workspace holds, to know when it has arrived.
            return Plan(move: move, departing: nil, arriving: AeroSpace.windows(on: move.to))
        }
    }

    /// Send the focused window to another workspace, as `kshell move <name>`
    /// asks: it flies off that way, and the windows it leaves behind grow
    /// into the room.
    public func move(_ target: String) {
        let target = target.trimmingCharacters(in: .whitespaces)
        guard !target.isEmpty else { return }
        perform(["move-node-to-workspace", target]) {
            guard let move = WorkspaceMove.plan(moving: target, workspaces: AeroSpace.workspaces()),
                  let window = AeroSpace.focusedWindow() else { return nil }
            return Plan(move: move, departing: window,
                        arriving: AeroSpace.windows(on: move.from).subtracting([window]))
        }
    }

    /// What a request does, worked out (on the switching queue) before it runs.
    private struct Plan {
        let move: WorkspaceMove
        /// The window sent to another workspace, when that's what this is.
        let departing: CGWindowID?
        /// The windows on screen afterwards, to wait for.
        let arriving: Set<CGWindowID>
    }

    /// Run an aerospace command that changes what a display shows, animated:
    /// `plan` says how, or nil to just run it.
    private func perform(_ command: [String], plan: @escaping () -> Plan?) {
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
        // lwp can lift its wallpaper over the windows: then the desktop keeps
        // moving behind the slide, and needs no picture of its own.
        let live = WallpaperCover.available
        queue.async { [weak self] in
            guard let self else { return }
            // Taking the picture and asking aerospace what the switch will do
            // each take a few dozen milliseconds; side by side they cost one.
            let early = likely.flatMap { likely in
                likely.id.map { id in Pending { await WindowCapture.scene(displayID: id, scale: likely.scale, background: !live) } }
            }
            guard let plan = plan(), screens.indices.contains(plan.move.screen - 1),
                  let displayID = screens[plan.move.screen - 1].id else {
                AeroSpace.run(command)
                return
            }
            let move = plan.move
            let scale = screens[move.screen - 1].scale

            // Before: the windows as they are (and the desktop behind them,
            // when it is still).
            let pending = likely?.id == displayID ? early
                : Pending { await WindowCapture.scene(displayID: displayID, scale: scale, background: !live) }
            guard let before = pending?.value(), live || before.background != nil else {
                AeroSpace.run(command)
                return
            }
            let shown: (overlay: WorkspaceOverlay, origin: CGPoint)? = DispatchQueue.main.sync {
                guard generation == self.generation,
                      let screen = NSScreen.screens.first(where: { $0.displayID == displayID }) else { return nil }
                let overlay = WorkspaceOverlay(screen: screen, scale: scale, scene: before, direction: move.direction,
                                               live: live, departing: plan.departing,
                                               config: self.config, colors: self.colors)
                self.overlay = overlay
                overlay.onFinish = { [weak self, weak overlay] in
                    guard let self else { return }
                    if self.overlay === overlay { self.overlay = nil }
                    self.release()
                }
                if live {
                    overlay.beforeHandOver = { [weak self, weak overlay] fade in
                        guard let self, let overlay else { return fade() }
                        self.queue.async {
                            // A translucent window's glass blurs whatever is
                            // behind the overlay: the wallpaper now, the real
                            // window once the wallpaper is down. Freeze it on
                            // the wallpaper first.
                            if overlay.hasGlass,
                               let behind = Pending({ await WindowCapture.behindOverlay(displayID: displayID, scale: scale) })
                                .value(timeout: 0.2) {
                                DispatchQueue.main.sync { overlay.freezeGlass(on: behind) }
                            }
                            DispatchQueue.main.async {
                                self.release {
                                    // macOS doesn't keep a hidden window's blur
                                    // current: the real one shows its old blur
                                    // for a frame or two. Let it catch up under
                                    // the frozen glass, then fade — the frozen
                                    // glass doesn't see the real window, so the
                                    // two only cross over, and an app that
                                    // reflowed for its new size (a window that
                                    // grew) eases into it rather than jumping.
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { fade() }
                                }
                            }
                        }
                    }
                }
                overlay.begin(holding: live)
                return (overlay, screen.frame.origin)
            }
            guard let (overlay, origin) = shown else {
                AeroSpace.run(command)
                return
            }

            if live {
                // The pictures are over the real windows; now the wallpaper
                // goes over them too, and the pictures can move.
                DispatchQueue.main.sync { self.lift() }
                guard self.cover.cover(origin, backdrop: .black) else {
                    DispatchQueue.main.async { overlay.abandon() }
                    AeroSpace.run(command)
                    return
                }
                DispatchQueue.main.async { overlay.go() }
                // The old windows again, this time without the desktop in
                // them: a translucent one would otherwise carry a still of the
                // wallpaper out with it. Only for one that may be translucent —
                // the switch waits on it.
                let opaque = self.opaque
                if before.windows.contains(where: { !opaque.contains($0.id) }),
                   let matted = Pending({ await WindowCapture.matted(displayID: displayID, scale: scale,
                                                                     cover: self.cover, origin: origin) }).value() {
                    self.learn(matted)
                    DispatchQueue.main.async { overlay.replace(matted.windows) }
                }
            } else {
                // Let the overlay reach the screen before anything moves under it.
                usleep(12_000)
            }

            AeroSpace.run(command)

            // A window sent away leaves the rest to be laid out again: they
            // count as landed once they have moved and stopped, and only
            // where they are now is needed — their pictures carry on.
            if plan.departing != nil {
                let origin = CGDisplayBounds(displayID).origin
                let before = Dictionary(uniqueKeysWithValues: before.windows.map {
                    ($0.id, $0.frame.offsetBy(dx: origin.x, dy: origin.y))
                })
                WindowCapture.waitUntilPlaced(plan.arriving, on: displayID, changedFrom: before)
                let frames = WindowCapture.frames(of: plan.arriving, on: displayID)
                DispatchQueue.main.async { overlay.relayout(frames) }
                return
            }

            // After: the windows aerospace has just put in place, once the
            // slowest of them has landed.
            WindowCapture.waitUntilPlaced(plan.arriving, on: displayID)
            let opaque = self.opaque
            let after = live
                ? Pending { await WindowCapture.matted(displayID: displayID, scale: scale, cover: self.cover,
                                                       origin: origin, opaque: opaque) }.value()
                : Pending { await WindowCapture.scene(displayID: displayID, scale: scale, background: false) }.value()
            if live, let after { self.learn(after) }
            DispatchQueue.main.async {
                guard let after else { return overlay.abandon() }
                overlay.enter(after.windows)
            }
        }
    }

    // MARK: - The lifted wallpaper

    /// Windows matting has found opaque, which don't need it again. The
    /// switching queue's.
    private var opaque: Set<CGWindowID> = []

    private func learn(_ scene: WindowCapture.Scene) {
        for shot in scene.windows where shot.matted {
            if shot.translucent { opaque.remove(shot.id) } else { opaque.insert(shot.id) }
        }
    }

    private let cover = WallpaperCover()
    /// The shell's desktop decoration, lifted over the wallpaper with it, and
    /// the levels to put it back at.
    private var lifted: [(window: NSWindow, level: NSWindow.Level)] = []

    /// Raise the shell's own desktop decoration (the theme's backdrop) to
    /// stay above the wallpaper while it is lifted. Main thread.
    private func lift() {
        guard lifted.isEmpty else { return }
        for window in NSApp.windows where window.isVisible && window is BackdropPanel {
            lifted.append((window, window.level))
            window.level = WindowLevel.coverBackdrop
        }
    }

    /// Put the wallpaper back on the desktop, and the decoration after it —
    /// then `then`. Main thread; does nothing if nothing is lifted.
    private func release(then: (() -> Void)? = nil) {
        guard !lifted.isEmpty || then != nil else { return }
        let lifted = lifted
        self.lifted = []
        // On the switching queue, so it can't overtake the next switch's lift.
        queue.async { [cover] in
            cover.uncover()
            DispatchQueue.main.async {
                for (window, level) in lifted { window.level = level }
                then?()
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
/// in — over the live wallpaper lifted behind it (`live`), or else over a still
/// picture of the desktop.
final class WorkspaceOverlay: NSPanel {
    var onFinish: (() -> Void)?
    /// Once every window has landed, before the overlay fades into the real
    /// ones: given the fade, to run when ready.
    var beforeHandOver: ((@escaping () -> Void) -> Void)?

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
    /// Where the windows' layers start: after the desktop's picture, if any.
    private var base = 0

    /// `departing`: the one window leaving for another workspace, the rest
    /// staying to be laid out again (`relayout`) — or nil when they all go
    /// (a switch).
    init(screen: NSScreen, scale: CGFloat, scene: WindowCapture.Scene, direction: Int, live: Bool,
         departing: CGWindowID? = nil, config: WorkspacesConfig, colors: (exit: NSColor, enter: NSColor)) {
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
        isOpaque = !live
        backgroundColor = live ? .clear : .black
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
        contentView = view

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if !live {
            root.backgroundColor = NSColor.black.cgColor
            let background = CALayer()
            background.frame = view.bounds
            background.contents = scene.background
            background.contentsGravity = .resize
            root.addSublayer(background)
        }
        base = root.sublayers?.count ?? 0

        let order = Self.leadingFirst(scene.windows, direction: self.direction)
        for shot in scene.windows {
            let slide = Slide(shot: shot, in: view.bounds, scale: scale, glow: colors.exit, config: config)
            if let departing {
                // Off towards the workspace it is going to; the rest stay put.
                if shot.id == departing {
                    slide.travel = (0, self.direction * width)
                    slide.departing = true
                }
            } else {
                slide.travel = (0, -self.direction * width)
                slide.delay = Double(order[shot.id] ?? 0) * Self.stagger
            }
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

    /// On screen, over the real windows it pictures; moving at once, or when
    /// told to `go` (once the wallpaper is over the real ones).
    func begin(holding: Bool = false) {
        orderFrontRegardless()
        CATransaction.flush()
        if !holding { go() }
    }

    func go() {
        guard !finished, clock == nil else { return }
        let clock = FrameClock(screen: screen ?? NSScreen.main!) { [weak self] dt in
            self?.step(dt) ?? false
        }
        self.clock = clock
        clock.start()
    }

    /// Better pictures of windows already on their way.
    func replace(_ shots: [WindowCapture.Shot]) {
        guard !finished else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for shot in shots {
            slides.first { $0.id == shot.id }?.show(shot)
        }
        CATransaction.commit()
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
            slide.update(width: width)
            root.insertSublayer(slide.layer, at: UInt32(base))
            slides.append(slide)
        }
        CATransaction.commit()
    }

    /// The windows left behind, laid out again (`frames`, where each is
    /// now): each grows or shrinks from where it was into place.
    func relayout(_ frames: [CGWindowID: CGRect]) {
        guard !finished, !entered else { return }
        entered = true
        for slide in slides where !slide.departing {
            guard let frame = frames[slide.id], frame != slide.home else { continue }
            slide.resize(to: frame)
            slide.delay = elapsed
        }
    }

    private var handingOver = false

    private func handOver() {
        guard !handingOver else { return }
        handingOver = true
        clock?.stop()
        guard let beforeHandOver else { return fade(over: 0.12) }
        beforeHandOver { [weak self] in self?.fade(over: 0.12) }
    }

    var hasGlass: Bool { slides.contains { $0.translucent } }

    /// Stop the translucent windows' glass following what's behind it: show
    /// `behind` (a picture of the display) through it instead.
    func freezeGlass(on behind: CGImage) {
        guard !finished else { return }
        let pixels = CGFloat(behind.width) / root.bounds.width
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for slide in slides where slide.translucent {
            slide.freeze(on: behind, pixels: pixels, display: root.bounds.size)
        }
        CATransaction.commit()
        CATransaction.flush()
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
        guard !finished, !fading, !handingOver else { return false }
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
            let reach = slide.reach
            // Settled by the screen, not the spring: within a couple of points
            // and slow, which the fade out covers. The overlay is a still
            // picture, so every frame it lingers after the windows have landed
            // is a frame of frozen apps — and a spring's tail is long.
            if reach * CGFloat(1 - slide.progress.value) < 2, reach * CGFloat(abs(slide.progress.velocity)) < 120 {
                slide.progress.settle()
            } else {
                moving = true
            }
            slide.update(width: width)
        }
        CATransaction.commit()

        if !entered {
            if elapsed > Self.patience { abandon() }
            return true
        }
        if !moving { handOver() }
        return moving
    }
}

/// One window's picture and where it is going.
private final class Slide {
    let id: CGWindowID
    let layer = CALayer()
    /// Rounds the picture's corners, and crops it when the window shrinks.
    private let clip = CALayer()
    private let picture = CALayer()
    /// The room a window grows into beyond its picture.
    private let room = CAShapeLayer()
    private let shade = CALayer()
    private let ring = CALayer()
    /// A live blur of what's behind, for a translucent window's glass.
    private var glass: CALayer?
    var translucent: Bool { glass != nil }
    /// Where the window was pictured, in the display's points from its top left.
    private let place: CGRect
    /// The display's height, for turning those into layer coordinates.
    private let height: CGFloat
    private let config: WorkspacesConfig
    /// Horizontal offsets from where the window really is: where it sets off
    /// from and where it comes to rest.
    var travel: (from: CGFloat, to: CGFloat) = (0, 0)
    /// Where the layout around it has moved it to: it grows or shrinks there
    /// from `place`.
    private(set) var resized: CGRect?
    /// On its way to another workspace: it shrinks as it goes.
    var departing = false
    var delay: Double = 0
    var progress = SpringValue(0)

    /// Where it ends up.
    var home: CGRect { resized ?? place }

    /// The most it moves, in points: what "close enough" is measured against.
    var reach: CGFloat {
        let slide = abs(travel.to - travel.from)
        guard let resized else { return slide }
        return max(slide, abs(resized.minX - place.minX), abs(resized.minY - place.minY),
                   abs(resized.maxX - place.maxX), abs(resized.maxY - place.maxY))
    }

    /// Roughly a macOS window's corner.
    private static let radius: CGFloat = 16

    init(shot: WindowCapture.Shot, in bounds: CGRect, scale: CGFloat, glow: NSColor, config: WorkspacesConfig) {
        self.id = shot.id
        self.place = shot.frame
        self.height = bounds.height
        self.config = config
        // Shots are measured from the display's top; layers from its bottom.
        // (A layer-hosting view's root ignores `isGeometryFlipped`: set there,
        // every window drew mirrored about the middle — up under the bar by
        // the difference between its top and bottom gaps.)
        layer.frame = CGRect(x: shot.frame.minX, y: bounds.height - shot.frame.maxY,
                             width: shot.frame.width, height: shot.frame.height)

        clip.frame = CGRect(origin: .zero, size: shot.frame.size)
        clip.cornerRadius = Self.radius
        clip.cornerCurve = .continuous
        clip.masksToBounds = true
        picture.frame = clip.bounds
        picture.contentsScale = scale
        picture.contentsGravity = .resize
        clip.addSublayer(room)
        clip.addSublayer(picture)
        layer.addSublayer(clip)
        show(shot)

        // The cut-out stops at the window's edge; this stands in for its
        // shadow. Outside it only, like a real window's: under a translucent
        // window a layer's own shadow showed through and darkened the glass.
        let spread: CGFloat = 48
        shade.frame = CGRect(origin: .zero, size: shot.frame.size).insetBy(dx: -spread, dy: -spread)
        let window = CGPath(roundedRect: CGRect(origin: CGPoint(x: spread, y: spread), size: shot.frame.size),
                            cornerWidth: Self.radius, cornerHeight: Self.radius, transform: nil)
        shade.shadowPath = window
        shade.shadowColor = NSColor.black.cgColor
        shade.shadowOpacity = 0.35
        shade.shadowRadius = 16
        shade.shadowOffset = .zero
        let outside = CAShapeLayer()
        outside.frame = shade.bounds
        let path = CGMutablePath()
        path.addRect(shade.bounds)
        path.addPath(window)
        outside.path = path
        outside.fillRule = .evenOdd
        shade.mask = outside
        layer.insertSublayer(shade, at: 0)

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

    func show(_ shot: WindowCapture.Shot) {
        // Rounded off (`clip`): a picture cut square out of the display leaves
        // the wallpaper that was in its corners behind.
        picture.contents = shot.image
        // Where a growing translucent window opens up past its picture, its own
        // tinted background, not bare glass: half of it was lighter than the rest.
        room.fillColor = shot.translucent ? Matte.background(of: shot.image) : nil
        if shot.translucent, glass == nil, let blur = Self.backdropBlur(radius: config.glassBlur / Self.blurUnits) {
            blur.frame = clip.frame
            blur.cornerRadius = Self.radius
            blur.cornerCurve = .continuous
            blur.masksToBounds = true
            layer.insertSublayer(blur, below: clip)
            glass = blur
        }
    }

    /// Grow or shrink into `frame` (the display's points from its top left),
    /// starting over from where it is.
    ///
    /// The picture isn't captured again — an app reflows its content once it
    /// has its new size, and a terminal caught mid-redraw was blank; the
    /// hand-over covers the reflow. A translucent window's stays pinned to its
    /// top left at its own size, cropped as it shrinks, the room it grows into
    /// opening up as more of its glass; an opaque window's stretches.
    func resize(to frame: CGRect) {
        resized = frame
        progress = SpringValue(0)
        // The stand-in shadow is drawn for one size; the real one comes back
        // with the window.
        shade.isHidden = true
    }

    /// The glass, no longer live: the part of `behind` (a picture of a display
    /// `display` points across, `pixels` to the point) under the window,
    /// blurred as the live glass blurs it. Only once the window has landed.
    func freeze(on behind: CGImage, pixels: CGFloat, display: CGSize) {
        let radius = config.glassBlur / Self.blurUnits
        guard let glass, let filter = Self.gaussian(radius: radius) else { return }
        // A margin past the window's edge, so the blur near it has something
        // to blur in rather than fading to nothing.
        let margin = CGFloat(radius) * 3
        let area = home.insetBy(dx: -margin, dy: -margin).intersection(CGRect(origin: .zero, size: display))
        let crop = CGRect(x: area.minX * pixels, y: area.minY * pixels,
                          width: area.width * pixels, height: area.height * pixels).integral
        guard let image = behind.cropping(to: crop) else { return }
        let still = CALayer()
        // In the window's own layer space, which runs bottom-up.
        still.frame = CGRect(x: area.minX - home.minX, y: home.maxY - area.maxY,
                             width: area.width, height: area.height)
        still.contents = image
        still.contentsGravity = .resize
        still.filters = [filter]
        let frozen = CALayer()
        frozen.frame = glass.frame
        frozen.cornerRadius = Self.radius
        frozen.cornerCurve = .continuous
        frozen.masksToBounds = true
        frozen.addSublayer(still)
        layer.replaceSublayer(glass, with: frozen)
        self.glass = frozen
    }

    /// A Core Animation blur of radius r looks like the window server's
    /// window blur (kitty's `background_blur`) of about 3r: matched by eye
    /// against kitty over the Eclipse wallpaper, still for still.
    private static let blurUnits = 3.0

    /// The window server's live blur of whatever is behind the overlay — the
    /// lifted wallpaper — as `NSVisualEffectView` gets it, minus the tint:
    /// a translucent window's glass, moving with it. From QuartzCore's private
    /// classes, so nil if they ever go.
    private static func backdropBlur(radius: Double) -> CALayer? {
        guard let layerClass = NSClassFromString("CABackdropLayer") as? CALayer.Type,
              let filter = gaussian(radius: radius) else { return nil }
        let blur = layerClass.init()
        blur.setValue(true, forKey: "windowServerAware")
        blur.filters = [filter]
        return blur
    }

    /// The blur the window server's backdrops use, for a layer of our own too.
    private static func gaussian(radius: Double) -> NSObject? {
        guard radius > 0,
              let filterClass = NSClassFromString("CAFilter") as? NSObject.Type,
              let filter = filterClass.perform(NSSelectorFromString("filterWithType:"), with: "gaussianBlur")?
                .takeUnretainedValue() as? NSObject else { return nil }
        filter.setValue(radius, forKey: "inputRadius")
        return filter
    }

    /// Draw the window where its progress has it, on a display `width` wide.
    func update(width: CGFloat) {
        let p = CGFloat(progress.value), v = CGFloat(progress.velocity)
        let span = travel.to - travel.from
        // Speed in screen-widths a second: about 4 at the fastest.
        var pace = span * v / max(width, 1)
        if let resized {
            let now = CGRect(x: place.minX + (resized.minX - place.minX) * p,
                             y: place.minY + (resized.minY - place.minY) * p,
                             width: place.width + (resized.width - place.width) * p,
                             height: place.height + (resized.height - place.height) * p)
            // Layers count up from the bottom; the picture keeps to the top.
            layer.frame = CGRect(x: now.minX, y: height - now.maxY, width: now.width, height: now.height)
            let bounds = CGRect(origin: .zero, size: now.size)
            clip.frame = bounds
            glass?.frame = bounds
            ring.frame = bounds
            // Glass grows as glass; an opaque window has nothing to show in the
            // new room, so its picture stretches instead.
            picture.frame = translucent
                ? CGRect(x: 0, y: now.height - place.height, width: place.width, height: place.height)
                : bounds
            let open = CGMutablePath()
            open.addRect(bounds)
            open.addRect(picture.frame.intersection(bounds))
            room.frame = bounds
            room.path = open
            room.fillRule = .evenOdd
            pace = reach * v / max(width, 1)
        }
        var transform = CATransform3DMakeTranslation(travel.from + span * p, 0, 0)
        if config.slant, resized == nil {
            // Lean into the motion, the top running ahead of the bottom.
            transform.m21 = max(-0.07, min(0.07, pace * 0.016))
        }
        // A little lift off the desktop on the way; a window leaving for
        // another workspace shrinks into the distance.
        var lift = 1 - min(0.035, abs(pace) * 0.009)
        if departing {
            lift *= 1 - 0.3 * p
            layer.opacity = Float(1 - 0.5 * p)
        }
        transform = CATransform3DScale(transform, lift, lift, 1)
        layer.transform = transform
        ring.opacity = config.glow ? Float(min(1, abs(pace) * 0.45)) : 0
    }
}
