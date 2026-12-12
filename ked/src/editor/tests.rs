use super::*;
use super::pty::key_to_bytes;

fn key(code: KeyCode) -> KeyEvent {
    KeyEvent::new(code, KeyModifiers::NONE)
}
fn ctrl(c: char) -> KeyEvent {
    KeyEvent::new(KeyCode::Char(c), KeyModifiers::CONTROL)
}

#[test]
fn prompt_edits_at_the_cursor() {
    let mut buf = String::new();
    let mut cur = 0;
    for c in "hi x".chars() {
        assert!(edit_prompt(&mut buf, &mut cur, &key(KeyCode::Char(c))));
    }
    assert_eq!(buf, "hi x");
    assert_eq!(cur, 4);
    // Left over the x, then delete the space.
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Left));
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Backspace));
    assert_eq!(buf, "hix");
    assert_eq!(cur, 2);
    // Home, then insert at the front.
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Home));
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Char('>')));
    assert_eq!(buf, ">hix");
    assert_eq!(cur, 1);
    // Delete removes forward.
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Delete));
    assert_eq!(buf, ">ix");
}

#[test]
fn prompt_word_delete_and_clear() {
    let mut buf = "git commit -m".to_string();
    let mut cur = buf.len();
    edit_prompt(&mut buf, &mut cur, &ctrl('w'));
    assert_eq!(buf, "git commit ");
    assert_eq!(cur, 11);
    edit_prompt(&mut buf, &mut cur, &ctrl('u'));
    assert_eq!(buf, "");
    assert_eq!(cur, 0);
}

#[test]
fn prompt_unicode_moves_by_char() {
    let mut buf = "héllo".to_string();
    let mut cur = buf.len();
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Left));
    assert_eq!(cur, 5); // before 'o', not mid-'é'
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Home));
    assert_eq!(cur, 0);
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Right));
    assert_eq!(cur, 1); // after 'h'
    edit_prompt(&mut buf, &mut cur, &key(KeyCode::Right));
    assert_eq!(cur, 3); // after the two-byte 'é'
}

#[test]
fn prompt_view_scrolls_to_keep_cursor_visible() {
    assert_eq!(prompt_view("hello", 5, 10), ("hello".to_string(), 5));
    let (text, x) = prompt_view("abcdefghijklmnop", 16, 10);
    assert_eq!(text, "hijklmnop");
    assert_eq!(x, 9);
    // Spaces are preserved as cells.
    let (text, x) = prompt_view("ab cd", 5, 10);
    assert_eq!(text, "ab cd");
    assert_eq!(x, 5);
}

#[test]
fn elide_left_keeps_the_filename_visible() {
    assert_eq!(elide_left("short.rs", 20), "short.rs");
    let s = "/Users/kayden/programs/projects/ked/src/editor.rs";
    let out = elide_left(s, 20);
    assert_eq!(col_width(&out), 20);
    assert!(out.starts_with('…'));
    assert!(out.ends_with("src/editor.rs"));
    assert_eq!(elide_left("abc", 0), "abc");
    assert_eq!(elide_left("abc", 1), "…");
}

#[test]
fn col_width_counts_cells_not_bytes() {
    assert_eq!(col_width("abc"), 3);
    assert_eq!(col_width("héllo"), 5); // 2-byte char, 1 cell
    assert_eq!(col_width("日本語"), 6); // 3 wide chars
    assert_eq!(col_width("🐍"), 2); // emoji is 2 cells
    assert_eq!(col_width("a\tb"), 9); // tab advances to col 8
    assert_eq!(col_width("e\u{301}"), 1); // combining mark is 0
}

#[test]
fn byte_at_col_finds_char_boundaries() {
    let s = "héllo";
    assert_eq!(byte_at_col(s, 1), 1); // after 'h'
    assert_eq!(byte_at_col(s, 2), 3); // after 'é' (1 byte + 2 bytes)
    assert_eq!(byte_at_col(s, 99), s.len());
}

#[test]
fn visible_spans_clips_and_expands_tabs() {
    let raw = "ab\tcd";
    let gutter = Span::styled("1│".to_string(), Style::new());

    // Window: columns [0, 4) → "ab  " (tab clipped at the edge).
    let spans = vec![
        gutter.clone(),
        Span::styled(raw.to_string(), Style::new()),
    ];
    let out = visible_spans(raw, spans, 0, 4);
    let text: String = out.iter().skip(1).map(|s| s.content.as_ref()).collect();
    assert_eq!(text, "ab  ");

    // Window: columns [8, 12) → "cd" (tab is left of the window).
    let spans = vec![gutter, Span::styled(raw.to_string(), Style::new())];
    let out = visible_spans(raw, spans, byte_at_col(raw, 8), 4);
    let text: String = out.iter().skip(1).map(|s| s.content.as_ref()).collect();
    assert_eq!(text, "cd");
}

