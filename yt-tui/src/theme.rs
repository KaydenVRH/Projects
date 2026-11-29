//! The ten trademark looks, shared with kshell:
//!
//! - **Neon** — a cyberpunk city on tape: hot magenta and electric cyan with
//!   sunset yellow, tags that lean forward (◢ … ◤), panels with cut corners and
//!   `▸▸` readout titles, a synthwave sun on the empty screens.
//! - **Stark** — a HUD: ice-blue light and Iron Man red, heavy corner brackets,
//!   `[ READOUT ]` titles and `[KEY]` tags, an arc reactor on the empty screens.
//! - **Arcane** — magic: violet into rose with a spectral spark, rounded panels
//!   with `✦` titles, glowing runestone tags, a magic circle among the stars.
//! - **Eclipse** — totality: the sun's gold and moonlight silver on midnight,
//!   `☾` titles in tracked capitals, `⟨ TAGS ⟩` like a star chart, an eclipse
//!   with its diamond ring on the empty screens.
//! - **Abyss** — the deep sea: bioluminescent teal and jellyfish violet, `≋`
//!   titles, tags in glowing pods, a jellyfish over the sea floor.
//! - **Forge** — a smithy at night: molten orange and white-gold on soot,
//!   heavy riveted panels, tags stamped into plates, an anvil throwing sparks.
//! - **Frost** — the polar night: glacier blue, the aurora's green and pink,
//!   panels with faceted corners, `❄` titles, the aurora over icy peaks.
//! - **Phosphor** — a green-screen terminal: P1 green and amber, `+--+`
//!   panels, `> prompt` titles, tags in inverse video, a monitor.
//! - **Sakura** — a garden at dusk: petal pink, lantern gold, wisteria,
//!   `❀` titles, a moonlit branch over a pond.
//! - **Tempest** — a thunderstorm: storm blue, the flash and bolt yellow,
//!   double-lined panels charged with `ϟ`, a storm at sea.
//!
//! By default the look follows whichever of the ten kshell is wearing (its
//! `[theme] name`), live; `theme = …` in the config, `--theme` or `t` pick one.
//! True colour throughout; the background is left to the terminal.

use ratatui::{
    style::{Color, Style, Stylize},
    symbols::border,
    text::{Line, Span},
    widgets::{Block, Borders},
};
use std::path::PathBuf;
use std::sync::atomic::{AtomicU8, Ordering};
use std::time::SystemTime;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Theme {
    Neon,
    Stark,
    Arcane,
    Eclipse,
    Abyss,
    Forge,
    Frost,
    Phosphor,
    Sakura,
    Tempest,
}

impl Theme {
    pub const ALL: [Theme; 10] = [
        Theme::Neon, Theme::Stark, Theme::Arcane, Theme::Eclipse, Theme::Abyss,
        Theme::Forge, Theme::Frost, Theme::Phosphor, Theme::Sakura, Theme::Tempest,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Theme::Neon => "Neon",
            Theme::Stark => "Stark",
            Theme::Arcane => "Arcane",
            Theme::Eclipse => "Eclipse",
            Theme::Abyss => "Abyss",
            Theme::Forge => "Forge",
            Theme::Frost => "Frost",
            Theme::Phosphor => "Phosphor",
            Theme::Sakura => "Sakura",
            Theme::Tempest => "Tempest",
        }
    }

    /// A theme by name, as kshell or a person would write it.
    pub fn parse(name: &str) -> Option<Theme> {
        match name.trim().to_lowercase().as_str() {
            "neon" | "cyberpunk" | "synthwave" => Some(Theme::Neon),
            "stark" | "hud" | "jarvis" => Some(Theme::Stark),
            "arcane" | "magic" => Some(Theme::Arcane),
            "eclipse" | "totality" | "celestial" => Some(Theme::Eclipse),
            "abyss" | "deep" | "deep sea" => Some(Theme::Abyss),
            "forge" | "smithy" => Some(Theme::Forge),
            "frost" | "polar" | "aurora" => Some(Theme::Frost),
            "phosphor" | "crt" | "green screen" => Some(Theme::Phosphor),
            "sakura" | "blossom" => Some(Theme::Sakura),
            "tempest" | "storm" => Some(Theme::Tempest),
            _ => None,
        }
    }

    pub fn next(self) -> Theme {
        let i = Self::ALL.iter().position(|&t| t == self).unwrap_or(0);
        Self::ALL[(i + 1) % Self::ALL.len()]
    }

    fn index(self) -> u8 {
        Self::ALL.iter().position(|&t| t == self).unwrap_or(0) as u8
    }
}

static CURRENT: AtomicU8 = AtomicU8::new(0);

pub fn current() -> Theme {
    Theme::ALL[CURRENT.load(Ordering::Relaxed) as usize % Theme::ALL.len()]
}

pub fn set(theme: Theme) {
    CURRENT.store(theme.index(), Ordering::Relaxed);
}

// MARK: - following kshell

/// Keeps the look in step with kshell's theme while it's on `auto`: checks
/// kshell's config when it changes (a stat a second, nothing more).
pub struct Follower {
    path: Option<PathBuf>,
    seen: Option<SystemTime>,
    pub auto: bool,
}

impl Follower {
    pub fn new(auto: bool) -> Self {
        let path = std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config/kshell/config.toml"));
        let mut follower = Follower { path, seen: None, auto };
        follower.poll();
        follower
    }

    /// Re-read kshell's theme if its config has changed. True when the look did.
    pub fn poll(&mut self) -> bool {
        if !self.auto {
            return false;
        }
        let Some(path) = &self.path else { return false };
        let modified = std::fs::metadata(path).and_then(|m| m.modified()).ok();
        if modified.is_none() || modified == self.seen {
            return false;
        }
        self.seen = modified;
        let Some(theme) = std::fs::read_to_string(path).ok().and_then(|text| kshell_theme(&text)) else {
            return false;
        };
        let changed = theme != current();
        set(theme);
        changed
    }
}

