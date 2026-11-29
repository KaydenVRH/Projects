import AppKit
import SwiftUI

/// A conversation with Claude Code that keeps going.
///
/// One headless `claude` process (`-p` with stream-json in and out) carries
/// the conversation, started on the first message and kept alive while the
/// shell runs, so the menu opening and closing never starts anything new. Its
/// session id is saved, so after a restart the same conversation is resumed
/// (`--resume`) and its history read back from Claude Code's own transcript.
/// ⌃N starts a fresh conversation, on purpose.
final class ClaudeSession: ObservableObject {
    static let shared = ClaudeSession()

    enum Role { case user, assistant, tool, note }

    struct Entry: Identifiable, Equatable {
        let id: String
        let role: Role
        var text: String
        /// For a tool: what it was given, in a line.
        var detail: String = ""
        var running = false
        var failed = false
    }

    @Published private(set) var entries: [Entry] = []
    @Published private(set) var busy = false
    @Published private(set) var status = "ready"
    @Published private(set) var model: String?
    @Published private(set) var sessionID: String

    /// Where the conversation runs, and so which project's sessions it is
    /// filed with.
    let directory = FileManager.default.homeDirectoryForCurrentUser
    private let stateFile: URL
    private var process: Process?
    private var input: FileHandle?
    private var pending = Data()
    /// The text block being streamed into, by stream index.
    private var streaming: [Int: String] = [:]
    private let parser = DispatchQueue(label: "kshell.claude-session")

    private init() {
        let state = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/state/kshell")
        try? FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        stateFile = state.appendingPathComponent("claude-session")
        let saved = (try? String(contentsOf: stateFile, encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        sessionID = saved.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString.lowercased()
        try? sessionID.write(to: stateFile, atomically: true, encoding: .utf8)
        loadHistory()
    }

    // MARK: talking

    func send(_ text: String) {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        entries.append(Entry(id: UUID().uuidString, role: .user, text: message))
        ensureRunning()
        let line: [String: Any] = ["type": "user", "message": ["role": "user", "content": message]]
        guard let data = try? JSONSerialization.data(withJSONObject: line), let input else {
            note("Couldn't reach Claude Code.")
            return
        }
        input.write(data + Data("\n".utf8))
        busy = true
        status = "thinking…"
    }

    /// Stop the turn in progress. The process goes with it; the conversation
    /// doesn't — the next message resumes it.
    func interrupt() {
        guard busy, let process else { return }
        process.interrupt()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak process] in
            if process?.isRunning == true { process?.terminate() }
        }
        finishTurn()
        note("Stopped.")
    }

    /// Put this conversation away and start a new one.
    func startOver() {
        process?.terminate()
        process = nil
        input = nil
        sessionID = UUID().uuidString.lowercased()
        try? sessionID.write(to: stateFile, atomically: true, encoding: .utf8)
        entries = []
        streaming = [:]
        finishTurn()
    }

    func stop() {
        process?.terminate()
        process = nil
        input = nil
    }

    // MARK: the process

    private var transcript: URL {
        // Claude Code files a session under its directory, with every
        // character that isn't a letter or a digit turned into a dash
        let key = String(directory.path.map { $0.isLetter || $0.isNumber ? $0 : "-" })
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects/\(key)/\(sessionID).jsonl")
    }

