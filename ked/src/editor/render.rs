//! Drawing the main view: buffer, tab bar, status line, splash screen,
//! markdown preview and file tree.

use super::*;

impl Editor {
    // ═══════════════════════════════════════════════════════════════
    //  Rendering
    // ═══════════════════════════════════════════════════════════════

    /// Draw the editor into the terminal frame.
    pub fn render(&mut self, f: &mut Frame) {
        self._frame = self._frame.wrapping_add(1);
        if self.mode != self._last_mode {
            self._mode_switched = self._frame;
            self._last_mode = self.mode;
        }

        let area = f.area();
        if area.width == 0 || area.height == 0 {
            return; // terminal too small, don't draw anything
        }

        // Full-area clear so shell-popup border artifacts don't
        // linger when the shell closes.
        f.render_widget(ratatui::widgets::Clear, area);

        // Cache dimensions for scroll clamping (called outside render).
        self.cache_w = area.width;
        self.cache_h = area.height;

        // Cache dimensions.
        let _height = area.height as usize;
        let width  = area.width as usize;

        // Split the screen: buffer bar + main content + status bar.
        // With `status_bar_top` the status bar sits above the buffer bar.
        let (bufbar_area, content_area, status_area) = if self.status_bar_top {
            let [status_area, bufbar_area, content_area] = Layout::vertical([
                Constraint::Length(1),
                Constraint::Length(1),
                Constraint::Min(1),
            ])
            .areas(area);
            (bufbar_area, content_area, status_area)
        } else {
            let [bufbar_area, content_area, status_area] = Layout::vertical([
                Constraint::Length(1),
                Constraint::Min(1),
                Constraint::Length(1),
            ])
            .areas(area);
            (bufbar_area, content_area, status_area)
        };

        // When the file tree is open, split content area horizontally.
        let (editor_area, tree_area) = if self.state == State::FileTree {
            let [t, e] = Layout::horizontal([
                Constraint::Length(self.filetree_width),
                Constraint::Min(1),
            ])
            .areas(content_area);
            (e, Some(t))
        } else {
            (content_area, None)
        };

        // Markdown preview pane (Ctrl+V): splits the remaining editor
        // area, leaving the editor fully editable.
        let is_markdown = highlight::detect_lang(
            self.filename.as_deref(),
            self.lines.first().map(|s| s.as_str()),
        ) == highlight::Lang::Markdown;
        let (editor_area, preview_area) = if self.preview && is_markdown {
            let [e, pv] = Layout::horizontal([
                Constraint::Min(1),
                Constraint::Percentage(45),
            ])
            .areas(editor_area);
            (e, Some(pv))
        } else {
            (editor_area, None)
        };

        // ── 1. main content / splash ────────────────────────────
        let mut theme = self.theme.theme();
        // Search matches get an extra "glow" while an fx mode is on:
        // the same shift as the theme, but amplified.
        let mut search_glow: Option<Color> = None;
        if self.fx_mode > 0 {
            // Quantise time to ~30 steps/sec: a full 60fps shift
            // recolours every token every frame, forcing a full
            // repaint (and cursor strobe) every frame.
            let elapsed = (self.fx_start.elapsed().as_secs_f64() * 30.0).floor() / 30.0;
            match self.fx_mode {
                1 => { // gentle: very slow ±15° hue oscillation
                    let hue = (elapsed * 3.0).sin() * 15.0;
                    theme = soft_shift_theme(&theme, hue, 0.0);
                    search_glow = Some(shift_color(theme.selection_bg, hue * 3.0, 0.12));
                }
                2 => { // breathing: very slow lightness pulse
                    let lightness = ((elapsed * 0.3).sin() * 0.5 + 0.5) * 0.08;
                    theme = soft_shift_theme(&theme, 0.0, lightness);
                    search_glow = Some(shift_color(theme.selection_bg, 0.0, lightness * 2.5));
                }
                3 => { // warm: very slow drift between amber and purple
                    let hue = (elapsed * 2.0).sin() * 25.0 + 270.0;
                    theme = soft_shift_theme(&theme, hue, 0.0);
                    search_glow = Some(shift_color(theme.selection_bg, hue * 2.5, 0.12));
                }
                _ => {}
            }
        } else if self.animations && self.last_search.is_some() {
            // No fx mode: search matches still pulse gently, like the
            // active-tab shimmer.
            let pulse = 0.5 + 0.5 * (self._frame as f64 * 0.12).sin();
            search_glow = Some(blend_colors(
                theme.selection_bg,
                theme.fg,
                0.0,
                (pulse * 0.12) as f32,
            ));
        }
        // Transparent content background
        if self.transparent {
            theme.bg = Color::Reset;
        }
        // Apply opacity to UI chrome
        if self.opacity < 1.0 {
            theme.status_bg = Color::Reset;
        }
        let is_splash = self.filename.is_none()
            && self.lines.len() == 1
            && self.lines[0].is_empty();
        // The editor's panel: drawn first, the text goes inside it.
        let framed = self.frame && !is_splash && editor_area.width >= 30 && editor_area.height >= 6;
        let editor_area = if framed { self.render_frame(f, editor_area, &theme) } else { editor_area };
        let is_visual = self.state == State::Visual;
        let sel_bounds = if is_visual {
            self.selection_anchor.filter(|&(ay, ax)| ay != self.cy || ax != self.cx)
                .map(|_| self.selection_bounds())
        } else {
            None
        };
        if is_splash {
            self.render_splash(f, editor_area, &theme);
        } else {
        // Re-parse the buffer for highlighting if it changed.
        self.ensure_highlight();
        let gutter = self.gutter_width() + 1;
        let mut lines_vec: Vec<Line> = Vec::new();
        let visible_lines = editor_area.height as usize;
        let visible_content_cols = editor_area.width.saturating_sub(gutter as u16) as usize;
        self.view_rows = editor_area.height;
        self.view_cols = visible_content_cols as u16;
        // The cursor's line: tinted, with its number lit in the accent.
        let accent = theme.keyword.fg.unwrap_or(theme.fg);
        // Blended from the theme's own background, so it shows on a
        // transparent one too.
        let base_bg = self.theme.theme().bg;
        let cursor_bg = if self.cursorline && !is_visual && color_to_rgb(base_bg).is_some() {
            Some(blend_colors(base_bg, accent, 0.0, 0.09))
        } else {
            None
        };

        // Inline images (kitty graphics protocol): find the markdown
        // references in view and the cell rectangle each occupies.
        let md_images = if self.inline_images && self.graphics.supported && is_markdown {
            crate::graphics::visible_images(
                &self.lines,
                self.cy,
                self.top,
                visible_lines,
                self.filename.as_deref().and_then(|f| Path::new(f).parent()),
                visible_content_cols as u16,
                &self.graphics,
                self.mode == Mode::Insert,
            )
        } else {
            Vec::new()
        };

        // Markdown rendered in place: every line but the cursor's (and not
        // while selecting, whose maths is in concealed-segment space).
        let render_md = is_markdown && self.md_rendering() && !is_visual;
        // Which buffer line each screen row shows: a big heading takes two.
        let mut row_map: Vec<Option<usize>> = Vec::with_capacity(visible_lines);
        {
            let mut r = self.top;
            while row_map.len() < visible_lines {
                row_map.push(Some(r));
                if r < self.lines.len() && self.line_rows(r) == 2 && row_map.len() < visible_lines {
                    row_map.push(None);
                }
                r += 1;
            }
        }
        // Big headings to draw after the frame: (x, y, level, text, bg).
        let mut sized: Vec<(u16, u16, u8, String, Option<Color>)> = Vec::new();
        let mut last_band: Option<Color> = None;

        for row in 0..visible_lines {
            // The second row of a big heading: its band, and nothing else.
            let Some(buf_row) = row_map[row] else {
                let bg = last_band.unwrap_or(theme.bg);
                lines_vec.push(
                    Line::from(vec![
                        Span::raw(" ".repeat(gutter)),
                        Span::raw(" ".repeat(visible_content_cols)),
                    ])
                    .style(Style::new().bg(bg)),
                );
                continue;
            };
            let on_cursor = buf_row == self.cy && cursor_bg.is_some();
            // A rendered markdown line: decorations, and maybe a band.
            let md_row = if render_md && buf_row != self.cy && buf_row < self.lines.len() {
                let kind = self.md_kinds.1.get(buf_row).cloned().unwrap_or(MdLine::Plain);
                let segs = self.highlight.as_ref().and_then(|h| h.md_line(buf_row)).unwrap_or(&[]);
                Some(md_render_row(
                    &self.lines[buf_row],
                    segs,
                    self.md_line_start(buf_row),
                    &kind,
                    &theme,
                    self.theme.theme().bg,
                    visible_content_cols,
                    self.text_sizing,
                    self.transparent,
                ))
            } else {
                None
            };
            let row_bg = if on_cursor {
                cursor_bg.unwrap()
            } else {
                md_row.as_ref().and_then(|r| r.bg).unwrap_or(theme.bg)
            };
            last_band = Some(row_bg);
            if let Some((level, text, col)) = md_row.as_ref().and_then(|r| r.sized.clone()) {
                sized.push((
                    editor_area.x + gutter as u16 + col as u16,
                    editor_area.y + row as u16,
                    level,
                    text,
                    md_row.as_ref().and_then(|r| r.bg),
                ));
            }
            let style = Style::new().fg(theme.fg).bg(row_bg);
            let line_style = Style::new().bg(row_bg);

            if buf_row >= self.lines.len() {
                // Past EOF: show "~" filler lines (like vim).
                let tilde = Span::styled("~", theme.tilde);
                lines_vec.push(
                    Line::from(vec![
                        Span::raw(" ".repeat(gutter + 1)),
                        tilde,
                    ]).style(line_style),
                );
                continue;
            }

            // A row covered by an inline image: leave the cells blank;
            // the image itself is placed after the frame is painted.
            if md_images
                .iter()
                .any(|im| buf_row >= im.line && buf_row < im.line + im.rows as usize)
            {
                lines_vec.push(
                    Line::from(vec![
                        Span::styled(
                            format!("{:>width$}│", buf_row + 1, width = gutter - 1),
                            theme.line_number,
                        ),
                        Span::raw(" ".repeat(visible_content_cols)),
                    ])
                    .style(line_style),
                );
                continue;
            }

            // (a) line number gutter
            let line_num = format!("{:>width$}", buf_row + 1, width = gutter - 1);
            let num_span = if buf_row == self.cy {
                Span::styled(line_num, Style::new().fg(accent).add_modifier(Modifier::BOLD))
            } else {
                Span::styled(line_num, theme.line_number)
            };
            // The bar after the number carries the git mark.
            let bar_span = match self.git.mark(buf_row) {
                LineChange::Added => Span::styled("┃", Style::new().fg(GIT_ADDED)),
                LineChange::Changed => Span::styled("┃", Style::new().fg(GIT_CHANGED)),
                LineChange::None => Span::styled(if self.frame { " " } else { "│" }, theme.line_number),
            };

            // (b) highlighted content (tree-sitter, cached per edit).
            // Markdown lines render from concealed display segments;
            // on the cursor line, markers under the cursor are
            // revealed.
            let raw = &self.lines[buf_row];
            let md_segs: Option<Vec<highlight::MdSeg>> = if render_md && buf_row == self.cy {
                // The cursor's line, raw.
                None
            } else {
                self.highlight
                    .as_ref()
                    .and_then(|h| h.md_line(buf_row))
                    .map(|s| s.to_vec())
            };
            let md_segs = match &md_segs {
                Some(segs) if buf_row == self.cy => {
                    let abs = self.md_line_start(buf_row) + self.cx;
                    Some(md_cursor_segs(segs, abs))
                }
                other => other.clone(),
            };
            let highlighted = if let Some(r) = &md_row {
                r.spans.clone()
            } else if let Some(segs) = &md_segs {
                md_seg_spans(segs, &theme)
            } else {
                match &self.highlight {
                    Some(h) => h.spans(buf_row, &theme),
                    None => vec![Span::styled(raw.to_string(), style)],
                }
            };

            // Build the line: gutter + content, with search-match
            // highlighting if there's an active query.
            let mut spans = vec![num_span];
            if let Some(ref query) = self.last_search {
                if !query.is_empty() && raw.contains(query.as_str()) {
                    let mut content_spans = Vec::new();
                    for span in highlighted {
                        let text = span.content.to_string();
                        let mut last = 0;
                        for (start, m) in text.match_indices(query.as_str()) {
                            if start > last {
                                content_spans.push(Span::styled(
                                    text[last..start].to_string(),
                                    span.style,
                                ));
                            }
                            // Search matches glow with the fx mode
                            // (brighter than the rest of the theme).
                            let match_bg = search_glow.unwrap_or(theme.selection_bg);
                            let match_style = Style::default()
                                .bg(match_bg)
                                .patch(span.style);
                            content_spans.push(Span::styled(m.to_string(), match_style));
                            last = start + m.len();
                        }
                        if last < text.len() {
                            content_spans.push(Span::styled(
                                text[last..].to_string(),
                                span.style,
                            ));
                        }
                    }
                    spans.extend(content_spans);
                } else {
                    spans.extend(highlighted);
                }
            } else {
                spans.extend(highlighted);
            }

            // Visual mode selection highlighting (character-granular).
            if let Some((sy, ey, sx, ex)) = sel_bounds {
                if buf_row >= sy && buf_row <= ey {
                    let fully = buf_row > sy && buf_row < ey;
                    // On concealed markdown lines the selection edges
                    // are display-space offsets.
                    let (sel_start, sel_end, full_len) = if let Some(segs) = &md_segs {
                        let total: usize = segs.iter().map(|s| s.display.len()).sum();
                        (
                            if buf_row == sy { md_segs_display_byte(segs, sx) } else { 0 },
                            if buf_row == ey { md_segs_display_byte(segs, ex) } else { total },
                            total,
                        )
                    } else {
                        (
                            if buf_row == sy { sx } else { 0 },
                            if buf_row == ey { ex } else { raw.len() },
                            raw.len(),
                        )
                    };
                    if fully || (sel_start <= 0 && sel_end >= full_len) {
                        // Entire content row selected — paint every span.
                        for span in spans.iter_mut().skip(1) {
                            span.style = span.style.patch(
                                Style::new().bg(theme.selection_bg));
                        }
                    } else {
                        // Partially selected row — split at selection edges.
                        let mut rebuilt = vec![spans[0].clone()];
                        let mut offset = 0usize;
                        for span in spans.drain(1..) {
                            let text = span.content.to_string();
                            let span_end = offset + text.len();
                            if span_end <= sel_start || offset >= sel_end {
                                rebuilt.push(span);
                            } else if offset >= sel_start && span_end <= sel_end {
                                let mut s = span;
                                s.style = s.style.patch(
                                    Style::new().bg(theme.selection_bg));
                                rebuilt.push(s);
                            } else {
                                // Span straddles a selection edge — split.
                                let s = span;
                                // part before selection
                                if sel_start > offset {
                                    let end = sel_start - offset;
                                    rebuilt.push(Span::styled(
                                        text[..end].to_string(), s.style));
                                }
                                // selected part
                                let m_start = offset.max(sel_start) - offset;
                                let m_end = span_end.min(sel_end) - offset;
                                if m_start < m_end {
                                    rebuilt.push(Span::styled(
                                        text[m_start..m_end].to_string(),
                                        s.style.patch(Style::new().bg(theme.selection_bg))));
                                }
                                // part after selection
                                if sel_end < span_end {
                                    rebuilt.push(Span::styled(
                                        text[(sel_end - offset)..].to_string(), s.style));
                                }
                            }
                            offset = span_end;
                        }
                        spans = rebuilt;
                    }
                }
            }

            // Clip content spans to the visible horizontal window
            // (in terminal cells), expanding tabs to spaces so the
            // frame never desynchronises.  Markdown lines clip their
            // concealed display spans by cell directly.
            let mut line_spans = if let Some(r) = &md_row {
                // Rendered: clipped by cell, from the left edge, and a band
                // (heading, code) carried on to the right edge.
                let mut v = vec![spans[0].clone()];
                let body = clip_spans_cells(spans[1..].to_vec(), 0, visible_content_cols);
                let used: usize = body.iter().map(|s| col_width(&s.content)).sum();
                v.extend(body);
                if let Some(bg) = r.bg.filter(|_| !on_cursor) {
                    v.push(Span::styled(
                        " ".repeat(visible_content_cols.saturating_sub(used)),
                        Style::new().bg(bg),
                    ));
                }
                v
            } else if let Some(segs) = &md_segs {
                let left_col = md_segs_col(segs, self.md_line_start(buf_row) + self.left);
                let mut v = vec![spans[0].clone()];
                v.extend(clip_spans_cells(
                    spans[1..].to_vec(),
                    left_col,
                    visible_content_cols,
                ));
                v
            } else {
                visible_spans(raw, spans, self.left, visible_content_cols)
            };
            // The git bar goes in after clipping: everything above treats
            // span 0 as the whole gutter.
            line_spans.insert(1, bar_span);
            // Right-gutter marker for externally changed lines.
            decorate_change_marker(
                &mut line_spans,
                buf_row,
                visible_content_cols,
                line_style,
                &theme,
                &self.line_changes,
                self.change_age,
            );
            lines_vec.push(Line::from(line_spans).style(line_style));
        }

        // Wrap in Paragraph and render.  We explicitly set the width
        // so long lines don't wrap (we handle horiz scroll ourselves).
        let content = Text::from(lines_vec);
        // Clear the entire content area first so shell-overlay artifacts
        // (text that rendered past the line-number gutter) don't ghost.
        f.render_widget(ratatui::widgets::Clear, editor_area);
        let paragraph = Paragraph::new(content)
            .style(Style::new().bg(theme.bg));
        f.render_widget(paragraph, editor_area);
        self.row_map = row_map;
        // Queue kitty-graphics placements for the images blanked above.
        self.queue_md_images(&md_images, editor_area, gutter);
        // The big headings are drawn at the very end, over whatever of
        // them no popup covers.
        self.sized_queue = sized;
        } // end else (normal content)

        // ── 2. buffer bar ──────────────────────────────────────────
        self.render_buffer_bar(f, bufbar_area, &theme);

        // ── 3. status bar ────────────────────────────────────────
        self.render_status(f, status_area, width, &theme);

        // ── 4. cursor position ───────────────────────────────────
        if let Some((prefix, buf)) = self.prompt_parts() {
            // The pill: its two rounded ends, the trimmed label, a space.
            let pw = col_width(prefix.trim()) as u16 + 3;
            let buf_width = status_area.width.saturating_sub(pw).max(1);
            let (_, off) = prompt_view(buf, self.prompt_cursor, buf_width);
            let x = (status_area.x + pw + off)
                .min(status_area.x + status_area.width.saturating_sub(1));
            self.cursor_screen = Some((x, status_area.y));
            f.set_cursor_position(Position::new(x, status_area.y));
        } else if self.state == State::Shell {
            // The shell sets (or hides) the cursor itself; parking the buffer
            // cursor here as well would drag the caret back out of the popup.
            self.cursor_screen = None;
        } else if is_splash {
            self.cursor_screen = Some((0, 0));
            f.set_cursor_position(Position::new(0, 0));
        } else if let Some(gutter) = self.gutter_width().checked_add(1) {
            let cy_screen = self.screen_row_of(self.cy).unwrap_or(0) as u16;
            // Cursor column in cells: convert byte offsets through
            // visual widths (concealed markdown chars contribute
            // nothing) so the cursor always sits on its character.
            let line = &self.lines[self.cy];
            let cx = line.floor_char_boundary(self.cx.min(line.len()));
            let left = line.floor_char_boundary(self.left.min(line.len()));
            let cx_screen = self
                .display_col(cx)
                .saturating_sub(self.display_col(left)) as u16
                + gutter as u16;
            if cy_screen < editor_area.height {
                let cursor_x = editor_area.x + cx_screen;
                let cursor_y = editor_area.y + cy_screen;
                self.cursor_screen = Some((cursor_x, cursor_y));
                f.set_cursor_position(Position::new(cursor_x, cursor_y));
            }
        }

        // ── flair: the flagship themes' animations, over the text ──
        if !is_splash {
            let gutter = self.gutter_width() as u16 + 1;
            let buf = f.buffer_mut();
            self.render_flair(buf, editor_area, gutter, &theme);
        }

        // ── 4. overlays ──────────────────────────────────────────
        // The preview pane draws under popups but over the editor.
        if let Some(pv) = preview_area {
            self.render_preview(f, pv, &theme);
        }
        match self.state {
            State::Command if !self.cmd_buf.is_empty() => {
                // Command is shown in the status bar already;
                // no separate overlay needed.
            }
            State::Finder => self.render_finder(f, area, &theme),
            State::Music => self.render_music(f, area, &theme),
            State::Theme => self.render_theme(f, area, &theme),
            State::Run => self.render_run(f, area, &theme),
            State::Shell => self.render_shell(f, area),
            State::FileTree => {
                if let Some(tree_area) = tree_area {
                    self.render_filetree(f, tree_area, &theme);
                }
            }
            State::SysInfo => self.render_sysinfo(f, area, &theme),
            State::Help => self.render_help(f, area, &theme),
            State::Memories => self.render_memories(f, area, &theme),
            State::Memo => {}
            State::Planner => self.render_planner(f, area, &theme),
            _ => {}
        }
        // The completion menu, under the cursor.
        self.render_completion(f, area, &theme);

        // Big headings (kitty text sizing), drawn over their blank cells
        // every frame: anything the frame wrote there has wiped them. One
        // that a popup, menu or panel now covers is left out, or it would
        // be drawn on top of it.
        let queue = std::mem::take(&mut self.sized_queue);
        if !queue.is_empty() {
            let buf = f.buffer_mut();
            let clear = |x: u16, y: u16, w: u16| {
                (y..y + 2).all(|yy| {
                    (x..x + w).all(|xx| {
                        buf.area.contains(Position::new(xx, yy)) && buf[(xx, yy)].symbol() == " "
                    })
                })
            };
            let mut drew = false;
            for (x, y, level, text, bg) in &queue {
                let w = sized_cols(*level, text) as u16;
                if !clear(*x, *y, w) {
                    continue;
                }
                let esc = md_sized_escape(*level, text, *x, *y, heading_colour(*level, &theme), *bg);
                self.graphics_out.extend(esc);
                self.sized_drawn.push((*x, *y, w, *bg));
                drew = true;
            }
            // Put the terminal's cursor back where this frame left it.
            if drew {
                if let Some((cx, cy)) = self.cursor_screen {
                    self.graphics_out.extend(format!("\x1b[{};{}H", cy + 1, cx + 1).into_bytes());
                }
            }
        }

        // Cursor shape per mode (applied in main.rs after draw)
        let prompt_active =
            matches!(self.state, State::Command | State::Search | State::Memo);
        self.cursor_style = if prompt_active {
            SetCursorStyle::BlinkingBar
        } else {
            match self.mode {
                Mode::Insert => SetCursorStyle::BlinkingBar,
                Mode::Normal if self.state == State::Visual => {
                    SetCursorStyle::SteadyUnderScore
                }
                _ => SetCursorStyle::SteadyBlock,
            }
        };
    }

