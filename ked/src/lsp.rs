//! A small Language Server Protocol client.
//!
//! One [`Server`] per (language server, project root).  The server runs
//! as a child process speaking JSON-RPC over stdio; a reader thread
//! parses its frames into a channel that the editor drains every tick,
//! so nothing here ever blocks the UI.
//!
//! Only what completion needs is implemented: the initialize handshake,
//! full-text document sync, and `textDocument/completion`.  Server
//! requests are answered with `null` so servers never hang waiting.

use std::{
    collections::HashMap,
    io::{BufRead, BufReader, Write},
    path::{Path, PathBuf},
    process::{Child, ChildStdin, Command, Stdio},
    sync::mpsc::{self, Receiver},
};

use serde_json::{json, Value};

// ── which server for which file ─────────────────────────────────

/// A language server ked knows how to start.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Spec {
    pub cmd: &'static str,
    pub args: &'static [&'static str],
    pub language_id: &'static str,
    /// Files whose presence marks a project root (searched upwards).
    pub root_markers: &'static [&'static str],
}

/// The server for a file, by extension.
pub fn spec_for(path: &str) -> Option<Spec> {
    let ext = Path::new(path).extension()?.to_str()?;
    Some(match ext {
        "go" => Spec { cmd: "gopls", args: &[], language_id: "go", root_markers: &["go.work", "go.mod"] },
        "rs" => Spec { cmd: "rust-analyzer", args: &[], language_id: "rust", root_markers: &["Cargo.toml"] },
        "py" => Spec { cmd: "pyright-langserver", args: &["--stdio"], language_id: "python", root_markers: &["pyproject.toml", "setup.py"] },
        "c" | "h" => Spec { cmd: "clangd", args: &[], language_id: "c", root_markers: &["compile_commands.json", "Makefile"] },
        "cpp" | "hpp" | "cc" => Spec { cmd: "clangd", args: &[], language_id: "cpp", root_markers: &["compile_commands.json", "CMakeLists.txt"] },
        "ts" | "tsx" | "js" | "jsx" => Spec {
            cmd: "typescript-language-server",
            args: &["--stdio"],
            language_id: match ext { "ts" => "typescript", "tsx" => "typescriptreact", "jsx" => "javascriptreact", _ => "javascript" },
            root_markers: &["package.json", "tsconfig.json"],
        },
        _ => return None,
    })
}

/// Find a server binary: `$PATH`, then the usual per-language install
/// dirs (`go install` puts gopls in ~/go/bin, which often isn't on PATH).
pub fn find_binary(cmd: &str) -> Option<PathBuf> {
    let mut dirs: Vec<PathBuf> = std::env::var_os("PATH")
        .map(|p| std::env::split_paths(&p).collect())
        .unwrap_or_default();
    if let Some(gopath) = std::env::var_os("GOPATH") {
        dirs.extend(std::env::split_paths(&gopath).map(|d| d.join("bin")));
    }
    if let Some(home) = std::env::var_os("HOME") {
        let home = PathBuf::from(home);
        dirs.push(home.join("go/bin"));
        dirs.push(home.join(".cargo/bin"));
        dirs.push(home.join(".local/bin"));
    }
    dirs.push("/opt/homebrew/bin".into());
    dirs.push("/usr/local/bin".into());
    dirs.into_iter().map(|d| d.join(cmd)).find(|p| p.is_file())
}

/// The project root for `file`: the nearest ancestor holding one of the
/// markers, else the file's own directory.
pub fn find_root(file: &Path, markers: &[&str]) -> PathBuf {
    let dir = file.parent().map(Path::to_path_buf).unwrap_or_else(|| PathBuf::from("."));
    let mut cur = Some(dir.as_path());
    while let Some(d) = cur {
        if markers.iter().any(|m| d.join(m).exists()) {
            return d.to_path_buf();
        }
        cur = d.parent();
    }
    dir
}