    private func ensureRunning() {
        if let process, process.isRunning { return }
        let resume = FileManager.default.fileExists(atPath: transcript.path)
        let flags = [
            "-p", "--input-format", "stream-json", "--output-format", "stream-json",
            "--include-partial-messages", "--verbose", "--permission-mode", "auto",
            resume ? "--resume" : "--session-id", sessionID,
        ].map(Shell.quote).joined(separator: " ")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // a login shell, for the PATH and environment a terminal would have
        process.arguments = ["-lc", "exec claude \(flags)"]
        process.currentDirectoryURL = directory
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle(forWritingAtPath: "/dev/null")
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            self?.parser.async { self?.consume(data) }
        }
        process.terminationHandler = { [weak self] ended in
            DispatchQueue.main.async {
                guard let self, self.process === ended else { return }
                self.process = nil
                self.input = nil
                if self.busy {
                    self.finishTurn()
                    self.note("Claude Code stopped. The next message picks the conversation up again.")
                }
            }
        }
        do {
            try process.run()
        } catch {
            note("Couldn't start claude: \(error.localizedDescription)")
            return
        }
        self.process = process
        input = stdin.fileHandleForWriting
        status = "starting…"
    }

    /// Whole lines out of the stream, as they arrive.
    private func consume(_ data: Data) {
        pending.append(data)
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending.subdata(in: pending.startIndex..<newline)
            pending.removeSubrange(pending.startIndex...newline)
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            DispatchQueue.main.async { [weak self] in self?.handle(object) }
        }
    }

    private func handle(_ event: [String: Any]) {
        // what a subagent says stays inside its tool call
        if event["parent_tool_use_id"] is String { return }
        switch event["type"] as? String {
        case "system":
            if event["subtype"] as? String == "init" {
                model = event["model"] as? String
                if let id = event["session_id"] as? String, id != sessionID {
                    sessionID = id
                    try? id.write(to: stateFile, atomically: true, encoding: .utf8)
                }
                if busy { status = "thinking…" }
            }
        case "stream_event":
            guard let inner = event["event"] as? [String: Any] else { return }
            let index = inner["index"] as? Int ?? 0
            switch inner["type"] as? String {
            case "content_block_start":
                let block = inner["content_block"] as? [String: Any]
                if block?["type"] as? String == "text" {
                    let id = UUID().uuidString
                    streaming[index] = id
                    entries.append(Entry(id: id, role: .assistant, text: ""))
                    status = "writing…"
                } else if block?["type"] as? String == "tool_use", let id = block?["id"] as? String {
                    let name = block?["name"] as? String ?? "tool"
                    entries.append(Entry(id: id, role: .tool, text: name, running: true))
                    status = "using \(name)…"
                }
            case "content_block_delta":
                let delta = inner["delta"] as? [String: Any]
                guard delta?["type"] as? String == "text_delta", let text = delta?["text"] as? String,
                      let id = streaming[index], let at = entries.lastIndex(where: { $0.id == id }) else { return }
                entries[at].text += text
            case "message_stop":
                streaming = [:]
            default:
                break
            }
        case "assistant":
            // the whole message: the tools' inputs are complete now
            let content = (event["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            for block in content where block["type"] as? String == "tool_use" {
                guard let id = block["id"] as? String, let at = entries.lastIndex(where: { $0.id == id }) else { continue }
                entries[at].detail = Self.summary(of: block["input"] as? [String: Any] ?? [:])
            }
        case "user":
            let content = (event["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            for block in content where block["type"] as? String == "tool_result" {
                guard let id = block["tool_use_id"] as? String, let at = entries.lastIndex(where: { $0.id == id }) else { continue }
                entries[at].running = false
                entries[at].failed = block["is_error"] as? Bool ?? false
                status = "thinking…"
            }
        case "result":
            if event["is_error"] as? Bool == true, let message = event["result"] as? String, !message.isEmpty {
                note(message)
            }
            finishTurn()
        default:
            break
        }
    }

    private func finishTurn() {
        busy = false
        status = "ready"
        streaming = [:]
        for index in entries.indices where entries[index].running { entries[index].running = false }
    }

    private func note(_ text: String) {
        entries.append(Entry(id: UUID().uuidString, role: .note, text: text))
    }

    /// A tool's input in a line: the command, the file, the pattern.
    static func summary(of input: [String: Any]) -> String {
        for key in ["command", "file_path", "pattern", "url", "query", "description", "prompt", "path"] {
            if let value = input[key] as? String, !value.isEmpty {
                let line = value.split(separator: "\n").first.map(String.init) ?? value
                return line.count > 140 ? String(line.prefix(140)) + "…" : line
            }
        }
        return ""
    }

    // MARK: history

    /// The conversation so far, read back from Claude Code's transcript: what
    /// was said, and which tools ran.
    private func loadHistory() {
        guard let text = try? String(contentsOf: transcript, encoding: .utf8) else { return }
        var restored: [Entry] = []
        for line in text.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  event["isSidechain"] as? Bool != true, event["isMeta"] as? Bool != true,
                  let message = event["message"] as? [String: Any] else { continue }
            let uuid = event["uuid"] as? String ?? UUID().uuidString
            switch event["type"] as? String {
            case "user":
                if let said = message["content"] as? String, !said.hasPrefix("<") {
                    restored.append(Entry(id: uuid, role: .user, text: said))
                } else if let blocks = message["content"] as? [[String: Any]] {
                    for block in blocks {
                        if block["type"] as? String == "text", let said = block["text"] as? String, !said.hasPrefix("<") {
                            restored.append(Entry(id: uuid + "-t", role: .user, text: said))
                        } else if block["type"] as? String == "tool_result", let id = block["tool_use_id"] as? String,
                                  let at = restored.lastIndex(where: { $0.id == id }) {
                            restored[at].failed = block["is_error"] as? Bool ?? false
                        }
                    }
                }
            case "assistant":
                for (index, block) in (message["content"] as? [[String: Any]] ?? []).enumerated() {
                    if block["type"] as? String == "text", let said = block["text"] as? String, !said.isEmpty {
                        restored.append(Entry(id: "\(uuid)-\(index)", role: .assistant, text: said))
                    } else if block["type"] as? String == "tool_use", let id = block["id"] as? String {
                        restored.append(Entry(id: id, role: .tool, text: block["name"] as? String ?? "tool",
                                              detail: Self.summary(of: block["input"] as? [String: Any] ?? [:])))
                    }
                }
            default:
                break
            }
        }
        entries = Array(restored.suffix(80))
    }
}

