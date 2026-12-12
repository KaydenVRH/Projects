//! Markdown preview rendering and concealed-syntax column maths.

use super::*;

/// Render a markdown document into styled chunks (one per block),
/// using the tree-sitter-md block grammar plus the inline grammar for
/// emphasis/strong/code/links.
pub(super) fn render_markdown(lines: &[String], theme: &Theme) -> Vec<MdChunk> {
    let source = lines.join("\n");
    let mut parser = tree_sitter::Parser::new();
    if parser
        .set_language(&tree_sitter_md::LANGUAGE.into())
        .is_err()
    {
        return Vec::new();
    }
    let Some(tree) = parser.parse(&source, None) else {
        return Vec::new();
    };
    let mut chunks = Vec::new();
    md_blocks(tree.root_node(), &source, theme, &mut chunks, 0);
    chunks
}

/// Walk the children of a block-level node, collecting chunks.
pub(super) fn md_blocks(node: tree_sitter::Node, source: &str, theme: &Theme, chunks: &mut Vec<MdChunk>, list_depth: usize) {
    for i in 0..node.child_count() {
        md_block(node.child(i as u32).unwrap(), source, theme, chunks, list_depth);
    }
}

/// Render one block-level markdown node into a chunk.
pub(super) fn md_block(node: tree_sitter::Node, source: &str, theme: &Theme, chunks: &mut Vec<MdChunk>, list_depth: usize) {
    let dim = Style::new().fg(theme.comment.fg.unwrap_or(theme.fg));
    let fg = Style::new().fg(theme.fg);

    match node.kind() {
        "section" | "document" => {
            md_blocks(node, source, theme, chunks, list_depth);
        }
        "list" => {
            for i in 0..node.child_count() {
                let c = node.child(i as u32).unwrap();
                if c.kind() == "list_item" {
                    md_list_item(c, source, theme, chunks, list_depth);
                } else if c.kind() == "list" {
                    md_block(c, source, theme, chunks, list_depth + 1);
                }
            }
        }
        "atx_heading" | "setext_heading" => {
            let level = md_heading_level(node);
            let base = match level {
                1 => Style::new().fg(theme.keyword.fg.unwrap_or(theme.fg)).add_modifier(Modifier::BOLD),
                2 => Style::new().fg(theme.rstype.fg.unwrap_or(theme.fg)).add_modifier(Modifier::BOLD),
                3 => Style::new().fg(theme.builtin.fg.unwrap_or(theme.fg)).add_modifier(Modifier::BOLD),
                _ => fg.add_modifier(Modifier::BOLD),
            };
            let text = md_heading_text(node, source).unwrap_or("").to_string();
            let mut lines = vec![Line::from("")];
            lines.push(Line::from(md_inline_spans(&text, theme, base)));
            if level == 1 {
                let w = text.chars().count();
                lines.push(Line::from(Span::styled("─".repeat(w), Style::new().fg(theme.border))));
            }
            lines.push(Line::from(""));
            chunks.push(md_chunk(node, lines));
        }
        "paragraph" => {
            // paragraph children are `inline` nodes
            let mut spans = Vec::new();
            for i in 0..node.child_count() {
                let c = node.child(i as u32).unwrap();
                if c.kind() == "inline" {
                    let t = c.utf8_text(source.as_bytes()).unwrap_or("").to_string();
                    spans.extend(md_inline_spans(&t, theme, fg));
                }
            }
            if !spans.is_empty() {
                chunks.push(md_chunk(node, vec![Line::from(spans)]));
            }
        }
        "fenced_code_block" | "indented_code_block" => {
            let mut info = String::new();
            let mut content: Vec<&str> = Vec::new();
            for i in 0..node.child_count() {
                let c = node.child(i as u32).unwrap();
                match c.kind() {
                    "info_string" => {
                        info = c.utf8_text(source.as_bytes()).unwrap_or("").to_string();
                    }
                    "code_fence_content" => {
                        let t = c.utf8_text(source.as_bytes()).unwrap_or("");
                        content = t.lines().collect();
                    }
                    _ => {}
                }
            }
            let mut lines = vec![Line::from(vec![
                Span::styled("```".to_string(), dim),
                Span::styled(info, Style::new().fg(theme.builtin.fg.unwrap_or(theme.fg))),
            ])];
            for l in content {
                lines.push(Line::from(Span::styled(l.to_string(), fg)));
            }
            lines.push(Line::from(Span::styled("```".to_string(), dim)));
            chunks.push(md_chunk(node, lines));
        }
        "block_quote" => {
            let text = node.utf8_text(source.as_bytes()).unwrap_or("");
            let lines = text
                .lines()
                .map(|l| {
                    let l = l.trim_start_matches('>').trim_start();
                    Line::from(vec![
                        Span::styled("│ ".to_string(), dim),
                        Span::styled(l.to_string(), fg),
                    ])
                })
                .collect();
            chunks.push(md_chunk(node, lines));
        }
        "thematic_break" => {
            chunks.push(md_chunk(node, vec![Line::from(Span::styled(
                "─".repeat(40),
                dim,
            ))]));
        }
        "html_block" => {
            let text = node.utf8_text(source.as_bytes()).unwrap_or("");
            let lines = text
                .lines()
                .map(|l| Line::from(Span::styled(l.to_string(), dim)))
                .collect();
            chunks.push(md_chunk(node, lines));
        }
        _ => {
            // tables etc.: render the raw text
            let text = node.utf8_text(source.as_bytes()).unwrap_or("");
            if !text.trim().is_empty() && node.child_count() > 0 {
                let lines = text
                    .lines()
                    .map(|l| Line::from(Span::styled(l.to_string(), fg)))
                    .collect();
                chunks.push(md_chunk(node, lines));
            }
        }
    }
}