    // ── the editor's panel ───────────────────────────────────────

    /// The panel around the text: a rounded frame in the theme's colours,
    /// titled with the file (and a dot when it has unsaved changes), the
    /// language and length on the right, the folder and the position along
    /// the bottom, and a scrollbar down the right edge.  Returns the area
    /// inside it.
    pub(super) fn render_frame(&self, f: &mut Frame, area: Rect, theme: &Theme) -> Rect {
        let accent = theme.keyword.fg.unwrap_or(theme.fg);
        let second = theme.function.fg.or(theme.string.fg).unwrap_or(accent);
        let dim = theme.comment.fg.unwrap_or(theme.fg);
        // Lit while the editor has the keyboard; plain under a popup.
        let typing_here = matches!(
            self.state,
            State::Normal | State::Visual | State::Command | State::Search | State::Memo
        );
        let edge = if typing_here {
            blend_colors(theme.border, accent, 0.0, 0.5)
        } else {
            theme.border
        };
        let mark = frame_mark(self._frame, self.animations);

        let path = self.filename.as_deref().unwrap_or("");
        let (dir, name) = match path.rsplit_once('/') {
            Some((d, n)) => (d.to_string(), n.to_string()),
            None => (String::new(), if path.is_empty() { "[No Name]".to_string() } else { path.to_string() }),
        };
        let total = self.lines.len().max(1);

        let mut title = vec![
            Span::styled(format!(" {mark} "), Style::new().fg(accent)),
            Span::styled(name, Style::new().fg(theme.fg).add_modifier(Modifier::BOLD)),
        ];
        if self.modified {
            title.push(Span::styled(" ●", Style::new().fg(second)));
        }
        title.push(Span::raw(" "));
        let info = Line::from(vec![
            Span::styled(format!(" {total} lines "), Style::new().fg(dim)),
        ])
        .right_aligned();

        // Where you are: line, column, and how far down.
        let page = area.height.saturating_sub(2) as usize;
        let pct = if total <= page {
            "all".to_string()
        } else if self.top == 0 {
            "top".to_string()
        } else if self.top + page >= total {
            "end".to_string()
        } else {
            format!("{}%", (self.top * 100) / (total - page).max(1))
        };
        let pos = Line::from(vec![
            Span::styled(format!(" {}", self.cy + 1), Style::new().fg(theme.fg)),
            Span::styled(format!(":{} ", self.cx + 1), Style::new().fg(dim)),
            Span::styled(format!("· {pct} "), Style::new().fg(dim)),
        ])
        .right_aligned();
        let home = std::env::var("HOME").unwrap_or_default();
        let shown_dir = if !home.is_empty() && dir.starts_with(&home) {
            format!("~{}", &dir[home.len()..])
        } else {
            dir
        };
        let max_dir = (area.width as usize).saturating_sub(30);
        let folder = Line::from(Span::styled(
            if shown_dir.is_empty() { String::new() } else { format!(" {} ", elide_left(&shown_dir, max_dir)) },
            Style::new().fg(dim),
        ));

        let block = Block::default()
            .borders(Borders::ALL)
            .border_type(BorderType::Rounded)
            .border_style(Style::new().fg(edge))
            .style(Style::new().bg(theme.bg))
            .title_top(Line::from(title))
            .title_top(info)
            .title_bottom(folder)
            .title_bottom(pos);
        let inner = block.inner(area);
        f.render_widget(Clear, area);
        f.render_widget(block, area);

        // The scrollbar: a thumb on the right edge, sized to the view.
        let h = inner.height as usize;
        if total > h && h > 2 {
            let thumb = ((h * h) / total).clamp(1, h);
            let start = ((h - thumb) * self.top) / (total - h).max(1);
            let x = area.right().saturating_sub(1);
            let buf = f.buffer_mut();
            for i in 0..h {
                let on = i >= start && i < start + thumb;
                if let Some(cell) = buf.cell_mut((x, inner.y + i as u16)) {
                    if on {
                        cell.set_symbol("┃").set_fg(accent);
                    }
                }
            }
        }
        inner
    }

