//! LSP completion: neovim-style suggestions while typing in insert mode.
//!
//! The current file's language server (gopls for Go, …) starts when the
//! file is first shown.  Typing an identifier character or `.` syncs
//! the buffer and asks for completions; the answer arrives in `tick`
//! and opens a menu under the cursor that keeps filtering as you type.
//!
//! Keys while the menu is open: Ctrl-n/Ctrl-p or ↓/↑ move, Tab / Enter /
//! Ctrl-y accept, Ctrl-e closes, Esc closes and leaves insert mode.
//! Ctrl-Space asks for completions by hand.

use super::*;
use crate::lsp::{self, CompletionItem, Incoming, Server, Spec};
use std::hash::{Hash, Hasher};

type Key = (String, PathBuf); // (server command, project root)

/// The current file as the language server sees it.
struct Doc {
    key: Key,
    spec: Spec,
    uri: String,
}

pub struct LspState {
    pub enabled: bool,
    servers: HashMap<Key, Server>,
    /// Servers that aren't installed or died: not retried this session.
    failed: HashMap<String, String>,
    /// filename → its doc, cached so tick doesn't touch the disk.
    doc_cache: Option<(String, Option<(Key, Spec, String)>)>,
    /// The completion request in flight: (server, id, line).
    pending: Option<(Key, i64, usize)>,
    pub menu: Option<Menu>,
    /// The last key was handled by the menu (don't re-trigger on it).
    consumed: bool,
}

pub struct Menu {
    items: Vec<CompletionItem>,
    /// Indices into `items` that match what's typed, best first.
    shown: Vec<usize>,
    sel: usize,
    scroll: usize,
    cy: usize,
    /// Byte where the word being completed starts.
    start: usize,
}

impl LspState {
    pub fn new(enabled: bool) -> Self {
        LspState {
            enabled,
            servers: HashMap::new(),
            failed: HashMap::new(),
            doc_cache: None,
            pending: None,
            menu: None,
            consumed: false,
        }
    }
}

fn is_word(c: char) -> bool {
    c.is_alphanumeric() || c == '_'
}

/// Byte where the identifier ending at `cx` starts.
fn word_start(line: &str, cx: usize) -> usize {
    let cx = line.floor_char_boundary(cx.min(line.len()));
    line[..cx]
        .char_indices()
        .rev()
        .take_while(|(_, c)| is_word(*c))
        .last()
        .map_or(cx, |(i, _)| i)
}

/// How well `typed` matches `cand` (higher is better), or None.
/// Prefix matches beat subsequence matches; case-exact beats not.
fn score(cand: &str, typed: &str) -> Option<u8> {
    if typed.is_empty() {
        return Some(0);
    }
    if cand.starts_with(typed) {
        return Some(3);
    }
    let lc = cand.to_lowercase();
    let lt = typed.to_lowercase();
    if lc.starts_with(&lt) {
        return Some(2);
    }
    // Fuzzy: first letters must agree, then a subsequence.
    if lc.chars().next() != lt.chars().next() {
        return None;
    }
    let mut it = lc.chars();
    lt.chars().all(|t| it.any(|c| c == t)).then_some(1)
}

/// Symbol + theme colour for an LSP CompletionItemKind.
fn kind_glyph(kind: u8, theme: &Theme) -> (&'static str, Style) {
    let s = |st: Style| st.fg.map_or(Style::new().fg(theme.fg), |c| Style::new().fg(c));
    match kind {
        2 | 3 | 4 => ("ƒ", s(theme.function)),       // method, function, constructor
        5 | 10 => ("▪", s(theme.property)),           // field, property
        6 => ("●", Style::new().fg(theme.fg)),        // variable
        7 | 22 => ("◆", s(theme.rstype)),             // class, struct
        8 => ("◇", s(theme.rstype)),                  // interface
        25 => ("τ", s(theme.rstype)),                 // type parameter
        9 => ("▣", s(theme.builtin)),                 // module / package
        13 | 20 => ("≡", s(theme.constant)),          // enum, enum member
        21 | 12 => ("π", s(theme.constant)),          // constant, value
        14 => ("κ", s(theme.keyword)),                // keyword
        15 => ("✂", s(theme.string)),                 // snippet
        24 => ("±", s(theme.operator)),               // operator
        _ => ("·", s(theme.comment)),
    }
}

