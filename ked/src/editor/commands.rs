//! `:` command execution, saving, and running the current file (Ctrl+E).

use super::*;

impl Editor {
    /// Put the cursor on line `num` (1-based), centred on screen.
    pub fn goto_line(&mut self, num: usize) {
        let line = num.saturating_sub(1);
        self.cy = line.min(self.lines.len().saturating_sub(1));
        self.cx = 0;
        self.left = 0;
        let page = self.page_rows().max(1);
        self.top = self.cy.saturating_sub(page / 2);
        self.clamp_scroll();
    }

    // ═══════════════════════════════════════════════════════════════
    //  Command execution
    // ═══════════════════════════════════════════════════════════════

    /// Parse and execute a command string (without the leading `:`).
    ///
    /// Returns `false` if the command should quit the editor.
    pub(super) fn exec_cmd(&mut self, cmd: &str) -> bool {
        // `:s/old/new/g` and `:%s/…` before the word split: patterns have spaces.
        if self.try_substitute(cmd.trim()) {
            return true;
        }
        let parts: Vec<&str> = cmd.trim().split_whitespace().collect();
        if parts.is_empty() {
            return true;
        }
        let cmd_name = parts[0];

        match cmd_name {
            // :q — close current buffer (quit if last)
            "q" => {
                if self.modified {
                    self.flash = Some("No write since last change (add ! to override)".to_string());
                    return true;
                }
                self.sync_to_buffer();
                self.buffers.remove(self.current);
                if self.buffers.is_empty() {
                    return false;
                }
                self.current = min(self.current, self.buffers.len().saturating_sub(1));
                self.sync_from_buffer(self.current);
            }
            // :q! — force close (quit if last)
            "q!" => {
                self.sync_to_buffer();
                self.buffers.remove(self.current);
                if self.buffers.is_empty() {
                    return false;
                }
                self.current = min(self.current, self.buffers.len().saturating_sub(1));
                self.sync_from_buffer(self.current);
            }
            // :w [file] — save (optionally to a new name)
            "w" => {
                let fname = if parts.len() > 1 {
                    let name = parts[1..].join(" ");
                    self.filename = Some(name.clone());
                    name
                } else {
                    match self.filename.clone() {
                        Some(f) => f,
                        None => {
                            self.flash = Some("No filename.  Use :w <name>".to_string());
                            return true;
                        }
                    }
                };
                match self.save_to_disk(&fname) {
                    Ok(_) => {
                        self.modified = false;
                        self.flash = Some(format!("'{}' written", fname));
                    }
                    Err(e) => {
                        self.flash = Some(format!("Error: {e}"));
                    }
                }
            }
            // :wq — save and close buffer (quit if last)
            "wq" => {
                let fname = self.filename.clone().unwrap_or_default();
                if !fname.is_empty() && self.save_to_disk(&fname).is_err() {
                    self.flash = Some("Error saving".to_string());
                    return true;
                }
                if fname.is_empty() {
                    self.flash = Some("No filename".to_string());
                    return true;
                }
                self.modified = false;
                self.sync_to_buffer();
                self.buffers.remove(self.current);
                if self.buffers.is_empty() {
                    return false;
                }
                self.current = min(self.current, self.buffers.len().saturating_sub(1));
                self.sync_from_buffer(self.current);
            }
            // :bn — next buffer
            "bn" | "bnext" => {
                if self.buffers.len() > 1 {
                    let next = (self.current + 1) % self.buffers.len();
                    self.switch_buffer(next);
                } else {
                    self.flash = Some("Only one buffer open".to_string());
                }
            }
            // :bp — previous buffer
            "bp" | "bprev" => {
                if self.buffers.len() > 1 {
                    let prev = if self.current == 0 {
                        self.buffers.len() - 1
                    } else {
                        self.current - 1
                    };
                    self.switch_buffer(prev);
                } else {
                    self.flash = Some("Only one buffer open".to_string());
                }
            }
            // :3 — hidden easter egg: cycle colour fx mode
            "3" => {
                self.fx_mode = (self.fx_mode + 1) % 4;
                self.fx_start = Instant::now();
                let names = ["off", "gentle", "breathing", "warm"];
                self.flash = Some(format!("fx: {}", names[self.fx_mode as usize]));
            }
            // :sys — system dashboard
            "sys" => {
                self.state = State::SysInfo;
                // Kick off a fresh stat collection so the dashboard
                // doesn't show zeros on first open.
                if self.sys_task.is_none() {
                    self.sys_task = Some(std::thread::spawn(collect_sys_stats));
                }
            }
            // :keys — show the effective (possibly customised) keymap
            "keys" | "keybinds" | "keymaps" => {
                self.run_output = self.keymap.describe();
                // Show the top of the list (usize::MAX clamps in render).
                self.run_scroll = usize::MAX;
                self.state = State::Run;
            }
            // :mem [text] — remember something (or open the dashboard)
            "mem" | "remember" => {
                if parts.len() > 1 {
                    let text = parts[1..].join(" ");
                    let now = memory::now();
                    let current = self.filename.clone();
                    match self.memory.add(&text, now, current.as_deref()) {
                        Ok(_) => self.flash = Some("Remembered".to_string()),
                        Err(e) => self.flash = Some(format!("memory: {e}")),
                    }
                } else {
                    self.open_memories();
                }
            }
            // :memories — reminders / notes dashboard
            "memories" | "notes" | "reminders" => self.open_memories(),
            // :shell — pop-up terminal
            "sh" | "shell" | "term" => self.open_shell(),
            // :cal — month planner / calendar
            "cal" | "planner" | "calendar" => self.open_planner(),
            // :today — open (or create) today's journal entry
            "today" | "journal" => {
                let now = memory::now();
                match self.memory.today_journal(now) {
                    Ok(path) => self.open_path(&path),
                    Err(e) => self.flash = Some(format!("journal: {e}")),
                }
            }
            // :e <file> — open file
            "e" if parts.len() > 1 => {
                let path = parts[1..].join(" ");
                match fs::read_to_string(&path) {
                    Ok(content) => {
                        let mut lines: Vec<String> = content.lines().map(|l| l.to_string()).collect();
                        if content.ends_with('\n') { lines.push(String::new()); }
                        if lines.is_empty() { lines.push(String::new()); }
                        let mtime = fs::metadata(&path).ok().and_then(|m| m.modified().ok());
                        self.sync_to_buffer();
                        self.buffers.push(Buffer::new(lines, Some(path.clone()), mtime));
                        self.current = self.buffers.len() - 1;
                        self.sync_from_buffer(self.current);
                        self.flash = Some(format!("Opened {path}"));
                    }
                    Err(e) => {
                        self.flash = Some(format!("Can't open {path}: {e}"));
                    }
                }
            }
            // :flair — the flagship themes' animations on/off
            "flair" => {
                self.flair.enabled = !self.flair.enabled;
                self.flash = Some(format!("flair {}", if self.flair.enabled { "on" } else { "off" }));
            }
            // :frame — the editor's titled panel on/off
            "frame" => {
                self.frame = !self.frame;
                self.view_rows = 0;
                self.view_cols = 0;
                self.flash = Some(format!("frame {}", if self.frame { "on" } else { "off" }));
            }
            // :lsp — language server status; :lsp on|off
            "lsp" => {
                match parts.get(1).copied() {
                    Some("on") => self.lsp.enabled = true,
                    Some("off") => {
                        self.lsp.enabled = false;
                        self.lsp.menu = None;
                    }
                    _ => {}
                }
                self.flash = Some(self.lsp_status());
            }
            // :cursorline — tint the cursor's line on/off
            // Markdown rendered in place, or raw (to edit around it).
            "render" | "md" => {
                self.md_render = !self.md_render;
                self.flash = Some(if self.md_render {
                    "markdown rendered (the cursor's line stays raw)".into()
                } else {
                    "markdown raw".into()
                });
            }
            "cursorline" | "cul" => {
                self.cursorline = !self.cursorline;
                self.flash = Some(format!("cursorline {}", if self.cursorline { "on" } else { "off" }));
            }
            // :theme <name> — switch theme
            "theme" if parts.len() > 1 => {
                let name = parts[1].to_lowercase();
                if name == "kshell" {
                    // Back to following the desktop.
                    self.follow_kshell = Some(Instant::now() - Duration::from_secs(60));
                    self.flash = Some("Theme: following kshell".to_string());
                } else if let Some(tk) = ThemeKind::from_str(&name) {
                    self.theme = tk;
                    self.follow_kshell = None;
                    self.flash = Some(format!("Theme: {}", tk.name()));
                } else {
                    self.flash = Some(format!("Unknown theme: {name}"));
                }
            }
            // :img — paste the clipboard image into the buffer
            "img" | "image" => {
                if let Err(e) = self.paste_clipboard_image() {
                    self.flash = Some(format!("img: {e}"));
                }
            }
            // :wq! — save and force close
            "wq!" => {
                let fname = self.filename.clone().unwrap_or_default();
                if !fname.is_empty() && self.save_to_disk(&fname).is_err() {
                    self.flash = Some("Error saving".to_string());
                    return true;
                }
                self.modified = false;
                self.sync_to_buffer();
                self.buffers.remove(self.current);
                if self.buffers.is_empty() { return false; }
                self.current = min(self.current, self.buffers.len().saturating_sub(1));
                self.sync_from_buffer(self.current);
            }
            // :<number> — jump to line
            cmd_name if cmd_name.parse::<usize>().is_ok() => {
                let num: usize = cmd_name.parse().unwrap();
                self.goto_line(num);
            }
            // Unknown command.
            _ => {
                self.flash = Some(format!("Unknown command: {cmd_name}"));
            }
        }
        true
    }