#[test]
fn visible_spans_drops_control_chars() {
    let raw = "a\x08b";
    let gutter = Span::styled("1│".to_string(), Style::new());
    let spans = vec![gutter, Span::styled(raw.to_string(), Style::new())];
    let out = visible_spans(raw, spans, 0, 8);
    let text: String = out.iter().skip(1).map(|s| s.content.as_ref()).collect();
    assert_eq!(text, "ab");
}

#[test]
fn undo_redo_roundtrip_restores_cursor() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();

    // One insert session: type "hello".
    ed.mode = Mode::Insert;
    ed.insert_saved = false;
    for ch in "hello".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    ed.mode = Mode::Normal;
    assert_eq!(ed.lines[0], "hello");
    assert_eq!(ed.cx, 5);

    // u — undo the whole session at once.
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('u'), KeyModifiers::NONE));
    assert!(ed.lines[0].is_empty());
    assert_eq!(ed.cx, 0);

    // Ctrl+R — redo it back (cursor restored too).
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('r'), KeyModifiers::CONTROL));
    assert_eq!(ed.lines[0], "hello");
    assert_eq!(ed.cx, 5);

    // Undo again — redo stack must still round-trip.
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('u'), KeyModifiers::NONE));
    assert!(ed.lines[0].is_empty());
}

#[test]
fn ctrl_chars_do_not_insert_in_insert_mode() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();

    ed.mode = Mode::Insert;
    ed.insert_saved = false;
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('s'), KeyModifiers::CONTROL));
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('r'), KeyModifiers::CONTROL));
    assert!(ed.lines[0].is_empty());

    // Ctrl+C exits insert mode back to normal.
    let keep = ed.handle_key(KeyEvent::new(KeyCode::Char('c'), KeyModifiers::CONTROL));
    assert!(keep);
    assert_eq!(ed.mode, Mode::Normal);
}

#[test]
fn bracketed_paste_inserts_literally() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();

    // Insert mode: multi-line paste types at the cursor.
    ed.mode = Mode::Insert;
    ed.insert_saved = false;
    ed.paste_from_terminal("foo\nbar");
    assert_eq!(ed.lines, vec!["foo".to_string(), "bar".to_string()]);
    assert_eq!(ed.cx, 3);
    assert_eq!(ed.cy, 1);

    // Normal mode: paste after the cursor like `p` — never as
    // commands.
    ed.mode = Mode::Normal;
    ed.paste_from_terminal("i not a command\ndd neither");
    assert!(ed.lines.contains(&"i not a command".to_string()));
    assert!(ed.lines.contains(&"dd neither".to_string()));

    // Windows line endings are normalised.
    ed.mode = Mode::Insert;
    ed.insert_saved = false;
    ed.cy = 0;
    ed.cx = 0;
    ed.paste_from_terminal("a\r\nb");
    // Inserting at col 0 splits the line: "a" stays, the rest is
    // carried onto the next line after the pasted "b".
    assert_eq!(ed.lines[0], "a");
    assert_eq!(ed.lines[1], "bfoo");
}

#[test]
fn paste_after_multiline_goes_below_cursor() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    ed.lines = vec!["one".to_string(), "two".to_string()];
    ed.cy = 0;
    ed.cx = 0;
    // Whole lines (ending in a newline) go below the cursor's line.
    ed.paste_after("x\ny\n");
    assert_eq!(ed.lines, vec!["one", "x", "y", "two"]);
    assert_eq!(ed.cy, 1);

    // Text without the trailing newline goes in after the cursor.
    ed.lines = vec!["ab".to_string()];
    ed.cy = 0;
    ed.cx = 0;
    ed.paste_after("1\n2");
    assert_eq!(ed.lines, vec!["a1", "2b"]);
}

#[test]
fn base64_roundtrip() {
    assert_eq!(base64_encode(b"ked"), "a2Vk");
    assert_eq!(base64_encode(b"ab"), "YWI=");
    assert_eq!(base64_encode(b"abc"), "YWJj");
    assert_eq!(base64_encode(b"hello world"), "aGVsbG8gd29ybGQ=");
}

#[test]
fn diff_lines_marks_added_and_changed() {
    use LineChange::*;
    let o = |v: &[&str]| v.iter().map(|s| s.to_string()).collect::<Vec<_>>();

    // Appended line.
    let d = diff_lines(&o(&["a", "b"]), &o(&["a", "b", "c"]));
    assert_eq!(d, vec![None, None, Added]);

    // Middle line changed in place.
    let d = diff_lines(&o(&["a", "b", "c"]), &o(&["a", "B", "c"]));
    assert_eq!(d, vec![None, Changed, None]);

    // Line inserted in the middle.
    let d = diff_lines(&o(&["a", "c"]), &o(&["a", "b", "c"]));
    assert_eq!(d, vec![None, Added, None]);

    // Deletion leaves nothing to mark.
    let d = diff_lines(&o(&["a", "b", "c"]), &o(&["a", "c"]));
    assert_eq!(d, vec![None, None]);

    // Two replaced by three: paired in order as two Changed
    // lines plus one Added.
    let d = diff_lines(&o(&["a", "x", "y", "d"]), &o(&["a", "p", "q", "r", "d"]));
    assert_eq!(d, vec![None, Changed, Changed, Added, None]);

    // Identical files.
    let d = diff_lines(&o(&["a", "b"]), &o(&["a", "b"]));
    assert_eq!(d, vec![None, None]);
}