/// The trademark theme named in a kshell config's `[theme]` section, if any.
pub fn kshell_theme(config: &str) -> Option<Theme> {
    let mut in_theme = false;
    for line in config.lines() {
        let line = line.split('#').next().unwrap_or("").trim();
        if line.starts_with('[') {
            in_theme = line == "[theme]";
            continue;
        }
        if !in_theme {
            continue;
        }
        if let Some((key, value)) = line.split_once('=') {
            if key.trim() == "name" {
                return Theme::parse(value.trim().trim_matches('"'));
            }
        }
    }
    None
}

// MARK: - colours

struct Palette {
    accent: Color,
    highlight: Color,
    mid: Color,
    text: Color,
    dim: Color,
    faint: Color,
    selected: Color,
    ink: Color,
}

fn palette() -> Palette {
    match current() {
        Theme::Neon => Palette {
            accent: Color::Rgb(255, 46, 151),
            highlight: Color::Rgb(0, 240, 255),
            mid: Color::Rgb(255, 210, 63),
            text: Color::Rgb(245, 230, 255),
            dim: Color::Rgb(122, 92, 153),
            faint: Color::Rgb(66, 40, 96),
            selected: Color::Rgb(52, 16, 74),
            ink: Color::Rgb(11, 4, 24),
        },
        Theme::Stark => Palette {
            accent: Color::Rgb(55, 216, 255),
            highlight: Color::Rgb(230, 246, 255),
            // Iron Man red-gold for the warm notes
            mid: Color::Rgb(255, 190, 70),
            text: Color::Rgb(207, 233, 247),
            dim: Color::Rgb(84, 122, 141),
            faint: Color::Rgb(30, 58, 72),
            selected: Color::Rgb(8, 42, 58),
            ink: Color::Rgb(2, 12, 18),
        },
        Theme::Arcane => Palette {
            accent: Color::Rgb(181, 108, 255),
            highlight: Color::Rgb(255, 122, 217),
            mid: Color::Rgb(125, 240, 255),
            text: Color::Rgb(236, 223, 255),
            dim: Color::Rgb(125, 106, 158),
            faint: Color::Rgb(62, 44, 92),
            selected: Color::Rgb(44, 22, 70),
            ink: Color::Rgb(14, 6, 26),
        },
        Theme::Eclipse => Palette {
            accent: Color::Rgb(233, 196, 106),
            highlight: Color::Rgb(200, 211, 245),
            // the corona's ember
            mid: Color::Rgb(255, 158, 94),
            text: Color::Rgb(230, 233, 245),
            dim: Color::Rgb(106, 113, 147),
            faint: Color::Rgb(40, 46, 74),
            selected: Color::Rgb(24, 30, 58),
            ink: Color::Rgb(7, 10, 24),
        },
        Theme::Abyss => Palette {
            accent: Color::Rgb(46, 230, 214),
            highlight: Color::Rgb(140, 123, 255),
            // plankton green
            mid: Color::Rgb(92, 255, 184),
            text: Color::Rgb(210, 244, 241),
            dim: Color::Rgb(63, 110, 122),
            faint: Color::Rgb(20, 52, 64),
            selected: Color::Rgb(6, 40, 52),
            ink: Color::Rgb(2, 12, 20),
        },
        Theme::Forge => Palette {
            accent: Color::Rgb(255, 122, 26),
            highlight: Color::Rgb(255, 210, 122),
            // ember red
            mid: Color::Rgb(255, 59, 47),
            text: Color::Rgb(246, 231, 216),
            dim: Color::Rgb(125, 97, 82),
            faint: Color::Rgb(62, 40, 28),
            selected: Color::Rgb(58, 36, 20),
            ink: Color::Rgb(20, 13, 9),
        },
        Theme::Frost => Palette {
            accent: Color::Rgb(166, 225, 255),
            highlight: Color::Rgb(116, 247, 181),
            // the aurora's pink fringe
            mid: Color::Rgb(255, 121, 198),
            text: Color::Rgb(230, 244, 255),
            dim: Color::Rgb(90, 117, 144),
            faint: Color::Rgb(30, 48, 70),
            selected: Color::Rgb(28, 53, 80),
            ink: Color::Rgb(7, 16, 27),
        },
        Theme::Phosphor => Palette {
            accent: Color::Rgb(57, 255, 122),
            highlight: Color::Rgb(200, 255, 216),
            // the warning lamp
            mid: Color::Rgb(255, 176, 0),
            text: Color::Rgb(180, 245, 198),
            dim: Color::Rgb(46, 107, 68),
            faint: Color::Rgb(15, 42, 24),
            selected: Color::Rgb(15, 58, 30),
            ink: Color::Rgb(2, 10, 5),
        },
        Theme::Sakura => Palette {
            accent: Color::Rgb(255, 143, 184),
            highlight: Color::Rgb(255, 203, 122),
            // wisteria
            mid: Color::Rgb(169, 139, 255),
            text: Color::Rgb(251, 239, 244),
            dim: Color::Rgb(140, 107, 128),
            faint: Color::Rgb(58, 34, 50),
            selected: Color::Rgb(58, 31, 48),
            ink: Color::Rgb(21, 11, 18),
        },
        Theme::Tempest => Palette {
            accent: Color::Rgb(143, 163, 255),
            highlight: Color::Rgb(230, 235, 255),
            // bolt yellow
            mid: Color::Rgb(255, 228, 92),
            text: Color::Rgb(225, 232, 245),
            dim: Color::Rgb(86, 97, 122),
            faint: Color::Rgb(32, 38, 58),
            selected: Color::Rgb(35, 43, 72),
            ink: Color::Rgb(8, 10, 17),
        },
    }
}