/// Render a list item: bullet + inline content, then nested lists.
pub(super) fn md_list_item(node: tree_sitter::Node, source: &str, theme: &Theme, chunks: &mut Vec<MdChunk>, list_depth: usize) {
    let fg = Style::new().fg(theme.fg);
    let indent = "  ".repeat(list_depth);
    let mut spans = vec![Span::styled(
        format!("{indent}• "),
        Style::new().fg(theme.builtin.fg.unwrap_or(theme.fg)),
    )];
    for i in 0..node.child_count() {
        let c = node.child(i as u32).unwrap();
        if c.kind() == "paragraph" {
            for j in 0..c.child_count() {
                let gc = c.child(j as u32).unwrap();
                if gc.kind() == "inline" {
                    let t = gc.utf8_text(source.as_bytes()).unwrap_or("").to_string();
                    spans.extend(md_inline_spans(&t, theme, fg));
                }
            }
        }
    }
    chunks.push(md_chunk(node, vec![Line::from(spans)]));
    for i in 0..node.child_count() {
        let c = node.child(i as u32).unwrap();
        if c.kind() == "list" {
            md_block(c, source, theme, chunks, list_depth + 1);
        }
    }
}

pub(super) fn md_chunk(node: tree_sitter::Node, lines: Vec<Line<'static>>) -> MdChunk {
    MdChunk {
        src_start: node.start_position().row,
        lines,
    }
}

pub(super) fn md_heading_level(node: tree_sitter::Node) -> usize {
    for i in 0..node.child_count() {
        let k = node.child(i as u32).unwrap().kind();
        if let Some(rest) = k.strip_prefix("atx_h") {
            if let Some(n) = rest.chars().next().and_then(|c| c.to_digit(10)) {
                return n as usize;
            }
        }
        if k == "setext_h1_underline" {
            return 1;
        }
        if k == "setext_h2_underline" {
            return 2;
        }
    }
    6
}

