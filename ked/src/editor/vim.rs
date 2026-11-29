//! The vim grammar: counts, operators, motions, text objects and `.`.
//!
//! Normal-mode keys are collected into a pending command until it is whole
//! (`3`, `3d`, `3di` are pending; `3diw` runs), then parsed and executed:
//!
//! ```text
//! [count] motion                 3w  f,  %  gg
//! [count] operator [count] (motion | text object | same operator)
//!                                d2w  ci"  yap  >>  dd
//! [count] simple command         x  D  J  ~  r_  p  .  *
//! ```
//!
//! Operators are `d` delete, `c` change, `y` yank, `>`/`<` indent.  A command
//! that changes the buffer is remembered (with whatever was typed in insert
//! mode, for `c`, `s`, `o`, `A`, …) so `.` can play it again.
//!
//! Keys this grammar doesn't know (`i`, `v`, `:`, `/`, `u`, arrows, …) fall
//! through to the plain normal-mode handler.

use super::*;

/// What a key sequence turned out to be.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Parse {
    /// More keys are needed.
    Incomplete,
    /// Not a grammar command: hand the key to the normal-mode handler.
    NotMine,
    /// Nonsense (`dz`): drop it.
    Invalid,
    Cmd(Cmd),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
struct Cmd {
    count: usize,
    /// Was a count typed?  (`G` is the last line, `5G` line five.)
    counted: bool,
    action: Action,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Action {
    Move(Motion),
    Operate(char, Target),
    /// `x X D C s S J ~ p P . * #`
    Simple(char),
    /// `r<c>`
    Replace(char),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Target {
    Motion(Motion),
    /// `iw`, `a"`, `i(` …: inner?, delimiter.
    Object(bool, char),
    /// The operator doubled (`dd`, `>>`): whole lines.
    Lines,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Motion {
    Left,
    Right,
    Down,
    Up,
    WordNext(bool),
    WordPrev(bool),
    WordEnd(bool),
    LineStart,
    FirstNonBlank,
    LineEnd,
    /// `gg` (count = line number).
    First,
    /// `G` (count = line number).
    Last,
    /// `f t F T` and the character.
    Find(char, char),
    /// `;` and `,`.
    RepeatFind(bool),
    Match,
    ParagraphNext,
    ParagraphPrev,
}

/// How an operator treats the span a motion covers.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Kind {
    Exclusive,
    Inclusive,
    Linewise,
}

/// A span of the buffer an operator acts on.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Span {
    /// From one position up to (not including) another.
    Chars((usize, usize), (usize, usize)),
    /// Whole lines, inclusive.
    Lines(usize, usize),
}

/// Pending keys, the last change (for `.`), the last `f`/`t`.
#[derive(Debug, Default)]
pub struct Vim {
    keys: Vec<KeyEvent>,
    chars: Vec<char>,
    last_change: Vec<KeyEvent>,
    /// The change being typed: its keys so far, and whether it has reached
    /// insert mode yet.
    recording: Option<(Vec<KeyEvent>, bool)>,
    last_find: Option<(char, char)>,
    replaying: bool,
    /// The running command's `counted`, for the motions that care.
    counted: bool,
}

impl Vim {
    /// Is a command half-typed?  Its keys then skip the keymap: after `f` or
    /// `di`, a key means itself, not whatever it is bound to.
    pub fn pending(&self) -> bool {
        !self.chars.is_empty()
    }
}

/// Character classes for word motions: blank, keyword, punctuation.
fn class(c: char, big: bool) -> u8 {
    if c.is_whitespace() {
        0
    } else if big || c.is_alphanumeric() || c == '_' {
        1
    } else {
        2
    }
}

/// Read a count (`1`–`9` then digits) from `keys[*i..]`.
fn read_count(keys: &[char], i: &mut usize) -> Option<usize> {
    let start = *i;
    while *i < keys.len() && keys[*i].is_ascii_digit() && !(*i == start && keys[*i] == '0') {
        *i += 1;
    }
    (*i > start).then(|| keys[start..*i].iter().collect::<String>().parse().unwrap_or(1))
}

/// Parse a motion at the start of `keys`; `None` when the key isn't one.
fn parse_motion(keys: &[char]) -> Option<Result<Motion, ()>> {
    let Some(&c) = keys.first() else { return Some(Err(())) };
    let need = |k: &[char]| k.get(1).copied();
    Some(Ok(match c {
        'h' => Motion::Left,
        'l' | ' ' => Motion::Right,
        'j' => Motion::Down,
        'k' => Motion::Up,
        'w' | 'W' => Motion::WordNext(c == 'W'),
        'b' | 'B' => Motion::WordPrev(c == 'B'),
        'e' | 'E' => Motion::WordEnd(c == 'E'),
        '0' => Motion::LineStart,
        '^' => Motion::FirstNonBlank,
        '$' => Motion::LineEnd,
        'G' => Motion::Last,
        '%' => Motion::Match,
        '}' => Motion::ParagraphNext,
        '{' => Motion::ParagraphPrev,
        ';' => Motion::RepeatFind(false),
        ',' => Motion::RepeatFind(true),
        'f' | 't' | 'F' | 'T' => match need(keys) {
            Some(ch) => Motion::Find(c, ch),
            None => return Some(Err(())),
        },
        'g' => match need(keys) {
            Some('g') => Motion::First,
            Some(_) => return None,
            None => return Some(Err(())),
        },
        _ => return None,
    }))
}

/// Parse a whole pending command.
fn parse(keys: &[char]) -> Parse {
    let mut i = 0;
    let count1 = read_count(keys, &mut i);
    let Some(&c) = keys.get(i) else { return Parse::Incomplete };
    let rest = &keys[i..];
    let cmd = |count: Option<usize>, action| {
        Parse::Cmd(Cmd { count: count.unwrap_or(1), counted: count.is_some(), action })
    };
    match c {
        'd' | 'c' | 'y' | '>' | '<' => {
            let mut j = i + 1;
            let count2 = read_count(keys, &mut j);
            let count = match (count1, count2) {
                (Some(a), Some(b)) => Some(a * b),
                (a, b) => a.or(b),
            };
            let Some(&next) = keys.get(j) else { return Parse::Incomplete };
            if next == c {
                return cmd(count, Action::Operate(c, Target::Lines));
            }
            if next == 'i' || next == 'a' {
                return match keys.get(j + 1) {
                    Some(&d) if "wW\"'`()b[]{}B<>p".contains(d) => {
                        cmd(count, Action::Operate(c, Target::Object(next == 'i', d)))
                    }
                    Some(_) => Parse::Invalid,
                    None => Parse::Incomplete,
                };
            }
            match parse_motion(&keys[j..]) {
                Some(Ok(m)) => cmd(count, Action::Operate(c, Target::Motion(m))),
                Some(Err(())) => Parse::Incomplete,
                None => Parse::Invalid,
            }
        }
        'r' => match rest.get(1) {
            Some(&ch) => cmd(count1, Action::Replace(ch)),
            None => Parse::Incomplete,
        },
        'x' | 'X' | 'D' | 'C' | 's' | 'S' | 'J' | '~' | 'p' | 'P' | '.' | '*' | '#' => {
            cmd(count1, Action::Simple(c))
        }
        _ => match parse_motion(rest) {
            Some(Ok(m)) => cmd(count1, Action::Move(m)),
            Some(Err(())) => Parse::Incomplete,
            // A count in front of something else (`3i`) is dropped.
            None if count1.is_some() => Parse::Invalid,
            None => Parse::NotMine,
        },
    }
}

impl Editor {
    // ── the key loop's hooks ─────────────────────────────────────