    // ═══════════════════════════════════════════════════════════════
    //  File operations
    // ═══════════════════════════════════════════════════════════════

    /// Save the current buffer to `path`.
    pub(super) fn save_to_disk(&mut self, path: &str) -> Result<()> {
        let content = self.lines.join("\n");
        fs::write(path, &content).with_context(|| format!("can't write {path}"))?;
        self.last_mtime = fs::metadata(path).ok().and_then(|m| m.modified().ok());
        Ok(())
    }

    /// Run a file and capture its stdout + stderr.
    /// Python files (`.py`) run via `python3`, C files (`.c`/`.h`)
    /// compile with `cc` then run the resulting binary.
    pub(super) fn run_file(&self, path: &str) -> String {
        let ext = path.rsplit('.').next().unwrap_or("");
        match ext {
            "c" | "h" => self.run_c(path),
            "rs" => self.run_rust(path),
            "py" => run_python(path),
            "go" => run_go(path),
            _ => format!("Don't know how to run .{ext} files.  Use .py, .rs, .c, .h, or .go."),
        }
    }

    /// Compile and run a C source file.
    pub(super) fn run_c(&self, path: &str) -> String {
        let bin = "/tmp/ked_c_bin";

        // Remove any stale binary so a failed compile can't leave an
        // old executable behind that "succeeds" on the next run.
        let _ = fs::remove_file(bin);

        // Compile
        let comp = ProcCmd::new("cc")
            .args(["-o", bin, "-Wall", "-Wextra", path])
            .output();
        let comp_out = match comp {
            Ok(out) => {
                let mut s = String::new();
                if !out.stdout.is_empty() {
                    s.push_str(&String::from_utf8_lossy(&out.stdout));
                }
                if !out.stderr.is_empty() {
                    if !s.is_empty() { s.push('\n'); }
                    s.push_str(&String::from_utf8_lossy(&out.stderr));
                }
                s
            }
            Err(e) => return format!("Error running cc: {e}"),
        };

        // Check if compilation succeeded (binary exists).
        if !std::path::Path::new(bin).exists() {
            let mut result = String::from("── Compilation failed ──\n");
            result.push_str(&comp_out);
            return result;
        }

        // Run
        let run = ProcCmd::new(bin).output();
        let run_out = match run {
            Ok(out) => {
                let mut s = String::new();
                if !out.stdout.is_empty() {
                    s.push_str(&String::from_utf8_lossy(&out.stdout));
                }
                if !out.stderr.is_empty() {
                    if !s.is_empty() { s.push('\n'); }
                    s.push_str(&String::from_utf8_lossy(&out.stderr));
                }
                s
            }
            Err(e) => format!("Error running binary: {e}"),
        };

        let mut result = String::new();
        if !comp_out.is_empty() {
            result.push_str("── Compilation ──\n");
            result.push_str(&comp_out);
            result.push('\n');
        }
        result.push_str("── Output ──\n");
        result.push_str(&run_out);
        result
    }