/// The main colour: magenta, ice blue, violet, gold, teal, molten orange,
/// glacier blue, phosphor green, petal pink, storm blue.
pub fn accent() -> Color {
    palette().accent
}
/// The second colour: cyan, white light, rose, moonlight, jellyfish violet.
pub fn highlight() -> Color {
    palette().highlight
}
/// The warm note: sunset yellow, Iron Man gold, spectral cyan, corona ember,
/// plankton green.
pub fn mid() -> Color {
    palette().mid
}
pub fn text() -> Color {
    palette().text
}
pub fn dim() -> Color {
    palette().dim
}
pub fn faint() -> Color {
    palette().faint
}
pub fn selected() -> Color {
    palette().selected
}
/// What sits on a filled tag: near-black.
pub fn ink() -> Color {
    palette().ink
}

// MARK: - glyphs

/// What leads a secondary line (a channel, a readout).
pub fn mark() -> &'static str {
    match current() {
        Theme::Neon => "▸▸",
        Theme::Stark => "//",
        Theme::Arcane => "✦",
        Theme::Eclipse => "☾",
        Theme::Abyss => "≋",
        Theme::Forge => "▰▰",
        Theme::Frost => "❄",
        Theme::Phosphor => ">_",
        Theme::Sakura => "❀",
        Theme::Tempest => "ϟ",
    }
}

/// The armed row's markers: a bar at the edge and a pointer.
pub fn cursor() -> (&'static str, &'static str) {
    match current() {
        Theme::Neon => ("▌", "▸"),
        Theme::Stark => ("┃", "▶"),
        Theme::Arcane => ("│", "✦"),
        Theme::Eclipse => ("│", "☾"),
        Theme::Abyss => ("│", "◉"),
        Theme::Forge => ("▐", "▶"),
        Theme::Frost => ("│", "❄"),
        Theme::Phosphor => ("█", ">"),
        Theme::Sakura => ("│", "❀"),
        Theme::Tempest => ("┃", "ϟ"),
    }
}

/// The progress bar: filled, head, empty.
pub fn track() -> (&'static str, &'static str, &'static str) {
    match current() {
        Theme::Neon => ("━", "◆", "─"),
        Theme::Stark => ("━", "▮", "╌"),
        Theme::Arcane => ("━", "✦", "┄"),
        Theme::Eclipse => ("━", "◐", "┈"),
        Theme::Abyss => ("━", "◉", "∙"),
        Theme::Forge => ("━", "✶", "─"),
        Theme::Frost => ("━", "❄", "┈"),
        Theme::Phosphor => ("█", "▌", "░"),
        Theme::Sakura => ("━", "❀", "┄"),
        Theme::Tempest => ("━", "ϟ", "╌"),
    }
}

// MARK: - pieces

/// A panel's corners cut off, the way a city sign would be.
const CUT: border::Set = border::Set {
    top_left: "╱",
    top_right: "╲",
    bottom_left: "╲",
    bottom_right: "╱",
    vertical_left: "│",
    vertical_right: "│",
    horizontal_top: "─",
    horizontal_bottom: "─",
};

/// Heavy corners on fine lines: a HUD's targeting brackets.
const BRACKETS: border::Set = border::Set {
    top_left: "┏",
    top_right: "┓",
    bottom_left: "┗",
    bottom_right: "┛",
    vertical_left: "╎",
    vertical_right: "╎",
    horizontal_top: "─",
    horizontal_bottom: "─",
};

/// A gem's corners on fine lines, for Frost.
const FACETS: border::Set = border::Set {
    top_left: "◆",
    top_right: "◆",
    bottom_left: "◆",
    bottom_right: "◆",
    vertical_left: "│",
    vertical_right: "│",
    horizontal_top: "─",
    horizontal_bottom: "─",
};

/// A terminal's own box drawing, for Phosphor.
const ASCII: border::Set = border::Set {
    top_left: "+",
    top_right: "+",
    bottom_left: "+",
    bottom_right: "+",
    vertical_left: "|",
    vertical_right: "|",
    horizontal_top: "-",
    horizontal_bottom: "-",
};