    /// Feed a normal-mode key to the grammar.  `true` when it was used.
    pub(super) fn vim_normal(&mut self, key: KeyEvent) -> bool {
        let plain = !key
            .modifiers
            .intersects(KeyModifiers::CONTROL | KeyModifiers::ALT | KeyModifiers::SUPER);
        let ch = match key.code {
            KeyCode::Char(c) if plain => Some(c),
            _ => None,
        };
        let Some(ch) = ch else {
            // Esc (or any special key) abandons a half-typed command.
            if self.vim.pending() {
                self.vim.keys.clear();
                self.vim.chars.clear();
                return true;
            }
            return false;
        };
        self.vim.keys.push(key);
        self.vim.chars.push(ch);
        match parse(&self.vim.chars) {
            Parse::Incomplete => true,
            Parse::Invalid => {
                self.vim.keys.clear();
                self.vim.chars.clear();
                true
            }
            Parse::NotMine => {
                let keys = std::mem::take(&mut self.vim.keys);
                self.vim.chars.clear();
                // Entering insert mode is a change `.` can repeat (`A;<esc>`).
                if matches!(ch, 'i' | 'a' | 'I' | 'A' | 'o' | 'O') {
                    self.vim.recording = Some((keys, false));
                }
                false
            }
            Parse::Cmd(cmd) => {
                let keys = std::mem::take(&mut self.vim.keys);
                self.vim.chars.clear();
                self.run_cmd(cmd, keys);
                true
            }
        }
    }

