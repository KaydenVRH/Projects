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

        let me = ProcessInfo.processInfo.processIdentifier
        // Everything up to and including ordinary windows: not the Dock, the
        // menu bar, notifications — nor the shell's own bar and frame, which
        // stay live over the overlay.
        let above = content.windows.filter {
            $0.windowLayer >= Int(WindowLevel.transition.rawValue)
                || ($0.windowLayer >= 0 && $0.owningApplication?.processID == me)
        }
        let behind = content.windows.filter { $0.windowLayer >= 0 }
        async let backdrop: CGImage? = background ? capture(display, excluding: behind, scale: scale) : nil
        guard let full = await capture(display, excluding: above, scale: scale) else { return nil }

        let bounds = CGRect(origin: .zero, size: display.frame.size)
        let pixels = CGFloat(full.width) / display.frame.width
        let shots: [Shot] = ordinary(content.windows, on: display.frame).compactMap { window in
            let frame = window.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY).intersection(bounds)
            let crop = CGRect(x: frame.minX * pixels, y: frame.minY * pixels,
                              width: frame.width * pixels, height: frame.height * pixels).integral
            guard !frame.isEmpty, let image = full.cropping(to: crop) else { return nil }
            return Shot(id: window.windowID, frame: frame, image: image)
        }
        return Scene(background: await backdrop, windows: shots)
    }

    /// Waits for `windows` to be in place on a display: on screen, mostly
    /// within it, and no longer moving. aerospace returns once it has asked
    /// the apps to move; some take a few frames to do it, and a picture taken
    /// before then misses them.
    static func waitUntilPlaced(_ windows: Set<CGWindowID>, on displayID: CGDirectDisplayID, timeout: TimeInterval = 0.25) {
        guard !windows.isEmpty else { return }
        let display = CGDisplayBounds(displayID)
        let deadline = Date().addingTimeInterval(timeout)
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
            if placed && frames == last { return }
            last = frames
            usleep(4_000)
        }
    }

    /// The windows worth animating, back to front: normal-level windows of
    /// other apps that are mostly on this display. aerospace hides a workspace
    /// by parking its windows in a corner with a sliver still on screen; those
    /// slivers are not windows anyone can see.
    private static func ordinary(_ windows: [SCWindow], on display: CGRect) -> [SCWindow] {
        let me = ProcessInfo.processInfo.processIdentifier
        let candidates = windows.filter { window in
            guard window.windowLayer == 0, window.isOnScreen,
                  window.owningApplication?.processID != me,
                  window.frame.width > 40, window.frame.height > 40 else { return false }
            let visible = window.frame.intersection(display)
            return visible.width * visible.height > 0.5 * window.frame.width * window.frame.height
        }
        // The window server lists windows front to back; ScreenCaptureKit
        // promises no order.
        let order = frontToBack()
        return candidates.sorted { (order[$0.windowID] ?? .max) > (order[$1.windowID] ?? .max) }
    }

    private static func frontToBack() -> [CGWindowID: Int] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        var order: [CGWindowID: Int] = [:]
        for (index, info) in list.enumerated() {
            if let id = info[kCGWindowNumber as String] as? CGWindowID { order[id] = index }
        }
        return order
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