/// `file://` URI for an absolute path (percent-encoding what must be).
pub fn path_to_uri(path: &Path) -> String {
    let mut out = String::from("file://");
    for b in path.to_string_lossy().bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'/' | b'-' | b'_' | b'.' | b'~' => out.push(b as char),
            _ => out.push_str(&format!("%{b:02X}")),
        }
    }
    out
}

// ── positions: LSP counts UTF-16 code units ─────────────────────

/// UTF-16 column of a byte offset in `line`.
pub fn byte_to_utf16(line: &str, byte: usize) -> u32 {
    let byte = line.floor_char_boundary(byte.min(line.len()));
    line[..byte].encode_utf16().count() as u32
}

/// Byte offset of a UTF-16 column in `line` (clamped to the line end).
pub fn utf16_to_byte(line: &str, col: u32) -> usize {
    let mut units = 0u32;
    for (i, ch) in line.char_indices() {
        if units >= col {
            return i;
        }
        units += ch.len_utf16() as u32;
    }
    line.len()
}

// ── completion items ────────────────────────────────────────────

/// An LSP text edit, positions still in (line, UTF-16 column).
#[derive(Debug, Clone, PartialEq)]
pub struct TextEdit {
    pub start: (usize, u32),
    pub end: (usize, u32),
    pub text: String,
}

#[derive(Debug, Clone)]
pub struct CompletionItem {
    pub label: String,
    pub kind: u8,
    pub detail: String,
    pub doc: String,
    pub filter: String,
    pub sort: String,
    /// The text to insert (snippet syntax when `snippet`).
    pub insert: String,
    pub snippet: bool,
    /// Range the insert replaces, if the server gave one.
    pub edit: Option<TextEdit>,
    /// Extra edits, e.g. an `import` the completion needs.
    pub additional: Vec<TextEdit>,
}

fn parse_edit(v: &Value) -> Option<TextEdit> {
    // A plain TextEdit has `range`; an InsertReplaceEdit has `insert`.
    let range = v.get("range").or_else(|| v.get("insert"))?;
    let pos = |p: &Value| -> Option<(usize, u32)> {
        Some((p.get("line")?.as_u64()? as usize, p.get("character")?.as_u64()? as u32))
    };
    Some(TextEdit {
        start: pos(range.get("start")?)?,
        end: pos(range.get("end")?)?,
        text: v.get("newText")?.as_str()?.to_string(),
    })
}

fn parse_item(v: &Value) -> Option<CompletionItem> {
    let s = |k: &str| v.get(k).and_then(Value::as_str).map(str::to_string);
    let label = s("label")?;
    let doc = match v.get("documentation") {
        Some(Value::String(d)) => d.clone(),
        Some(d) => d.get("value").and_then(Value::as_str).unwrap_or("").to_string(),
        None => String::new(),
    };
    let edit = v.get("textEdit").and_then(parse_edit);
    let insert = edit
        .as_ref()
        .map(|e| e.text.clone())
        .or_else(|| s("insertText"))
        .unwrap_or_else(|| label.clone());
    Some(CompletionItem {
        kind: v.get("kind").and_then(Value::as_u64).unwrap_or(0) as u8,
        detail: s("detail").unwrap_or_default(),
        doc,
        filter: s("filterText").unwrap_or_else(|| label.clone()),
        sort: s("sortText").unwrap_or_else(|| label.clone()),
        snippet: v.get("insertTextFormat").and_then(Value::as_u64) == Some(2),
        insert,
        edit,
        additional: v
            .get("additionalTextEdits")
            .and_then(Value::as_array)
            .map(|a| a.iter().filter_map(parse_edit).collect())
            .unwrap_or_default(),
        label,
    })
}

/// Parse a completion result (`CompletionItem[]` or `CompletionList`),
/// sorted by the server's `sortText`.
pub fn parse_completion(result: &Value) -> Vec<CompletionItem> {
    let arr = match result {
        Value::Array(a) => a,
        Value::Object(_) => match result.get("items").and_then(Value::as_array) {
            Some(a) => a,
            None => return Vec::new(),
        },
        _ => return Vec::new(),
    };
    let mut items: Vec<CompletionItem> = arr.iter().filter_map(parse_item).collect();
    items.sort_by(|a, b| a.sort.cmp(&b.sort));
    items
}