// MARK: - the menu

/// The Claude menu: the conversation, and a line to say the next thing.
final class ClaudeMenu {
    private let overlay: OverlayLauncher

    init(viewModel: BarViewModel) {
        overlay = OverlayLauncher(
            viewModel: viewModel,
            centered: true,
            size: MenuSize.large,
            content: { onClose in
                AnyView(ClaudeMenuView(viewModel: viewModel, session: .shared, onClose: onClose))
            }
        )
    }

    func toggle() { overlay.toggle() }
    func show() { overlay.show() }
    func hide(animated: Bool = true) { overlay.hide(animated: animated) }
}

struct ClaudeMenuView: View {
    @ObservedObject var viewModel: BarViewModel
    @ObservedObject var session: ClaudeSession
    let onClose: () -> Void

    @State private var draft = ""
    @FocusState private var focused: Bool

    private var bar: BarConfig { viewModel.appearance }
    private var palette: KitPalette { KitPalette(theme: viewModel.theme, bar: bar) }

    var body: some View {
        VStack(spacing: 0) {
            KitHeader(icon: "sparkle", title: "Claude", subtitle: subtitle, palette: palette) {
                if session.busy {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                }
            }
            transcript
            composer
            KitFooter(hints: [("⏎", "send"), ("⇧⏎", "new line"), ("⌃C", "stop"), ("⌃N", "new chat"), ("esc", "close")],
                      palette: palette) {
                Text(session.sessionID.prefix(8))
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundColor(palette.dim)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .modifier(PanelSurface(viewModel: viewModel, edge: .top, fallback: SheetShape(radius: 22)))
        .onKeyPress(.escape) { onClose(); return .handled }
        .onKeyPress(keys: ["c"]) { press in
            guard press.modifiers.contains(.control) else { return .ignored }
            session.interrupt()
            return .handled
        }
        .onKeyPress(keys: ["n"]) { press in
            guard press.modifiers.contains(.control) else { return .ignored }
            session.startOver()
            return .handled
        }
        .onExitCommand { onClose() }
        .onAppear { refocus() }
        .onPanelKey { refocus() }
    }

    private var subtitle: String {
        let model = session.model.map { $0.replacingOccurrences(of: "claude-", with: "") }
        return [session.status, model].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: the conversation

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if session.entries.isEmpty {
                        KitEmpty(icon: "sparkle", title: "Ask me anything",
                                 detail: "One conversation that keeps going — close this and come back, it's still here.",
                                 palette: palette)
                            .frame(height: 300)
                    }
                    ForEach(session.entries) { entry in
                        row(entry).id(entry.id)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
            }
            .onChange(of: session.entries) { _, _ in
                proxy.scrollTo("end", anchor: .bottom)
            }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
        }
    }

    @ViewBuilder
    private func row(_ entry: ClaudeSession.Entry) -> some View {
        switch entry.role {
        case .user:
            HStack {
                Spacer(minLength: 80)
                Text(entry.text)
                    .font(.custom(bar.fontFamily, size: 13))
                    .foregroundColor(palette.foreground)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(palette.accent.opacity(0.18)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(palette.accent.opacity(0.4), lineWidth: 1))
            }
        case .assistant:
            ClaudeReply(text: entry.text, palette: palette, font: bar.fontFamily)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .tool:
            HStack(spacing: 8) {
                if entry.running {
                    ProgressView().controlSize(.small).scaleEffect(0.55).frame(width: 12, height: 12)
                } else {
                    Image(systemName: entry.failed ? "xmark.circle" : "checkmark.circle")
                        .font(.system(size: 10))
                        .foregroundColor(entry.failed ? .red.opacity(0.8) : palette.accent.opacity(0.8))
                }
                Text(entry.text)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(palette.highlight)
                Text(entry.detail)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(palette.dim)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(palette.foreground.opacity(0.05)))
        case .note:
            Text(entry.text)
                .font(.custom(bar.fontFamily, size: 11).italic())
                .foregroundColor(palette.dim)
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: the composer

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField(session.busy ? "Claude is working — ⌃C to stop" : "Ask Claude…", text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.custom(bar.fontFamily, size: 13.5))
                .foregroundColor(palette.foreground)
                .lineLimit(1...8)
                .focused($focused)
                .onKeyPress(.return, phases: .down) { press in
                    if press.modifiers.contains(.shift) || press.modifiers.contains(.option) { return .ignored }
                    submit()
                    return .handled
                }
            Button(action: submit) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.black.opacity(0.8))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(draft.isEmpty || session.busy ? palette.dim.opacity(0.5) : palette.accent))
            }
            .buttonStyle(.plain)
            .disabled(draft.isEmpty || session.busy)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.foreground.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(palette.accent.opacity(focused ? 0.6 : 0.2), lineWidth: 1))
        .padding(.horizontal, 18)
        .padding(.bottom, 10)
    }

    private func submit() {
        guard !session.busy else { return }
        let text = draft
        draft = ""
        session.send(text)
    }

    private func refocus() {
        DispatchQueue.main.async { focused = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { focused = true }
    }
}

/// A reply: prose with its inline markdown, and fenced code as blocks.
private struct ClaudeReply: View {
    let text: String
    let palette: KitPalette
    let font: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                if part.code {
                    Text(part.text)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(palette.foreground.opacity(0.92))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.black.opacity(0.3)))
                } else {
                    Text(markdown(part.text))
                        .font(.custom(font, size: 13))
                        .foregroundColor(palette.foreground)
                        .tint(palette.accent)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Prose and code, split on the fences.
    private var parts: [(text: String, code: Bool)] {
        let pieces = text.components(separatedBy: "```")
        return pieces.enumerated().compactMap { index, piece in
            var piece = piece
            let code = index % 2 == 1
            if code, let newline = piece.firstIndex(of: "\n") {
                // the fence's language tag
                piece = String(piece[piece.index(after: newline)...])
            }
            let trimmed = piece.trimmingCharacters(in: .newlines)
            return trimmed.isEmpty ? nil : (trimmed, code)
        }
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text,
                               options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}