/// A panel in the current look: lit when it has the keyboard, faint otherwise.
pub fn panel(title: impl Into<String>, focused: bool) -> Block<'static> {
    let title = title.into();
    let p = palette();
    let edge = Style::new().fg(if focused { p.accent } else { p.faint });
    let (set, spans) = match current() {
        Theme::Neon => (
            CUT,
            vec![
                Span::raw(" "),
                Span::styled("▸▸ ", Style::new().fg(if focused { p.accent } else { p.dim })),
                Span::styled(title.trim().to_uppercase(), Style::new().fg(if focused { p.highlight } else { p.dim }).bold()),
                Span::raw(" "),
            ],
        ),
        Theme::Stark => (
            BRACKETS,
            vec![
                Span::styled(" [ ", Style::new().fg(if focused { p.accent } else { p.dim })),
                Span::styled(title.trim().to_uppercase(), Style::new().fg(if focused { p.highlight } else { p.dim }).bold()),
                Span::styled(" ] ", Style::new().fg(if focused { p.accent } else { p.dim })),
            ],
        ),
        Theme::Arcane => (
            border::ROUNDED,
            vec![
                Span::styled(" ✦ ", Style::new().fg(if focused { p.highlight } else { p.dim })),
                Span::styled(title.trim().to_string(), Style::new().fg(if focused { p.text } else { p.dim }).italic().bold()),
                Span::styled(" ✦ ", Style::new().fg(if focused { p.accent } else { p.dim })),
            ],
        ),
        Theme::Eclipse => (
            border::ROUNDED,
            vec![
                Span::styled(" ☾ ", Style::new().fg(if focused { p.accent } else { p.dim })),
                Span::styled(title.trim().to_uppercase(), Style::new().fg(if focused { p.highlight } else { p.dim }).bold()),
                Span::styled(" ✧ ", Style::new().fg(if focused { p.accent } else { p.dim })),
            ],
        ),
        Theme::Abyss => (
            border::ROUNDED,
            vec![
                Span::styled(" ≋ ", Style::new().fg(if focused { p.accent } else { p.dim })),
                Span::styled(title.trim().to_string(), Style::new().fg(if focused { p.text } else { p.dim }).bold()),
                Span::styled(" ∘ ", Style::new().fg(if focused { p.highlight } else { p.dim })),
            ],
        ),
        Theme::Forge => (
            border::THICK,
            vec![
                Span::styled(" ▰ ", Style::new().fg(if focused { p.mid } else { p.dim })),
                Span::styled(title.trim().to_uppercase(), Style::new().fg(if focused { p.highlight } else { p.dim }).bold()),
                Span::styled(" ▰ ", Style::new().fg(if focused { p.accent } else { p.dim })),
            ],
        ),
        Theme::Frost => (
            FACETS,
            vec![
                Span::styled(" ❄ ", Style::new().fg(if focused { p.accent } else { p.dim })),
                Span::styled(title.trim().to_string(), Style::new().fg(if focused { p.text } else { p.dim })),
                Span::styled(" ❅ ", Style::new().fg(if focused { p.highlight } else { p.dim })),
            ],
        ),
        Theme::Phosphor => (
            ASCII,
            vec![
                Span::styled(" > ", Style::new().fg(if focused { p.accent } else { p.dim })),
                Span::styled(title.trim().to_uppercase(), Style::new().fg(if focused { p.accent } else { p.dim }).bold()),
                Span::styled(if focused { "█ " } else { "  " }, Style::new().fg(p.accent)),
            ],
        ),
        Theme::Sakura => (
            border::ROUNDED,
            vec![
                Span::styled(" ❀ ", Style::new().fg(if focused { p.accent } else { p.dim })),
                Span::styled(title.trim().to_string(), Style::new().fg(if focused { p.text } else { p.dim }).italic()),
                Span::styled(" ✿ ", Style::new().fg(if focused { p.highlight } else { p.dim })),
            ],
        ),
        Theme::Tempest => (
            border::DOUBLE,
            vec![
                Span::styled(" ϟ ", Style::new().fg(if focused { p.mid } else { p.dim })),
                Span::styled(title.trim().to_uppercase(), Style::new().fg(if focused { p.highlight } else { p.dim }).bold().italic()),
                Span::styled(" ϟ ", Style::new().fg(if focused { p.mid } else { p.dim })),
            ],
        ),
    };
    let mut block = Block::new().borders(Borders::ALL).border_set(set).border_style(edge);
    if !title.trim().is_empty() {
        block = block.title(Line::from(spans));
    }
    block
}

/// A tag: `◢ TEXT ◤` leaning forward, `[TEXT]` on a HUD, a glowing runestone
/// with round ends, `⟨ TEXT ⟩` like a label on a star chart, or a glowing pod.
pub fn tag(text: impl Into<String>, colour: Color) -> Vec<Span<'static>> {
    let text = text.into();
    match current() {
        Theme::Neon => vec![
            Span::styled("◢", Style::new().fg(colour)),
            Span::styled(text, Style::new().fg(ink()).bg(colour).bold()),
            Span::styled("◤", Style::new().fg(colour)),
        ],
        Theme::Stark => vec![
            Span::styled("[", Style::new().fg(colour)),
            Span::styled(text.trim().to_uppercase(), Style::new().fg(colour).bold()),
            Span::styled("]", Style::new().fg(colour)),
        ],
        Theme::Arcane => vec![
            Span::styled("\u{e0b6}", Style::new().fg(colour)),
            Span::styled(text, Style::new().fg(ink()).bg(colour).bold()),
            Span::styled("\u{e0b4}", Style::new().fg(colour)),
        ],
        Theme::Eclipse => vec![
            Span::styled("⟨", Style::new().fg(colour)),
            Span::styled(text.trim().to_uppercase(), Style::new().fg(colour).bold()),
            Span::styled("⟩", Style::new().fg(colour)),
        ],
        Theme::Abyss => vec![
            Span::styled("◖", Style::new().fg(colour)),
            Span::styled(text, Style::new().fg(ink()).bg(colour).bold()),
            Span::styled("◗", Style::new().fg(colour)),
        ],
        Theme::Forge => vec![
            Span::styled("▐", Style::new().fg(colour)),
            Span::styled(text.trim().to_uppercase(), Style::new().fg(ink()).bg(colour).bold()),
            Span::styled("▌", Style::new().fg(colour)),
        ],
        Theme::Frost => vec![
            Span::styled("◇", Style::new().fg(colour)),
            Span::styled(text, Style::new().fg(colour).bold()),
            Span::styled("◇", Style::new().fg(colour)),
        ],
        Theme::Phosphor => vec![
            Span::styled(format!(" {} ", text.trim().to_uppercase()), Style::new().fg(ink()).bg(colour).bold()),
        ],
        Theme::Sakura => vec![
            Span::styled("❀", Style::new().fg(colour)),
            Span::styled(text, Style::new().fg(colour).bold()),
        ],
        Theme::Tempest => vec![
            Span::styled("⟦", Style::new().fg(colour)),
            Span::styled(text.trim().to_uppercase(), Style::new().fg(colour).bold().italic()),
            Span::styled("⟧", Style::new().fg(colour)),
        ],
    }
}