#[test]
fn editing_clears_change_markers() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    ed.line_changes = Some(vec![LineChange::Added]);
    ed.save_undo();
    assert!(ed.line_changes.is_none());
}

#[test]
fn markdown_preview_renders_blocks() {
    let lines: Vec<String> = vec![
        "# Title".into(),
        "".into(),
        "Some *em* and **bold** text.".into(),
        "".into(),
        "- item one".into(),
        "  - nested".into(),
        "".into(),
        "```rust".into(),
        "let x = 1;".into(),
        "```".into(),
        "".into(),
        "> quoted".into(),
    ];
    let theme = crate::theme::ThemeKind::Default.theme();
    let chunks = render_markdown(&lines, &theme);
    let all: Vec<String> = chunks
        .iter()
        .flat_map(|c| c.lines.iter())
        .map(|l| {
            l.spans
                .iter()
                .map(|s| s.content.as_ref())
                .collect::<String>()
        })
        .collect();
    let joined = all.join("\n");
    assert!(joined.contains("Title"), "heading text missing: {joined}");
    assert!(joined.contains("Some em and bold text."));
    assert!(joined.contains("• item one"));
    assert!(joined.contains("• nested"));
    assert!(joined.contains("let x = 1;"));
    assert!(joined.contains("│ quoted"));
    // scroll mapping: the chunk containing source line 2 exists
    assert!(chunks.iter().any(|c| c.src_start <= 2));
}

#[test]
fn markdown_inline_styles() {
    let theme = crate::theme::ThemeKind::Default.theme();
    let spans = md_inline_spans("a *i* **b** `c`", &theme, Style::new().fg(theme.fg));
    let kinds: Vec<bool> = spans.iter().map(|s| {
        s.style.add_modifier.contains(Modifier::ITALIC)
            || s.style.add_modifier.contains(Modifier::BOLD)
            || s.style == theme.string
    }).collect();
    assert!(kinds.iter().any(|b| *b), "no styled spans: {spans:?}");
    let text: String = spans.iter().map(|s| s.content.as_ref()).collect();
    assert_eq!(text, "a i b c");
}

#[test]
fn markdown_conceal_segments() {
    use crate::highlight::{build_md_segs, MdSegKind};
    let src = "# My Title\nplain **bold** and *em* and `code`\n- a list\n> quoted\n";
    let segs = build_md_segs(src);

    // Line 0: "# My Title" → marker concealed, text styled.
    let l0 = segs[0].iter().map(|s| s.display.as_str()).collect::<String>();
    assert_eq!(l0, "My Title");
    assert!(segs[0].iter().any(|s| s.kind == MdSegKind::Heading(1) && s.display == "My Title"));

    // Line 1: delimiters concealed, content styled.
    let l1 = segs[1].iter().map(|s| s.display.as_str()).collect::<String>();
    assert_eq!(l1, "plain bold and em and code");
    assert!(segs[1].iter().any(|s| s.kind == MdSegKind::Strong && s.display == "bold"));
    assert!(segs[1].iter().any(|s| s.kind == MdSegKind::Emph && s.display == "em"));
    assert!(segs[1].iter().any(|s| s.kind == MdSegKind::Code && s.display == "code"));

    // Line 2: list marker replaced with a bullet (same width).
    let l2 = segs[2].iter().map(|s| s.display.as_str()).collect::<String>();
    assert_eq!(l2, "\u{2022} a list");

    // Line 3: quote marker replaced.
    let l3 = segs[3].iter().map(|s| s.display.as_str()).collect::<String>();
    assert_eq!(l3, "\u{2502} quoted");
}

#[test]
fn markdown_display_col_skips_concealed() {
    use crate::highlight::build_md_segs;
    let src = "# Title\nplain **bold** tail\n";
    let segs = build_md_segs(src);

    // Raw byte 2 is after "# " (2 raw chars) — display col 0.
    assert_eq!(md_segs_col(&segs[0], 2), 0);
    // End of raw line (7) → display col 5 ("Title").
    assert_eq!(md_segs_col(&segs[0], 7), 5);

    // Line 1 (starts at raw byte 8): "plain **bold** tail".
    // The "**" markers are concealed, so the display column does
    // not advance across them.
    assert_eq!(md_segs_col(&segs[1], 14), 6); // after "plain "
    assert_eq!(md_segs_col(&segs[1], 16), 6); // inside leading "**"
    assert_eq!(md_segs_col(&segs[1], 22), 10); // after "**bold**"
    assert_eq!(md_segs_col(&segs[1], 23), 11); // the space after
}