    /// Remember a key typed in insert mode, if a change is being recorded.
    pub(super) fn vim_record(&mut self, key: KeyEvent) {
        if let Some((keys, _)) = self.vim.recording.as_mut() {
            keys.push(key);
        }
    }

    /// Called around every normal/insert key: once a recorded change has
    /// been through insert mode and come back out, it becomes the last change.
    pub(super) fn vim_settle(&mut self) {
        let Some((_, entered)) = self.vim.recording.as_mut() else { return };
        if self.mode == Mode::Insert {
            *entered = true;
            return;
        }
        if *entered {
            let (mut keys, _) = self.vim.recording.take().unwrap();
            if keys.last().map(|k| k.code) != Some(KeyCode::Esc) {
                keys.push(KeyEvent::new(KeyCode::Esc, KeyModifiers::NONE));
            }
            self.vim.last_change = keys;
        } else {
            self.vim.recording = None;
        }
    }

    // ── running a command ───────────────────────────────────────

    fn run_cmd(&mut self, cmd: Cmd, keys: Vec<KeyEvent>) {
        let n = cmd.count;
        self.vim.counted = cmd.counted;
        match cmd.action {
            Action::Move(m) => {
                if let Some((y, x, _)) = self.motion_target(m, n, false) {
                    self.cy = y;
                    self.cx = x;
                }
            }
            Action::Operate(op, target) => {
                let Some(span) = self.target_span(op, target, n) else { return };
                self.operate(op, span);
                self.remember(keys, op == 'c');
            }
            Action::Replace(ch) => {
                let end = self.chars_right(self.cy, self.cx, n);
                if end.1 - self.cx < n || end.0 != self.cy {
                    return; // vim refuses when there aren't n characters
                }
                self.save_undo();
                let with: String = std::iter::repeat(ch).take(n).collect();
                self.lines[self.cy].replace_range(self.cx..end.1, &with);
                self.cx += with.len() - ch.len_utf8();
                self.modified = true;
                self.remember(keys, false);
            }
            Action::Simple(c) => self.run_simple(c, n, keys),
        }
    }