/// Text running from one colour to another, character by character.
pub fn gradient(text: &str, from: Color, to: Color, style: Style) -> Vec<Span<'static>> {
    let chars: Vec<char> = text.chars().collect();
    let n = chars.len().max(2) - 1;
    chars
        .iter()
        .enumerate()
        .map(|(i, c)| Span::styled(c.to_string(), style.fg(mix(from, to, i as f64 / n as f64))))
        .collect()
}

/// A colour part-way between two RGB colours.
pub fn mix(a: Color, b: Color, t: f64) -> Color {
    match (a, b) {
        (Color::Rgb(r1, g1, b1), Color::Rgb(r2, g2, b2)) => {
            let l = |x: u8, y: u8| (x as f64 + (y as f64 - x as f64) * t.clamp(0.0, 1.0)).round() as u8;
            Color::Rgb(l(r1, r2), l(g1, g2), l(b1, b2))
        }
        _ => a,
    }
}

/// The yt-tui logo in the current look.
pub fn logo() -> Vec<Span<'static>> {
    let p = palette();
    match current() {
        Theme::Neon => {
            let mut spans = tag(" ▶ ", p.accent);
            spans.push(Span::raw(" "));
            spans.extend(gradient("YT//TUI", p.accent, p.highlight, Style::new().bold().italic()));
            spans
        }
        Theme::Stark => {
            let mut spans = vec![Span::styled("◉ ", Style::new().fg(p.accent).bold())];
            spans.extend(gradient("Y T · T U I", p.highlight, p.accent, Style::new().bold()));
            spans.push(Span::styled("  // MK-II", Style::new().fg(p.dim)));
            spans
        }
        Theme::Arcane => {
            let mut spans = vec![Span::styled("✦ ", Style::new().fg(p.highlight).bold())];
            spans.extend(gradient("yt·tui", p.accent, p.highlight, Style::new().bold().italic()));
            spans.push(Span::styled(" ✧", Style::new().fg(p.mid)));
            spans
        }
        Theme::Eclipse => {
            let mut spans = vec![Span::styled("◐ ", Style::new().fg(p.accent).bold())];
            spans.extend(gradient("Y T · T U I", p.accent, p.highlight, Style::new().bold()));
            spans.push(Span::styled("  ☾ ✧", Style::new().fg(p.dim)));
            spans
        }
        Theme::Abyss => {
            let mut spans = vec![Span::styled("≋ ", Style::new().fg(p.accent).bold())];
            spans.extend(gradient("yt-tui", p.accent, p.highlight, Style::new().bold()));
            spans.push(Span::styled(" ∘ °", Style::new().fg(p.mid)));
            spans
        }
        Theme::Forge => {
            let mut spans = tag(" ▲ ", p.accent);
            spans.push(Span::raw(" "));
            spans.extend(gradient("YT-TUI", p.highlight, p.mid, Style::new().bold()));
            spans.push(Span::styled("  ✶ ·", Style::new().fg(p.highlight)));
            spans
        }
        Theme::Frost => {
            let mut spans = vec![Span::styled("❄ ", Style::new().fg(p.accent).bold())];
            spans.extend(gradient("y t · t u i", Color::Rgb(255, 255, 255), p.accent, Style::new()));
            spans.push(Span::styled("  ❅ ·", Style::new().fg(p.highlight)));
            spans
        }
        Theme::Phosphor => vec![
            Span::styled("> ", Style::new().fg(p.accent).bold()),
            Span::styled("YT-TUI", Style::new().fg(p.accent).bold()),
            Span::styled("█", Style::new().fg(p.accent)),
            Span::styled("  READY.", Style::new().fg(p.dim)),
        ],
        Theme::Sakura => {
            let mut spans = vec![Span::styled("❀ ", Style::new().fg(p.accent).bold())];
            spans.extend(gradient("yt-tui", p.accent, p.highlight, Style::new().italic()));
            spans.push(Span::styled(" ✿ ·", Style::new().fg(p.mid)));
            spans
        }
        Theme::Tempest => {
            let mut spans = vec![Span::styled("ϟ ", Style::new().fg(p.mid).bold())];
            spans.extend(gradient("YT//TUI", p.highlight, p.accent, Style::new().bold().italic()));
            spans.push(Span::styled("  ╱╲╱", Style::new().fg(p.dim)));
            spans
        }
    }
}

/// A key hint: the key on a small tag, the label after it.
pub fn hint(key: &str, what: &str) -> Vec<Span<'static>> {
    let mut spans = tag(key.to_string(), accent());
    let label = match current() {
        Theme::Arcane | Theme::Abyss | Theme::Frost | Theme::Sakura => what.to_string(),
        Theme::Phosphor => what.to_lowercase(),
        _ => what.to_uppercase(),
    };
    spans.push(Span::styled(format!(" {label}   "), Style::new().fg(dim())));
    spans
}

/// The picture for the empty and loading screens, `width` columns wide.
pub fn scene(width: u16) -> Vec<Line<'static>> {
    let mut lines = match current() {
        Theme::Neon => synthwave(width),
        Theme::Stark => arc_reactor(width),
        Theme::Arcane => magic_circle(width),
        Theme::Eclipse => eclipse(width),
        Theme::Abyss => jellyfish(width),
        Theme::Forge => anvil(width),
        Theme::Frost => polar_night(width),
        Theme::Phosphor => monitor(width),
        Theme::Sakura => moonlit_branch(width),
        Theme::Tempest => storm(width),
    };
    // Every row the full width: centred as lines, the picture keeps its shape.
    let w = width.clamp(18, 44) as usize;
    for line in &mut lines {
        let gap = w.saturating_sub(line.width());
        if gap > 0 {
            line.spans.push(Span::raw(" ".repeat(gap)));
        }
    }
    lines
}