    // ── status bar ───────────────────────────────────────────────

    /// The top bar: a `✦ ked` mark, the open buffers as pills (the current
    /// one filled with the accent, a dot on unsaved ones), and on the right
    /// (with `bar_stats`) git, what's playing and the clock.
    pub(super) fn render_buffer_bar(&self, f: &mut Frame, area: Rect, theme: &Theme) {
        let accent = theme.keyword.fg.unwrap_or(theme.status_fg);
        let second = theme.function.fg.or(theme.string.fg).unwrap_or(accent);
        let dim = theme.comment.fg.unwrap_or(theme.fg);
        let bar_bg = theme.bg;
        let sep = || Span::styled("  ·  ", Style::new().fg(blend_colors(dim, bar_bg, 0.0, 0.35)));

        // ── right: context ──
        // Each part is a group of spans; groups are joined by dots.
        let mut parts: Vec<Vec<Span>> = Vec::new();
        if self.buffers.len() > 1 {
            parts.push(vec![Span::styled(format!("{}/{}", self.current + 1, self.buffers.len()), Style::new().fg(dim))]);
        }
        if let Some(branch) = &self.git.branch {
            let mut g = vec![Span::styled(format!(" {branch}"), Style::new().fg(theme.fg))];
            if self.git.added > 0 {
                g.push(Span::styled(format!(" +{}", self.git.added), Style::new().fg(GIT_ADDED)));
            }
            if self.git.changed > 0 {
                g.push(Span::styled(format!(" ~{}", self.git.changed), Style::new().fg(GIT_CHANGED)));
            }
            parts.push(g);
        }
        let music = now_playing_text(
            self.music_player.playing,
            self.music_player.current_song.as_deref(),
            self._frame,
            MUSIC_MAX,
        );
        if !music.is_empty() {
            parts.push(vec![Span::styled(music.trim().to_string(), Style::new().fg(second))]);
        }
        parts.push(vec![Span::styled(chrono::Local::now().format("%H:%M").to_string(), Style::new().fg(theme.fg))]);
        let mut right: Vec<Span> = Vec::new();
        for (i, part) in parts.into_iter().enumerate() {
            if i > 0 {
                right.push(sep());
            }
            right.extend(part);
        }
        right.push(Span::raw(" "));
        let right = Line::from(right);
        let info_w = if self.bar_stats {
            (right.width() as u16).min(area.width.saturating_sub(24))
        } else {
            0
        };
        let [tabs_area, info_area] =
            Layout::horizontal([Constraint::Min(1), Constraint::Length(info_w)]).areas(area);

        // ── left: the mark, then the buffers ──
        let mark = frame_mark(self._frame, self.animations);
        let mut tabs: Vec<Span> = vec![
            Span::styled(format!(" {mark} "), Style::new().fg(accent)),
            Span::styled("ked ", Style::new().fg(theme.fg).add_modifier(Modifier::BOLD)),
        ];
        for (i, buf) in self.buffers.iter().enumerate() {
            let name = buf
                .filename
                .as_deref()
                .map(|p| p.rsplit('/').next().unwrap_or(p))
                .unwrap_or("[No Name]");
            let modified = if i == self.current { self.modified } else { buf.modified };
            tabs.push(Span::raw(" "));
            if i == self.current {
                let ink = crate::theme::contrast_fg(accent);
                let pill = Style::new().fg(ink).bg(accent).add_modifier(Modifier::BOLD);
                tabs.push(Span::styled("\u{e0b6}", Style::new().fg(accent)));
                tabs.push(Span::styled(name.to_string(), pill));
                if modified {
                    tabs.push(Span::styled(" ●", Style::new().fg(ink).bg(accent)));
                }
                tabs.push(Span::styled("\u{e0b4}", Style::new().fg(accent)));
            } else {
                tabs.push(Span::styled(format!(" {name}"), Style::new().fg(dim)));
                if modified {
                    tabs.push(Span::styled(" ●", Style::new().fg(second)));
                }
                tabs.push(Span::raw(" "));
            }
        }
        f.render_widget(Paragraph::new(Line::from(tabs)).style(Style::new().bg(bar_bg)), tabs_area);
        if self.bar_stats {
            f.render_widget(
                Paragraph::new(right).alignment(Alignment::Right).style(Style::new().bg(bar_bg)),
                info_area,
            );
        }
    }