/// Expand a snippet to plain text.  Placeholders are dropped (there's no
/// select-mode to type over them), so `Println(${1:a ...any})` becomes
/// `Println()`.  Returns the text and the byte offset for the cursor:
/// the first tabstop, else `$0`, else the end.
pub fn expand_snippet(snippet: &str) -> (String, usize) {
    let mut out = String::new();
    let mut stops: Vec<(u32, usize)> = Vec::new();
    let chars: Vec<char> = snippet.chars().collect();
    let mut i = 0;
    let mut depth = 0usize; // inside how many `${n:` placeholders
    while i < chars.len() {
        let c = chars[i];
        if c == '\\' && i + 1 < chars.len() {
            if depth == 0 { out.push(chars[i + 1]); }
            i += 2;
            continue;
        }
        if c == '$' {
            // $N
            let mut j = i + 1;
            while j < chars.len() && chars[j].is_ascii_digit() { j += 1; }
            if j > i + 1 {
                let n: u32 = chars[i + 1..j].iter().collect::<String>().parse().unwrap_or(0);
                if depth == 0 { stops.push((n, out.len())); }
                i = j;
                continue;
            }
            // ${N} / ${N:placeholder} / ${N|a,b|}
            if j < chars.len() && chars[j] == '{' {
                let mut k = j + 1;
                while k < chars.len() && chars[k].is_ascii_digit() { k += 1; }
                if k > j + 1 {
                    let n: u32 = chars[j + 1..k].iter().collect::<String>().parse().unwrap_or(0);
                    if depth == 0 { stops.push((n, out.len())); }
                    match chars.get(k) {
                        Some('}') => { i = k + 1; continue; }
                        Some(':') | Some('|') => { depth += 1; i = k + 1; continue; }
                        _ => {}
                    }
                }
            }
        }
        if c == '}' && depth > 0 {
            depth -= 1;
            i += 1;
            continue;
        }
        if depth == 0 { out.push(c); }
        i += 1;
    }
    let cursor = stops
        .iter()
        .filter(|(n, _)| *n > 0)
        .min_by_key(|(n, _)| *n)
        .or_else(|| stops.iter().find(|(n, _)| *n == 0))
        .map(|(_, at)| *at)
        .unwrap_or(out.len());
    (out, cursor)
}

// ── the server process ──────────────────────────────────────────

/// What the reader thread hands back.
pub enum Incoming {
    Response { id: i64, result: Value },
    /// The server exited or its output stopped making sense.
    Closed,
}

pub struct Server {
    child: Child,
    stdin: ChildStdin,
    rx: Receiver<Value>,
    next_id: i64,
    init_id: i64,
    ready: bool,
    /// Messages written before `initialize` returned.
    queued: Vec<Value>,
    /// Open documents: uri → (version, content hash).
    docs: HashMap<String, (i64, u64)>,
    pub alive: bool,
}