fn centred(text: &str, w: usize, style: Style) -> Line<'static> {
    let len = text.chars().count();
    Line::from(vec![Span::raw(" ".repeat(w.saturating_sub(len) / 2)), Span::styled(text.to_string(), style)])
}

/// A striped sun going down behind a grid floor.
fn synthwave(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    let w = width.clamp(18, 44) as usize;
    let mut lines = Vec::new();
    // The sun, drawn in half blocks: rows of a circle, yellow fading into
    // magenta, with stripes cut out of its lower half.
    let rows = 5usize;
    let radius = (w as f64 * 0.32).min(12.0);
    for row in 0..rows {
        let y = (row as f64 + 0.5) / rows as f64; // 0 top .. 1 bottom (the horizon)
        let half = radius * (1.0 - (1.0 - y) * (1.0 - y)).sqrt().max(0.0);
        let half = if row == 0 { half * 0.75 } else { half };
        let span_w = (half * 2.0).round() as usize;
        let pad = w.saturating_sub(span_w) / 2;
        let colour = mix(p.mid, p.accent, y);
        let glyph = if row >= 2 && row % 2 == 0 { "▀" } else { "█" };
        lines.push(Line::from(vec![
            Span::raw(" ".repeat(pad)),
            Span::styled(glyph.repeat(span_w), Style::new().fg(colour)),
        ]));
    }
    // The horizon, then the floor's rays fanning out.
    lines.push(Line::from(gradient(&"━".repeat(w), p.accent, p.highlight, Style::new())));
    for row in 0..3usize {
        let mut s = String::new();
        let spread = 2 + row * 3;
        for i in 0..w {
            let off = i as isize - (w / 2) as isize;
            let on = off.unsigned_abs() % spread == 0;
            s.push(if !on { ' ' } else if off < 0 { '╱' } else if off > 0 { '╲' } else { '│' });
        }
        lines.push(Line::styled(s, Style::new().fg(mix(p.accent, p.faint, row as f64 / 3.0))));
    }
    lines
}

/// An arc reactor: a glowing core in a ring of coils, under a readout.
fn arc_reactor(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    let w = width.clamp(18, 44) as usize;
    let ring = Style::new().fg(p.accent);
    let coil = Style::new().fg(p.dim);
    let core = Style::new().fg(p.highlight).bold();
    let row = |parts: Vec<(&str, Style)>| -> Line<'static> {
        let len: usize = parts.iter().map(|(s, _)| s.chars().count()).sum();
        let mut spans = vec![Span::raw(" ".repeat(w.saturating_sub(len) / 2))];
        spans.extend(parts.into_iter().map(|(s, st)| Span::styled(s.to_string(), st)));
        Line::from(spans)
    };
    // every row 14 wide, so centring each keeps the drawing square
    vec![
        row(vec![("  ╭─", ring), ("▮▮▮▮▮▮", coil), ("─╮  ", ring)]),
        row(vec![("╭─╯ ", ring), ("▮", coil), ("╭──╮", ring), ("▮", coil), (" ╰─╮", ring)]),
        row(vec![("│   ", ring), ("▮", coil), ("│", ring), ("◉◉", core), ("│", ring), ("▮", coil), ("   │", ring)]),
        row(vec![("╰─╮ ", ring), ("▮", coil), ("╰──╯", ring), ("▮", coil), (" ╭─╯", ring)]),
        row(vec![("  ╰─", ring), ("▮▮▮▮▮▮", coil), ("─╯  ", ring)]),
        Line::raw(""),
        centred("[ REACTOR ONLINE ]", w, Style::new().fg(p.mid)),
    ]
}

/// A magic circle among the stars: rings, runes and a star at the heart.
fn magic_circle(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    let w = width.clamp(18, 44) as usize;
    let violet = Style::new().fg(p.accent);
    let rose = Style::new().fg(p.highlight);
    let star = Style::new().fg(p.mid).bold();
    let faint = Style::new().fg(p.dim);
    let row = |parts: Vec<(&str, Style)>| -> Line<'static> {
        let len: usize = parts.iter().map(|(s, _)| s.chars().count()).sum();
        let mut spans = vec![Span::raw(" ".repeat(w.saturating_sub(len) / 2))];
        spans.extend(parts.into_iter().map(|(s, st)| Span::styled(s.to_string(), st)));
        Line::from(spans)
    };
    // every row 17 wide, so centring each keeps the circle round
    vec![
        row(vec![("✧   ", faint), ("· ᚠ · ᚱ ·", rose), ("   ✧", faint)]),
        row(vec![("  ╭─", violet), ("ᛟ", rose), ("───────", violet), ("ᛉ", rose), ("─╮  ", violet)]),
        row(vec![("  │   ", violet), ("╲ ✦ ╱", rose), ("   │  ", violet)]),
        row(vec![("· ᛞ ", rose), ("──  ", violet), ("✦", star), ("  ──", violet), (" ᚹ ·", rose)]),
        row(vec![("  │   ", violet), ("╱ ✦ ╲", rose), ("   │  ", violet)]),
        row(vec![("  ╰─", violet), ("ᛒ", rose), ("───────", violet), ("ᛗ", rose), ("─╯  ", violet)]),
        row(vec![("✧   ", faint), ("· ᛃ · ᛜ ·", rose), ("   ✧", faint)]),
    ]
}