#[test]
fn shell_key_encoding() {
    let k = |code: KeyCode, mods: KeyModifiers| KeyEvent::new(code, mods);
    assert_eq!(
        key_to_bytes(k(KeyCode::Char('c'), KeyModifiers::CONTROL), false),
        vec![3]
    );
    assert_eq!(
        key_to_bytes(k(KeyCode::Char('x'), KeyModifiers::ALT), false),
        vec![0x1b, b'x']
    );
    assert_eq!(
        key_to_bytes(k(KeyCode::Left, KeyModifiers::NONE), false),
        b"\x1b[D".to_vec()
    );
    assert_eq!(
        key_to_bytes(k(KeyCode::Left, KeyModifiers::NONE), true),
        b"\x1bOD".to_vec()
    );
    assert_eq!(
        key_to_bytes(k(KeyCode::Up, KeyModifiers::CONTROL), false),
        b"\x1b[1;5A".to_vec()
    );
    assert_eq!(
        key_to_bytes(k(KeyCode::Backspace, KeyModifiers::NONE), false),
        vec![0x7f]
    );
    assert_eq!(
        key_to_bytes(k(KeyCode::F(5), KeyModifiers::NONE), false),
        b"\x1b[15~".to_vec()
    );
    assert_eq!(
        key_to_bytes(k(KeyCode::BackTab, KeyModifiers::NONE), false),
        b"\x1b[Z".to_vec()
    );
    assert!(key_to_bytes(
        k(KeyCode::Char('c'), KeyModifiers::SUPER),
        false
    )
    .is_empty());
}

#[test]
fn theme_selector_filters_fuzzily_and_applies() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('t'), KeyModifiers::CONTROL));
    assert_eq!(ed.state, State::Theme);
    // Unfiltered: the canonical list, in ThemeKind::all() order.
    assert_eq!(ed.theme_matches(), ThemeKind::all().to_vec());

    for ch in "tokyo".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    assert_eq!(ed.theme_query, "tokyo");
    let m = ed.theme_matches();
    assert!(m.contains(&ThemeKind::TokyoNight), "{m:?}");
    assert!(m.contains(&ThemeKind::TokyoNightDay), "{m:?}");

    // Enter applies whatever is highlighted in the filtered list.
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Enter, KeyModifiers::NONE));
    assert_eq!(ed.state, State::Normal);
    assert_eq!(ed.theme, m[0]);
}

#[test]
fn theme_selector_esc_clears_the_filter_before_closing() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('t'), KeyModifiers::CONTROL));
    for ch in "gruv".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    assert!(ed.theme_matches().contains(&ThemeKind::Gruvbox));

    // First Esc: filter cleared, selector still open.
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Esc, KeyModifiers::NONE));
    assert_eq!(ed.state, State::Theme);
    assert!(ed.theme_query.is_empty());
    assert_eq!(ed.theme_matches().len(), ThemeKind::all().len());

    // Second Esc: closed, theme unchanged.
    let before = ed.theme;
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Esc, KeyModifiers::NONE));
    assert_eq!(ed.state, State::Normal);
    assert_eq!(ed.theme, before);
}

#[test]
fn theme_selector_rejects_non_matches() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('t'), KeyModifiers::CONTROL));
    for ch in "zzzq".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    assert!(ed.theme_matches().is_empty());
    // Enter on an empty result set must not panic or change the theme.
    let before = ed.theme;
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Enter, KeyModifiers::NONE));
    assert_eq!(ed.theme, before);
    assert_eq!(ed.state, State::Theme);
}

#[test]
fn theme_selector_draws_the_filtered_rows() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;

    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    let mut term = Terminal::new(TestBackend::new(80, 24)).unwrap();

    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char('t'), KeyModifiers::CONTROL));
    term.draw(|f| ed.render(f)).unwrap();
    let unfiltered: String = term
        .backend()
        .buffer()
        .content()
        .iter()
        .map(|c| c.symbol())
        .collect();
    assert!(unfiltered.contains("theme selector"), "{unfiltered}");
    assert!(unfiltered.contains("type to filter themes"));

    for ch in "vice".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    term.draw(|f| ed.render(f)).unwrap();
    let filtered: String = term
        .backend()
        .buffer()
        .content()
        .iter()
        .map(|c| c.symbol())
        .collect();
    assert!(filtered.contains("vice-city"), "filtered screen: {filtered}");
    assert!(!filtered.contains("gruvbox"), "unrelated theme still drawn");
}


// ── the vim grammar ────────────────────────────────────────────

/// An editor holding `text`, cursor at the start.
fn vim(text: &str) -> Editor {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    ed.lines = text.split('\n').map(String::from).collect();
    ed.cy = 0;
    ed.cx = 0;
    ed
}

/// Type keys the way the terminal would send them; `<esc>` is Escape.
fn typ(ed: &mut Editor, keys: &str) {
    let mut rest = keys;
    while !rest.is_empty() {
        if let Some(after) = rest.strip_prefix("<esc>") {
            ed.handle_key(key(KeyCode::Esc));
            rest = after;
            continue;
        }
        let c = rest.chars().next().unwrap();
        ed.handle_key(key(KeyCode::Char(c)));
        rest = &rest[c.len_utf8()..];
    }
}

