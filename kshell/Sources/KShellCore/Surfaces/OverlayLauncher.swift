import AppKit
import SwiftUI

/// Manages a themed overlay panel that slides in from a screen edge. Used by
/// the app launcher, the script launcher, and future popups.
final class OverlayLauncher {
    private let viewModel: BarViewModel
    private let edge: OverlayEdge
    private let align: OverlayAlign
    private var margin: CGFloat
    private let preferredSize: (NSScreen) -> NSSize
    private let makeContent: (@escaping () -> Void) -> AnyView

    private var panel: OverlayPanel?
    private var isVisible = false

    /// Called once the panel is up, and once it has gone — for a panel that
    /// polls only while it is on screen.
    var onShow: (() -> Void)?
    var onHide: (() -> Void)?
    /// The margin on a given screen, when it isn't the same everywhere (a
    /// top panel has to clear that screen's bar).
    var marginOn: ((NSScreen) -> CGFloat)?

    init(
        viewModel: BarViewModel,
        edge: OverlayEdge = .bottom,
        align: OverlayAlign = .center,
        margin: CGFloat = 0,
        size: @escaping (NSScreen) -> NSSize,
        content: @escaping (@escaping () -> Void) -> AnyView
    ) {
        self.viewModel = viewModel
        self.edge = edge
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

        isVisible = true
        let overlay = OverlayPanel(
            screen: screen,
            size: preferredSize(screen),
            edge: edge,
            margin: marginOn?(screen) ?? margin,
            align: align,
            appearance: viewModel.appearance,
            style: viewModel.panelStyle(for: edge),
            glass: viewModel.makeGlass,
            content: makeContent { [weak self] in self?.hide() }
        )
        panel = overlay
        overlay.show(animated: animated)
        onShow?()
    }

    func hide(animated: Bool = true) {
        guard isVisible else { return }
        isVisible = false
        let current = panel
        panel = nil
        current?.hide(animated: animated)
        onHide?()
    }
}
