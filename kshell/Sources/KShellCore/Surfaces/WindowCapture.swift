import AppKit
import ScreenCaptureKit

/// Pictures of what a display shows, so the shell can animate windows it has
/// no way to move smoothly itself.
///
/// macOS gives no other app the compositor: a window manager can only place
/// windows, and they jump. What moves instead is a picture of each window on a
/// shell overlay, while the real ones are rearranged underneath it.
enum WindowCapture {
    /// One window, as it was when captured.
    struct Shot {
        let id: CGWindowID
        /// In the display's own points, top-left origin.
        let frame: CGRect
        let image: CGImage
        /// Separated from what was behind it (`Matte`), with real alpha —
        /// rather than cut square out of the display.
        var matted = false
        /// See-through across a good part of itself, like a terminal with a
        /// translucent background.
        var translucent = false
    }

    /// A display's desktop and the ordinary windows on it, back to front.
    struct Scene {
        let background: CGImage?
        let windows: [Shot]
    }

    /// Whether the shell may capture the screen. Asks macOS once per run when
    /// it may not — the prompt sends the user to System Settings.
    static func authorised() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        if !asked {
            asked = true
            CGRequestScreenCaptureAccess()
        }
        return false
    }

    private static var asked = false

    /// The ordinary windows on a display (and, with `background`, everything
    /// behind them: wallpaper, desktop icons, the theme's backdrop).
    ///
    /// Each window is cut out of one picture of the whole display rather than
    /// captured on its own: alone, a translucent window comes out without the
    /// blur behind it — a terminal's dark glass turned flat grey. Cut from the
    /// display it looks exactly as it did. Tiled windows don't overlap, so a
    /// cut-out is the whole window.
    static func scene(displayID: CGDirectDisplayID, scale: CGFloat, background: Bool) async -> Scene? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }

        // Everything up to and including ordinary windows: not the Dock, the
        // menu bar, notifications — nor the shell's own bar and frame, which
        // stay live over the overlay.
        let above = covering(content.windows)
        let behind = content.windows.filter { $0.windowLayer >= 0 }
        async let backdrop: CGImage? = background ? capture(display, excluding: behind, scale: scale) : nil
        guard let full = await capture(display, excluding: above, scale: scale) else { return nil }

        let pixels = CGFloat(full.width) / display.frame.width
        let shots: [Shot] = ordinary(content.windows, on: display.frame).compactMap { window, frame in
            let crop = CGRect(x: frame.minX * pixels, y: frame.minY * pixels,
                              width: frame.width * pixels, height: frame.height * pixels).integral
            guard !frame.isEmpty, let image = full.cropping(to: crop) else { return nil }
            return Shot(id: window.windowID, frame: frame, image: image)
        }
        return Scene(background: await backdrop, windows: shots)
    }

    /// Everything that isn't an ordinary window or the desktop: the Dock, the
    /// menu bar, notifications, a lifted wallpaper — and the shell's own bar
    /// and frame, which stay live over the overlay.
    private static func covering(_ windows: [SCWindow]) -> [SCWindow] {
        let me = ProcessInfo.processInfo.processIdentifier
        return windows.filter {
            $0.windowLayer >= Int(WindowLevel.cover.rawValue)
                || ($0.windowLayer >= 0 && $0.owningApplication?.processID == me)
        }
    }

    /// The ordinary windows on a display, each separated from the desktop —
    /// with the wallpaper lifted over them by `cover`, which this switches
    /// between a black backdrop and a white one underneath (see `Matte`).
    /// Waits on lwp: run it off the main thread.
    ///
    /// Windows in `opaque` are known not to be see-through: when there are only
    /// those, one capture over black does — a cut-out rounded at the corners,
    /// as `scene` makes, where the corners hide black instead of a wallpaper.
    static func matted(displayID: CGDirectDisplayID, scale: CGFloat, cover: WallpaperCover,
                       origin: CGPoint, opaque: Set<CGWindowID> = []) async -> Scene? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
        let above = covering(content.windows)
        let windows = ordinary(content.windows, on: display.frame)
        let bounds = CGRect(origin: .zero, size: display.frame.size)
        let frames = windows.map(\.frame)

        // A spot no window covers, to check the backdrop has really changed
        // before trusting a capture: lwp swaps it a frame or so after it says.
        let probe = [CGPoint(x: bounds.midX, y: 4), CGPoint(x: 4, y: bounds.midY), CGPoint(x: bounds.maxX - 4, y: bounds.midY),
                     CGPoint(x: bounds.midX, y: bounds.maxY - 4)]
            .first { point in !frames.contains { $0.contains(point) } }

        // Pure black and pure white only: a dark wallpaper passed for black,
        // and a stale capture of it — the window composited over the
        // wallpaper — came out as an opaque window with the moon in it.
        func shot(_ backdrop: WallpaperCover.Backdrop) async -> CGImage? {
            guard cover.cover(origin, backdrop: backdrop) else { return nil }
            for _ in 0..<8 {
                guard let image = await capture(display, excluding: above, scale: scale) else { return nil }
                guard let probe, let level = brightness(of: image, at: probe, in: bounds) else { return image }
                if backdrop == .black ? level < 0.005 : level > 0.995 { return image }
                usleep(10_000)
            }
            return nil
        }
        let pixels = CGFloat(display.width) * scale / display.frame.width
        func rect(_ frame: CGRect) -> CGRect {
            CGRect(x: frame.minX * pixels, y: frame.minY * pixels, width: frame.width * pixels, height: frame.height * pixels)
        }

        guard windows.contains(where: { !opaque.contains($0.window.windowID) }) else {
            guard let black = await shot(.black) else { return nil }
            let shots: [Shot] = windows.compactMap { window, frame in
                guard !frame.isEmpty, let image = black.cropping(to: rect(frame).integral) else { return nil }
                return Shot(id: window.windowID, frame: frame, image: image)
            }
            return Scene(background: nil, windows: shots)
        }

        // Whichever backdrop is up already first: changing it costs a frame
        // or two. (It stays up until the wallpaper comes down — lwp takes it
        // away first then — since hiding it and showing it again cost more.)
        var black: CGImage?, white: CGImage?
        if cover.backdrop == .white {
            white = await shot(.white)
            black = await shot(.black)
        } else {
            black = await shot(.black)
            white = await shot(.white)
        }
        guard let black, let white else { return nil }

        let shots: [Shot] = windows.compactMap { window, frame in
            guard !frame.isEmpty else { return nil }
            guard let matte = Matte.extract(black: black, white: white, rect: rect(frame)) else { return nil }
            return Shot(id: window.windowID, frame: frame, image: matte.image,
                        matted: true, translucent: matte.translucent)
        }
        return Scene(background: nil, windows: shots)
    }

    /// What shows behind a transition overlay: the lifted wallpaper and the
    /// shell's decoration over it.
    static func behindOverlay(displayID: CGDirectDisplayID, scale: CGFloat) async -> CGImage? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
        let over = content.windows.filter { $0.windowLayer >= Int(WindowLevel.transition.rawValue) }
        return await capture(display, excluding: over, scale: scale)
    }

    /// 0…1 at a point (in the display's points, top-left origin).
    private static func brightness(of image: CGImage, at point: CGPoint, in bounds: CGRect) -> CGFloat? {
        let scale = CGFloat(image.width) / bounds.width
        let pixel = CGRect(x: (point.x * scale).rounded(.down), y: (point.y * scale).rounded(.down), width: 1, height: 1)
        guard let one = image.cropping(to: pixel) else { return nil }
        var rgba = [UInt8](repeating: 0, count: 4)
        let drawn: Bool = rgba.withUnsafeMutableBytes { raw in
            guard let context = CGContext(data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                          bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        return drawn ? CGFloat(Int(rgba[0]) + Int(rgba[1]) + Int(rgba[2])) / (3 * 255) : nil
    }

    /// Where `windows` are on a display, in its points from its top left.
    static func frames(of windows: Set<CGWindowID>, on displayID: CGDirectDisplayID) -> [CGWindowID: CGRect] {
        let display = CGDisplayBounds(displayID)
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        var frames: [CGWindowID: CGRect] = [:]
        for info in list {
            guard let id = info[kCGWindowNumber as String] as? CGWindowID, windows.contains(id),
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
            frames[id] = frame.offsetBy(dx: -display.minX, dy: -display.minY)
        }
        return frames
    }

    /// Waits for `windows` to be in place on a display: on screen, mostly
    /// within it, and no longer moving. aerospace returns once it has asked
    /// the apps to move; some take a few frames to do it, and a picture taken
    /// before then misses them.
    ///
    /// `changedFrom`: where they were before, for windows that were on screen
    /// already and are only being laid out again — they count as placed once
    /// one of them has moved (or a little while has passed: a floating window
    /// leaving changes nothing).
    static func waitUntilPlaced(_ windows: Set<CGWindowID>, on displayID: CGDirectDisplayID,
                                changedFrom before: [CGWindowID: CGRect] = [:], timeout: TimeInterval = 0.25) {
        guard !windows.isEmpty else { return }
        let display = CGDisplayBounds(displayID)
        let deadline = Date().addingTimeInterval(timeout)
        let patience = Date().addingTimeInterval(0.12)
        var last: [CGWindowID: CGRect] = [:]
        while Date() < deadline {
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
            var frames: [CGWindowID: CGRect] = [:]
            for info in list {
                guard let id = info[kCGWindowNumber as String] as? CGWindowID, windows.contains(id),
                      let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                      let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
                frames[id] = frame
            }
            let placed = windows.allSatisfy { id in
                guard let frame = frames[id] else { return false }
                let visible = frame.intersection(display)
                return visible.width * visible.height > 0.5 * frame.width * frame.height
            }
            let moved = before.isEmpty || Date() > patience
                || frames.contains { id, frame in before[id].map { $0 != frame } ?? false }
            if placed && moved && frames == last { return }
            last = frames
            usleep(4_000)
        }
    }

    /// The windows worth animating, back to front, each with where the window
    /// server says it is (in the display's points, top-left origin): normal-
    /// level windows of other apps that are mostly on this display. aerospace
    /// hides a workspace by parking its windows in a corner with a sliver still
    /// on screen; those slivers are not windows anyone can see.
    ///
    /// The window server, not ScreenCaptureKit, for where: right after a
    /// switch ScreenCaptureKit still had a parked window full-screen, and the
    /// window that was really there was cut out under its name.
    private static func ordinary(_ windows: [SCWindow], on display: CGRect) -> [(window: SCWindow, frame: CGRect)] {
        let me = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        // Front to back, as the window server lists them.
        var placed: [CGWindowID: (order: Int, frame: CGRect)] = [:]
        for (index, info) in list.enumerated() {
            guard let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { continue }
            placed[id] = (index, frame)
        }
        let bounds = CGRect(origin: .zero, size: display.size)
        return windows.compactMap { window -> (window: SCWindow, frame: CGRect, order: Int)? in
            guard window.windowLayer == 0, window.owningApplication?.processID != me,
                  let (order, frame) = placed[window.windowID],
                  frame.width > 40, frame.height > 40 else { return nil }
            let visible = frame.intersection(display)
            guard visible.width * visible.height > 0.5 * frame.width * frame.height else { return nil }
            return (window, frame.offsetBy(dx: -display.minX, dy: -display.minY).intersection(bounds), order)
        }
        .sorted { $0.order > $1.order }
        .map { ($0.window, $0.frame) }
    }

    private static func capture(_ display: SCDisplay, excluding windows: [SCWindow], scale: CGFloat) async -> CGImage? {
        let filter = SCContentFilter(display: display, excludingWindows: windows)
        let config = SCStreamConfiguration()
        config.width = Int(CGFloat(display.width) * scale)
        config.height = Int(CGFloat(display.height) * scale)
        config.showsCursor = false
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