    fn run_simple(&mut self, c: char, n: usize, keys: Vec<KeyEvent>) {
        let motion = |m| Target::Motion(m);
        match c {
            'x' | 'X' | 'D' | 'C' | 's' | 'S' => {
                let (op, target) = match c {
                    'x' => ('d', motion(Motion::Right)),
                    'X' => ('d', motion(Motion::Left)),
                    'D' => ('d', motion(Motion::LineEnd)),
                    'C' => ('c', motion(Motion::LineEnd)),
                    's' => ('c', motion(Motion::Right)),
                    _ => ('c', Target::Lines),
                };
                if let Some(span) = self.target_span(op, target, n) {
                    // `x` on an empty line does nothing (and mustn't join).
                    if matches!(span, Span::Chars(a, b) if a == b) && op == 'd' {
                        return;
                    }
                    self.operate(op, span);
                    self.remember(keys, op == 'c');
                }
            }
            'J' => {
                let last = (self.cy + n.max(2) - 1).min(self.lines.len() - 1);
                if last == self.cy {
                    return;
                }
                self.save_undo();
                for _ in self.cy..last {
                    let next = self.lines.remove(self.cy + 1);
                    let next = next.trim_start();
                    let line = &mut self.lines[self.cy];
                    let trimmed = line.trim_end().len();
                    line.truncate(trimmed);
                    self.cx = line.len();
                    if !line.is_empty() && !next.is_empty() && !next.starts_with(')') {
                        line.push(' ');
                    }
                    line.push_str(next);
                }
                self.modified = true;
                self.remember(keys, false);
            }
            '~' => {
                let end = self.chars_right(self.cy, self.cx, n);
                if end.0 != self.cy || end.1 == self.cx {
                    return;
                }
                self.save_undo();
                let line = &mut self.lines[self.cy];
                let flipped: String = line[self.cx..end.1]
                    .chars()
                    .flat_map(|c| -> Vec<char> {
                        if c.is_uppercase() { c.to_lowercase().collect() } else { c.to_uppercase().collect() }
                    })
                    .collect();
                line.replace_range(self.cx..end.1, &flipped);
                self.cx = (self.cx + flipped.len()).min(line.len());
                self.modified = true;
                self.remember(keys, false);
            }
            'p' | 'P' => {
                let text = self.clipboard_text.repeat(n);
                if c == 'p' { self.paste_after(&text) } else { self.paste_before(&text) }
                self.remember(keys, false);
            }
            '.' => {
                if self.vim.replaying || self.vim.last_change.is_empty() {
                    return;
                }
                let change = self.vim.last_change.clone();
                self.vim.replaying = true;
                for _ in 0..n {
                    for k in &change {
                        self.handle_key(*k);
                    }
                }
                self.vim.replaying = false;
                self.vim.last_change = change;
            }
            '*' | '#' => {
                let Some((s, e)) = self.word_at(self.cy, self.cx, false) else { return };
                let word = self.lines[self.cy][s..e].to_string();
                if class(word.chars().next().unwrap_or(' '), false) == 0 {
                    return;
                }
                self.last_search = Some(word.clone());
                self.cx = s;
                for _ in 0..n {
                    if c == '*' { self.search_next() } else { self.search_prev() }
                }
                self.flash = Some(format!("/{word}"));
            }
            _ => {}
        }
    }

    /// Keep a change for `.`: now if it's done, or once its insert ends.
    fn remember(&mut self, keys: Vec<KeyEvent>, inserts: bool) {
        if self.vim.replaying {
            return;
        }
        if inserts {
            self.vim.recording = Some((keys, true));
        } else {
            self.vim.last_change = keys;
            self.vim.recording = None;
        }
    }

    // ── operators ───────────────────────────────────────────────

    /// The span an operator covers, from the cursor.
    fn target_span(&mut self, op: char, target: Target, n: usize) -> Option<Span> {
        let here = (self.cy, self.cx);
        match target {
            Target::Lines => {
                let last = (self.cy + n - 1).min(self.lines.len() - 1);
                Some(Span::Lines(self.cy, last))
            }
            Target::Object(inner, d) => self.text_object(inner, d),
            Target::Motion(m) => {
                // `cw` on a word changes to its end, like `ce` (vim's rule).
                let m = match m {
                    Motion::WordNext(big) if op == 'c' && !self.at_blank(here) => Motion::WordEnd(big),
                    m => m,
                };
                let (y, x, kind) = self.motion_target(m, n, true)?;
                let (a, b) = if (y, x) < here { ((y, x), here) } else { (here, (y, x)) };
                match kind {
                    Kind::Linewise => Some(Span::Lines(a.0, b.0)),
                    Kind::Inclusive => Some(Span::Chars(a, self.step(b).unwrap_or((b.0, self.lines[b.0].len())))),
                    Kind::Exclusive => {
                        let mut b = b;
                        // `dw` on the last word of a line stops at its end
                        // rather than eating the line break.
                        if matches!(m, Motion::WordNext(_)) && b.0 > a.0 {
                            b = (a.0, self.lines[a.0].len());
                        }
                        // An exclusive span ending at the start of a line ends
                        // at the end of the line before (`d}`).
                        if b.1 == 0 && b.0 > a.0 {
                            b = (b.0 - 1, self.lines[b.0 - 1].len());
                        }
                        Some(Span::Chars(a, b))
                    }
                }
            }
        }
    }