impl Editor {
    // ── attaching ────────────────────────────────────────────────

    fn lsp_doc(&mut self) -> Option<Doc> {
        let name = self.filename.clone()?;
        let fresh = !matches!(&self.lsp.doc_cache, Some((n, _)) if *n == name);
        if fresh {
            let found = lsp::spec_for(&name).map(|spec| {
                let path = Path::new(&name);
                let abs = fs::canonicalize(path).unwrap_or_else(|_| {
                    std::env::current_dir().map(|d| d.join(path)).unwrap_or_else(|_| path.to_path_buf())
                });
                let root = lsp::find_root(&abs, spec.root_markers);
                ((spec.cmd.to_string(), root), spec, lsp::path_to_uri(&abs))
            });
            self.lsp.doc_cache = Some((name, found));
        }
        let (key, spec, uri) = self.lsp.doc_cache.as_ref()?.1.clone()?;
        Some(Doc { key, spec, uri })
    }

    /// Start the server for the current file if needed and bring its copy
    /// of the buffer up to date.  Returns the doc when a server is live.
    fn lsp_attach(&mut self) -> Option<Doc> {
        if !self.lsp.enabled {
            return None;
        }
        let doc = self.lsp_doc()?;
        if self.lsp.failed.contains_key(&doc.key.0) {
            return None;
        }
        if !self.lsp.servers.contains_key(&doc.key) {
            let Some(bin) = lsp::find_binary(doc.spec.cmd) else {
                self.lsp.failed.insert(doc.key.0.clone(), "not installed".into());
                return None;
            };
            match Server::start(&bin, &doc.spec, &doc.key.1) {
                Ok(s) => {
                    self.lsp.servers.insert(doc.key.clone(), s);
                }
                Err(e) => {
                    self.lsp.failed.insert(doc.key.0.clone(), e.to_string());
                    return None;
                }
            }
        }
        let text = self.lines.join("\n");
        let mut h = std::collections::hash_map::DefaultHasher::new();
        text.hash(&mut h);
        let server = self.lsp.servers.get_mut(&doc.key)?;
        server.sync(&doc.uri, doc.spec.language_id, &text, h.finish());
        Some(doc)
    }

    /// Ask for completions at the cursor.
    fn lsp_request(&mut self, trigger: Option<char>) {
        let Some(doc) = self.lsp_attach() else { return };
        let line = &self.lines[self.cy];
        let col = lsp::byte_to_utf16(line, self.cx);
        let cy = self.cy;
        if let Some(server) = self.lsp.servers.get_mut(&doc.key) {
            let id = server.complete(&doc.uri, cy, col, trigger);
            self.lsp.pending = Some((doc.key, id, cy));
        }
    }

    // ── the loop's hooks ─────────────────────────────────────────

    /// Called every tick: attach to the current file, and take in
    /// whatever the servers answered.
    pub(super) fn lsp_tick(&mut self) {
        if !self.lsp.enabled {
            return;
        }
        // Attach early so the server has loaded the project by the
        // time the first suggestion is wanted.
        if let Some(doc) = self.lsp_doc() {
            if !self.lsp.servers.contains_key(&doc.key) && !self.lsp.failed.contains_key(&doc.key.0) {
                self.lsp_attach();
            }
        }
        let mut answers = Vec::new();
        let mut dead = Vec::new();
        for (key, server) in self.lsp.servers.iter_mut() {
            for msg in server.poll() {
                match msg {
                    Incoming::Response { id, result } => answers.push((key.clone(), id, result)),
                    Incoming::Closed => dead.push(key.clone()),
                }
            }
        }
        for key in dead {
            self.lsp.servers.remove(&key);
            self.lsp.failed.insert(key.0.clone(), "exited".into());
            self.flash = Some(format!("lsp: {} exited", key.0));
        }
        for (key, id, result) in answers {
            let wanted = matches!(&self.lsp.pending, Some((k, i, _)) if *k == key && *i == id);
            if !wanted {
                continue; // an answer we stopped caring about
            }
            let (_, _, cy) = self.lsp.pending.take().unwrap();
            if cy != self.cy || self.mode != Mode::Insert || self.state != State::Normal {
                continue;
            }
            let items = lsp::parse_completion(&result);
            let start = word_start(&self.lines[self.cy], self.cx);
            self.lsp.menu = Some(Menu { items, shown: Vec::new(), sel: 0, scroll: 0, cy, start });
            self.lsp_filter();
        }
    }