    /// The prompt on the status line, if one is open: its label (drawn as a
    /// pill) and what's been typed.  The cursor is placed from this too.
    pub(super) fn prompt_parts(&self) -> Option<(&'static str, &str)> {
        match self.state {
            State::Command => Some((" : ", self.cmd_buf.as_str())),
            State::Search => Some((" / ", self.search_query.as_str())),
            State::Memo => Some((" remember ", self.memo_buf.as_str())),
            _ => None,
        }
    }

    /// The status bar: a rounded pill for the mode, the file's folder (dim)
    /// and name, and on the right reminders and the theme (and the position,
    /// when the panel isn't showing it).  A prompt or a message takes the
    /// line over, after its own pill.
    pub(super) fn render_status(&self, f: &mut Frame, area: Rect, _width: usize, theme: &Theme) {
        f.render_widget(ratatui::widgets::Clear, area);
        // Always solid, whatever `transparent` and `opacity` do to the rest:
        // the theme's own status colour (or, for a theme without one, its
        // background lifted a little toward the text).
        // Lifted toward the accent, so it reads as a bar on dark themes.
        let base = self.theme.theme();
        let base_accent = base.keyword.fg.unwrap_or(base.fg);
        let bar_bg = match base.status_bg {
            Color::Reset => blend_colors(base.bg, base_accent, 0.0, 0.13),
            c => blend_colors(c, base_accent, 0.0, 0.13),
        };
        f.render_widget(Block::default().style(Style::new().bg(bar_bg)), area);
        let accent = theme.keyword.fg.unwrap_or(theme.status_fg);
        let second = theme.function.fg.or(theme.string.fg).unwrap_or(accent);
        let dim = Style::new().fg(theme.comment.fg.unwrap_or(theme.fg));

        let pill = |label: &str, colour: Color| -> Vec<Span<'static>> {
            vec![
                Span::styled("\u{e0b6}", Style::new().fg(colour)),
                Span::styled(
                    label.to_string(),
                    Style::new().fg(crate::theme::contrast_fg(colour)).bg(colour).add_modifier(Modifier::BOLD),
                ),
                Span::styled("\u{e0b4}", Style::new().fg(colour)),
            ]
        };