/// The heading's inline text (atx: `heading_content` field; setext:
/// the paragraph child).
pub(super) fn md_heading_text<'a>(node: tree_sitter::Node<'a>, source: &'a str) -> Option<&'a str> {
    if let Some(n) = node.child_by_field_name("heading_content") {
        return n.utf8_text(source.as_bytes()).ok();
    }
    for i in 0..node.child_count() {
        let c = node.child(i as u32).unwrap();
        if c.kind() == "inline" || c.kind() == "paragraph" {
            return c.utf8_text(source.as_bytes()).ok();
        }
    }
    None
}

/// Style one piece of inline markdown: emphasis (italic), strong
/// (bold), code spans (string colour), links (underlined accent).
pub(super) fn md_inline_spans(text: &str, theme: &Theme, base: Style) -> Vec<Span<'static>> {
    let mut parser = tree_sitter::Parser::new();
    if parser
        .set_language(&tree_sitter_md::INLINE_LANGUAGE.into())
        .is_err()
    {
        return vec![Span::styled(text.to_string(), base)];
    }
    let Some(tree) = parser.parse(text, None) else {
        return vec![Span::styled(text.to_string(), base)];
    };
    let root = tree.root_node();
    let mut out: Vec<Span<'static>> = Vec::new();
    let mut last = 0;
    for i in 0..root.child_count() {
        let c = root.child(i as u32).unwrap();
        let start = c.start_byte();
        if start > last {
            out.push(Span::styled(text[last..start].to_string(), base));
        }
        md_inline_child(c, text, theme, base, &mut out);
        last = c.end_byte();
    }
    if last < text.len() {
        out.push(Span::styled(text[last..].to_string(), base));
    }
    if out.is_empty() {
        out.push(Span::styled(text.to_string(), base));
    }
    out
}

pub(super) fn md_inline_child(node: tree_sitter::Node, text: &str, theme: &Theme, base: Style, out: &mut Vec<Span<'static>>) {
    match node.kind() {
        "emphasis" => {
            let inner = md_delimited_inner(node, text);
            out.push(Span::styled(inner, base.add_modifier(Modifier::ITALIC)));
        }
        "strong_emphasis" => {
            let inner = md_delimited_inner(node, text);
            out.push(Span::styled(inner, base.add_modifier(Modifier::BOLD)));
        }
        "code_span" => {
            let inner = md_delimited_inner(node, text);
            out.push(Span::styled(inner, theme.string));
        }
        "inline_link" | "image" => {
            // show the link/alt text, not the URL
            let mut shown = false;
            for i in 0..node.child_count() {
                let c = node.child(i as u32).unwrap();
                if c.kind() == "link_text" {
                    let lt = c.utf8_text(text.as_bytes()).unwrap_or("").to_string();
                    out.push(Span::styled(
                        lt,
                        Style::new()
                            .fg(theme.builtin.fg.unwrap_or(theme.fg))
                            .add_modifier(Modifier::UNDERLINED),
                    ));
                    shown = true;
                }
            }
            if !shown {
                let t = node.utf8_text(text.as_bytes()).unwrap_or("");
                out.push(Span::styled(t.to_string(), base));
            }
        }
        _ => {
            let t = node.utf8_text(text.as_bytes()).unwrap_or("");
            if node.child_count() > 0 {
                for i in 0..node.child_count() {
                    md_inline_child(node.child(i as u32).unwrap(), text, theme, base, out);
                }
            } else if !t.is_empty() {
                out.push(Span::styled(t.to_string(), base));
            }
        }
    }
}

/// The text of a delimiter-wrapped node (emphasis, code spans) with
/// the delimiter characters stripped from both ends.
pub(super) fn md_delimited_inner(node: tree_sitter::Node, text: &str) -> String {
    let raw = node.utf8_text(text.as_bytes()).unwrap_or("");
    match raw.chars().next() {
        Some(d) if !d.is_alphanumeric() && !d.is_whitespace() => {
            raw.trim_start_matches(d).trim_end_matches(d).to_string()
        }
        _ => raw.to_string(),
    }
}