    /// Apply an operator to a span.
    fn operate(&mut self, op: char, span: Span) {
        match op {
            'y' => {
                let text = self.span_text(span);
                self.set_clipboard(text);
                match span {
                    Span::Chars(a, _) => (self.cy, self.cx) = a,
                    Span::Lines(a, _) => self.cy = a,
                }
            }
            '>' | '<' => {
                let (first, last) = match span {
                    Span::Chars(a, b) => (a.0, b.0),
                    Span::Lines(a, b) => (a, b),
                };
                self.save_undo();
                for line in &mut self.lines[first..=last] {
                    if op == '>' {
                        if !line.is_empty() {
                            line.insert_str(0, "    ");
                        }
                    } else {
                        let blanks = line.chars().take(4).take_while(|c| *c == ' ').count();
                        let blanks = if blanks == 0 && line.starts_with('\t') { 1 } else { blanks };
                        line.replace_range(..blanks, "");
                    }
                }
                self.cy = first;
                self.cx = self.first_non_blank(first);
                self.modified = true;
            }
            'd' | 'c' => {
                self.save_undo();
                let text = self.span_text(span);
                self.set_clipboard(text);
                match span {
                    Span::Chars(a, b) => {
                        let tail = self.lines[b.0][b.1..].to_string();
                        self.lines[a.0].truncate(a.1);
                        self.lines[a.0].push_str(&tail);
                        self.lines.drain(a.0 + 1..=b.0);
                        (self.cy, self.cx) = a;
                    }
                    Span::Lines(a, b) if op == 'c' => {
                        let indent: String =
                            self.lines[a].chars().take_while(|c| c.is_whitespace()).collect();
                        self.lines.drain(a + 1..=b);
                        self.cx = indent.len();
                        self.lines[a] = indent;
                        self.cy = a;
                    }
                    Span::Lines(a, b) => {
                        self.lines.drain(a..=b);
                        if self.lines.is_empty() {
                            self.lines.push(String::new());
                        }
                        self.cy = a.min(self.lines.len() - 1);
                        self.cx = self.first_non_blank(self.cy);
                    }
                }
                self.modified = true;
                if op == 'c' {
                    self.mode = Mode::Insert;
                    self.insert_saved = true; // the snapshot above covers it
                } else {
                    // Normal mode keeps the cursor on a character.
                    let len = self.lines[self.cy].len();
                    if self.cx >= len && len > 0 {
                        self.cx = self.lines[self.cy].floor_char_boundary(len - 1);
                    }
                }
            }
            _ => {}
        }
    }

    /// The text a span covers; whole lines end with a newline, which is how
    /// `p` knows to put them on lines of their own.
    fn span_text(&self, span: Span) -> String {
        match span {
            Span::Lines(a, b) => self.lines[a..=b].join("\n") + "\n",
            Span::Chars(a, b) if a.0 == b.0 => self.lines[a.0][a.1..b.1].to_string(),
            Span::Chars(a, b) => {
                let mut parts = vec![self.lines[a.0][a.1..].to_string()];
                parts.extend(self.lines[a.0 + 1..b.0].iter().cloned());
                parts.push(self.lines[b.0][..b.1].to_string());
                parts.join("\n")
            }
        }
    }

    // ── positions ───────────────────────────────────────────────

    /// The character at a position; the end of a line reads as a newline.
    fn char_at(&self, (y, x): (usize, usize)) -> char {
        self.lines[y][x..].chars().next().unwrap_or('\n')
    }

    fn at_blank(&self, p: (usize, usize)) -> bool {
        class(self.char_at(p), false) == 0
    }

    /// One character on, crossing into the next line after its end.
    fn step(&self, (y, x): (usize, usize)) -> Option<(usize, usize)> {
        let line = &self.lines[y];
        if x < line.len() {
            Some((y, x + line[x..].chars().next().map_or(1, char::len_utf8)))
        } else if y + 1 < self.lines.len() {
            Some((y + 1, 0))
        } else {
            None
        }
    }

    /// One character back, onto the end of the previous line from column 0.
    fn step_back(&self, (y, x): (usize, usize)) -> Option<(usize, usize)> {
        if x > 0 {
            Some((y, self.lines[y].floor_char_boundary(x - 1)))
        } else if y > 0 {
            Some((y - 1, self.lines[y - 1].len()))
        } else {
            None
        }
    }

    /// `n` characters right of a position, staying on its line.
    fn chars_right(&self, y: usize, x: usize, n: usize) -> (usize, usize) {
        let line = &self.lines[y];
        let end = line[x..].char_indices().nth(n).map_or(line.len(), |(i, _)| x + i);
        (y, end)
    }