        if let Some((prefix, buf)) = self.prompt_parts() {
            let pw = col_width(prefix.trim()) as u16 + 3;
            let buf_width = area.width.saturating_sub(pw).max(1);
            let (visible, _) = prompt_view(buf, self.prompt_cursor, buf_width);
            let mut spans = pill(prefix.trim(), accent);
            spans.push(Span::raw(" "));
            spans.push(Span::styled(visible, Style::new().fg(theme.fg)));
            f.render_widget(Paragraph::new(Line::from(spans)), area);
            return;
        }

        let (mode_text, colour) = match self.state {
            State::Visual => ("VISUAL", theme.rstype.fg.unwrap_or(theme.status_fg)),
            State::FileTree => ("FILES", second),
            _ => match self.mode {
                Mode::Insert => ("INSERT", theme.builtin.fg.unwrap_or(theme.status_fg)),
                Mode::Normal => ("NORMAL", accent),
            },
        };
        let mut left = pill(mode_text, colour);

        if let Some(ref msg) = self.flash {
            left.push(Span::styled(format!("  {} ", frame_mark(self._frame, self.animations)), Style::new().fg(accent)));
            left.push(Span::styled(msg.clone(), Style::new().fg(theme.fg)));
            f.render_widget(Paragraph::new(Line::from(left)), area);
            return;
        }