/// The style of one kind of markdown display segment.
pub(super) fn md_seg_style(kind: highlight::MdSegKind, theme: &Theme) -> Style {
    let fg = Style::new().fg(theme.fg);
    let dim = Style::new().fg(theme.comment.fg.unwrap_or(theme.fg));
    match kind {
        highlight::MdSegKind::Plain => fg,
        highlight::MdSegKind::Heading(1) => {
            fg.fg(theme.keyword.fg.unwrap_or(theme.fg)).add_modifier(Modifier::BOLD)
        }
        highlight::MdSegKind::Heading(2) => {
            fg.fg(theme.rstype.fg.unwrap_or(theme.fg)).add_modifier(Modifier::BOLD)
        }
        highlight::MdSegKind::Heading(3) => {
            fg.fg(theme.builtin.fg.unwrap_or(theme.fg)).add_modifier(Modifier::BOLD)
        }
        highlight::MdSegKind::Heading(_) => fg.add_modifier(Modifier::BOLD),
        highlight::MdSegKind::Strong => fg.add_modifier(Modifier::BOLD),
        highlight::MdSegKind::Emph => fg.add_modifier(Modifier::ITALIC),
        highlight::MdSegKind::Code => theme.string,
        highlight::MdSegKind::Link => fg
            .fg(theme.builtin.fg.unwrap_or(theme.fg))
            .add_modifier(Modifier::UNDERLINED),
        highlight::MdSegKind::Bullet => fg.fg(theme.builtin.fg.unwrap_or(theme.fg)),
        highlight::MdSegKind::QuoteMark => dim,
        highlight::MdSegKind::Fence => dim,
        highlight::MdSegKind::FenceInfo => fg.fg(theme.builtin.fg.unwrap_or(theme.fg)),
    }
}

/// Map markdown display segments to styled spans for one line.
pub(super) fn md_seg_spans(segs: &[highlight::MdSeg], theme: &Theme) -> Vec<Span<'static>> {
    segs.iter()
        .map(|s| Span::styled(s.display.clone(), md_seg_style(s.kind, theme)))
        .collect()
}

/// Effective display segments for the cursor's line: width-changing
/// concealed segments (hidden markers) that contain the cursor are
/// revealed, so the cursor is always visibly on a character and
/// moves one cell per keypress.
pub(super) fn md_cursor_segs(segs: &[highlight::MdSeg], cx: usize) -> Vec<highlight::MdSeg> {
    segs.iter()
        .map(|s| {
            let mut s = s.clone();
            if s.display != s.raw && s.start <= cx && cx < s.end {
                s.display = s.raw.clone();
            }
            s
        })
        .collect()
}

/// Display column (in terminal cells) of a raw byte offset on a
/// concealed markdown line: concealed characters contribute nothing.
pub(super) fn md_segs_col(segs: &[highlight::MdSeg], byte: usize) -> usize {    let mut col = 0usize;
    for s in segs {
        if s.end <= byte {
            col += col_width(&s.display);
        } else if s.start < byte {
            // Cursor inside the segment: visible segments contribute
            // their prefix width; concealed/replaced ones don't.
            if s.display == s.raw {
                let cut = byte - s.start;
                col += col_width(&s.display[..cut.min(s.display.len())]);
            }
        }
    }
    col
}

/// Inverse of [`md_segs_col`]: the raw byte offset whose display
/// column is at least `target` (used for horizontal scrolling on
/// concealed markdown lines).
pub(super) fn md_segs_byte_at_col(segs: &[highlight::MdSeg], target: usize) -> usize {
    let mut w = 0usize;
    for s in segs {
        let dw = col_width(&s.display);
        if w + dw > target {
            if s.display == s.raw {
                let mut c = w;
                for (i, ch) in s.display.char_indices() {
                    if c >= target {
                        return s.start + i;
                    }
                    c += char_width(ch);
                }
                return s.end;
            }
            // Concealed/replaced segment — land at its raw start.
            return s.start;
        }
        w += dw;
    }
    segs.last().map(|s| s.end).unwrap_or(0)
}