fn text(ed: &Editor) -> String {
    ed.lines.join("\n")
}

#[test]
fn vim_counts_move_and_dd_deletes_lines() {
    let mut ed = vim("a\nb\nc\nd\ne");
    typ(&mut ed, "3j");
    assert_eq!(ed.cy, 3);
    typ(&mut ed, "gg");
    assert_eq!(ed.cy, 0);
    typ(&mut ed, "2dd");
    assert_eq!(text(&ed), "c\nd\ne");
    typ(&mut ed, "p");
    assert_eq!(text(&ed), "c\na\nb\nd\ne", "dd'd lines paste back as lines");
    typ(&mut ed, "G");
    assert_eq!(ed.cy, 4);
    typ(&mut ed, "2G");
    assert_eq!(ed.cy, 1);
}

#[test]
fn vim_operators_take_motions() {
    let mut ed = vim("one two three four");
    typ(&mut ed, "dw");
    assert_eq!(text(&ed), "two three four");
    typ(&mut ed, "d2w");
    assert_eq!(text(&ed), "four");

    let mut ed = vim("alpha beta gamma");
    typ(&mut ed, "wD");
    assert_eq!(text(&ed), "alpha ");

    let mut ed = vim("alpha beta gamma");
    typ(&mut ed, "de");
    assert_eq!(text(&ed), " beta gamma");

    let mut ed = vim("call(a, b, c)");
    typ(&mut ed, "dt,");
    assert_eq!(text(&ed), ", b, c)");
    typ(&mut ed, "x;");
    assert_eq!(ed.cx, 1, "; repeats the t, search");

    let mut ed = vim("last word");
    typ(&mut ed, "wdw");
    assert_eq!(text(&ed), "last ", "dw at the end of a line keeps the break");
}

#[test]
fn vim_change_enters_insert_and_dot_repeats_it() {
    let mut ed = vim("foo bar\nfoo baz");
    typ(&mut ed, "cwqux<esc>");
    assert_eq!(text(&ed), "qux bar\nfoo baz");
    assert_eq!(ed.mode, Mode::Normal);
    typ(&mut ed, "j0.");
    assert_eq!(text(&ed), "qux bar\nqux baz");

    let mut ed = vim("a\nb\nc");
    typ(&mut ed, "A;<esc>j.j.");
    assert_eq!(text(&ed), "a;\nb;\nc;");

    let mut ed = vim("x1 x2 x3 x4");
    typ(&mut ed, "x..");
    assert_eq!(text(&ed), "x2 x3 x4");
}

#[test]
fn vim_text_objects() {
    let mut ed = vim("let s = \"hello world\";");
    typ(&mut ed, "fhci\"bye<esc>");
    assert_eq!(text(&ed), "let s = \"bye\";");

    let mut ed = vim("f(a, g(b), c)");
    typ(&mut ed, "fbdi(");
    assert_eq!(text(&ed), "f(a, g(), c)");
    typ(&mut ed, "0fadi(");
    assert_eq!(text(&ed), "f()");

    let mut ed = vim("one two three");
    typ(&mut ed, "wdaw");
    assert_eq!(text(&ed), "one three");
    typ(&mut ed, "yiw$p");
    assert_eq!(text(&ed), "one threethree");

    let mut ed = vim("fn main() {\n    a();\n    b();\n}");
    typ(&mut ed, "jdi{");
    assert_eq!(text(&ed), "fn main() {\n}");

    let mut ed = vim("p1\np1\n\np2");
    typ(&mut ed, "dap");
    assert_eq!(text(&ed), "p2");
}

#[test]
fn vim_simple_commands() {
    let mut ed = vim("  one\n    two");
    typ(&mut ed, "J");
    assert_eq!(text(&ed), "  one two");

    let mut ed = vim("abc");
    typ(&mut ed, "3~");
    assert_eq!(text(&ed), "ABC");
    typ(&mut ed, "0rz");
    assert_eq!(text(&ed), "zBC");

    let mut ed = vim("a\nb");
    typ(&mut ed, ">>j>>");
    assert_eq!(text(&ed), "    a\n    b");
    typ(&mut ed, "gg<j");
    assert_eq!(text(&ed), "a\nb");

    let mut ed = vim("if (x) { y }");
    typ(&mut ed, "%");
    assert_eq!(ed.cx, 5);
    typ(&mut ed, "f{%");
    assert_eq!(ed.cx, 11);

    let mut ed = vim("foo bar foo");
    typ(&mut ed, "*");
    assert_eq!(ed.cx, 8);

    // A half-typed command is dropped by Esc and doesn't leak keys.
    let mut ed = vim("abc");
    typ(&mut ed, "d<esc>l");
    assert_eq!((text(&ed), ed.cx), ("abc".to_string(), 1));
}

