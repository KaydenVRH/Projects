import CoreGraphics
import Foundation

/// The window manager's command line.
///
/// Called directly rather than through `Shell`: a workspace switch waits on it,
/// and starting a login shell alone takes longer than the switch itself.
public enum AeroSpace {
    static let executable: String? = [
        "/opt/homebrew/bin/aerospace",
        "/usr/local/bin/aerospace",
    ].first { FileManager.default.isExecutableFile(atPath: $0) }

    /// Runs `aerospace <arguments>` and returns its trimmed output, or nil
    /// when aerospace isn't installed.
    @discardableResult
    public static func run(_ arguments: [String], timeout: TimeInterval = 2) -> String? {
        guard let executable else { return nil }
        return ProcessRunner.runBounded(executable: executable, arguments: arguments, timeout: timeout)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    struct Workspace: Equatable {
        let name: String
        /// Which display shows it: a 1-based index into `NSScreen.screens`.
        let screen: Int
        let visible: Bool
        let focused: Bool
    }

    static let workspaceFormat =
        "%{workspace}|%{monitor-appkit-nsscreen-screens-id}|%{workspace-is-visible}|%{workspace-is-focused}"

    /// Every workspace, in aerospace's order.
    static func workspaces() -> [Workspace] {
        parseWorkspaces(run(["list-workspaces", "--all", "--format", workspaceFormat]) ?? "")
    }

    static func parseWorkspaces(_ output: String) -> [Workspace] {
        output.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "|", omittingEmptySubsequences: false)
            guard fields.count == 4, !fields[0].isEmpty, let screen = Int(fields[1]) else { return nil }
            return Workspace(name: String(fields[0]), screen: screen,
                             visible: fields[2] == "true", focused: fields[3] == "true")
        }
    }

    /// The windows on a workspace (aerospace's ids are the window server's).
    static func windows(on workspace: String) -> Set<CGWindowID> {
        let output = run(["list-windows", "--workspace", workspace, "--format", "%{window-id}"]) ?? ""
        return Set(output.split(separator: "\n").compactMap { CGWindowID($0) })
    }

    /// The focused window, if there is one.
    static func focusedWindow() -> CGWindowID? {
        run(["list-windows", "--focused", "--format", "%{window-id}"]).flatMap { CGWindowID($0) }
    }

    /// The aerospace command a `kshell workspace` request stands for: a
    /// workspace name, `next` / `prev` (wrapping), or `back-and-forth`.
    public static func command(for request: String) -> [String] {
        switch request {
        case "next", "prev": return ["workspace", "--wrap-around", request]
        case "back-and-forth": return ["workspace-back-and-forth"]
        default: return ["workspace", request]
        }
    }
}

/// A workspace switch the shell is about to animate.
struct WorkspaceMove: Equatable {
    let from: String
    let to: String
    /// The display it happens on: a 1-based index into `NSScreen.screens`.
    let screen: Int
    /// +1 when the new workspace comes in from the right, -1 from the left.
    let direction: Int

    /// What a request will do, judged from aerospace's workspaces before it
    /// runs — or nil when there is nothing to animate: the workspace is
    /// already on screen (switching only moves focus to its display), it is
    /// unknown, or it is the one already focused.
    static func plan(_ request: String, workspaces: [AeroSpace.Workspace], previous: String?) -> WorkspaceMove? {
        guard let focused = workspaces.first(where: \.focused) else { return nil }

        let target: AeroSpace.Workspace?
        var direction: Int?
        switch request {
        case "next", "prev":
            // aerospace steps through the focused display's workspaces.
            let local = workspaces.filter { $0.screen == focused.screen }
            guard local.count > 1, let index = local.firstIndex(of: focused) else { return nil }
            let step = request == "next" ? 1 : -1
            target = local[(index + step + local.count) % local.count]
            direction = step
        case "back-and-forth":
            target = workspaces.first { $0.name == previous }
        default:
            target = workspaces.first { $0.name == request }
        }

        guard let target, !target.visible,
              let from = workspaces.first(where: { $0.visible && $0.screen == target.screen }),
              let fromIndex = workspaces.firstIndex(of: from),
              let toIndex = workspaces.firstIndex(of: target) else { return nil }
        return WorkspaceMove(from: from.name, to: target.name, screen: target.screen,
                             direction: direction ?? (toIndex > fromIndex ? 1 : -1))
    }

    /// Sending the focused window to `target`: it leaves the focused
    /// workspace's display towards where `target` sits (to the right for a
    /// workspace that doesn't exist yet) — or nil for the workspace it is on.
    static func plan(moving target: String, workspaces: [AeroSpace.Workspace]) -> WorkspaceMove? {
        guard let focused = workspaces.first(where: \.focused), target != focused.name,
              let fromIndex = workspaces.firstIndex(of: focused) else { return nil }
        let toIndex = workspaces.firstIndex { $0.name == target }
        return WorkspaceMove(from: focused.name, to: target, screen: focused.screen,
                             direction: toIndex.map { $0 > fromIndex ? 1 : -1 } ?? 1)
    }
}