    /// Re-filter the menu against the word under the cursor; close it
    /// if nothing matches.
    fn lsp_filter(&mut self) {
        let Some(menu) = self.lsp.menu.as_mut() else { return };
        let line = &self.lines[self.cy];
        let start = word_start(line, self.cx);
        if menu.cy != self.cy || menu.start != start {
            self.lsp.menu = None;
            return;
        }
        let typed = &line[start..line.floor_char_boundary(self.cx.min(line.len()))];
        let mut scored: Vec<(u8, usize)> = menu
            .items
            .iter()
            .enumerate()
            .filter_map(|(i, it)| score(&it.filter, typed).map(|s| (s, i)))
            .collect();
        // Stable: within a score, the server's order stands.
        scored.sort_by(|a, b| b.0.cmp(&a.0));
        menu.shown = scored.into_iter().map(|(_, i)| i).collect();
        // Nothing left, or only the word already typed: nothing to offer.
        let done = menu.shown.is_empty()
            || (menu.shown.len() == 1 && menu.items[menu.shown[0]].label == typed);
        if done {
            self.lsp.menu = None;
            return;
        }
        menu.sel = 0;
        menu.scroll = 0;
    }

    /// After every key: keep the menu in step with the text.
    pub(super) fn lsp_after_key(&mut self, key: &KeyEvent) {
        if std::mem::take(&mut self.lsp.consumed) {
            return;
        }
        if self.mode != Mode::Insert || self.state != State::Normal || !self.lsp.enabled {
            self.lsp.menu = None;
            self.lsp.pending = None;
            return;
        }
        let plain = !key.modifiers.intersects(KeyModifiers::CONTROL | KeyModifiers::ALT | KeyModifiers::SUPER);
        let line = &self.lines[self.cy];
        let in_word = word_start(line, self.cx) < self.cx;
        match key.code {
            KeyCode::Char('.') if plain => {
                self.lsp.menu = None;
                self.lsp_request(Some('.'));
            }
            // a path: `Vec::`, `std::io::` (Rust, C++)
            KeyCode::Char(':') if plain && line[..line.floor_char_boundary(self.cx.min(line.len()))].ends_with("::") => {
                self.lsp.menu = None;
                self.lsp_request(Some(':'));
            }
            KeyCode::Char(c) if plain && is_word(c) => {
                self.lsp_filter();
                self.lsp_request(None);
            }
            KeyCode::Backspace if in_word => {
                self.lsp_filter();
                self.lsp_request(None);
            }
            _ => {
                self.lsp.menu = None;
                self.lsp.pending = None;
            }
        }
    }