/// Display byte offset within the concatenated display text of a
/// line, for a raw byte offset (used to map selection edges onto
/// concealed markdown display spans).
pub(super) fn md_segs_display_byte(segs: &[highlight::MdSeg], byte: usize) -> usize {    let mut n = 0usize;
    for s in segs {
        if s.end <= byte {
            n += s.display.len();
        } else if s.start < byte {
            if s.display.len() == s.end - s.start {
                let cut = byte - s.start;
                n += s.display[..cut.min(s.display.len())].len();
            }
        }
    }
    n
}


// ── markdown rendered in place ───────────────────────────────────
//
// Like render-markdown.nvim: every line but the cursor's is drawn
// rendered (heading bands and icons, checkbox and bullet icons, code
// blocks, quotes, rules, table borders); the cursor's line is raw, so
// editing never happens around an icon. With kitty's text-sizing protocol
// `#` and `##` headings are drawn bigger, over two rows.

/// What each line of a markdown buffer is.
pub(super) fn md_line_kinds(lines: &[String]) -> Vec<MdLine> {
    let mut out = Vec::with_capacity(lines.len());
    let mut fence: Option<String> = None;
    for (i, l) in lines.iter().enumerate() {
        let t = l.trim_start();
        if let Some(f) = &fence {
            if t.starts_with(f.as_str()) {
                out.push(MdLine::FenceClose);
                fence = None;
            } else {
                out.push(MdLine::Code);
            }
            continue;
        }
        if t.starts_with("```") || t.starts_with("~~~") {
            fence = Some(t[..3].to_string());
            out.push(MdLine::FenceOpen(t[3..].trim().to_string()));
            continue;
        }
        let hashes = t.chars().take_while(|c| *c == '#').count();
        if (1..=6).contains(&hashes) && (t.len() == hashes || t[hashes..].starts_with(' ')) && l.len() == t.len() {
            out.push(MdLine::Heading(hashes as u8));
            continue;
        }
        let marks: String = t.chars().filter(|c| !c.is_whitespace()).collect();
        let prev_blank = i == 0 || lines[i - 1].trim().is_empty();
        if marks.len() >= 3
            && prev_blank
            && (marks.chars().all(|c| c == '-') || marks.chars().all(|c| c == '*') || marks.chars().all(|c| c == '_'))
        {
            out.push(MdLine::Rule);
            continue;
        }
        if t.starts_with('|') {
            let sep = t.chars().all(|c| matches!(c, '|' | '-' | ':' | ' ')) && t.contains('-');
            out.push(if sep { MdLine::TableSep } else { MdLine::TableRow });
            continue;
        }
        out.push(MdLine::Plain);
    }
    out
}

/// One line, rendered.
pub(super) struct MdRow {
    pub spans: Vec<Span<'static>>,
    /// A background across the whole row (heading bands, code blocks).
    pub bg: Option<Color>,
    /// A big heading, drawn after the frame with OSC 66: (level, text,
    /// content column it starts at).
    pub sized: Option<(u8, String, usize)>,
}

/// org-bullets' marks, one per level (plain Unicode, in every font).
const HEADING_ICONS: [&str; 6] = ["◉ ", "○ ", "✸ ", "✿ ", "◆ ", "◇ "];
const CHECK_OPEN: &str = "\u{F0131} ";
const CHECK_DONE: &str = "\u{F0C52} ";
const BULLETS: [&str; 4] = ["● ", "○ ", "◆ ", "◇ "];

pub(super) fn heading_colour(level: u8, theme: &Theme) -> Color {
    match level {
        1 => theme.keyword.fg,
        2 => theme.rstype.fg,
        3 => theme.builtin.fg,
        _ => theme.function.fg,
    }
    .unwrap_or(theme.fg)
}