#[test]
fn substitute_takes_ranges_flags_and_groups() {
    let mut ed = vim("foo foo\nfoo\nbar");
    ed.exec_cmd("s/foo/baz/");
    assert_eq!(text(&ed), "baz foo\nfoo\nbar");
    ed.exec_cmd("%s/foo/qux/g");
    assert_eq!(text(&ed), "baz qux\nqux\nbar");
    ed.exec_cmd("2,3s/(\\w+)/<$1>/");
    assert_eq!(text(&ed), "baz qux\n<qux>\n<bar>");
    ed.exec_cmd("%s#<#[&#g");
    assert_eq!(text(&ed), "baz qux\n[<qux>\n[<bar>");
    ed.exec_cmd("%s/BAZ/z/i");
    assert_eq!(text(&ed), "z qux\n[<qux>\n[<bar>");
    typ(&mut ed, "u");
    assert_eq!(text(&ed), "baz qux\n[<qux>\n[<bar>", "one undo step per :s");
    // Not substitutions.
    assert!(!ed.try_substitute("sys"));
    assert!(!ed.try_substitute("keys"));
    assert!(!ed.try_substitute("shell"));
}

#[test]
fn git_marks_follow_edits_against_head() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;

    // This crate's own Cargo.toml, as committed.
    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/Cargo.toml");
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(Some(path), &cfg).unwrap();
    ed.update_git();
    if ed.git.branch.is_none() {
        return; // not in a checkout (a packaged build): nothing to test
    }
    let committed = ed.git.added + ed.git.changed;
    ed.lines.insert(0, "# a new first line".to_string());
    ed.lines[2].push_str(" # edited");
    ed.git.fetched = Some(Instant::now());
    std::thread::sleep(Duration::from_millis(250));
    ed.update_git();
    assert_ne!(ed.git.mark(0), LineChange::None);
    assert!(ed.git.added + ed.git.changed >= committed + 2);

    ed.bar_stats = true;
    let mut term = Terminal::new(TestBackend::new(140, 12)).unwrap();
    term.draw(|f| ed.render(f)).unwrap();
    let screen: String = term.backend().buffer().content().iter().map(|c| c.symbol()).collect();
    assert!(screen.contains('┃'), "gutter mark drawn");
    assert!(screen.contains(" +"), "counts in the context bar: {screen}");
}

// ── flair ──────────────────────────────────────────────────────

#[test]
fn flair_plays_every_beat_without_touching_the_text() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;

    let source = "fn main() {\n    let stars = vec![\"sirius\", \"vega\"];\n    for s in &stars {\n        println!(\"{s}\");\n    }\n}";
    for framed in [false, true] {
    for theme in ["stark", "arcane", "arcane-moonsteel", "neon", "neon-violet", "eclipse", "abyss", "forge", "frost", "phosphor", "phosphor-ultraviolet", "sakura", "tempest", "obsidian"] {
        let mut ed = vim(source);
        ed.frame = framed;
        ed.theme = ThemeKind::from_str(theme).unwrap();
        ed.animations = true;
        ed.flair.enabled = true;
        let mut term = Terminal::new(TestBackend::new(100, 30)).unwrap();
        let mut frame = |ed: &mut Editor| {
            term.draw(|f| ed.render(f)).unwrap();
            let buf = term.backend().buffer().clone();
            (0..buf.area.height)
                .map(|y| (0..buf.area.width).map(|x| buf[(x, y)].symbol().to_string()).collect::<String>())
                .collect::<Vec<_>>()
        };
        frame(&mut ed);
        // Type, delete, yank, paste, undo, jump, and every effect in flight.
        typ(&mut ed, "jA // twinkle<esc>");
        typ(&mut ed, "yyjddpuGgg");
        for _ in 0..30 {
            let screen = frame(&mut ed);
            for (row, line) in ed.lines.iter().enumerate() {
                // Framed: one more row (the panel's top) and the text
                // after the border, the number and a space.
                let shown = &screen[if framed { 2 } else { 1 } + row];
                let text: String = if framed {
                    shown.chars().skip(1 + ed.gutter_width() + 1).collect()
                } else {
                    let start = shown.find('│').unwrap() + '│'.len_utf8();
                    shown[start..].to_string()
                };
                // The text right after the gutter is exactly the line.
                assert!(
                    text.starts_with(line.as_str()),
                    "{theme} (framed: {framed}): line {row} drawn as {shown:?}"
                );
            }
            std::thread::sleep(Duration::from_millis(5));
        }
    }
    }
}

#[test]
fn scrolloff_keeps_context_and_uses_the_drawn_view() {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    ed.lines = (0..100).map(|i| format!("line {i}")).collect();
    // The last frame drew 20 rows of text (inside the panel).
    ed.view_rows = 20;
    ed.view_cols = 60;
    ed.cy = 50;
    ed.clamp_scroll();
    // Three lines stay visible below the cursor.
    assert_eq!(ed.top + 20, ed.cy + 3 + 1);
    // Moving up near the top edge scrolls with three lines above.
    ed.cy = ed.top + 1;
    ed.clamp_scroll();
    assert_eq!(ed.top, ed.cy - 3);
    // At the very top there's nothing to keep: no underflow.
    ed.cy = 0;
    ed.clamp_scroll();
    assert_eq!(ed.top, 0);
}