/// The sun at totality: a dark moon in a ring of light, the corona's rays
/// round it, the diamond ring's bead on its edge.
fn eclipse(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    let w = width.clamp(18, 44) as usize;
    let ring = Style::new().fg(p.accent).bold();
    let ray = Style::new().fg(p.mid);
    let star = Style::new().fg(p.highlight);
    let faint = Style::new().fg(p.dim);
    let bead = Style::new().fg(Color::White).bold();
    let row = |parts: Vec<(&str, Style)>| -> Line<'static> {
        let len: usize = parts.iter().map(|(s, _)| s.chars().count()).sum();
        let mut spans = vec![Span::raw(" ".repeat(w.saturating_sub(len) / 2))];
        spans.extend(parts.into_iter().map(|(s, st)| Span::styled(s.to_string(), st)));
        Line::from(spans)
    };
    // every row 17 wide, so centring each keeps the disc round
    vec![
        row(vec![("·", faint), ("   ╲   ", ray), ("│", ray), ("   ╱   ", ray), ("✧", star)]),
        row(vec![("  ─ ", ray), ("╭──────", ring), ("◆", bead), ("╮", ring), (" ─  ", ray)]),
        row(vec![("──  ", ray), ("│       │", ring), ("  ──", ray)]),
        row(vec![("  ─ ", ray), ("╰───────╯", ring), (" ─  ", ray)]),
        row(vec![("✧", star), ("   ╱   ", ray), ("│", ray), ("   ╲   ", ray), ("·", faint)]),
        Line::raw(""),
        centred("⟨ TOTALITY ⟩", w, Style::new().fg(p.highlight)),
    ]
}

/// A jellyfish drifting over the sea floor, bubbles rising past it.
fn jellyfish(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    let w = width.clamp(18, 44) as usize;
    let bell = Style::new().fg(p.accent).bold();
    let glow = Style::new().fg(p.highlight);
    let tentacle = Style::new().fg(p.dim);
    let bubble = Style::new().fg(p.mid);
    let floor = Style::new().fg(p.faint);
    let row = |parts: Vec<(&str, Style)>| -> Line<'static> {
        let len: usize = parts.iter().map(|(s, _)| s.chars().count()).sum();
        let mut spans = vec![Span::raw(" ".repeat(w.saturating_sub(len) / 2))];
        spans.extend(parts.into_iter().map(|(s, st)| Span::styled(s.to_string(), st)));
        Line::from(spans)
    };
    // every row 17 wide, so centring each keeps the creature upright
    vec![
        row(vec![("   ∘             ", bubble)]),
        row(vec![("     ", bell), ("╭─────╮", bell), ("   ° ", bubble)]),
        row(vec![("  ∘ ", bubble), ("╱", bell), (" ◦ ◦ ◦ ", glow), ("╲", bell), ("    ", bell)]),
        row(vec![("    ", bell), ("╰┬┴┬┴┬┴┬╯", bell), ("    ", bell)]),
        row(vec![("     ", tentacle), ("┊ ╎ ┊ ╎", tentacle), ("     ", tentacle)]),
        row(vec![("    ", tentacle), ("┊ ╎ ┊ ╎", tentacle), ("   ", tentacle), ("∘", bubble), ("  ", tentacle)]),
        row(vec![("≈≈≈≈≈≈≈≈≈≈≈≈≈≈≈≈≈", floor)]),
    ]
}

/// Rows of a picture, each in its own colours, centred as a block.
fn picture(width: u16, rows: Vec<Vec<(&str, Color)>>, caption: Option<(&str, Color)>) -> Vec<Line<'static>> {
    let w = width.clamp(18, 44) as usize;
    let mut lines: Vec<Line<'static>> = rows
        .into_iter()
        .map(|parts| {
            let len: usize = parts.iter().map(|(s, _)| s.chars().count()).sum();
            let mut spans = vec![Span::raw(" ".repeat(w.saturating_sub(len) / 2))];
            spans.extend(parts.into_iter().map(|(s, c)| Span::styled(s.to_string(), Style::new().fg(c))));
            Line::from(spans)
        })
        .collect();
    if let Some((text, colour)) = caption {
        lines.push(Line::raw(""));
        lines.push(centred(text, w, Style::new().fg(colour)));
    }
    lines
}

/// An anvil on a floor of lava, sparks flying off its face.
fn anvil(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    // every row 17 wide
    picture(width, vec![
        vec![("   ·  ✶  ·  ✶    ", p.highlight)],
        vec![("  ✶   ·", p.highlight), ("╲│╱", p.mid), ("·   ·  ", p.highlight)],
        vec![("▀▀▀▀▀", p.dim), ("█████████", p.accent), ("▀▀ ", p.dim)],
        vec![("     ▀███████▀   ", p.dim)],
        vec![("       █████     ", p.dim)],
        vec![("     ▄███████▄   ", p.dim)],
        vec![("≈≈≈≈≈≈≈≈≈≈≈≈≈≈≈≈≈", p.mid)],
    ], Some(("▰ IRON IS HOT ▰", p.accent)))
}

/// The aurora over a range of icy peaks, a frozen lake below.
fn polar_night(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    picture(width, vec![
        vec![("  ·  ❄    ·   ❅  ", p.text)],
        vec![("░▒▒░░", p.highlight), ("▒▒▒░░", p.mid), ("░▒▒░░▒░", p.highlight)],
        vec![("      ╱╲     ·   ", p.accent)],
        vec![("  ╱╲ ╱  ╲  ╱╲    ", p.accent)],
        vec![(" ╱  ╳    ╲╱  ╲   ", p.accent)],
        vec![("╱  ╱ ╲   ╱    ╲  ", p.dim)],
        vec![("═════════════════", p.faint)],
    ], Some(("❄ the long night ❄", p.highlight)))
}