    fn first_non_blank(&self, y: usize) -> usize {
        let line = &self.lines[y];
        line.len() - line.trim_start().len()
    }

    // ── motions ─────────────────────────────────────────────────

    /// Where a motion lands, and how an operator should treat it.
    /// `for_op` lets `l` reach past the last character (so `x` at the end of
    /// a line still deletes it).
    fn motion_target(&mut self, m: Motion, n: usize, for_op: bool) -> Option<(usize, usize, Kind)> {
        let (mut y, mut x) = (self.cy, self.cx);
        let last_line = self.lines.len() - 1;
        let kind = match m {
            Motion::Left => {
                for _ in 0..n {
                    if x == 0 { break }
                    x = self.lines[y].floor_char_boundary(x - 1);
                }
                Kind::Exclusive
            }
            Motion::Right => {
                let len = self.lines[y].len();
                (y, x) = self.chars_right(y, x, n);
                if !for_op && x >= len && len > 0 {
                    x = self.lines[y].floor_char_boundary(len - 1).max(self.cx.min(len));
                }
                Kind::Exclusive
            }
            Motion::Down | Motion::Up => {
                y = if m == Motion::Down { (y + n).min(last_line) } else { y.saturating_sub(n) };
                // `dj` on the last line has nowhere to go.
                if for_op && y == self.cy {
                    return None;
                }
                x = x.min(self.lines[y].len());
                Kind::Linewise
            }
            Motion::WordNext(big) => {
                for _ in 0..n {
                    (y, x) = self.word_next((y, x), big);
                }
                Kind::Exclusive
            }
            Motion::WordPrev(big) => {
                for _ in 0..n {
                    (y, x) = self.word_prev((y, x), big);
                }
                Kind::Exclusive
            }
            Motion::WordEnd(big) => {
                for _ in 0..n {
                    (y, x) = self.word_end((y, x), big);
                }
                Kind::Inclusive
            }
            Motion::LineStart => {
                x = 0;
                Kind::Exclusive
            }
            Motion::FirstNonBlank => {
                x = self.first_non_blank(y);
                Kind::Exclusive
            }
            Motion::LineEnd => {
                y = (y + n - 1).min(last_line);
                let len = self.lines[y].len();
                // As a cursor motion, `$` sits after the last character the
                // way ked always has; as an operator span it stops on it.
                x = if for_op && len > 0 { self.lines[y].floor_char_boundary(len - 1) } else { len };
                if for_op && len == 0 {
                    return Some((y, 0, Kind::Exclusive));
                }
                Kind::Inclusive
            }
            Motion::First | Motion::Last => {
                let explicit = self.vim.counted;
                y = if explicit { (n - 1).min(last_line) } else if m == Motion::First { 0 } else { last_line };
                x = self.first_non_blank(y);
                Kind::Linewise
            }
            Motion::Find(how, ch) => {
                if !self.vim.replaying {
                    self.vim.last_find = Some((how, ch));
                }
                x = self.find_in_line(how, ch, n, false)?;
                if how == 'f' || how == 't' { Kind::Inclusive } else { Kind::Exclusive }
            }
            Motion::RepeatFind(reverse) => {
                let (how, ch) = self.vim.last_find?;
                let how = if reverse {
                    match how { 'f' => 'F', 'F' => 'f', 't' => 'T', _ => 't' }
                } else {
                    how
                };
                x = self.find_in_line(how, ch, n, true)?;
                if how == 'f' || how == 't' { Kind::Inclusive } else { Kind::Exclusive }
            }
            Motion::Match => {
                (y, x) = self.match_pair((y, x))?;
                Kind::Inclusive
            }
            Motion::ParagraphNext | Motion::ParagraphPrev => {
                let down = m == Motion::ParagraphNext;
                for _ in 0..n {
                    // Off any blank lines, then on to the next blank one.
                    let blank = |l: &String| l.trim().is_empty();
                    let mut row = y;
                    loop {
                        let next = if down { row + 1 } else { row.wrapping_sub(1) };
                        if next > last_line { row = if down { last_line } else { 0 }; break }
                        row = next;
                        if blank(&self.lines[row]) && !blank(&self.lines[if down { row - 1 } else { row + 1 }]) {
                            break;
                        }
                    }
                    y = row;
                }
                x = if down && y == last_line && !self.lines[y].trim().is_empty() { self.lines[y].len() } else { 0 };
                Kind::Exclusive
            }
        };
        Some((y, x, kind))
    }