/// How many columns a big heading's text takes (h1 2×, h2 1.5×).
pub(super) fn sized_cols(level: u8, text: &str) -> usize {
    if level == 1 {
        return 2 * col_width(text);
    }
    sized_chunks(text).iter().map(|(_, w)| 2 * w).sum()
}

/// h2's text in chunks of about four columns, each with the `w` that fits
/// it at 1.5× in a 2-row block (`s * w` columns wide).
fn sized_chunks(text: &str) -> Vec<(String, usize)> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let mut cw = 0usize;
    for ch in text.chars() {
        // A symbol (the heading's mark) goes in a chunk of its own: kitty
        // lays out a mixed chunk wrongly.
        if !ch.is_ascii() {
            if !cur.is_empty() {
                out.push((std::mem::take(&mut cur), (3 * cw).div_ceil(4).max(1)));
                cw = 0;
            }
            out.push((ch.to_string(), (3 * char_width(ch)).div_ceil(4).max(1)));
            continue;
        }
        cur.push(ch);
        cw += char_width(ch);
        if cw >= 4 {
            out.push((std::mem::take(&mut cur), (3 * cw).div_ceil(4)));
            cw = 0;
        }
    }
    if !cur.is_empty() {
        out.push((cur, (3 * cw).div_ceil(4).max(1)));
    }
    out
}

/// The escapes that draw a big heading at (x, y) (0-based screen cells).
pub(super) fn md_sized_escape(level: u8, text: &str, x: u16, y: u16, fg: Color, bg: Option<Color>) -> Vec<u8> {
    let mut out = format!("\x1b[{};{}H\x1b[0;1", y + 1, x + 1);
    if let Some((r, g, b)) = color_to_rgb(fg) {
        out.push_str(&format!(";38;2;{r};{g};{b}"));
    }
    if let Some((r, g, b)) = bg.and_then(color_to_rgb) {
        out.push_str(&format!(";48;2;{r};{g};{b}"));
    }
    out.push('m');
    let safe: String = text.chars().filter(|c| !c.is_control()).collect();
    if level == 1 {
        out.push_str(&format!("\x1b]66;s=2;{safe}\x1b\\"));
    } else {
        for (chunk, w) in sized_chunks(&safe) {
            out.push_str(&format!("\x1b]66;s=2:n=3:d=4:v=2:w={w};{chunk}\x1b\\"));
        }
    }
    out.push_str("\x1b[0m");
    out.into_bytes()
}

/// `- [ ] ` / `  * [x] `: (byte length of the prefix, checked, depth).
fn checkbox_prefix(raw: &str) -> Option<(usize, bool, usize)> {
    let t = raw.trim_start_matches([' ', '\t']);
    let indent = raw.len() - t.len();
    let b = t.as_bytes();
    if b.len() < 5 || !matches!(b[0], b'-' | b'*' | b'+') || b[1] != b' ' || b[2] != b'[' || b[4] != b']' {
        return None;
    }
    let checked = match b[3] {
        b' ' => false,
        b'x' | b'X' => true,
        _ => return None,
    };
    if b.len() > 5 && b[5] != b' ' {
        return None;
    }
    Some((indent + 5 + usize::from(b.len() > 5), checked, indent / 2))
}

/// The spans of the line from raw byte `cut` (absolute) on.
fn segs_after(segs: &[highlight::MdSeg], cut: usize, theme: &Theme) -> Vec<Span<'static>> {
    let mut out = Vec::new();
    for s in segs {
        if s.end <= cut {
            continue;
        }
        let style = md_seg_style(s.kind, theme);
        if s.start >= cut {
            out.push(Span::styled(s.display.clone(), style));
        } else if s.display == s.raw {
            let from = s.display.floor_char_boundary(cut - s.start);
            out.push(Span::styled(s.display[from..].to_string(), style));
        }
    }
    out
}