    /// Keys for the open menu (and Ctrl-Space to open one).
    /// `Some(go_on)` when the key was used up.
    pub(super) fn completion_key(&mut self, key: &KeyEvent) -> Option<bool> {
        if self.mode != Mode::Insert || self.state != State::Normal || !self.lsp.enabled {
            return None;
        }
        let ctrl = key.modifiers == KeyModifiers::CONTROL;
        if self.lsp.menu.is_none() {
            if ctrl && key.code == KeyCode::Char(' ') {
                self.lsp.consumed = true;
                self.lsp_request(None);
                let live = self.lsp_doc().is_some_and(|d| self.lsp.servers.contains_key(&d.key));
                if !live {
                    self.flash = Some(self.lsp_status());
                }
                return Some(true);
            }
            return None;
        }
        let n = self.lsp.menu.as_ref().map_or(0, |m| m.shown.len());
        let step = |m: &mut Menu, d: isize| {
            m.sel = (m.sel as isize + d).rem_euclid(n.max(1) as isize) as usize;
        };
        match key.code {
            KeyCode::Down => step(self.lsp.menu.as_mut()?, 1),
            KeyCode::Up => step(self.lsp.menu.as_mut()?, -1),
            KeyCode::Char('n') if ctrl => step(self.lsp.menu.as_mut()?, 1),
            KeyCode::Char('p') if ctrl => step(self.lsp.menu.as_mut()?, -1),
            KeyCode::Char('e') if ctrl => self.lsp.menu = None,
            KeyCode::Tab | KeyCode::Enter => {
                if !self.lsp_accept() && key.code == KeyCode::Enter {
                    // Accepting changed nothing: Enter is a newline.
                    return None;
                }
            }
            KeyCode::Char('y') if ctrl => {
                self.lsp_accept();
            }
            KeyCode::Esc => {
                self.lsp.menu = None;
                self.lsp.pending = None;
                return None; // and leave insert mode as usual
            }
            _ => return None,
        }
        self.lsp.consumed = true;
        Some(true)
    }

    /// Insert the selected item.  Returns whether the text changed.
    fn lsp_accept(&mut self) -> bool {
        let Some(menu) = self.lsp.menu.take() else { return false };
        self.lsp.pending = None;
        let Some(item) = menu.shown.get(menu.sel).map(|&i| menu.items[i].clone()) else {
            return false;
        };
        let line = &self.lines[self.cy];
        let cx = line.floor_char_boundary(self.cx.min(line.len()));
        // Replace from the server's range start (on this line) to the
        // cursor — the cursor may be past the range end by now.
        let start = match &item.edit {
            Some(e) if e.start.0 == self.cy => lsp::utf16_to_byte(line, e.start.1).min(cx),
            _ => menu.start.min(cx),
        };
        let (text, off) = if item.snippet {
            lsp::expand_snippet(&item.insert)
        } else {
            (item.insert.clone(), item.insert.len())
        };
        if line[start..cx] == text && item.additional.is_empty() {
            return false;
        }
        self.save_undo_if_needed();

        // Apply everything on the joined text, last edit first, then
        // map the cursor back to (line, col).
        let line_starts: Vec<usize> = std::iter::once(0)
            .chain(self.lines.iter().scan(0, |acc, l| {
                *acc += l.len() + 1;
                Some(*acc)
            }))
            .collect();
        let abs = |(ln, col): (usize, u32)| -> usize {
            match self.lines.get(ln) {
                Some(l) => line_starts[ln] + lsp::utf16_to_byte(l, col),
                None => line_starts[self.lines.len()] - 1,
            }
        };
        let main_start = line_starts[self.cy] + start;
        let main_end = line_starts[self.cy] + cx;
        let mut edits: Vec<(usize, usize, String)> = item
            .additional
            .iter()
            .map(|e| (abs(e.start), abs(e.end), e.text.clone()))
            .filter(|(s, e, _)| *e <= main_start || *s >= main_end) // never overlap
            .collect();
        edits.push((main_start, main_end, text));
        edits.sort_by(|a, b| b.0.cmp(&a.0));
        let mut cursor = main_start + off;
        for (s, e, t) in &edits {
            if *e <= main_start && *s < main_start {
                cursor = (cursor + t.len()).saturating_sub(e - s);
            }
        }
        let mut doc = self.lines.join("\n");
        for (s, e, t) in edits {
            if s <= e && e <= doc.len() && doc.is_char_boundary(s) && doc.is_char_boundary(e) {
                doc.replace_range(s..e, &t);
            }
        }
        self.lines = doc.split('\n').map(str::to_string).collect();
        let before = &doc[..cursor.min(doc.len())];
        self.cy = before.matches('\n').count();
        self.cx = before.len() - before.rfind('\n').map_or(0, |i| i + 1);
        self.modified = true;
        self.clamp_scroll();
        true
    }