        // ── right: language, reminders, theme, position ──
        let now = memory::now();
        let due = self.memory.due_count(now);
        let next = self.memory.next_due(now);
        let mut right_spans = Vec::new();
        let sep = || Span::styled("  ·  ", Style::new().fg(blend_colors(theme.comment.fg.unwrap_or(theme.fg), theme.bg, 0.0, 0.35)));
        let lang = highlight::detect_lang(self.filename.as_deref(), self.lines.first().map(|s| s.as_str())).name();
        right_spans.push(Span::styled(lang.to_string(), Style::new().fg(second)));
        right_spans.push(sep());
        let reminder = match (due, next) {
            (d, Some(n)) if d > 0 => format!("⏰ {d} due · next {}", n.format("%H:%M")),
            (d, None) if d > 0 => format!("⏰ {d} due"),
            (_, Some(n)) => format!("⏰ {}", n.format("%H:%M")),
            _ => String::new(),
        };
        if !reminder.is_empty() {
            let c = if due > 0 { second } else { theme.fg };
            right_spans.push(Span::styled(reminder, Style::new().fg(c)));
            right_spans.push(sep());
        }
        right_spans.push(Span::styled(self.theme.name().to_string(), dim));
        if !self.frame {
            right_spans.push(sep());
            right_spans.push(Span::styled(format!("{}:{}", self.cy + 1, self.cx + 1), Style::new().fg(theme.fg)));
        }
        right_spans.push(Span::raw(" "));
        let right = Line::from(right_spans);
        let max_right = area.width.saturating_sub(12);
        let right_w = (right.width() as u16).min(max_right);
        let left_w = area.width.saturating_sub(right_w);

        // ── left: folder (dim) and name ──
        let fname = self.filename.as_deref().unwrap_or("[No Name]");
        let mode_w: usize = left.iter().map(|s| s.width()).sum();
        let avail = (left_w as usize).saturating_sub(mode_w + 4);
        let shown = elide_left(fname, avail);
        let (dir, name) = match shown.rsplit_once('/') {
            Some((d, n)) => (format!("{d}/"), n.to_string()),
            None => (String::new(), shown),
        };
        left.push(Span::raw("  "));
        left.push(Span::styled(dir, dim));
        left.push(Span::styled(name, Style::new().fg(theme.fg).add_modifier(Modifier::BOLD)));
        if self.modified {
            left.push(Span::styled(" ●", Style::new().fg(second)));
        }