/// recall's marks on a task line: its id (`^k3f9`) and tick time
/// (`✓2026-12-10T14:02`) are hidden, its time (`@2026-12-15 09:00`,
/// `@weekly`) is lit.
fn tidy_task(spans: Vec<Span<'static>>, when: Style) -> Vec<Span<'static>> {
    // The segments split words at punctuation (`^`, `k3f9`): join runs of
    // one style first, so each mark is one word.
    let mut merged: Vec<Span<'static>> = Vec::new();
    for s in spans {
        match merged.last_mut() {
            Some(last) if last.style == s.style => {
                let joined = format!("{}{}", last.content, s.content);
                last.content = joined.into();
            }
            _ => merged.push(s),
        }
    }
    let spans = merged;
    let mut out: Vec<Span<'static>> = Vec::new();
    let mut after_date = false;
    for s in spans {
        let mut buf = String::new();
        for (k, word) in s.content.split(' ').enumerate() {
            let sep = if k > 0 { " " } else { "" };
            let id = word.strip_prefix('^').is_some_and(|x| {
                (3..=16).contains(&x.len()) && x.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')
            });
            let tick = word.starts_with('✓');
            let is_time = after_date && word.len() == 5 && word.as_bytes().get(2) == Some(&b':');
            if id || tick {
                buf.push_str(sep.trim());
                after_date = false;
                continue;
            }
            if word.starts_with('@') || is_time {
                buf.push_str(sep);
                if !buf.is_empty() {
                    out.push(Span::styled(std::mem::take(&mut buf), s.style));
                }
                out.push(Span::styled(word.to_string(), when));
                after_date = word.starts_with('@') && word.len() == 11;
                continue;
            }
            after_date = false;
            buf.push_str(sep);
            buf.push_str(word);
        }
        if !buf.is_empty() {
            out.push(Span::styled(buf, s.style));
        }
    }
    // Trailing spaces left by hidden marks.
    while let Some(last) = out.last_mut() {
        let t = last.content.trim_end().to_string();
        if t.is_empty() {
            out.pop();
        } else {
            last.content = t.into();
            break;
        }
    }
    out
}

/// Render one (non-cursor) markdown line. `base_bg` is the theme's real
/// background, to tint bands from; with `transparent` nothing gets a
/// background at all, since the terminal only lets the desktop show
/// through cells with its default background.
#[allow(clippy::too_many_arguments)]
pub(super) fn md_render_row(
    raw: &str,
    segs: &[highlight::MdSeg],
    line_start: usize,
    kind: &MdLine,
    theme: &Theme,
    base_bg: Color,
    width: usize,
    sizing: bool,
    transparent: bool,
) -> MdRow {
    let dim = Style::new().fg(theme.comment.fg.unwrap_or(theme.fg));
    let edge = Style::new().fg(blend_colors(theme.border, theme.fg, 0.0, 0.25));
    let accent = theme.keyword.fg.unwrap_or(theme.fg);
    let tint = |c: Color, by: f32| if transparent { None } else { Some(blend_colors(base_bg, c, 0.0, by)) };
    let code_bg = tint(theme.fg, 0.06);
    let plain = |spans| MdRow { spans, bg: None, sized: None };
    match kind {
        MdLine::Heading(level) => {
            let colour = heading_colour(*level, theme);
            let band = tint(colour, 0.14);
            let text: String = segs.iter().map(|s| s.display.as_str()).collect::<String>().trim().to_string();
            let icon = Span::styled(
                HEADING_ICONS[(*level as usize - 1).min(5)],
                Style::new().fg(colour).add_modifier(Modifier::BOLD),
            );
            if sizing && *level <= 2 {
                // The mark and the text, drawn big together (so the mark
                // sits on the text's line). Fit what fits, with an ellipsis.
                let full = format!("{}{text}", HEADING_ICONS[(*level as usize - 1).min(5)]);
                let mut shown = full.clone();
                if sized_cols(*level, &shown) > width {
                    let mut cut = String::new();
                    for ch in full.chars() {
                        let next = format!("{cut}{ch}…");
                        if sized_cols(*level, &next) > width {
                            break;
                        }
                        cut.push(ch);
                    }
                    shown = format!("{}…", cut.trim_end());
                }
                let cols = sized_cols(*level, &shown);
                return MdRow {
                    spans: vec![Span::raw(" ".repeat(cols))],
                    bg: band,
                    sized: Some((*level, shown, 0)),
                };
            }
            let mut spans = vec![icon];
            let style = Style::new().fg(colour).add_modifier(Modifier::BOLD);
            for s in segs {
                if !s.display.is_empty() {
                    spans.push(Span::styled(s.display.clone(), md_seg_style(s.kind, theme).patch(style)));
                }
            }
            MdRow { spans, bg: band, sized: None }
        }
        MdLine::FenceOpen(lang) => MdRow {
            spans: vec![Span::styled(
                format!(" \u{F0169} {}", if lang.is_empty() { "code" } else { lang.as_str() }),
                dim.add_modifier(Modifier::ITALIC),
            )],
            bg: code_bg,
            sized: None,
        },
        MdLine::Code => MdRow { spans: md_seg_spans(segs, theme), bg: code_bg, sized: None },
        MdLine::FenceClose => MdRow { spans: vec![], bg: code_bg, sized: None },
        MdLine::Rule => plain(vec![Span::styled("─".repeat(width), dim)]),
        MdLine::TableSep => {
            let t = raw.trim();
            let last = t.char_indices().filter(|(_, c)| *c == '|').map(|(i, _)| i).last();
            let mut out = " ".repeat(raw.len() - raw.trim_start().len());
            for (i, c) in t.char_indices() {
                out.push(match c {
                    '|' if i == 0 => '├',
                    '|' if Some(i) == last => '┤',
                    '|' => '┼',
                    _ => '─',
                });
            }
            plain(vec![Span::styled(out, edge)])
        }
        MdLine::TableRow => {
            let mut out = Vec::new();
            for sp in md_seg_spans(segs, theme) {
                let mut buf = String::new();
                for ch in sp.content.chars() {
                    if ch == '|' {
                        if !buf.is_empty() {
                            out.push(Span::styled(std::mem::take(&mut buf), sp.style));
                        }
                        out.push(Span::styled("│", edge));
                    } else {
                        buf.push(ch);
                    }
                }
                if !buf.is_empty() {
                    out.push(Span::styled(buf, sp.style));
                }
            }
            plain(out)
        }
        MdLine::Plain => {
            if let Some((len, checked, depth)) = checkbox_prefix(raw) {
                let icon_style = if checked { dim } else { Style::new().fg(accent) };
                let mut spans = vec![
                    Span::raw("  ".repeat(depth)),
                    Span::styled(if checked { CHECK_DONE } else { CHECK_OPEN }, icon_style),
                ];
                let when = Style::new().fg(theme.string.fg.unwrap_or(accent));
                let mut rest = tidy_task(segs_after(segs, line_start + len, theme), when);
                if checked {
                    for s in rest.iter_mut() {
                        s.style = s.style.patch(dim).add_modifier(Modifier::CROSSED_OUT);
                    }
                }
                spans.extend(rest);
                return plain(spans);
            }
            let mut spans = md_seg_spans(segs, theme);
            let depth = (raw.len() - raw.trim_start().len()) / 2;
            for s in spans.iter_mut() {
                if s.content == "• " {
                    *s = Span::styled(BULLETS[depth % 4], s.style);
                } else if s.content == "│ " && s.style == dim {
                    *s = Span::styled("▋ ", Style::new().fg(accent));
                }
            }
            plain(spans)
        }
    }
}