    /// One line for `:lsp` / the flash.
    pub(super) fn lsp_status(&mut self) -> String {
        if !self.lsp.enabled {
            return "lsp: off (:lsp on)".into();
        }
        let Some(doc) = self.lsp_doc() else {
            return "lsp: no language server for this file".into();
        };
        if let Some(why) = self.lsp.failed.get(&doc.key.0) {
            let hint = if doc.key.0 == "gopls" && why == "not installed" {
                " — go install golang.org/x/tools/gopls@latest"
            } else {
                ""
            };
            return format!("lsp: {} {why}{hint}", doc.key.0);
        }
        if self.lsp.servers.contains_key(&doc.key) {
            format!("lsp: {} ✓ {}", doc.key.0, doc.key.1.display())
        } else {
            format!("lsp: {} not started", doc.key.0)
        }
    }

    // ── drawing ──────────────────────────────────────────────────

    pub(super) fn render_completion(&mut self, f: &mut Frame, area: Rect, theme: &Theme) {
        if self.mode != Mode::Insert || self.state != State::Normal {
            return;
        }
        let Some((cur_x, cur_y)) = self.cursor_screen else { return };
        let Some(menu) = self.lsp.menu.as_mut() else { return };
        if menu.shown.is_empty() || menu.cy != self.cy {
            return;
        }
        let line = &self.lines[self.cy];
        let typed_w = col_width(&line[menu.start.min(line.len())..line.floor_char_boundary(self.cx.min(line.len()))]) as u16;

        const MAX_ROWS: usize = 10;
        let rows = menu.shown.len().min(MAX_ROWS);
        if menu.sel < menu.scroll {
            menu.scroll = menu.sel;
        } else if menu.sel >= menu.scroll + rows {
            menu.scroll = menu.sel + 1 - rows;
        }
        let label_w = menu.shown.iter().map(|&i| col_width(&menu.items[i].label)).max().unwrap_or(0).min(36);
        let detail_w = menu.shown.iter().map(|&i| col_width(&menu.items[i].detail)).max().unwrap_or(0).min(34);
        // │ ƒ label  detail │
        let inner_w = (2 + label_w + if detail_w > 0 { 2 + detail_w } else { 0 }) as u16 + 1;
        let w = (inner_w + 2).min(area.width);
        let h = rows as u16 + 2;

        // Under the word being completed, or above it when there's no room.
        let below = cur_y + 1 + h <= area.y + area.height;
        let y = if below { cur_y + 1 } else { cur_y.saturating_sub(h) };
        let x = cur_x.saturating_sub(typed_w + 3).max(area.x).min(area.x + area.width.saturating_sub(w));
        let rect = Rect::new(x, y, w, h.min(area.height));

        let accent = theme.keyword.fg.unwrap_or(theme.fg);
        let border = Style::new().fg(blend_colors(theme.border, accent, 0.0, 0.6));
        let dim = theme.comment.fg.map_or(Style::new(), |c| Style::new().fg(c));
        let sel_style = selected_style(theme);

        let mut out = Vec::new();
        for (row, &i) in menu.shown.iter().enumerate().skip(menu.scroll).take(rows) {
            let it = &menu.items[i];
            let (glyph, gstyle) = kind_glyph(it.kind, theme);
            let selected = row == menu.sel;
            let label = truncate_cols(&it.label, label_w);
            let pad = " ".repeat(label_w.saturating_sub(col_width(&label)));
            let mut spans = vec![
                Span::styled(format!("{glyph} "), if selected { sel_style } else { gstyle }),
                Span::styled(format!("{label}{pad}"), if selected { sel_style } else { Style::new().fg(theme.fg) }),
            ];
            if detail_w > 0 {
                let d = truncate_cols(&it.detail, detail_w);
                let dpad = " ".repeat(detail_w.saturating_sub(col_width(&d)));
                spans.push(Span::styled(format!("  {d}{dpad} "), if selected { sel_style } else { dim }));
            } else {
                spans.push(Span::styled(" ", if selected { sel_style } else { Style::new() }));
            }
            out.push(Line::from(spans));
        }
        let count = format!(" {}/{} ", menu.sel + 1, menu.shown.len());
        let block = Block::default()
            .borders(Borders::ALL)
            .border_type(BorderType::Rounded)
            .border_style(border)
            .title_bottom(Line::from(Span::styled(count, dim)).alignment(Alignment::Right))
            .style(Style::new().bg(theme.bg));
        f.render_widget(Clear, rect);
        f.render_widget(Paragraph::new(out).block(block), rect);

        // The selected item's docs beside the menu (signature + doc
        // comment): handy when the API is new to you.
        let it = &menu.items[menu.shown[menu.sel]];
        if it.doc.trim().is_empty() && col_width(&it.detail) <= detail_w {
            return;
        }
        let right_room = (area.x + area.width).saturating_sub(rect.x + rect.width);
        let left_room = rect.x.saturating_sub(area.x);
        let doc_w = right_room.max(left_room).min(60);
        if doc_w < 24 {
            return;
        }
        let doc_x = if right_room >= doc_w { rect.x + rect.width } else { rect.x - doc_w };
        let mut text: Vec<Line> = Vec::new();
        if !it.detail.is_empty() {
            text.push(Line::from(Span::styled(it.detail.clone(), Style::new().fg(theme.fg).add_modifier(Modifier::BOLD))));
        }
        let body = it.doc.trim();
        if !body.is_empty() {
            if !text.is_empty() {
                text.push(Line::from(""));
            }
            for l in body.lines() {
                text.push(Line::from(Span::styled(l.to_string(), dim)));
            }
        }
        // Rough wrapped height, capped.
        let inner = doc_w.saturating_sub(4).max(1) as usize;
        let wrapped: usize = text
            .iter()
            .map(|l| (l.width().max(1) + inner - 1) / inner)
            .sum();
        let doc_h = (wrapped as u16 + 2).min(14).min(area.height);
        let doc_y = if below { rect.y } else { (rect.y + rect.height).saturating_sub(doc_h) };
        let doc_rect = Rect::new(doc_x, doc_y, doc_w, doc_h);
        let block = Block::default()
            .borders(Borders::ALL)
            .border_type(BorderType::Rounded)
            .border_style(border)
            .style(Style::new().bg(theme.bg))
            .padding(ratatui::widgets::Padding::horizontal(1));
        f.render_widget(Clear, doc_rect);
        f.render_widget(Paragraph::new(text).wrap(Wrap { trim: false }).block(block), doc_rect);
    }
}

/// Cut `s` to `max` terminal columns, with an ellipsis when cut.
fn truncate_cols(s: &str, max: usize) -> String {
    if col_width(s) <= max {
        return s.to_string();
    }
    let mut out = String::new();
    let mut w = 0;
    for ch in s.chars() {
        let cw = col_width(&ch.to_string());
        if w + cw + 1 > max {
            break;
        }
        out.push(ch);
        w += cw;
    }
    out.push('…');
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn word_start_stops_at_non_identifiers() {
        assert_eq!(word_start("fmt.Prin", 8), 4);
        assert_eq!(word_start("fmt.", 4), 4);
        assert_eq!(word_start("  foo_bar", 9), 2);
    }

    #[test]
    fn scoring_prefers_prefixes() {
        assert_eq!(score("Println", "Pr"), Some(3));
        assert_eq!(score("Println", "pr"), Some(2));
        assert_eq!(score("Println", "pln"), Some(1));
        assert_eq!(score("Println", "ln"), None);
    }
}