impl Server {
    pub fn start(bin: &Path, spec: &Spec, root: &Path) -> std::io::Result<Server> {
        let mut child = Command::new(bin)
            .args(spec.args)
            .current_dir(root)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()?;
        let stdin = child.stdin.take().expect("piped stdin");
        let stdout = child.stdout.take().expect("piped stdout");
        let (tx, rx) = mpsc::channel();
        std::thread::spawn(move || {
            let mut r = BufReader::new(stdout);
            while let Some(msg) = read_frame(&mut r) {
                if tx.send(msg).is_err() {
                    break;
                }
            }
        });
        let mut s = Server {
            child,
            stdin,
            rx,
            next_id: 1,
            init_id: 0,
            ready: false,
            queued: Vec::new(),
            docs: HashMap::new(),
            alive: true,
        };
        let root_uri = path_to_uri(root);
        let name = root.file_name().and_then(|n| n.to_str()).unwrap_or("root").to_string();
        s.init_id = s.next();
        let init = json!({
            "jsonrpc": "2.0", "id": s.init_id, "method": "initialize",
            "params": {
                "processId": std::process::id(),
                "clientInfo": { "name": "ked" },
                "rootUri": root_uri,
                "workspaceFolders": [{ "uri": root_uri, "name": name }],
                "capabilities": {
                    "textDocument": {
                        "synchronization": { "didSave": false },
                        "completion": {
                            "completionItem": {
                                "snippetSupport": true,
                                "documentationFormat": ["plaintext", "markdown"],
                                "insertReplaceSupport": false,
                            },
                            "contextSupport": true,
                        },
                    },
                    "general": { "positionEncodings": ["utf-16"] },
                },
            }
        });
        s.write(&init);
        Ok(s)
    }

    fn next(&mut self) -> i64 {
        let id = self.next_id;
        self.next_id += 1;
        id
    }

    fn write(&mut self, msg: &Value) {
        let body = msg.to_string();
        let frame = format!("Content-Length: {}\r\n\r\n{body}", body.len());
        if self.stdin.write_all(frame.as_bytes()).and_then(|_| self.stdin.flush()).is_err() {
            self.alive = false;
        }
    }

    /// Send now, or after the handshake if it hasn't finished.
    fn send(&mut self, msg: Value) {
        if self.ready {
            self.write(&msg);
        } else {
            self.queued.push(msg);
        }
    }

    fn notify(&mut self, method: &str, params: Value) {
        self.send(json!({ "jsonrpc": "2.0", "method": method, "params": params }));
    }

    /// Make the server's copy of `uri` match `text` (open it the first
    /// time, full-text `didChange` after).  Cheap when nothing changed.
    pub fn sync(&mut self, uri: &str, language_id: &str, text: &str, hash: u64) {
        match self.docs.get(uri).copied() {
            Some((_, h)) if h == hash => {}
            Some((v, _)) => {
                self.docs.insert(uri.to_string(), (v + 1, hash));
                self.notify("textDocument/didChange", json!({
                    "textDocument": { "uri": uri, "version": v + 1 },
                    "contentChanges": [{ "text": text }],
                }));
            }
            None => {
                self.docs.insert(uri.to_string(), (1, hash));
                self.notify("textDocument/didOpen", json!({
                    "textDocument": { "uri": uri, "languageId": language_id, "version": 1, "text": text },
                }));
            }
        }
    }

    /// Ask for completions at (line, UTF-16 col).  Returns the request id.
    pub fn complete(&mut self, uri: &str, line: usize, col: u32, trigger: Option<char>) -> i64 {
        let id = self.next();
        let context = match trigger {
            Some(c) => json!({ "triggerKind": 2, "triggerCharacter": c.to_string() }),
            None => json!({ "triggerKind": 1 }),
        };
        self.send(json!({
            "jsonrpc": "2.0", "id": id, "method": "textDocument/completion",
            "params": {
                "textDocument": { "uri": uri },
                "position": { "line": line, "character": col },
                "context": context,
            }
        }));
        id
    }