#[test]
fn frame_command_toggles_the_panel() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;

    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    ed.filename = Some("src/demo.rs".to_string());
    ed.lines = (0..40).map(|i| format!("let x{i} = {i};")).collect();
    let mut term = Terminal::new(TestBackend::new(80, 24)).unwrap();
    term.draw(|f| ed.render(f)).unwrap();
    let screen: String = term.backend().buffer().content().iter().map(|c| c.symbol()).collect();
    assert!(!ed.frame, "unframed by default");
    assert!(!screen.contains("╭"));
    // The language sits in the status bar.
    assert!(screen.contains("Rust"));
    assert_eq!(ed.view_rows, 22);

    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(':'), KeyModifiers::NONE));
    for ch in "frame".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Enter, KeyModifiers::NONE));
    assert!(ed.frame);
    term.draw(|f| ed.render(f)).unwrap();
    let screen: String = term.backend().buffer().content().iter().map(|c| c.symbol()).collect();
    assert!(screen.contains("╭"));
    assert!(screen.contains("demo.rs"));
    // Two bars, two frame rows: 20 rows of text.
    assert_eq!(ed.view_rows, 20);

    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(':'), KeyModifiers::NONE));
    for ch in "frame".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Enter, KeyModifiers::NONE));
    assert!(!ed.frame);
}

// ── markdown rendered in place ───────────────────────────────────

fn md_editor(lines: &[&str], sizing: bool) -> Editor {
    let cfg = crate::config::Config::default();
    let mut ed = Editor::new(None, &cfg).unwrap();
    ed.filename = Some("notes.md".to_string());
    ed.lines = lines.iter().map(|s| s.to_string()).collect();
    ed.md_render = true;
    ed.text_sizing = sizing;
    ed
}

fn screen_rows(term: &ratatui::Terminal<ratatui::backend::TestBackend>) -> Vec<String> {
    let buf = term.backend().buffer();
    (0..buf.area.height)
        .map(|y| (0..buf.area.width).map(|x| buf[(x, y)].symbol()).collect::<String>())
        .collect()
}

#[test]
fn markdown_line_kinds() {
    let lines: Vec<String> = [
        "# Title", "", "para", "---", "", "---", "```rust", "# not a heading", "```",
        "| a | b |", "|---|---|", "| 1 | 2 |", "  # indented is not a heading",
    ]
    .iter()
    .map(|s| s.to_string())
    .collect();
    let k = md_line_kinds(&lines);
    assert_eq!(k[0], MdLine::Heading(1));
    assert_eq!(k[3], MdLine::Plain, "--- under a paragraph is a setext underline, not a rule");
    assert_eq!(k[5], MdLine::Rule);
    assert_eq!(k[6], MdLine::FenceOpen("rust".into()));
    assert_eq!(k[7], MdLine::Code);
    assert_eq!(k[8], MdLine::FenceClose);
    assert_eq!((k[9].clone(), k[10].clone(), k[11].clone()), (MdLine::TableRow, MdLine::TableSep, MdLine::TableRow));
    assert_eq!(k[12], MdLine::Plain);
}

#[test]
fn tasks_render_with_icons_and_without_recall_marks() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;
    let mut ed = md_editor(
        &[
            "intro",
            "- [ ] call IT about the image !2 @2026-12-15 09:00 ^k3f9",
            "- [x] order chargers @2026-12-10 09:00 ✓2026-12-10T14:02 ^m8q0",
            "- plain bullet",
            "  - nested",
            "> a quote",
        ],
        false,
    );
    let mut term = Terminal::new(TestBackend::new(90, 12)).unwrap();
    term.draw(|f| ed.render(f)).unwrap();
    let rows = screen_rows(&term);
    let all = rows.join("\n");
    // The cursor sits on line 1 ("intro"); everything below is rendered.
    assert!(all.contains("\u{F0131} call IT about the image !2 @2026-12-15 09:00"), "{all}");
    assert!(!all.contains("^k3f9") && !all.contains("^m8q0") && !all.contains('✓'), "{all}");
    assert!(all.contains("\u{F0C52} order chargers"), "{all}");
    assert!(all.contains("● plain bullet") && all.contains("○ nested"), "{all}");
    assert!(all.contains("▋ a quote"), "{all}");
    // The checked task is struck through.
    let buf = term.backend().buffer();
    let y = rows.iter().position(|r| r.contains("order chargers")).unwrap() as u16;
    let x = rows[y as usize].find("order").map(|b| rows[y as usize][..b].chars().count()).unwrap() as u16;
    assert!(buf[(x, y)].modifier.contains(Modifier::CROSSED_OUT));

    // On the cursor's line the raw text is back, to edit.
    ed.cy = 1;
    term.draw(|f| ed.render(f)).unwrap();
    let all = screen_rows(&term).join("\n");
    assert!(all.contains("- [ ] call IT about the image !2 @2026-12-15 09:00 ^k3f9"), "{all}");
    // :render off shows the old concealed view everywhere.
    ed.md_render = false;
    term.draw(|f| ed.render(f)).unwrap();
    let all = screen_rows(&term).join("\n");
    assert!(!all.contains('\u{F0C52}'), "{all}");
}