        let [left_area, right_area] =
            Layout::horizontal([Constraint::Min(1), Constraint::Length(right_w)]).areas(area);
        f.render_widget(Paragraph::new(Line::from(left)), left_area);
        f.render_widget(Paragraph::new(right).alignment(Alignment::Right), right_area);
    }

    // ── finder overlay ───────────────────────────────────────────

     fn render_finder(&mut self, f: &mut Frame, area: Rect, theme: &Theme) {

        // The standard centered modal.
        let popup = modal_rect(area, MODAL_W, MODAL_H);
        f.render_widget(Clear, popup);

        // Uniform overlay frame with scrolling title.
        let block = overlay_block("Find File", self._frame, self.animations, theme);
        let inner = block.inner(popup);
        f.render_widget(block, popup);

        // Split inner area: query bar (1 line) + results list (rest).
        if inner.height < 2 {
            return;
        }
        let [query_area, list_area] = Layout::vertical([
            Constraint::Length(1),
            Constraint::Min(1),
        ])
        .areas(inner);

        // Query bar (status-bar style line) + navigation hint.
        let query_text = if self.finder.scanning && self.finder.files.is_empty() {
            " scanning…".to_string()
        } else if self.finder_query.is_empty() {
            " type to search…".to_string()
        } else {
            format!(" {}", self.finder_query)
        };
        let hint = if self.finder.scanning {
            " scanning files… ".to_string()
        } else {
            format!(
                " {} files · ↑↓/Ctrl+N/P · Enter · Esc ",
                self.finder.files.len()
            )
        };
        let [q_area, hint_area] = Layout::horizontal([
            Constraint::Min(1),
            Constraint::Length(hint.chars().count() as u16),
        ])
        .areas(query_area);
        let query_span = Span::styled(
            query_text,
            Style::new().fg(theme.status_fg).bg(theme.status_bg),
        );
        f.render_widget(
            Paragraph::new(Line::from(query_span))
                .style(Style::new().bg(theme.status_bg)),
            q_area,
        );
        f.render_widget(
            Paragraph::new(Line::from(Span::styled(
                hint,
                Style::new()
                    .fg(theme.comment.fg.unwrap_or(theme.fg))
                    .bg(theme.status_bg),
            )))
            .style(Style::new().bg(theme.status_bg)),
            hint_area,
        );

        let visible_h = list_area.height as usize;

        // Auto-scroll
        if self.finder_selection < self.finder_scroll {
            self.finder_scroll = self.finder_selection;
        }
        if self.finder_selection >= self.finder_scroll + visible_h {
            self.finder_scroll = self.finder_selection - visible_h + 1;
        }

        // Results list.
        let results: Vec<ListItem> = self
            .finder
            .results
            .iter()
            .enumerate()
            .skip(self.finder_scroll)
            .take(visible_h)
            .map(|(i, (path, _score))| {
                if i == self.finder_selection {
                    return ListItem::new(Line::from(Span::styled(
                        path.clone(),
                        selected_style(theme),
                    )));
                }
                // Directory dim, file name bright.
                let split = path.rfind('/').map(|p| p + 1).unwrap_or(0);
                let (dir, name) = path.split_at(split);
                ListItem::new(Line::from(vec![
                    Span::styled(
                        dir.to_string(),
                        Style::new().fg(theme.comment.fg.unwrap_or(theme.fg)).bg(theme.bg),
                    ),
                    Span::styled(name.to_string(), Style::new().fg(theme.fg).bg(theme.bg)),
                ]))
            })
            .collect();

        if results.is_empty() {
            let msg = if self.finder.scanning && self.finder.files.is_empty() {
                " scanning…"
            } else {
                " (no files found)"
            };
            let no_files = vec![ListItem::new(Line::from(Span::styled(
                msg,
                Style::new().fg(theme.fg).bg(theme.bg),
            )))];
            f.render_widget(
                List::new(no_files).style(Style::new().bg(theme.bg)),
                list_area,
            );
        } else {
            f.render_widget(
                List::new(results).style(Style::new().bg(theme.bg)),
                list_area,
            );
        }
    }

    // ── music player overlay (Ctrl+M) ──────────────────────────

    pub(super) fn render_splash(&self, f: &mut Frame, area: Rect, theme: &Theme) {
        f.render_widget(Clear, area);

        let figlet = [
            "   __          __",
            "  / /_____ ___/ /",
            " /  '_/ -_) _  / ",
            "/_/\\_\\\\__/\\_,_/  ",
            "                 ",
        ];

        // Rainbow colours for the logo — cycle through theme highlights
        let splash_colors: [(Color, f64); 5] = [
            (theme.keyword.fg.unwrap_or(theme.fg), 0.0),
            (theme.builtin.fg.unwrap_or(theme.fg), 0.2),
            (theme.rstype.fg.unwrap_or(theme.fg), 0.4),
            (theme.string.fg.unwrap_or(theme.fg), 0.6),
            (theme.number.fg.unwrap_or(theme.fg), 0.8),
        ];
        let anim_offset = self._frame as f64 * 0.04;

        let keybinds = [
            ("Ctrl+P", "find file"),
            ("Ctrl+F", "file tree"),
            ("Ctrl+J", "terminal"),
            ("Ctrl+M", "music"),
            ("Ctrl+T", "theme"),
            ("Ctrl+E", "run"),
            ("Ctrl+R", "redo"),
            ("Ctrl+K", "keybinds"),
            ("Tab",    "switch buf"),
            (":wq",    "save & quit"),
        ];

        // Compute column widths for alignment: keys in one column,
        // descriptions in the next, and a fixed-width first column so
        // the second column lines up on every row.
        let key_w = keybinds.iter().map(|(k, _)| k.len()).max().unwrap_or(6);
        let first_w = keybinds
            .chunks(2)
            .filter_map(|c| c.first())
            .map(|(_, d)| key_w + 2 + d.len())
            .max()
            .unwrap_or(key_w + 2);

        let mut lines: Vec<Line> = Vec::new();

        let total_h = figlet.len() + 3 + keybinds.len();
        let pad_top = (area.height as usize).saturating_sub(total_h) / 2;
        for _ in 0..pad_top {
            lines.push(Line::from(""));
        }

        for (li, line) in figlet.iter().enumerate() {
            let color = if self.animations {
                splash_colors[(li as f64 + anim_offset) as usize % splash_colors.len()].0
            } else {
                theme.keyword.fg.unwrap_or(theme.fg)
            };
            lines.push(Line::from(Span::styled(*line, Style::new().fg(color))));
        }

        lines.push(Line::from(""));

        // Subtitle
        lines.push(Line::from(Span::styled(
            "kayden's editor (now in rust!)",
            Style::new().fg(theme.comment.fg.unwrap_or(theme.fg)),
        )));

        lines.push(Line::from(""));

        // Keys as little keycaps in the accent; every row padded to the same
        // width, so centring them keeps both columns lined up.
        let accent = theme.keyword.fg.unwrap_or(theme.fg);
        let cap = Style::new()
            .fg(accent)
            .bg(blend_colors(theme.bg, accent, 0.0, 0.16))
            .add_modifier(Modifier::BOLD);
        let second_w = keybinds
            .chunks(2)
            .filter_map(|c| c.get(1))
            .map(|(_, d)| d.len())
            .max()
            .unwrap_or(0);
        let col = |key: &str, desc: &str, w: usize| -> Vec<Span<'static>> {
            vec![
                Span::styled(format!(" {key:^key_w$} "), cap),
                Span::raw("  "),
                Span::styled(format!("{desc:<w$}"), Style::new().fg(theme.fg)),
            ]
        };
        let first_desc = first_w - key_w - 2;
        for chunk in keybinds.chunks(2) {
            let mut spans = col(chunk[0].0, chunk[0].1, first_desc);
            spans.push(Span::raw("    "));
            match chunk.get(1) {
                Some((k, d)) => spans.extend(col(k, d, second_w)),
                None => spans.push(Span::raw(" ".repeat(key_w + 4 + second_w))),
            }
            lines.push(Line::from(spans));
            lines.push(Line::from(""));
        }

        let paragraph = Paragraph::new(Text::from(lines))
            .alignment(Alignment::Center)
            .style(Style::new().bg(theme.bg));
        f.render_widget(paragraph, area);
    }

    // ── markdown preview pane (Ctrl+V) ──────────────────────────

    /// Render the live markdown preview pane: our own tree-sitter-md
    /// renderer, or `glow` when it's installed.  Follows the cursor.
    pub(super) fn render_preview(&mut self, f: &mut Frame, area: Rect, theme: &Theme) {
        let block = Block::default()
            .borders(Borders::LEFT)
            .title(" Preview ")
            .title_style(Style::new().fg(theme.comment.fg.unwrap_or(theme.fg)))
            .border_style(Style::new().fg(theme.border));
        let inner = block.inner(area);
        f.render_widget(block, area);
        if inner.width < 3 || inner.height < 1 {
            return;
        }

        let hash = hash_lines(&self.lines) ^ ((inner.width as u64) << 32);
        let stale = match &self.preview_cache {
            Some((h, _)) => *h != hash,
            None => true,
        };
        if stale {
            let rendered = if self.glow_installed() {
                PreviewRendered::Lines(self.render_with_glow())
            } else {
                PreviewRendered::Chunks(render_markdown(&self.lines, theme))
            };
            self.preview_cache = Some((hash, rendered));
        }

        match self.preview_cache.as_ref().map(|(_, r)| r) {
            Some(PreviewRendered::Chunks(chunks)) => {
                // Flatten, attributing each display line to the source
                // line of its chunk, then follow the cursor.
                let mut display: Vec<Line> = Vec::new();
                let mut srcs: Vec<usize> = Vec::new();
                for ch in chunks {
                    for l in &ch.lines {
                        display.push(l.clone());
                        srcs.push(ch.src_start);
                    }
                }
                let target = srcs.iter().rposition(|s| *s <= self.cy).unwrap_or(0);
                let scroll = target.saturating_sub(inner.height as usize / 3);
                f.render_widget(
                    Paragraph::new(Text::from(display))
                        .wrap(Wrap { trim: false })
                        .scroll((scroll as u16, 0))
                        .style(Style::new().bg(theme.bg)),
                    inner,
                );
            }
            Some(PreviewRendered::Lines(lines)) => {
                // glow output has no source mapping — scroll
                // proportionally through the document.
                let frac = if self.lines.len() > 1 {
                    self.cy as f64 / (self.lines.len() - 1) as f64
                } else {
                    0.0
                };
                let max_scroll = lines.len().saturating_sub(inner.height as usize);
                let scroll = (frac * max_scroll as f64) as u16;
                f.render_widget(
                    Paragraph::new(Text::from(lines.clone()))
                        .wrap(Wrap { trim: false })
                        .scroll((scroll, 0))
                        .style(Style::new().bg(theme.bg)),
                    inner,
                );
            }
            None => {}
        }
    }

    /// Is the `glow` CLI installed?  Checked once per session.
    pub(super) fn glow_installed(&mut self) -> bool {
        if let Some(v) = self.glow_available {
            return v;
        }
        let ok = std::process::Command::new("glow")
            .arg("--version")
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .status()
            .map(|s| s.success())
            .unwrap_or(false);
        self.glow_available = Some(ok);
        ok
    }

    /// Render the buffer through the `glow` CLI.
    pub(super) fn render_with_glow(&self) -> Vec<Line<'static>> {
        use std::io::Write;
        let default_style = Style::new().fg(self.theme.theme().fg);
        let result = std::process::Command::new("glow")
            .args(["-s", "dark", "-w", "80", "-"])
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::piped())
            .stderr(std::process::Stdio::null())
            .spawn()
            .and_then(|mut child| {
                child
                    .stdin
                    .as_mut()
                    .unwrap()
                    .write_all(self.lines.join("\n").as_bytes())?;
                child.wait_with_output()
            });
        match result {
            Ok(out) => {
                let text = String::from_utf8_lossy(&out.stdout).to_string();
                crate::shell::ansi_to_lines(&text, default_style)
            }
            Err(_) => Vec::new(),
        }
    }

    // ── file tree panel ─────────────────────────────────────────

    pub(super) fn render_filetree(&mut self, f: &mut Frame, area: Rect, theme: &Theme) {
        // A panel beside the editor's, lit while it has the keyboard.
        let block = if self.frame {
            let root = std::env::current_dir()
                .ok()
                .and_then(|d| d.file_name().map(|n| n.to_string_lossy().into_owned()))
                .unwrap_or_else(|| "files".into());
            overlay_block(&root, self._frame, self.animations, theme)
                .title_alignment(Alignment::Left)
                .title_bottom(Line::from(Span::styled(
                    format!(" {} ", self.filetree.entries.len()),
                    Style::new().fg(theme.comment.fg.unwrap_or(theme.fg)),
                )).right_aligned())
        } else {
            Block::default()
                .borders(Borders::RIGHT)
                .title(" Files ")
                .title_style(Style::new().fg(theme.comment.fg.unwrap_or(theme.fg)))
                .border_style(Style::new().fg(theme.border))
        };
        let inner = block.inner(area);
        f.render_widget(block, area);

        if inner.height < 1 {
            return;
        }

        let max_idx = self.filetree.entries.len().saturating_sub(1);
        let selected = self.filetree.selected.min(max_idx);

        // Auto-scroll: keep selected in view.
        self.filetree.scroll = if selected < self.filetree.scroll {
            selected
        } else if selected >= self.filetree.scroll + inner.height as usize {
            selected.saturating_sub(inner.height as usize - 1)
        } else {
            self.filetree.scroll
        };
        let scroll = self.filetree.scroll;

        let visible: Vec<ListItem> = self.filetree.entries
            .iter()
            .enumerate()
            .skip(scroll)
            .take(inner.height as usize)
            .map(|(i, entry)| {
                let prefix = if entry.is_dir {
                    if entry.expanded { "▾ " } else { "▸ " }
                } else {
                    "  "
                };
                let icon = ft_icon(&entry.path, entry.is_dir);
                if i == selected {
                    let indent = "  ".repeat(entry.depth);
                    let label = format!("{indent}{prefix}{icon} {}", entry.name);
                    return ListItem::new(Line::from(Span::styled(
                        label,
                        selected_style(theme),
                    )));
                }
                let dim = Style::new().fg(theme.comment.fg.unwrap_or(theme.fg)).bg(theme.bg);
                let is_open = self.filename.as_deref() == Some(entry.path.as_str());
                let name_style = if entry.is_dir {
                    Style::new()
                        .fg(theme.keyword.fg.unwrap_or(theme.fg))
                        .bg(theme.bg)
                        .add_modifier(Modifier::BOLD)
                } else if is_open {
                    Style::new().fg(theme.builtin.fg.unwrap_or(theme.fg)).bg(theme.bg)
                } else {
                    Style::new().fg(theme.fg).bg(theme.bg)
                };
                ListItem::new(Line::from(vec![
                    Span::styled("  ".repeat(entry.depth), dim),
                    Span::styled(prefix.to_string(), dim),
                    Span::styled(format!("{icon} "), dim),
                    Span::styled(entry.name.clone(), name_style),
                ]))
            })
            .collect();

        f.render_widget(
            List::new(visible).style(Style::new().bg(theme.bg)),
            inner,
        );
    }
}

/// The ✦ in the panel's title: it twinkles slowly while animations are on.
fn frame_mark(frame: u64, animated: bool) -> &'static str {
    if !animated {
        return "✦";
    }
    ["✦", "✦", "✦", "✧", "⋆", "✧"][((frame / 14) % 6) as usize]
}