    /// Compile and run a Rust source file.
    pub(super) fn run_rust(&self, path: &str) -> String {
        let bin = "/tmp/ked_rust_bin";

        // Remove any stale binary so a failed compile can't leave an
        // old executable behind that "succeeds" on the next run.
        let _ = fs::remove_file(bin);

        let comp = ProcCmd::new("rustup")
            .args(["run", "stable", "rustc", "-o", bin, path])
            .output();
        let comp_out = match comp {
            Ok(out) => {
                let mut s = String::new();
                if !out.stdout.is_empty() {
                    s.push_str(&String::from_utf8_lossy(&out.stdout));
                }
                if !out.stderr.is_empty() {
                    if !s.is_empty() { s.push('\n'); }
                    s.push_str(&String::from_utf8_lossy(&out.stderr));
                }
                s
            }
            Err(e) => return format!("Error running rustc: {e}"),
        };

        if !std::path::Path::new(bin).exists() {
            let mut result = String::from("── Compilation failed ──\n");
            result.push_str(&comp_out);
            return result;
        }

        let run = ProcCmd::new(bin).output();
        let run_out = match run {
            Ok(out) => {
                let mut s = String::new();
                if !out.stdout.is_empty() {
                    s.push_str(&String::from_utf8_lossy(&out.stdout));
                }
                if !out.stderr.is_empty() {
                    if !s.is_empty() { s.push('\n'); }
                    s.push_str(&String::from_utf8_lossy(&out.stderr));
                }
                s
            }
            Err(e) => format!("Error running binary: {e}"),
        };

        let mut result = String::new();
        if !comp_out.is_empty() {
            result.push_str("── Compilation ──\n");
            result.push_str(&comp_out);
            result.push('\n');
        }
        result.push_str("── Output ──\n");
        result.push_str(&run_out);
        result
    }
}

