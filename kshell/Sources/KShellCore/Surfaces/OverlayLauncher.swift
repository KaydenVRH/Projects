import AppKit
import SwiftUI

/// The one menu that's open. Opening another closes it first, so two never
/// sit on top of each other fighting over the keyboard. Every launcher and
/// menu goes through `OverlayLauncher`, which reports here; the media centre
/// and the media island, which open their own way, report here too.
enum OpenMenu {
    private static var current: (owner: ObjectIdentifier, close: () -> Void)?

    /// `owner` is opening; whatever else is open closes.
    static func opening(_ owner: AnyObject, close: @escaping () -> Void) {
        let id = ObjectIdentifier(owner)
        if let open = current, open.owner != id {
            current = nil
            open.close()
        }
        current = (id, close)
    }

    /// `owner` has closed.
    static func closed(_ owner: AnyObject) {
        if current?.owner == ObjectIdentifier(owner) { current = nil }
    }
}

/// Manages a themed overlay panel: one that grows out of a screen edge, or a
/// centred menu. Used by every launcher and menu.
final class OverlayLauncher {
    private let viewModel: BarViewModel
    private let edge: OverlayEdge
    private let align: OverlayAlign
    private var margin: CGFloat
    private let preferredSize: (NSScreen) -> NSSize
    private let centered: Bool
    private let makeContent: (@escaping () -> Void) -> AnyView

    private var panel: OverlayPanel?
    private var isVisible = false

    /// Called once the panel is up, and once it has gone — for a panel that
    /// polls only while it is on screen.
    var onShow: (() -> Void)?
    var onHide: (() -> Void)?

    init(
        viewModel: BarViewModel,
        edge: OverlayEdge = .bottom,
        align: OverlayAlign = .center,
        margin: CGFloat = 0,
        /// In the middle of the screen, opening downward, free of the frame.
        centered: Bool = false,
        size: @escaping (NSScreen) -> NSSize,
        content: @escaping (@escaping () -> Void) -> AnyView
    ) {
        self.viewModel = viewModel
        self.centered = centered
        // a centred panel opens downward, the way a page drops into view
        self.edge = centered ? .top : edge
        self.align = align
        self.margin = margin
        self.preferredSize = size
        self.makeContent = content
    }

    func toggle() { visible ? hide() : show() }

    var visible: Bool { isVisible }

    /// The distance between the panel and the screen edge it grows from. The
    /// frame's thickness can change at runtime (`border_toggle`), so this follows.
    func setMargin(_ value: CGFloat) {
        guard value != margin else { return }
        margin = value
        // An open panel was built with the old distance; rebuild it so the glass
        // and the outline still meet the frame.
        if isVisible {
            hide(animated: false)
            show(animated: false)
        }
    }

    func show(animated: Bool = true) {
        guard !isVisible else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first else { return }

        OpenMenu.opening(self) { [weak self] in self?.hide() }
        isVisible = true
        var style = viewModel.panelStyle(for: edge)
        if centered {
            // nothing to meet: free on every side, whatever the theme
            style?.attachment = .none
            style?.filletRadius = 0
        }
        let overlay = OverlayPanel(
            screen: screen,
            size: preferredSize(screen),
            edge: edge,
            margin: margin,
            align: align,
            appearance: viewModel.appearance,
            style: style,
            glass: viewModel.makeGlass,
            centered: centered,
            content: makeContent { [weak self] in self?.hide() }
        )
        panel = overlay
        overlay.show(animated: animated)
        onShow?()
    }

    func hide(animated: Bool = true) {
        guard isVisible else { return }
        isVisible = false
        OpenMenu.closed(self)
        let current = panel
        panel = nil
        current?.hide(animated: animated)
        onHide?()
    }
}

/// The sizes the centred menus share, so they read as one family.
enum MenuSize {
    /// Roughly the bar's height, which the centring leaves room for.
    static let barAllowance: CGFloat = 44

    /// The big two-pane menus: themes, wallpapers, Bluetooth, the calendar.
    static func large(_ screen: NSScreen) -> NSSize {
        NSSize(width: min(screen.frame.width * 0.74, 1140),
               height: min((screen.frame.height - barAllowance) * 0.8, 740))
    }

    /// The single-list menus: launchers, the clipboard, notifications.
    static func medium(_ screen: NSScreen) -> NSSize {
        NSSize(width: min(screen.frame.width * 0.56, 860),
               height: min((screen.frame.height - barAllowance) * 0.72, 640))
    }
}