    fn word_next(&self, p: (usize, usize), big: bool) -> (usize, usize) {
        let start = p;
        let mut p = p;
        let cls = class(self.char_at(p), big);
        if cls != 0 {
            while let Some(q) = self.step(p) {
                p = q;
                if class(self.char_at(p), big) != cls {
                    break;
                }
            }
        }
        // Over blanks and line breaks; an empty line is a word of its own.
        while class(self.char_at(p), big) == 0 {
            if p != start && p.1 == 0 && self.lines[p.0].is_empty() {
                break;
            }
            match self.step(p) {
                Some(q) => p = q,
                None => break,
            }
        }
        p
    }

    fn word_prev(&self, p: (usize, usize), big: bool) -> (usize, usize) {
        let Some(mut p) = self.step_back(p) else { return p };
        while class(self.char_at(p), big) == 0 {
            if p.1 == 0 && self.lines[p.0].is_empty() {
                return p;
            }
            match self.step_back(p) {
                Some(q) => p = q,
                None => return p,
            }
        }
        let cls = class(self.char_at(p), big);
        while let Some(q) = self.step_back(p) {
            if q.0 != p.0 || class(self.char_at(q), big) != cls {
                break;
            }
            p = q;
        }
        p
    }

    fn word_end(&self, p: (usize, usize), big: bool) -> (usize, usize) {
        let Some(mut p) = self.step(p) else { return p };
        while class(self.char_at(p), big) == 0 {
            match self.step(p) {
                Some(q) => p = q,
                None => return p,
            }
        }
        let cls = class(self.char_at(p), big);
        while let Some(q) = self.step(p) {
            if q.0 != p.0 || class(self.char_at(q), big) != cls {
                break;
            }
            p = q;
        }
        p
    }

    /// `f t F T` on the cursor's line.  A repeated `t`/`T` (`;`) skips the
    /// character it is already against, or it would never move.
    fn find_in_line(&self, how: char, ch: char, n: usize, repeat: bool) -> Option<usize> {
        let line = &self.lines[self.cy];
        let x = self.cx;
        let mut hits = 0;
        if how == 'f' || how == 't' {
            let mut from = x + line[x..].chars().next().map_or(0, char::len_utf8);
            if repeat && how == 't' {
                from += line[from.min(line.len())..].chars().next().map_or(0, char::len_utf8);
            }
            for (i, c) in line.get(from..)?.char_indices() {
                if c == ch {
                    hits += 1;
                    if hits == n {
                        let at = from + i;
                        return Some(if how == 't' { line.floor_char_boundary(at - 1) } else { at });
                    }
                }
            }
        } else {
            let mut to = x;
            if repeat && how == 'T' && to > 0 {
                to = line.floor_char_boundary(to - 1);
            }
            for (i, c) in line[..to].char_indices().rev() {
                if c == ch {
                    hits += 1;
                    if hits == n {
                        return Some(if how == 'T' { i + c.len_utf8() } else { i });
                    }
                }
            }
        }
        None
    }

    /// `%`: the bracket on or after the cursor on its line, and its partner.
    fn match_pair(&self, (y, x): (usize, usize)) -> Option<(usize, usize)> {
        const PAIRS: [(char, char); 3] = [('(', ')'), ('[', ']'), ('{', '}')];
        let line = &self.lines[y];
        let (at, c) = line[x..].char_indices().find(|(_, c)| "()[]{}".contains(*c))?;
        let mut p = (y, x + at);
        let forward = PAIRS.iter().any(|(o, _)| *o == c);
        let (open, close) = *PAIRS.iter().find(|(o, cl)| *o == c || *cl == c)?;
        let mut depth = 0i32;
        loop {
            let here = self.char_at(p);
            if here == open { depth += if forward { 1 } else { -1 } }
            if here == close { depth += if forward { -1 } else { 1 } }
            if depth == 0 {
                return Some(p);
            }
            p = if forward { self.step(p)? } else { self.step_back(p)? };
        }
    }

    // ── text objects ────────────────────────────────────────────