pub(super) fn run_python(path: &str) -> String {
    let output = ProcCmd::new("python3")
        .arg(path)
        .output();
    match output {
        Ok(out) => {
            let mut result = String::new();
            if !out.stdout.is_empty() {
                result.push_str(&String::from_utf8_lossy(&out.stdout));
            }
            if !out.stderr.is_empty() {
                if !result.is_empty() {
                    result.push('\n');
                }
                result.push_str(&String::from_utf8_lossy(&out.stderr));
            }
            if result.is_empty() {
                result = "(no output)".to_string();
            }
            result
        }
        Err(e) => format!("Error running python3: {e}"),
    }
}

pub(super) fn run_go(path: &str) -> String {
    let output = ProcCmd::new("go").args(["run", path]).output();
    match output {
        Ok(out) => {
            let mut result = String::new();
            if !out.stdout.is_empty() {
                result.push_str(&String::from_utf8_lossy(&out.stdout));
            }
            if !out.stderr.is_empty() {
                if !result.is_empty() {
                    result.push('\n');
                }
                result.push_str(&String::from_utf8_lossy(&out.stderr));
            }
            if result.is_empty() {
                result = "(no output)".to_string();
            }
            result
        }
        Err(e) => format!("Error running go: {e}"),
    }
}

impl Editor {
    /// `:[range]s/pattern/replacement/[flags]`.  The range is nothing (this
    /// line), `%` (every line) or `a,b` (line numbers, `.` and `$` allowed).
    /// Patterns are regular expressions (Rust's syntax); the replacement can
    /// use `$1` or `${name}`, and `&` for the whole match as in vim.  Flags:
    /// `g` every match on a line, `i` ignore case.  Any delimiter works
    /// (`:s#/usr#/opt#`).  Returns false when `cmd` isn't a substitution.
    pub(super) fn try_substitute(&mut self, cmd: &str) -> bool {
        let (range, rest) = match cmd.find('s') {
            Some(i) => (&cmd[..i], &cmd[i + 1..]),
            None => return false,
        };
        let range_ok = range.is_empty()
            || range == "%"
            || range.chars().all(|c| c.is_ascii_digit() || matches!(c, ',' | '.' | '$'));
        let Some(delim) = rest.chars().next() else { return false };
        if !range_ok || delim.is_alphanumeric() || delim.is_whitespace() || delim == '\\' {
            return false;
        }
        let fields = split_unescaped(&rest[delim.len_utf8()..], delim);
        let (pattern, replacement, flags) = match fields.as_slice() {
            [p] => (p.clone(), String::new(), String::new()),
            [p, r] => (p.clone(), r.clone(), String::new()),
            [p, r, f, ..] => (p.clone(), r.clone(), f.clone()),
            _ => return false,
        };
        let pattern = if pattern.is_empty() {
            match &self.last_search {
                Some(q) => regex::escape(q),
                None => {
                    self.flash = Some("s: no previous pattern".into());
                    return true;
                }
            }
        } else {
            pattern
        };
        let re = match regex::RegexBuilder::new(&pattern).case_insensitive(flags.contains('i')).build() {
            Ok(re) => re,
            Err(e) => {
                self.flash = Some(format!("s: {}", e.to_string().lines().last().unwrap_or("bad pattern")));
                return true;
            }
        };
        // vim's `&` is the whole match; `\&` a literal ampersand.
        let replacement = replacement.replace("\\&", "\u{0}").replace('&', "${0}").replace('\u{0}', "&");
        let last = self.lines.len().saturating_sub(1);
        let line_no = |s: &str, here: usize| -> Option<usize> {
            match s {
                "." | "" => Some(here),
                "$" => Some(last),
                n => n.parse::<usize>().ok().map(|n| n.saturating_sub(1).min(last)),
            }
        };
        let (first, end) = match range {
            "" => (self.cy, self.cy),
            "%" => (0, last),
            r => match r.split_once(',') {
                Some((a, b)) => match (line_no(a, self.cy), line_no(b, self.cy)) {
                    (Some(a), Some(b)) => (a.min(b), a.max(b)),
                    _ => return false,
                },
                None => match line_no(r, self.cy) {
                    Some(a) => (a, a),
                    None => return false,
                },
            },
        };
        let global = flags.contains('g');
        let mut changed = 0;
        let mut last_changed = None;
        let mut snapshot = Some(Snapshot::of(self.lines.clone(), self.cy, self.cx));
        for row in first..=end {
            let line = &self.lines[row];
            if !re.is_match(line) {
                continue;
            }
            let new = if global {
                re.replace_all(line, replacement.as_str()).into_owned()
            } else {
                re.replace(line, replacement.as_str()).into_owned()
            };
            if new != *line {
                if let Some(snap) = snapshot.take() {
                    self.undo_stack.push(snap);
                    self.redo_stack.clear();
                    self.line_changes = None;
                }
                changed += 1;
                last_changed = Some(row);
                self.lines[row] = new;
            }
        }
        match last_changed {
            Some(row) => {
                self.cy = row;
                self.cx = self.lines[row].len() - self.lines[row].trim_start().len();
                self.modified = true;
                self.clamp_scroll();
                self.flash = Some(format!(
                    "{changed} line{} changed",
                    if changed == 1 { "" } else { "s" }
                ));
            }
            None => self.flash = Some(format!("s: pattern not found: {pattern}")),
        }
        true
    }
}

/// Split on `delim`, honouring `\<delim>` as a literal delimiter.
fn split_unescaped(s: &str, delim: char) -> Vec<String> {
    let mut out = vec![String::new()];
    let mut chars = s.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '\\' && chars.peek() == Some(&delim) {
            out.last_mut().unwrap().push(chars.next().unwrap());
        } else if c == delim {
            out.push(String::new());
        } else {
            out.last_mut().unwrap().push(c);
        }
    }
    out
}