#[test]
fn big_headings_take_two_rows_and_scrolling_counts_them() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;
    let mut lines = vec!["intro", "# Big title", "text under it", "## Second", "more"];
    let filler: Vec<String> = (0..40).map(|i| format!("line {i}")).collect();
    lines.extend(filler.iter().map(|s| s.as_str()));
    let mut ed = md_editor(&lines, true);
    let mut term = Terminal::new(TestBackend::new(80, 16)).unwrap();
    term.draw(|f| ed.render(f)).unwrap();
    assert_eq!(ed.line_rows(1), 2);
    assert_eq!(ed.line_rows(3), 2);
    assert_eq!(ed.line_rows(2), 1);
    assert_eq!(&ed.row_map[..6], &[Some(0), Some(1), None, Some(2), Some(3), None]);
    // The heading text itself is drawn with OSC 66, not into the cells.
    let out = String::from_utf8_lossy(&ed.take_graphics()).to_string();
    // The mark is part of the big text, so it sits on the text's line.
    assert!(out.contains("\x1b]66;s=2;◉ Big title\x1b\\"), "{out:?}");
    assert!(out.contains("\x1b]66;s=2:n=3:d=4:v=2:w=1;○\x1b\\\x1b]66;s=2:n=3:d=4:v=2:w=3; Sec\x1b\\"), "{out:?}");
    // Before the next frame, each big heading is taken off by a blank in
    // its top-left cell.
    let pre = String::from_utf8_lossy(&ed.take_pre_frame()).to_string();
    // (Its whole top row, so every block in it goes.)
    assert_eq!(pre.matches("\x1b[0m").count(), 4, "{pre:?}");
    assert!(pre.contains(&format!("{}\x1b[0m", " ".repeat(sized_cols(1, "◉ Big title")))), "{pre:?}");
    assert!(ed.take_pre_frame().is_empty());
    assert!(!screen_rows(&term).join("\n").contains("Big title"));
    // And the cursor is put back afterwards.
    assert!(out.ends_with(&format!("\x1b[{};{}H", ed.cursor_screen.unwrap().1 + 1, ed.cursor_screen.unwrap().0 + 1)));

    // Going down, the cursor stays in view though the headings take more rows.
    let page = ed.page_rows();
    ed.cy = 20;
    ed.clamp_scroll();
    term.draw(|f| ed.render(f)).unwrap();
    let at = ed.screen_row_of(20).expect("the cursor's line is on screen");
    assert!(at < page, "cursor row {at} of {page}");
    // Back to the top: the heading's own line shows raw when the cursor is on it.
    ed.cy = 1;
    ed.top = 0;
    term.draw(|f| ed.render(f)).unwrap();
    assert!(screen_rows(&term).join("\n").contains("# Big title"));
    assert_eq!(ed.screen_row_of(2), Some(3), "it still takes two rows");
}

#[test]
fn render_command_toggles() {
    let mut ed = md_editor(&["# x"], false);
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(':'), KeyModifiers::NONE));
    for ch in "render".chars() {
        let _ = ed.handle_key(KeyEvent::new(KeyCode::Char(ch), KeyModifiers::NONE));
    }
    let _ = ed.handle_key(KeyEvent::new(KeyCode::Enter, KeyModifiers::NONE));
    assert!(!ed.md_render);
}


#[test]
fn transparent_rendering_paints_no_backgrounds() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;
    let mut ed = md_editor(&["top", "# Title", "```rust", "let x = 1;", "```", "end"], true);
    ed.transparent = true;
    let mut term = Terminal::new(TestBackend::new(60, 12)).unwrap();
    term.draw(|f| ed.render(f)).unwrap();
    let buf = term.backend().buffer();
    let gutter = ed.gutter_width() as u16 + 1;
    // Every content cell under the cursor's line keeps the default background.
    for y in 2..9 {
        for x in gutter..60 {
            assert_eq!(buf[(x, y)].bg, Color::Reset, "cell {x},{y}");
        }
    }
    let out = String::from_utf8_lossy(&ed.take_graphics()).to_string();
    assert!(out.contains("◉ Title") && !out.contains(";48;2;"), "no background on the big text: {out:?}");
}

#[test]
fn big_headings_are_not_drawn_over_popups() {
    use ratatui::backend::TestBackend;
    use ratatui::Terminal;
    let mut ed = md_editor(&["top", "# Title", "text"], true);
    let mut term = Terminal::new(TestBackend::new(80, 24)).unwrap();
    term.draw(|f| ed.render(f)).unwrap();
    assert!(String::from_utf8_lossy(&ed.take_graphics()).contains("Title"));
    // The help panel covers the editor: the heading stays under it.
    ed.state = State::Help;
    term.draw(|f| ed.render(f)).unwrap();
    assert!(!String::from_utf8_lossy(&ed.take_graphics()).contains("Title"));
}