    /// The run of same-class characters around `x` (`iw`), as byte bounds.
    fn word_at(&self, y: usize, x: usize, big: bool) -> Option<(usize, usize)> {
        let line = &self.lines[y];
        if line.is_empty() {
            return None;
        }
        let x = line.floor_char_boundary(x.min(line.len() - 1));
        let cls = class(line[x..].chars().next()?, big);
        let start = line[..x]
            .char_indices()
            .rev()
            .take_while(|(_, c)| class(*c, big) == cls)
            .last()
            .map_or(x, |(i, _)| i);
        let end = line[x..]
            .char_indices()
            .find(|(_, c)| class(*c, big) != cls)
            .map_or(line.len(), |(i, _)| x + i);
        Some((start, end))
    }

    fn text_object(&self, inner: bool, d: char) -> Option<Span> {
        let y = self.cy;
        match d {
            'w' | 'W' => {
                let big = d == 'W';
                let (s, e) = self.word_at(y, self.cx, big)?;
                if inner {
                    return Some(Span::Chars((y, s), (y, e)));
                }
                // `aw` takes the blanks after the word, or before it at the
                // end of a line.
                let line = &self.lines[y];
                let after = line[e..].len() - line[e..].trim_start().len();
                if after > 0 {
                    Some(Span::Chars((y, s), (y, e + after)))
                } else {
                    let before = line[..s].len() - line[..s].trim_end().len();
                    Some(Span::Chars((y, s - before), (y, e)))
                }
            }
            '"' | '\'' | '`' => {
                let line = &self.lines[y];
                let quotes: Vec<usize> = line.char_indices().filter(|(_, c)| *c == d).map(|(i, _)| i).collect();
                // The pair around the cursor, else the first pair after it.
                let pair = quotes.chunks(2).filter(|p| p.len() == 2).find(|p| self.cx <= p[1])?;
                let (open, close) = (pair[0], pair[1]);
                if inner {
                    Some(Span::Chars((y, open + 1), (y, close)))
                } else {
                    Some(Span::Chars((y, open), (y, close + 1)))
                }
            }
            'p' => {
                let blank = |row: usize| self.lines[row].trim().is_empty();
                let here = blank(y);
                let mut first = y;
                while first > 0 && blank(first - 1) == here {
                    first -= 1;
                }
                let mut last = y;
                while last + 1 < self.lines.len() && blank(last + 1) == here {
                    last += 1;
                }
                if !inner {
                    while last + 1 < self.lines.len() && blank(last + 1) {
                        last += 1;
                    }
                }
                Some(Span::Lines(first, last))
            }
            _ => {
                let (open, close) = match d {
                    '(' | ')' | 'b' => ('(', ')'),
                    '[' | ']' => ('[', ']'),
                    '{' | '}' | 'B' => ('{', '}'),
                    _ => ('<', '>'),
                };
                // Walk back to the unmatched opener, then forward to its partner.
                let mut p = (y, self.cx);
                let mut depth = 0;
                let start = loop {
                    let c = self.char_at(p);
                    if c == close && p != (y, self.cx) {
                        depth += 1;
                    } else if c == open {
                        if depth == 0 { break p }
                        depth -= 1;
                    }
                    p = self.step_back(p)?;
                };
                let end = self.match_pair_from(start, open, close)?;
                if !inner {
                    return Some(Span::Chars(start, self.step(end).unwrap_or(end)));
                }
                let inside_start = self.step(start)?;
                // A block whose brackets sit on lines of their own: its inner
                // lines, whole.
                if inside_start.1 == self.lines[inside_start.0].len()
                    && end.0 > start.0 + 1
                    && self.lines[end.0][..end.1].trim().is_empty()
                {
                    return Some(Span::Lines(start.0 + 1, end.0 - 1));
                }
                Some(Span::Chars(inside_start, end))
            }
        }
    }

    fn match_pair_from(&self, from: (usize, usize), open: char, close: char) -> Option<(usize, usize)> {
        let mut depth = 0;
        let mut p = from;
        loop {
            let c = self.char_at(p);
            if c == open { depth += 1 }
            if c == close {
                depth -= 1;
                if depth == 0 {
                    return Some(p);
                }
            }
            p = self.step(p)?;
        }
    }
}