/// A monitor on its stand, a trace and a hex dump on its face.
fn monitor(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    picture(width, vec![
        vec![("┌───────────────┐", p.dim)],
        vec![("│", p.dim), (" > _           ", p.accent), ("│", p.dim)],
        vec![("│", p.dim), (" ∿∿╱╲∿∿╱╲∿∿╱╲∿ ", p.highlight), ("│", p.dim)],
        vec![("│", p.dim), (" 0F3A 77C1 9E2 ", p.accent), ("│", p.dim)],
        vec![("└───────────────┘", p.dim)],
        vec![("      ▀▀▀▀▀      ", p.faint)],
    ], Some(("READY.", p.mid)))
}

/// A flowering branch across a full moon, petals falling to a pond.
fn moonlit_branch(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    let moon = Color::Rgb(255, 240, 225);
    picture(width, vec![
        vec![("  ✿     ·   ", p.accent), ("▄▄▄", moon), ("  ", p.accent)],
        vec![("──", p.dim), ("❀", p.accent), ("───╮    ", p.dim), ("█████", moon), (" ", p.dim)],
        vec![("  ❁   ", p.accent), ("╰─", p.dim), ("✿", p.accent), ("─  ", p.dim), ("▀▀▀", moon), ("  ", p.dim)],
        vec![("    ·    ❀     · ", p.accent)],
        vec![("  ❀   ·      ✿   ", p.accent)],
        vec![("∽∽∽∽∽∽∽∽∽", p.mid), ("▬▬▬", moon), ("∽∽∽∽∽", p.mid)],
    ], Some(("❀ in bloom ❀", p.highlight)))
}

/// A storm at sea: cloud, slanting rain, a lighthouse and its lamp.
fn storm(width: u16) -> Vec<Line<'static>> {
    let p = palette();
    picture(width, vec![
        vec![("▒▓▓▒░░▒▓▓▓▒░░▒▓▒░", p.dim)],
        vec![("░▒▒░ ", p.dim), ("╲", p.accent), (" ░▒░", p.dim), ("╲", p.accent), ("  ░▒░ ", p.dim)],
        vec![(" ╲   ╲", p.accent), ("│", p.mid), ("  ╲  ╲  ", p.accent), ("◆─", p.mid)],
        vec![("   ╲  ╲   ╲    ", p.accent), ("█", p.text), (" ", p.accent)],
        vec![(" ╲   ╱  ╲     ╲", p.accent), ("█", p.mid), (" ", p.accent)],
        vec![("≈~≈≈~~≈≈~≈~~≈≈~≈≈", p.faint)],
    ], Some(("ϟ STORM WARNING ϟ", p.mid)))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Mutex;

    /// The look is global: tests that change it take turns.
    static LOOK: Mutex<()> = Mutex::new(());

    #[test]
    fn gradient_runs_end_to_end() {
        let spans = gradient("abc", Color::Rgb(0, 0, 0), Color::Rgb(200, 100, 50), Style::new());
        assert_eq!(spans.len(), 3);
        assert_eq!(spans[0].style.fg, Some(Color::Rgb(0, 0, 0)));
        assert_eq!(spans[2].style.fg, Some(Color::Rgb(200, 100, 50)));
    }

    #[test]
    fn every_scene_fits_its_width() {
        let _turn = LOOK.lock().unwrap_or_else(|e| e.into_inner());
        for theme in Theme::ALL {
            set(theme);
            for w in [1u16, 18, 30, 80] {
                for line in scene(w) {
                    assert_eq!(line.width(), (w.clamp(18, 44)) as usize, "{theme:?} at {w}");
                }
            }
        }
        set(Theme::Neon);
    }

    #[test]
    fn scene_rows_line_up() {
        let _turn = LOOK.lock().unwrap_or_else(|e| e.into_inner());
        for theme in [Theme::Stark, Theme::Arcane, Theme::Eclipse, Theme::Abyss, Theme::Forge, Theme::Frost,
                      Theme::Phosphor, Theme::Sakura, Theme::Tempest] {
            set(theme);
            let lines = scene(44);
            let widths: Vec<usize> = lines.iter().take(5).map(|l| l.width()).collect();
            assert!(widths.windows(2).all(|w| w[0] == w[1]), "{theme:?}: {widths:?}");
        }
        set(Theme::Neon);
    }

    #[test]
    fn reads_kshells_theme() {
        let config = "[bar]\nname = \"bar\"\n\n[theme]\nname = \"Stark\"  # trademark\naccent = \"#fff\"\n";
        assert_eq!(kshell_theme(config), Some(Theme::Stark));
        assert_eq!(kshell_theme("[theme]\nname = \"Rose Pine\"\n"), None);
        assert_eq!(kshell_theme("[bar]\nname = \"Arcane\"\n"), None, "only the [theme] section counts");
    }

    #[test]
    fn names_and_cycling() {
        assert_eq!(Theme::parse("ARCANE"), Some(Theme::Arcane));
        assert_eq!(Theme::parse("hud"), Some(Theme::Stark));
        assert_eq!(Theme::parse("auto"), None);
        assert_eq!(Theme::Neon.next(), Theme::Stark);
        assert_eq!(Theme::Arcane.next(), Theme::Eclipse);
        assert_eq!(Theme::Abyss.next(), Theme::Forge);
        assert_eq!(Theme::Tempest.next(), Theme::Neon);
        assert_eq!(Theme::parse("storm"), Some(Theme::Tempest));
        assert_eq!(Theme::parse("Eclipse"), Some(Theme::Eclipse));
        assert_eq!(Theme::parse("deep sea"), Some(Theme::Abyss));
    }
}