    /// Drain everything the server sent since last time.
    pub fn poll(&mut self) -> Vec<Incoming> {
        let mut out = Vec::new();
        loop {
            let msg = match self.rx.try_recv() {
                Ok(m) => m,
                Err(mpsc::TryRecvError::Empty) => break,
                Err(mpsc::TryRecvError::Disconnected) => {
                    if self.alive {
                        self.alive = false;
                        out.push(Incoming::Closed);
                    }
                    break;
                }
            };
            let id = msg.get("id").cloned();
            let method = msg.get("method").and_then(Value::as_str).map(str::to_string);
            match (id, method) {
                // A request from the server: answer so it never waits on us.
                (Some(id), Some(method)) => {
                    let result = if method == "workspace/configuration" {
                        let n = msg.pointer("/params/items").and_then(Value::as_array).map_or(0, Vec::len);
                        Value::Array(vec![Value::Null; n])
                    } else {
                        Value::Null
                    };
                    self.write(&json!({ "jsonrpc": "2.0", "id": id, "result": result }));
                }
                // A response to one of ours.
                (Some(id), None) => {
                    let Some(id) = id.as_i64() else { continue };
                    let result = msg.get("result").cloned().unwrap_or(Value::Null);
                    if id == self.init_id && !self.ready {
                        self.ready = true;
                        self.write(&json!({ "jsonrpc": "2.0", "method": "initialized", "params": {} }));
                        for m in std::mem::take(&mut self.queued) {
                            self.write(&m);
                        }
                    } else {
                        out.push(Incoming::Response { id, result });
                    }
                }
                // Notifications (diagnostics, progress, logs): not used yet.
                _ => {}
            }
        }
        out
    }
}

impl Drop for Server {
    fn drop(&mut self) {
        if self.ready {
            let id = self.next();
            self.write(&json!({ "jsonrpc": "2.0", "id": id, "method": "shutdown" }));
            self.write(&json!({ "jsonrpc": "2.0", "method": "exit" }));
        }
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}

/// Read one `Content-Length` framed JSON message.
fn read_frame(r: &mut impl BufRead) -> Option<Value> {
    loop {
        let mut len = None;
        loop {
            let mut header = String::new();
            if r.read_line(&mut header).ok()? == 0 {
                return None;
            }
            let header = header.trim_end();
            if header.is_empty() {
                break;
            }
            if let Some(v) = header.strip_prefix("Content-Length:") {
                len = v.trim().parse::<usize>().ok();
            }
        }
        let Some(len) = len else { continue };
        let mut body = vec![0u8; len];
        r.read_exact(&mut body).ok()?;
        if let Ok(v) = serde_json::from_slice(&body) {
            return Some(v);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn utf16_round_trip() {
        let line = "a😀b";
        assert_eq!(byte_to_utf16(line, 5), 3);
        assert_eq!(utf16_to_byte(line, 3), 5);
        assert_eq!(utf16_to_byte(line, 99), line.len());
    }

    #[test]
    fn snippets_drop_placeholders() {
        assert_eq!(expand_snippet("Println(${1:a ...any})"), ("Println()".into(), 8));
        assert_eq!(expand_snippet("Println($0)"), ("Println()".into(), 8));
        assert_eq!(expand_snippet("for ${1:i} := range ${2:x} {\n\t$0\n}"), ("for  := range  {\n\t\n}".into(), 4));
        assert_eq!(expand_snippet("plain"), ("plain".into(), 5));
        assert_eq!(expand_snippet(r"a\$b"), ("a$b".into(), 3));
    }

    #[test]
    fn frames_parse() {
        let data = b"Content-Length: 13\r\n\r\n{\"id\":1,\"x\":2}";
        // 14 bytes of body but header says 13: invalid json is skipped, then EOF.
        assert!(read_frame(&mut &data[..]).is_none());
        let data = b"Content-Length: 14\r\n\r\n{\"id\":1,\"x\":2}";
        assert_eq!(read_frame(&mut &data[..]).unwrap()["x"], 2);
    }

    #[test]
    fn completion_lists_parse() {
        let v = serde_json::json!({ "isIncomplete": true, "items": [
            { "label": "Println", "kind": 3, "sortText": "00001", "insertTextFormat": 2,
              "textEdit": { "range": { "start": {"line":3,"character":5}, "end": {"line":3,"character":7} }, "newText": "Println($0)" } },
            { "label": "Printf", "kind": 3, "sortText": "00000" },
        ]});
        let items = parse_completion(&v);
        assert_eq!(items[0].label, "Printf");
        assert_eq!(items[1].edit.as_ref().unwrap().start, (3, 5));
        assert!(items[1].snippet);
    }
}
