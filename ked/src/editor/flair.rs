//! Flair: the flagship themes come alive.
//!
//! Stark, Arcane, Neon, Eclipse, Abyss, Forge, Frost, Phosphor, Sakura,
//! Tempest, Obsidian and Dusk each get three layers of motion,
//! drawn after the text so they never cover it (particles only land on blank
//! cells; the few effects that touch text only tint it):
//!
//! - **Ambient life** in the empty space around the code: fireflies, stars,
//!   bubbles and fish, glitch bars, HUD scan lines, embers, snow, flickering
//!   hex, drifting petals, rain, glints winking off black glass.
//! - **A horizon** below the end of the file, when there is room: a synthwave
//!   grid and sun, a turning magic circle, an eclipse with its corona, a
//!   seabed with swaying kelp, an arc reactor, an anvil throwing sparks, the
//!   aurora over icy peaks, an oscilloscope, a moonlit cherry branch, a storm
//!   at sea, a knapped blade of obsidian over ember-lit cracks, a ringed
//!   planet and a crescent moon over the afterglow.
//! - **Reactions** to what you do: typing throws sparks / motes / stardust /
//!   bubbles; deleting makes the text glitch, dissolve into runes, burn or
//!   sink or chip off in shards; saving sends a scan line, a magic circle,
//!   a corona flash, a sonar ping or a glint along the line across the screen; yanking, pasting, undoing, jumping and entering
//!   insert mode all have their own beat.
//!
//! Everything is frame-time based and capped, and `animations = false`,
//! `flair = false` or `:flair` turn it off.

use super::*;
use ratatui::buffer::Buffer;

/// Which flagship is on (or none: then flair stays still).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Flavor {
    Stark,
    Arcane,
    Neon,
    Eclipse,
    Abyss,
    Forge,
    Frost,
    Phosphor,
    Sakura,
    Tempest,
    Obsidian,
    /// The evening seen from orbit: stars, a ringed planet, a crescent moon,
    /// shooting stars, stardust in lavender, starlight and the afterglow.
    Dusk,
}

impl Flavor {
    pub fn of(theme: ThemeKind) -> Option<Flavor> {
        match theme {
            ThemeKind::Stark => Some(Flavor::Stark),
            ThemeKind::Arcane | ThemeKind::ArcaneBloodmoon | ThemeKind::ArcaneVerdant
            | ThemeKind::ArcaneMoonsteel => Some(Flavor::Arcane),
            ThemeKind::Neon | ThemeKind::NeonViolet => Some(Flavor::Neon),
            ThemeKind::Eclipse => Some(Flavor::Eclipse),
            ThemeKind::Abyss => Some(Flavor::Abyss),
            ThemeKind::Forge => Some(Flavor::Forge),
            ThemeKind::Frost => Some(Flavor::Frost),
            ThemeKind::Phosphor | ThemeKind::PhosphorUltraviolet => Some(Flavor::Phosphor),
            ThemeKind::Sakura => Some(Flavor::Sakura),
            ThemeKind::Tempest => Some(Flavor::Tempest),
            ThemeKind::Obsidian => Some(Flavor::Obsidian),
            ThemeKind::Dusk => Some(Flavor::Dusk),
            _ => None,
        }
    }
}

/// Something that happened, for the effects to answer.
#[derive(Debug, Clone)]
pub enum Beat {
    /// A character typed at a screen cell.
    Type(u16, u16),
    /// Enter in insert mode.
    Newline(u16, u16),
    /// Backspace.
    Erase(u16, u16),
    /// Text removed at a screen row (its first few lines), from a column.
    Delete(u16, u16, Vec<String>),
    /// Lines copied: screen rows first..=last.
    Yank(u16, u16),
    /// Text put in: screen rows first..=last.
    Paste(u16, u16),
    Save,
    Undo,
    /// Into insert mode at a cell.
    Insert(u16, u16),
    /// A long cursor jump, from one cell to another.
    Jump((u16, u16), (u16, u16)),
}

#[derive(Debug, Clone, Copy, PartialEq)]
enum Motion {
    /// Straight line with gravity.
    Ballistic,
    /// Rising with a sideways sway (motes, bubbles).
    Sway,
    /// Drifting about at random (fireflies).
    Wander,
}

#[derive(Debug, Clone)]
struct Particle {
    x: f32,
    y: f32,
    vx: f32,
    vy: f32,
    gravity: f32,
    age: f32,
    life: f32,
    glyphs: &'static [&'static str],
    from: Color,
    to: Color,
    motion: Motion,
    seed: f32,
}

/// An expanding ring (save, sonar, corona).
#[derive(Debug, Clone)]
struct Ring {
    x: f32,
    y: f32,
    age: f32,
    life: f32,
    reach: f32,
    glyph: &'static str,
    color: Color,
    /// Runes along the ring rather than one glyph.
    runes: bool,
}

/// A full-width line that sweeps the screen (save, undo).
#[derive(Debug, Clone)]
struct Sweep {
    age: f32,
    life: f32,
    color: Color,
    up: bool,
    glyph: &'static str,
}

/// A brief tint over some rows (yank, paste, insert).
#[derive(Debug, Clone)]
struct Glow {
    first: u16,
    last: u16,
    age: f32,
    life: f32,
    color: Color,
}

/// A glint sliding along one row (Obsidian): the text it passes lights up
/// cold white, a star riding its head over the blanks.
#[derive(Debug, Clone)]
struct Glint {
    row: u16,
    age: f32,
    life: f32,
    color: Color,
}

/// A fish swimming across (Abyss).
#[derive(Debug, Clone)]
struct Fish {
    x: f32,
    y: u16,
    speed: f32,
    body: &'static str,
    color: Color,
}

#[derive(Debug)]
pub struct Flair {
    pub enabled: bool,
    particles: Vec<Particle>,
    rings: Vec<Ring>,
    sweeps: Vec<Sweep>,
    glows: Vec<Glow>,
    fish: Vec<Fish>,
    glints: Vec<Glint>,
    /// The cursor's cell as last drawn, for effects that start from it.
    cursor: Option<(u16, u16)>,
    rng: std::cell::Cell<u64>,
    last: Option<Instant>,
    clock: f32,
    ambient_due: f32,
    shooting_due: f32,
    /// A torn row: which, time left, and whether it may shift the text
    /// (only right after a delete; ambient glitches touch blanks only).
    glitch: Option<(u16, f32, bool)>,
    /// The flagship drawn last, so a theme switch can clear the stage.
    shown: Option<Flavor>,
    /// Where the text area was last drawn, its gutter, and the first row
    /// past the end of the file.
    pub(super) area: Rect,
    pub(super) gutter: u16,
    pub(super) eof_row: u16,
}

impl Default for Flair {
    fn default() -> Self {
        Flair {
            enabled: true,
            particles: Vec::new(),
            rings: Vec::new(),
            sweeps: Vec::new(),
            glows: Vec::new(),
            fish: Vec::new(),
            glints: Vec::new(),
            cursor: None,
            rng: std::cell::Cell::new(0x9e37_79b9_7f4a_7c15),
            last: None,
            clock: 0.0,
            ambient_due: 0.0,
            shooting_due: 4.0,
            glitch: None,
            shown: None,
            area: Rect::default(),
            gutter: 0,
            eof_row: u16::MAX,
        }
    }
}

const MAX_PARTICLES: usize = 500;

// Glyph sets.
const SPARKS: &[&str] = &["✦", "+", "·", "*", "⋆"];
const NEON_BITS: &[&str] = &["▚", "▞", "▓", "▒", "░"];
const MOTES: &[&str] = &["✧", "⋆", "˚", "·", "✦", "∗"];
const RUNES: &[&str] = &["ᚠ", "ᚢ", "ᚦ", "ᚨ", "ᚱ", "ᚲ", "ᚷ", "ᚹ", "ᚺ", "ᚾ", "ᛁ", "ᛃ", "ᛇ", "ᛉ", "ᛊ", "ᛏ"];
const STARDUST: &[&str] = &["·", "∙", "*", "⋅", "✧"];
const EMBERS: &[&str] = &["▪", "•", "·", "˙"];
const BUBBLES: &[&str] = &["∘", "°", "o", "O", "°"];
const HUD_BITS: &[&str] = &["▪", "▫", "▸", "·"];
const HEX: &[&str] = &["0", "1", "7", "A", "F", "3", "E", "9", "C"];
const FIREFLY: &[&str] = &["•", "∙", "·"];
const STARS: &[&str] = &["·", "⋅", "∙", "✦", "*", "+"];
const FORGE_SPARKS: &[&str] = &["✶", "*", "+", "·", "˙"];
const SLAG: &[&str] = &["▪", "▫", "·", "˙"];
const SNOW: &[&str] = &["❄", "❅", "*", "·"];
const ICE: &[&str] = &["◆", "◇", "✧", "·"];
const BLOCKS: &[&str] = &["█", "▓", "▒", "░"];
const PETALS: &[&str] = &["❀", "✿", "❁", "•", "·"];
const CRACKLE: &[&str] = &["✕", "+", "×", "·"];
const RAIN: &[&str] = &["╲", "╲", "'"];
const SHARDS: &[&str] = &["◆", "◢", "◤", "◣", "◥", "▴", "·"];
const FLAKES: &[&str] = &["▴", "◦", "·", "˙"];
const GLINTS: &[&str] = &["✦", "✧", "+", "·"];
const DUSK_STARS: &[&str] = &["✧", "⋆", "·", "✦", "∙"];

/// Dusk's afterglow peach and rose, for the few things the palette's roles
/// don't cover.
const PEACH: Color = Color::Rgb(0xf4, 0xae, 0x8a);
const ROSE: Color = Color::Rgb(0xe5, 0x8f, 0xb6);

/// The theme's colours as roles.
#[derive(Clone, Copy)]
struct Palette {
    a: Color,
    b: Color,
    c: Color,
    d: Color,
    dim: Color,
    bg: Color,
}

impl Palette {
    fn of(theme: &Theme) -> Palette {
        let pick = |s: Style, fallback: Color| s.fg.unwrap_or(fallback);
        Palette {
            a: pick(theme.keyword, theme.border),
            b: pick(theme.rstype, theme.border),
            c: pick(theme.string, theme.fg),
            d: pick(theme.number, theme.fg),
            dim: pick(theme.comment, theme.fg),
            bg: match theme.bg {
                Color::Rgb(..) => theme.bg,
                _ => theme.status_bg,
            },
        }
    }
}

fn rgb(c: Color) -> (f32, f32, f32) {
    match c {
        Color::Rgb(r, g, b) => (r as f32, g as f32, b as f32),
        _ => (200.0, 200.0, 200.0),
    }
}

/// Mix two colours, `t` from 0 (a) to 1 (b).
fn mix(a: Color, b: Color, t: f32) -> Color {
    let t = t.clamp(0.0, 1.0);
    let (ar, ag, ab) = rgb(a);
    let (br, bg, bb) = rgb(b);
    Color::Rgb(
        (ar + (br - ar) * t) as u8,
        (ag + (bg - ag) * t) as u8,
        (ab + (bb - ab) * t) as u8,
    )
}

/// A stable pseudo-random 0..1 for a cell, so twinkling stars stay put.
fn cell_hash(x: u16, y: u16, salt: u32) -> f32 {
    let mut h = (x as u32).wrapping_mul(0x9E37_79B1) ^ (y as u32).wrapping_mul(0x85EB_CA77) ^ salt;
    h ^= h >> 15;
    h = h.wrapping_mul(0x2C1B_3C6D);
    h ^= h >> 12;
    (h & 0xFFFF) as f32 / 65535.0
}

impl Flair {
    pub fn new(enabled: bool) -> Flair {
        Flair { enabled, ..Default::default() }
    }

    fn rand(&self) -> f32 {
        let mut r = self.rng.get();
        r ^= r << 13;
        r ^= r >> 7;
        r ^= r << 17;
        self.rng.set(r);
        (r >> 40) as f32 / (1u64 << 24) as f32
    }

    fn range(&self, lo: f32, hi: f32) -> f32 {
        lo + (hi - lo) * self.rand()
    }

    fn pick<T: Copy>(&self, items: &[T]) -> T {
        items[(self.rand() * items.len() as f32) as usize % items.len()]
    }

    #[allow(clippy::too_many_arguments)]
    fn spawn(
        &mut self,
        x: f32, y: f32, vx: f32, vy: f32, gravity: f32, life: f32,
        glyphs: &'static [&'static str], from: Color, to: Color, motion: Motion,
    ) {
        if self.particles.len() >= MAX_PARTICLES {
            self.particles.remove(0);
        }
        let seed = self.rand() * 100.0;
        self.particles.push(Particle {
            x, y, vx, vy, gravity, age: 0.0, life, glyphs, from, to, motion, seed,
        });
    }

    /// A letter of deleted text, set loose.
    #[allow(clippy::too_many_arguments)]
    fn ghost(&mut self, x: f32, y: f32, vx: f32, vy: f32, gravity: f32, life: f32,
             glyph: &'static [&'static str], from: Color, to: Color) {
        // Ghost letters show where the line was blank or ran short; they never
        // cover the code that moved up into the deleted line's place.
        self.spawn(x, y, vx, vy, gravity, life, glyph, from, to, Motion::Ballistic);
    }

    // ── reacting ────────────────────────────────────────────────

    pub fn beat(&mut self, flavor: Flavor, theme: &Theme, beat: Beat) {
        if !self.enabled {
            return;
        }
        let p = Palette::of(theme);
        match beat {
            Beat::Type(x, y) => self.on_type(flavor, p, x as f32 + 1.5, y as f32, 1.0),
            Beat::Newline(x, y) => {
                for i in 0..3 {
                    self.on_type(flavor, p, x as f32 + i as f32 * 2.0, y as f32, 1.3);
                }
            }
            Beat::Erase(x, y) => self.on_erase(flavor, p, x as f32, y as f32),
            Beat::Delete(x, y, lines) => self.on_delete(flavor, p, x, y, &lines),
            Beat::Yank(a, b) => {
                let color = match flavor {
                    Flavor::Neon | Flavor::Forge => p.b,
                    Flavor::Abyss | Flavor::Frost | Flavor::Phosphor | Flavor::Sakura | Flavor::Tempest
                    | Flavor::Obsidian | Flavor::Dusk => p.a,
                    _ => p.c,
                };
                self.glows.push(Glow { first: a, last: b, age: 0.0, life: 0.45, color });
                let (x0, w) = (self.area.x + self.gutter, self.area.width.saturating_sub(self.gutter));
                for _ in 0..(6 + (b - a) as usize * 2).min(30) {
                    let x = x0 as f32 + self.rand() * w as f32;
                    let y = self.range(a as f32, b as f32 + 0.99);
                    let glyphs = match flavor {
                        Flavor::Arcane => MOTES, Flavor::Abyss => BUBBLES, Flavor::Eclipse => STARDUST,
                        Flavor::Stark => HUD_BITS, Flavor::Neon => SPARKS, Flavor::Forge => EMBERS,
                        Flavor::Frost => SNOW, Flavor::Phosphor => HEX, Flavor::Sakura => PETALS,
                        Flavor::Tempest => CRACKLE, Flavor::Obsidian => GLINTS, Flavor::Dusk => DUSK_STARS,
                    };
                    self.spawn(x, y, 0.0, -self.range(2.0, 5.0), 0.0, 0.7, glyphs, color, p.bg, Motion::Sway);
                }
            }
            Beat::Paste(a, b) => {
                self.glows.push(Glow { first: a, last: b, age: 0.0, life: 0.6, color: p.a });
            }
            Beat::Save => self.on_save(flavor, p),
            Beat::Undo => {
                let glyph = match flavor {
                    Flavor::Neon => "▔", Flavor::Arcane => "∽", Flavor::Eclipse => "─",
                    Flavor::Abyss => "≈", Flavor::Stark => "▁", Flavor::Forge => "▄",
                    Flavor::Frost => "∗", Flavor::Phosphor => "▒", Flavor::Sakura => "~",
                    Flavor::Tempest => "╌", Flavor::Obsidian => "─", Flavor::Dusk => "⋅",
                };
                self.sweeps.push(Sweep { age: 0.0, life: 0.35, color: p.b, up: true, glyph });
            }
            Beat::Insert(x, y) => {
                let row = y;
                self.glows.push(Glow { first: row, last: row, age: 0.0, life: 0.35, color: p.a });
                for _ in 0..8 {
                    self.on_type(flavor, p, x as f32, y as f32, 0.8);
                }
            }
            Beat::Jump(from, to) => self.on_jump(flavor, p, from, to),
        }
    }

    fn on_type(&mut self, flavor: Flavor, p: Palette, x: f32, y: f32, power: f32) {
        let n = (2.0 * power).ceil() as usize + (self.rand() * 2.0) as usize;
        for _ in 0..n {
            match flavor {
                Flavor::Neon => {
                    let dir = if self.rand() < 0.5 { -1.0 } else { 1.0 };
                    let col = if self.rand() < 0.5 { p.a } else { p.b };
                    let vx = dir * self.range(8.0, 22.0) * power;
                    let vy = -self.range(2.0, 9.0);
                    self.spawn(x, y, vx, vy, 30.0, self.range(0.25, 0.5), SPARKS, col, p.bg, Motion::Ballistic);
                }
                Flavor::Arcane => {
                    let vx = self.range(-3.0, 3.0);
                    let vy = -self.range(3.0, 7.0) * power;
                    let col = if self.rand() < 0.6 { p.a } else { p.c };
                    self.spawn(x, y, vx, vy, 0.0, self.range(0.7, 1.3), MOTES, col, p.bg, Motion::Sway);
                }
                Flavor::Eclipse => {
                    let ang = self.range(0.0, std::f32::consts::TAU);
                    let sp = self.range(4.0, 12.0) * power;
                    let col = if self.rand() < 0.7 { p.a } else { p.d };
                    self.spawn(x, y, ang.cos() * sp * 2.0, ang.sin() * sp, 8.0, self.range(0.4, 0.8), STARDUST, col, p.bg, Motion::Ballistic);
                }
                Flavor::Abyss => {
                    let col = if self.rand() < 0.6 { p.a } else { p.b };
                    let vy = -self.range(3.0, 6.0) * power;
                    self.spawn(x + self.range(-1.0, 1.0), y, 0.0, vy, 0.0, self.range(0.8, 1.5), BUBBLES, col, p.bg, Motion::Sway);
                }
                Flavor::Stark => {
                    let vx = self.range(6.0, 16.0) * power;
                    let col = if self.rand() < 0.5 { p.a } else { p.d };
                    self.spawn(x, y, vx, self.range(-1.5, 1.5), 0.0, self.range(0.2, 0.4), HUD_BITS, col, p.bg, Motion::Ballistic);
                }
                Flavor::Forge => {
                    // The hammer on hot metal: sparks flung up, falling back.
                    let col = if self.rand() < 0.6 { p.b } else { p.a };
                    let vx = self.range(-10.0, 10.0) * power;
                    let vy = -self.range(5.0, 11.0) * power;
                    self.spawn(x, y, vx, vy, 34.0, self.range(0.4, 0.7), FORGE_SPARKS, col, p.d, Motion::Ballistic);
                }
                Flavor::Frost => {
                    // A flake shaken loose, drifting down.
                    let col = if self.rand() < 0.7 { p.a } else { p.b };
                    let vy = self.range(1.5, 3.5) * power;
                    self.spawn(x + self.range(-1.0, 1.0), y, 0.0, vy, 0.0, self.range(0.8, 1.4), SNOW, col, p.bg, Motion::Sway);
                }
                Flavor::Phosphor => {
                    // Afterglow: the beam's trail fading out past the letter.
                    let i = self.rand() * 4.0;
                    self.spawn(x + 1.0 + i, y, 0.0, 0.0, 0.0, 0.12 + i * 0.06, BLOCKS, p.a, p.bg, Motion::Ballistic);
                }
                Flavor::Sakura => {
                    // A petal lifted off by the breeze.
                    let col = if self.rand() < 0.75 { p.a } else { p.b };
                    let vx = self.range(2.0, 6.0) * power;
                    let vy = self.range(-2.0, 1.0);
                    self.spawn(x, y, vx, vy, 0.0, self.range(0.9, 1.6), PETALS, col, p.bg, Motion::Sway);
                }
                Flavor::Tempest => {
                    // Crackle: sparks spat out every way, gone in a blink.
                    let ang = self.range(0.0, std::f32::consts::TAU);
                    let sp = self.range(12.0, 26.0) * power;
                    let col = if self.rand() < 0.6 { p.a } else { p.b };
                    self.spawn(x, y, ang.cos() * sp * 2.0, ang.sin() * sp, 0.0, self.range(0.12, 0.28), CRACKLE, col, p.bg, Motion::Ballistic);
                }
                Flavor::Dusk => {
                    // Stardust: a few specks of starlight, lavender and the
                    // afterglow, drifting up off the letter and winking out.
                    let roll = self.rand();
                    let col = if roll < 0.45 { p.a } else if roll < 0.75 { p.b } else { PEACH };
                    let vx = self.range(-4.0, 4.0) * power;
                    let vy = -self.range(2.0, 6.0) * power;
                    self.spawn(x, y, vx, vy, -1.5, self.range(0.6, 1.2), DUSK_STARS, col, p.bg, Motion::Sway);
                }
                Flavor::Obsidian => {
                    // Knapping: a tiny flake flicked off, glinting as it falls.
                    let col = if self.rand() < 0.5 { p.b } else { p.a };
                    let vx = self.range(4.0, 12.0) * power * if self.rand() < 0.3 { -1.0 } else { 1.0 };
                    let vy = -self.range(3.0, 7.0) * power;
                    self.spawn(x, y, vx, vy, 30.0, self.range(0.3, 0.55), FLAKES, col, p.bg, Motion::Ballistic);
                }
            }
        }
    }

    fn on_erase(&mut self, flavor: Flavor, p: Palette, x: f32, y: f32) {
        let (glyphs, col, g) = match flavor {
            Flavor::Neon => (NEON_BITS, p.a, 0.0),
            Flavor::Arcane => (RUNES, p.a, -6.0),
            Flavor::Eclipse => (EMBERS, p.d, 18.0),
            Flavor::Abyss => (BUBBLES, p.a, -4.0),
            Flavor::Stark => (HEX, p.b, 14.0),
            Flavor::Forge => (SLAG, p.d, 20.0),
            Flavor::Frost => (ICE, p.a, 12.0),
            Flavor::Phosphor => (BLOCKS, p.a, 0.0),
            Flavor::Sakura => (PETALS, p.a, 5.0),
            Flavor::Tempest => (CRACKLE, p.b, 0.0),
            Flavor::Obsidian => (SHARDS, p.a, 24.0),
            Flavor::Dusk => (DUSK_STARS, PEACH, -4.0),
        };
        for _ in 0..2 {
            let vx = self.range(-6.0, 6.0);
            self.spawn(x + 1.0, y, vx, self.range(-3.0, 1.0), g, self.range(0.3, 0.6), glyphs, col, p.bg, Motion::Ballistic);
        }
    }

    fn on_delete(&mut self, flavor: Flavor, p: Palette, x: u16, y: u16, lines: &[String]) {
        let bottom = self.area.y + self.area.height;
        for (dy, line) in lines.iter().take(6).enumerate() {
            let row = y + dy as u16;
            if row >= bottom {
                break;
            }
            for (i, ch) in line.chars().take(160).enumerate() {
                if ch.is_whitespace() {
                    continue;
                }
                let cx = x as f32 + i as f32;
                if cx >= (self.area.x + self.area.width) as f32 {
                    break;
                }
                // Keep the letters themselves for the first part of the fall.
                let glyph: &'static [&'static str] = leak_char(ch);
                match flavor {
                    Flavor::Neon => {
                        let jitter = self.range(-3.0, 3.0);
                        self.ghost(cx + jitter, row as f32, self.range(-20.0, 20.0), 0.0, 0.0,
                                   self.range(0.15, 0.45), glyph, p.b, p.a);
                        if self.rand() < 0.5 {
                            self.spawn(cx, row as f32, self.range(-12.0, 12.0), 0.0, 0.0,
                                       self.range(0.2, 0.5), NEON_BITS, p.a, p.bg, Motion::Ballistic);
                        }
                    }
                    Flavor::Arcane => {
                        self.ghost(cx, row as f32, 0.0, -self.range(1.0, 3.0), 0.0,
                                   self.range(0.15, 0.35), glyph, p.c, p.a);
                        self.spawn(cx, row as f32, self.range(-2.0, 2.0), -self.range(3.0, 7.0), 0.0,
                                   self.range(0.8, 1.6), RUNES, p.a, p.bg, Motion::Sway);
                    }
                    Flavor::Eclipse => {
                        self.ghost(cx, row as f32, 0.0, 0.0, 0.0, self.range(0.1, 0.3), glyph, p.d, p.a);
                        self.spawn(cx, row as f32, self.range(-3.0, 3.0), -self.range(0.0, 4.0), 20.0,
                                   self.range(0.5, 1.1), EMBERS, p.d, p.bg, Motion::Ballistic);
                    }
                    Flavor::Abyss => {
                        self.ghost(cx, row as f32, self.range(-0.5, 0.5), self.range(2.0, 5.0), 3.0,
                                   self.range(0.5, 0.9), glyph, p.dim, p.bg);
                        if self.rand() < 0.4 {
                            self.spawn(cx, row as f32, 0.0, -self.range(3.0, 6.0), 0.0,
                                       self.range(0.8, 1.4), BUBBLES, p.a, p.bg, Motion::Sway);
                        }
                    }
                    Flavor::Stark => {
                        self.ghost(cx, row as f32, 0.0, 0.0, 0.0, self.range(0.05, 0.2), glyph, p.a, p.b);
                        self.spawn(cx, row as f32, 0.0, self.range(2.0, 6.0), 25.0,
                                   self.range(0.4, 0.8), HEX, p.b, p.bg, Motion::Ballistic);
                    }
                    Flavor::Forge => {
                        // The letters melt and run, embers lifting off them.
                        self.ghost(cx, row as f32, 0.0, self.range(1.0, 3.0), 16.0,
                                   self.range(0.4, 0.8), glyph, p.b, p.d);
                        if self.rand() < 0.5 {
                            self.spawn(cx, row as f32, self.range(-1.5, 1.5), -self.range(3.0, 6.0), 0.0,
                                       self.range(0.7, 1.3), EMBERS, p.a, p.bg, Motion::Sway);
                        }
                    }
                    Flavor::Frost => {
                        // Frozen for a beat, then shattered into shards.
                        self.ghost(cx, row as f32, 0.0, 0.0, 0.0, self.range(0.12, 0.22), glyph, Color::Rgb(255, 255, 255), p.a);
                        let ang = self.range(0.0, std::f32::consts::TAU);
                        let sp = self.range(5.0, 14.0);
                        self.spawn(cx, row as f32, ang.cos() * sp * 2.0, ang.sin() * sp - 3.0, 24.0,
                                   self.range(0.4, 0.8), ICE, p.a, p.bg, Motion::Ballistic);
                    }
                    Flavor::Phosphor => {
                        // Scrambled to hex, then the phosphor fades.
                        self.ghost(cx, row as f32, 0.0, 0.0, 0.0, self.range(0.06, 0.14), glyph, p.b, p.a);
                        self.spawn(cx, row as f32, 0.0, 0.0, 0.0, self.range(0.3, 0.7), HEX, p.a, p.bg, Motion::Ballistic);
                    }
                    Flavor::Sakura => {
                        // Blown away on the breeze as petals.
                        self.ghost(cx, row as f32, self.range(5.0, 12.0), self.range(-1.0, 1.0), 0.0,
                                   self.range(0.3, 0.6), glyph, p.c, p.a);
                        if self.rand() < 0.6 {
                            self.spawn(cx, row as f32, self.range(4.0, 10.0), self.range(-2.0, 2.0), 0.0,
                                       self.range(0.9, 1.6), PETALS, p.a, p.bg, Motion::Sway);
                        }
                    }
                    Flavor::Tempest => {
                        // Struck: the letters jolt about and burn out in crackle.
                        self.ghost(cx + self.range(-1.0, 1.0), row as f32, self.range(-18.0, 18.0), 0.0, 0.0,
                                   self.range(0.08, 0.2), glyph, Color::Rgb(255, 255, 255), p.a);
                        if self.rand() < 0.5 {
                            let ang = self.range(0.0, std::f32::consts::TAU);
                            self.spawn(cx, row as f32, ang.cos() * 30.0, ang.sin() * 12.0, 0.0,
                                       self.range(0.1, 0.25), CRACKLE, p.b, p.bg, Motion::Ballistic);
                        }
                    }
                    Flavor::Dusk => {
                        // The letters go to starlight and rise away, each
                        // leaving a speck of stardust behind.
                        self.ghost(cx, row as f32, self.range(-0.5, 0.5), -self.range(1.0, 3.0), 0.0,
                                   self.range(0.25, 0.5), glyph, p.b, p.a);
                        if self.rand() < 0.5 {
                            self.spawn(cx, row as f32, self.range(-2.0, 2.0), -self.range(2.0, 5.0), 0.0,
                                       self.range(0.7, 1.4), DUSK_STARS, if self.rand() < 0.6 { p.a } else { ROSE },
                                       p.bg, Motion::Sway);
                        }
                    }
                    Flavor::Obsidian => {
                        // Struck: the letter goes glass-white for a blink,
                        // then chips off in shards that tumble away.
                        self.ghost(cx, row as f32, 0.0, 0.0, 0.0, self.range(0.06, 0.14), glyph, p.b, p.a);
                        if self.rand() < 0.7 {
                            let side = if self.rand() < 0.5 { -1.0 } else { 1.0 };
                            self.spawn(cx, row as f32, side * self.range(4.0, 16.0), -self.range(2.0, 7.0), 26.0,
                                       self.range(0.45, 0.85), SHARDS, if self.rand() < 0.6 { p.a } else { p.b }, p.bg,
                                       Motion::Ballistic);
                        }
                    }
                }
            }
        }
        if flavor == Flavor::Neon {
            self.glitch = Some((y, 0.18, true));
        }
        if flavor == Flavor::Tempest {
            // the flash of the strike, over the rows it hit
            let last = (y + lines.len().min(6) as u16).saturating_sub(1).max(y);
            self.glows.push(Glow { first: y, last, age: 0.0, life: 0.18, color: p.b });
        }
        if flavor == Flavor::Obsidian {
            // the heat of the fracture, a moment in the rows it broke
            let last = (y + lines.len().min(6) as u16).saturating_sub(1).max(y);
            self.glows.push(Glow { first: y, last, age: 0.0, life: 0.22, color: p.d });
        }
    }

    fn on_save(&mut self, flavor: Flavor, p: Palette) {
        let cx = (self.area.x + self.area.width / 2) as f32;
        let cy = (self.area.y + self.area.height / 2) as f32;
        let reach = self.area.width.max(self.area.height * 2) as f32 * 0.6;
        match flavor {
            Flavor::Neon => {
                self.sweeps.push(Sweep { age: 0.0, life: 0.6, color: p.b, up: false, glyph: "━" });
                self.sweeps.push(Sweep { age: -0.08, life: 0.6, color: p.a, up: false, glyph: "─" });
            }
            Flavor::Stark => {
                self.sweeps.push(Sweep { age: 0.0, life: 0.7, color: p.a, up: false, glyph: "▔" });
                self.rings.push(Ring { x: cx, y: cy, age: 0.0, life: 0.6, reach: reach * 0.5, glyph: "◦", color: p.d, runes: false });
            }
            Flavor::Arcane => {
                self.rings.push(Ring { x: cx, y: cy, age: 0.0, life: 0.9, reach, glyph: "∘", color: p.a, runes: true });
                self.rings.push(Ring { x: cx, y: cy, age: -0.15, life: 0.9, reach: reach * 0.7, glyph: "·", color: p.c, runes: false });
            }
            Flavor::Eclipse => {
                // The diamond ring: a flash at the top of the corona, then the
                // corona itself spreading out.
                self.rings.push(Ring { x: cx, y: cy, age: 0.0, life: 0.8, reach, glyph: "·", color: p.a, runes: false });
                self.rings.push(Ring { x: cx, y: cy, age: -0.1, life: 0.8, reach: reach * 0.8, glyph: "∙", color: p.d, runes: false });
                for _ in 0..24 {
                    let ang = self.range(0.0, std::f32::consts::TAU);
                    let sp = self.range(10.0, 25.0);
                    self.spawn(cx, cy, ang.cos() * sp * 2.0, ang.sin() * sp, 0.0, 0.9, STARDUST, p.a, p.bg, Motion::Ballistic);
                }
            }
            Flavor::Abyss => {
                for k in 0..3 {
                    self.rings.push(Ring { x: cx, y: cy, age: -0.18 * k as f32, life: 1.1, reach, glyph: "·", color: p.a, runes: false });
                }
            }
            Flavor::Forge => {
                // A blow of the hammer: a shock ring, and sparks every way.
                self.rings.push(Ring { x: cx, y: cy, age: 0.0, life: 0.6, reach: reach * 0.8, glyph: "*", color: p.b, runes: false });
                for _ in 0..36 {
                    let ang = self.range(0.0, std::f32::consts::TAU);
                    let sp = self.range(8.0, 22.0);
                    self.spawn(cx, cy, ang.cos() * sp * 2.0, ang.sin() * sp - 6.0, 22.0, self.range(0.6, 1.1),
                               FORGE_SPARKS, p.b, p.d, Motion::Ballistic);
                }
            }
            Flavor::Frost => {
                // A freeze running out from the middle, and a fall of snow.
                self.rings.push(Ring { x: cx, y: cy, age: 0.0, life: 1.0, reach, glyph: "❄", color: p.a, runes: false });
                self.rings.push(Ring { x: cx, y: cy, age: -0.12, life: 1.0, reach: reach * 0.75, glyph: "·", color: p.b, runes: false });
                let (x0, w) = ((self.area.x + self.gutter) as f32, self.area.width.saturating_sub(self.gutter) as f32);
                for _ in 0..24 {
                    let x = x0 + self.rand() * w;
                    self.spawn(x, self.area.y as f32, 0.0, self.range(4.0, 9.0), 0.0, self.range(1.2, 2.2), SNOW, p.a, p.bg, Motion::Sway);
                }
            }
            Flavor::Phosphor => {
                // The tube refreshing: two bands rolling down.
                self.sweeps.push(Sweep { age: 0.0, life: 0.45, color: p.a, up: false, glyph: "▒" });
                self.sweeps.push(Sweep { age: -0.06, life: 0.45, color: p.b, up: false, glyph: "░" });
            }
            Flavor::Sakura => {
                // A ring of blossom, and petals thrown out on the breeze.
                self.rings.push(Ring { x: cx, y: cy, age: 0.0, life: 1.0, reach: reach * 0.85, glyph: "❀", color: p.a, runes: false });
                for _ in 0..28 {
                    let ang = self.range(0.0, std::f32::consts::TAU);
                    let sp = self.range(4.0, 12.0);
                    self.spawn(cx, cy, ang.cos() * sp * 2.0 + 4.0, ang.sin() * sp, 0.0, self.range(1.0, 1.8),
                               PETALS, if self.rand() < 0.7 { p.a } else { p.b }, p.bg, Motion::Sway);
                }
            }
            Flavor::Tempest => {
                // Lightning: a bolt from the top down to the middle, the whole
                // screen lit for a blink, a ring of crackle where it lands.
                let mut x = cx + self.range(-6.0, 6.0);
                let mut y = self.area.y as f32;
                while y < cy {
                    let step = self.range(-2.0, 2.0);
                    let glyph: &'static [&'static str] = if step > 0.7 { &["╲"] } else if step < -0.7 { &["╱"] } else { &["│"] };
                    self.spawn(x, y, 0.0, 0.0, 0.0, 0.35 + (y - self.area.y as f32) * 0.004,
                               glyph, Color::Rgb(255, 255, 255), p.a, Motion::Ballistic);
                    x += step;
                    y += 1.0;
                }
                let bottom = (self.area.y + self.area.height).saturating_sub(1);
                self.glows.push(Glow { first: self.area.y, last: bottom, age: 0.0, life: 0.16, color: p.b });
                self.rings.push(Ring { x, y: cy, age: 0.0, life: 0.5, reach: reach * 0.4, glyph: "+", color: p.d, runes: false });
            }
            Flavor::Dusk => {
                // A shooting star across the screen, its tail of lavender
                // warming into the afterglow, and a ring of stars where it
                // passes the middle.
                let y = cy - self.area.height as f32 * 0.2;
                let x_start = (self.area.x + self.gutter) as f32;
                for i in 0..14 {
                    let k = i as f32;
                    let col = if i == 0 { p.b } else if i < 5 { p.a } else if i < 9 { ROSE } else { PEACH };
                    self.spawn(x_start - k * 1.8, y - k * 0.25, 60.0, 8.0, 0.0, 0.75 - k * 0.04,
                               if i == 0 { &["✦"] } else if i < 6 { &["━"] } else { &["─"] }, col, p.bg, Motion::Ballistic);
                }
                self.rings.push(Ring { x: cx, y: cy, age: -0.2, life: 0.9, reach: reach * 0.7, glyph: "✧", color: p.a, runes: false });
                self.rings.push(Ring { x: cx, y: cy, age: -0.3, life: 0.9, reach: reach * 0.5, glyph: "·", color: PEACH, runes: false });
            }
            Flavor::Obsidian => {
                // Polished: a glint runs along the line, its echo along the
                // lines either side, and a star of light where it leaves.
                let row = self.cursor.map_or(cy as u16, |c| c.1);
                self.glints.push(Glint { row, age: 0.0, life: 0.7, color: p.b });
                let top = self.area.y;
                let bottom = self.area.y + self.area.height;
                if row > top {
                    self.glints.push(Glint { row: row - 1, age: -0.08, life: 0.7, color: mix(p.a, p.bg, 0.3) });
                }
                if row + 1 < bottom {
                    self.glints.push(Glint { row: row + 1, age: -0.08, life: 0.7, color: mix(p.a, p.bg, 0.3) });
                }
                self.sweeps.push(Sweep { age: -0.1, life: 0.9, color: mix(p.a, p.bg, 0.55), up: false, glyph: "─" });
            }
        }
    }

    fn on_jump(&mut self, flavor: Flavor, p: Palette, from: (u16, u16), to: (u16, u16)) {
        let (fx, fy) = (from.0 as f32, from.1 as f32);
        let (tx, ty) = (to.0 as f32, to.1 as f32);
        let steps = ((ty - fy).abs().max((tx - fx).abs() / 2.0)) as usize;
        let glyphs = match flavor {
            Flavor::Neon => SPARKS, Flavor::Arcane => MOTES, Flavor::Eclipse => STARDUST,
            Flavor::Abyss => BUBBLES, Flavor::Stark => HUD_BITS, Flavor::Forge => FORGE_SPARKS,
            Flavor::Frost => ICE, Flavor::Phosphor => BLOCKS, Flavor::Sakura => PETALS,
            Flavor::Tempest => CRACKLE, Flavor::Obsidian => GLINTS, Flavor::Dusk => DUSK_STARS,
        };
        for i in 0..steps.min(40) {
            let t = i as f32 / steps.max(1) as f32;
            let x = fx + (tx - fx) * t;
            let y = fy + (ty - fy) * t;
            // A comet: the tail (start) fades first.
            let life = 0.2 + 0.4 * t;
            self.spawn(x, y, 0.0, 0.0, 0.0, life, glyphs, p.a, p.bg, Motion::Ballistic);
        }
    }

    // ── time ────────────────────────────────────────────────────

    fn step(&mut self, flavor: Option<Flavor>, p: Option<Palette>) {
        let now = Instant::now();
        let dt = self.last.map_or(0.016, |t| now.duration_since(t).as_secs_f32()).min(0.1);
        self.last = Some(now);
        self.clock += dt;

        for q in &mut self.particles {
            q.age += dt;
            match q.motion {
                Motion::Ballistic => {
                    q.vy += q.gravity * dt;
                }
                Motion::Sway => {
                    q.vx = (q.age * 5.0 + q.seed).sin() * 2.5;
                }
                Motion::Wander => {
                    q.vx = (q.age * 0.9 + q.seed).sin() * 3.0;
                    q.vy = (q.age * 0.7 + q.seed * 1.7).cos() * 1.2;
                }
            }
            q.x += q.vx * dt;
            q.y += q.vy * dt;
        }
        self.particles.retain(|q| q.age < q.life);
        for r in &mut self.rings { r.age += dt; }
        self.rings.retain(|r| r.age < r.life);
        for s in &mut self.sweeps { s.age += dt; }
        self.sweeps.retain(|s| s.age < s.life);
        for g in &mut self.glows { g.age += dt; }
        self.glows.retain(|g| g.age < g.life);
        for g in &mut self.glints { g.age += dt; }
        self.glints.retain(|g| g.age < g.life);
        if let Some((row, left, tear)) = self.glitch {
            self.glitch = (left - dt > 0.0).then_some((row, left - dt, tear));
        }
        let right = (self.area.x + self.area.width) as f32;
        for f in &mut self.fish { f.x += f.speed * dt; }
        self.fish.retain(|f| f.x > -6.0 && f.x < right + 6.0);

        let (Some(flavor), Some(p)) = (flavor, p) else { return };
        self.ambient(flavor, p, dt);
    }

    /// Spawn the background life.
    fn ambient(&mut self, flavor: Flavor, p: Palette, dt: f32) {
        let a = self.area;
        if a.width < 10 || a.height < 4 {
            return;
        }
        let x0 = (a.x + self.gutter) as f32;
        let w = a.width.saturating_sub(self.gutter) as f32;
        let y0 = a.y as f32;
        let h = a.height as f32;
        // Busier screens get more: about one thing per 220 cells, capped.
        let budget = ((w * h) / 220.0).clamp(4.0, 40.0) as usize;
        let ambient_now = self.particles.iter().filter(|q| q.motion == Motion::Wander || q.life > 3.0).count();
        self.ambient_due -= dt;
        if self.ambient_due <= 0.0 && ambient_now < budget {
            self.ambient_due = self.range(0.15, 0.5);
            match flavor {
                Flavor::Arcane => {
                    let (x, y) = (x0 + self.rand() * w, y0 + self.rand() * h);
                    let col = if self.rand() < 0.5 { p.a } else { p.c };
                    self.spawn(x, y, 0.0, 0.0, 0.0, self.range(4.0, 8.0), FIREFLY, col, p.bg, Motion::Wander);
                }
                Flavor::Abyss => {
                    let x = x0 + self.rand() * w;
                    let col = if self.rand() < 0.7 { p.a } else { p.b };
                    self.spawn(x, y0 + h, 0.0, -self.range(1.5, 3.5), 0.0, h / 1.5 + 2.0, BUBBLES, col, p.bg, Motion::Sway);
                }
                Flavor::Neon => {
                    // Rain of light down the empty right side.
                    let x = x0 + self.rand() * w;
                    let col = if self.rand() < 0.5 { p.a } else { p.b };
                    self.spawn(x, y0, 0.0, self.range(8.0, 16.0), 0.0, h / 8.0 + 1.0, &["╎", "¦", "│"], col, p.bg, Motion::Ballistic);
                    if let Some(q) = self.particles.last_mut() { q.life = h / q.vy + 0.5; }
                }
                Flavor::Forge => {
                    // Embers lifting off the coals below.
                    let x = x0 + self.rand() * w;
                    let col = if self.rand() < 0.6 { p.a } else { p.d };
                    self.spawn(x, y0 + h, 0.0, -self.range(1.0, 2.5), 0.0, h / 1.6 + 2.0, EMBERS, col, p.bg, Motion::Sway);
                }
                Flavor::Frost => {
                    // Snow sifting down.
                    let x = x0 + self.rand() * w;
                    let col = mix(p.a, Color::Rgb(255, 255, 255), self.rand() * 0.6);
                    self.spawn(x, y0, 0.0, self.range(0.8, 2.0), 0.0, h / 1.2 + 2.0, SNOW, col, p.bg, Motion::Sway);
                }
                Flavor::Phosphor => {
                    // A word of hex lit up in the margin for a moment.
                    let (x, y) = (x0 + w * self.range(0.55, 0.95), y0 + self.rand() * h);
                    for i in 0..4 {
                        self.spawn(x + i as f32, y, 0.0, 0.0, 0.0, self.range(1.0, 2.6), HEX, mix(p.bg, p.a, 0.55), p.bg, Motion::Ballistic);
                    }
                }
                Flavor::Sakura => {
                    // Petals drifting down across, on the breeze.
                    let x = x0 + self.rand() * w * 0.8;
                    let col = if self.rand() < 0.8 { p.a } else { mix(p.a, Color::Rgb(255, 255, 255), 0.5) };
                    self.spawn(x, y0, self.range(1.5, 3.5), self.range(0.8, 1.8), 0.0, h / 1.2 + 2.0, PETALS, col, p.bg, Motion::Sway);
                }
                Flavor::Tempest => {
                    // Rain, slanting.
                    let x = x0 + self.rand() * w;
                    let col = mix(p.bg, p.a, self.range(0.35, 0.7));
                    let vy = self.range(14.0, 22.0);
                    self.spawn(x, y0, vy * 0.5, vy, 0.0, h / vy + 0.5, RAIN, col, p.bg, Motion::Ballistic);
                }
                Flavor::Obsidian => {
                    // A facet in the black catching the light for a moment.
                    let (x, y) = (x0 + w * self.range(0.3, 1.0), y0 + self.rand() * h);
                    let col = if self.rand() < 0.75 { mix(p.a, p.bg, 0.25) } else { p.b };
                    self.spawn(x, y, 0.0, 0.0, 0.0, self.range(0.5, 1.1), &["·", "✧", "✦", "✧", "·"], col, p.bg, Motion::Ballistic);
                }
                Flavor::Dusk => {
                    // A star coming out somewhere in the dark, then fading.
                    let (x, y) = (x0 + w * self.range(0.25, 1.0), y0 + self.rand() * h);
                    let roll = self.rand();
                    let col = if roll < 0.5 { mix(p.b, p.bg, 0.2) } else if roll < 0.8 { p.a } else { PEACH };
                    self.spawn(x, y, 0.0, 0.0, 0.0, self.range(1.2, 2.6), &["·", "⋆", "✧", "✦", "✧", "⋆", "·"], col, p.bg,
                               Motion::Ballistic);
                }
                Flavor::Eclipse | Flavor::Stark => {}
            }
        }
        // Rarer events: shooting stars, fish, glitch bars, scan lines.
        self.shooting_due -= dt;
        if self.shooting_due <= 0.0 {
            self.shooting_due = self.range(3.0, 8.0);
            match flavor {
                Flavor::Eclipse => {
                    let (x, y) = (x0 + self.rand() * w * 0.6, y0 + self.rand() * h * 0.5);
                    for i in 0..6 {
                        self.spawn(x - i as f32 * 1.6, y - i as f32 * 0.4, 34.0, 8.0, 0.0, 0.5 - i as f32 * 0.05,
                                   if i == 0 { &["✦"] } else { &["·"] }, p.a, p.bg, Motion::Ballistic);
                    }
                }
                Flavor::Dusk => {
                    // A shooting star, its tail lavender warming to peach.
                    let (x, y) = (x0 + self.rand() * w * 0.6, y0 + self.rand() * h * 0.5);
                    for i in 0..7 {
                        let col = if i == 0 { p.b } else if i < 3 { p.a } else { PEACH };
                        self.spawn(x - i as f32 * 1.6, y - i as f32 * 0.4, 30.0, 7.0, 0.0, 0.6 - i as f32 * 0.05,
                                   if i == 0 { &["✦"] } else { &["·"] }, col, p.bg, Motion::Ballistic);
                    }
                }
                Flavor::Abyss => {
                    let left = self.rand() < 0.5;
                    let row = (y0 + self.rand() * h) as u16;
                    let (body, speed, x) = if left {
                        (self.pick(&["><>", "><(((°>", "><°>"]), self.range(6.0, 14.0), x0 - 6.0)
                    } else {
                        (self.pick(&["<><", "<°)))><", "<°><"]), -self.range(6.0, 14.0), x0 + w + 2.0)
                    };
                    let color = if self.rand() < 0.5 { p.a } else { p.d };
                    self.fish.push(Fish { x, y: row, speed, body, color });
                }
                Flavor::Neon => {
                    self.glitch = Some(((y0 + self.rand() * h) as u16, 0.2, false));
                }
                Flavor::Stark => {
                    self.sweeps.push(Sweep { age: 0.0, life: 1.6, color: mix(p.a, p.bg, 0.55), up: false, glyph: "┄" });
                }
                Flavor::Arcane => {
                    // A spark of spellwork off in the margin.
                    let (x, y) = (x0 + w * self.range(0.5, 0.95), y0 + self.rand() * h);
                    for _ in 0..6 {
                        let ang = self.range(0.0, std::f32::consts::TAU);
                        self.spawn(x, y, ang.cos() * 6.0, ang.sin() * 3.0, 0.0, 0.8, MOTES, p.c, p.bg, Motion::Ballistic);
                    }
                }
                Flavor::Forge => {
                    // A shower of sparks off something struck out of sight.
                    let x = x0 + w * self.range(0.5, 0.95);
                    for _ in 0..10 {
                        self.spawn(x, y0, self.range(-6.0, 6.0), self.range(0.0, 4.0), 18.0, self.range(0.8, 1.5),
                                   FORGE_SPARKS, p.b, p.d, Motion::Ballistic);
                    }
                }
                Flavor::Frost => {
                    // The aurora passing over.
                    self.sweeps.push(Sweep { age: 0.0, life: 2.2, color: mix(p.b, p.bg, 0.45), up: true, glyph: "≈" });
                }
                Flavor::Phosphor => {
                    // The refresh bar rolling down the tube.
                    self.sweeps.push(Sweep { age: 0.0, life: 1.4, color: mix(p.a, p.bg, 0.6), up: false, glyph: "░" });
                }
                Flavor::Sakura => {
                    // A gust: petals blown in from the left.
                    for _ in 0..10 {
                        let y = y0 + self.rand() * h;
                        self.spawn(x0, y, self.range(10.0, 18.0), self.range(-1.0, 1.0), 0.0, w / 14.0 + 1.0,
                                   PETALS, p.a, p.bg, Motion::Sway);
                    }
                }
                Flavor::Tempest => {
                    // Lightning somewhere off in the margin, and the flash of it.
                    let mut x = x0 + w * self.range(0.6, 0.95);
                    let mut y = y0;
                    let reach = y0 + h * self.range(0.4, 0.9);
                    while y < reach {
                        let step = self.range(-1.6, 1.6);
                        let glyph: &'static [&'static str] = if step > 0.6 { &["╲"] } else if step < -0.6 { &["╱"] } else { &["│"] };
                        self.spawn(x, y, 0.0, 0.0, 0.0, 0.3, glyph, Color::Rgb(255, 255, 255), p.a, Motion::Ballistic);
                        x += step;
                        y += 1.0;
                    }
                    let last = (y0 + h) as u16;
                    self.glows.push(Glow { first: y0 as u16, last: last.saturating_sub(1), age: 0.0, life: 0.12, color: p.b });
                }
                Flavor::Obsidian => {
                    // A glint sliding along some line, or the light polishing
                    // down the whole face.
                    if self.rand() < 0.7 {
                        let row = (y0 + self.rand() * h) as u16;
                        self.glints.push(Glint { row, age: 0.0, life: 1.1, color: mix(p.a, p.b, 0.5) });
                    } else {
                        self.sweeps.push(Sweep { age: 0.0, life: 2.0, color: mix(p.a, p.bg, 0.7), up: false, glyph: "─" });
                    }
                }
            }
        }
    }

    // ── drawing ─────────────────────────────────────────────────

    pub fn draw(&mut self, buf: &mut Buffer, flavor: Option<Flavor>, theme: &Theme, cursor: Option<(u16, u16)>) {
        if flavor != self.shown {
            // New theme, new stage: the old one's bubbles don't drift into it.
            self.shown = flavor;
            self.particles.clear();
            self.rings.clear();
            self.sweeps.clear();
            self.glows.clear();
            self.fish.clear();
            self.glints.clear();
            self.glitch = None;
        }
        self.cursor = cursor;
        let p = flavor.map(|_| Palette::of(theme));
        self.step(flavor.filter(|_| self.enabled), p);
        let (Some(flavor), Some(p)) = (flavor, p) else { return };
        if !self.enabled {
            return;
        }
        let a = self.area;
        let text_x = a.x + self.gutter;
        let inside = |x: i32, y: i32| {
            x >= text_x as i32 && y >= a.y as i32 && x < (a.x + a.width) as i32 && y < (a.y + a.height) as i32
        };
        // Where each row's text ends: effects keep to the right of it, so a
        // space between two words is never mistaken for room.
        let ends: Vec<u16> = (a.y..a.y + a.height)
            .map(|y| {
                (text_x..a.x + a.width)
                    .rev()
                    .find(|&x| buf.cell((x, y)).is_some_and(|c| c.symbol() != " " && c.symbol() != "~"))
                    .map_or(text_x, |x| x + 2)
            })
            .collect();
        let blank = |buf: &Buffer, x: u16, y: u16| {
            let past_text = ends.get((y - a.y) as usize).is_none_or(|&end| x >= end);
            past_text && buf.cell((x, y)).is_some_and(|c| c.symbol() == " " || c.symbol() == "~")
        };
        let put = |buf: &mut Buffer, x: u16, y: u16, glyph: &str, color: Color, over: bool| {
            if Some((x, y)) == cursor {
                return;
            }
            if !over && !blank(buf, x, y) {
                return;
            }
            if let Some(cell) = buf.cell_mut((x, y)) {
                cell.set_symbol(glyph);
                cell.set_fg(color);
            }
        };

        // The horizon below the file.
        self.horizon(buf, flavor, p);

        // Still life: Eclipse's stars, Stark's grid dots.
        if matches!(flavor, Flavor::Eclipse | Flavor::Stark | Flavor::Dusk) {
            for y in a.y..a.y + a.height {
                for x in text_x..a.x + a.width {
                    let h = cell_hash(x, y, 7);
                    let density = match flavor { Flavor::Eclipse => 0.012, Flavor::Dusk => 0.016, _ => 0.0 };
                    if flavor == Flavor::Stark {
                        // A faint HUD lattice every few cells in the margin.
                        if (x - text_x) % 12 == 11 && (y - a.y) % 4 == 3 && blank(buf, x, y) {
                            put(buf, x, y, "+", mix(p.bg, p.a, 0.22), false);
                        }
                        continue;
                    }
                    if h < density {
                        let tw = ((self.clock * (1.0 + h * 90.0) + h * 300.0).sin() * 0.5 + 0.5).powf(3.0);
                        let set_ = if flavor == Flavor::Dusk { DUSK_STARS } else { STARS };
                        let glyph = set_[(cell_hash(x, y, 9) * set_.len() as f32) as usize % set_.len()];
                        let far = if flavor == Flavor::Dusk { p.b } else { p.c };
                        let col = mix(p.bg, if h < 0.004 { p.a } else { far }, 0.25 + 0.75 * tw);
                        put(buf, x, y, glyph, col, false);
                    }
                }
            }
        }

        // Glows (tint the text of some rows).
        for g in &self.glows {
            let t = 1.0 - g.age / g.life;
            for y in g.first..=g.last {
                for x in text_x..a.x + a.width {
                    if !inside(x as i32, y as i32) { continue }
                    if let Some(cell) = buf.cell_mut((x, y)) {
                        let bg = match cell.bg { Color::Rgb(..) => cell.bg, _ => p.bg };
                        cell.set_bg(mix(bg, g.color, 0.28 * t));
                    }
                }
            }
        }

        // Neon's glitch bar: a row torn sideways in colour.
        if let Some((row, left, false)) = self.glitch {
            // An ambient glitch: a bar of static across the row's blanks.
            if inside(text_x as i32, row as i32) {
                for x in text_x..a.x + a.width {
                    let h = cell_hash(x, row, (left * 60.0) as u32);
                    if h < 0.6 {
                        let glyph = NEON_BITS[(h * 10.0) as usize % NEON_BITS.len()];
                        put(buf, x, row, glyph, if h < 0.3 { p.a } else { p.b }, false);
                    }
                }
            }
        }
        if let Some((row, left, true)) = self.glitch {
            // Right after a delete: the row flickers between the two neons,
            // static crackling past its end. The letters stay put.
            if inside(text_x as i32, row as i32) {
                let flip = (left * 40.0) as u32;
                for x in text_x..a.x + a.width {
                    if blank(buf, x, row) {
                        let h = cell_hash(x, row, flip);
                        if h < 0.5 {
                            put(buf, x, row, NEON_BITS[(h * 10.0) as usize % NEON_BITS.len()], if h < 0.25 { p.a } else { p.b }, false);
                        }
                    } else if let Some(cell) = buf.cell_mut((x, row)) {
                        cell.set_fg(if (x as u32 + flip) % 5 < 2 { p.a } else { p.b });
                    }
                }
            }
        }

        // Glints sliding along rows.
        for g in &self.glints {
            if g.age < 0.0 || !inside(text_x as i32, g.row as i32) { continue }
            let t = g.age / g.life;
            let span = a.width.saturating_sub(self.gutter) as f32 + 12.0;
            let head = text_x as f32 - 6.0 + span * (1.0 - (1.0 - t).powi(2));
            for x in text_x..a.x + a.width {
                let d = head - x as f32;
                // a bright head and a short tail behind it
                let lit = if d >= 0.0 { (-d / 4.0).exp() } else { (d * 1.5).exp() };
                if lit < 0.08 { continue }
                if blank(buf, x, g.row) {
                    let glyph = if d.abs() < 0.5 { "✦" } else if d > 0.0 { "─" } else { continue };
                    put(buf, x, g.row, glyph, mix(p.bg, g.color, lit), false);
                } else if Some((x, g.row)) != cursor {
                    if let Some(cell) = buf.cell_mut((x, g.row)) {
                        let fg = match cell.fg { Color::Rgb(..) => cell.fg, _ => p.a };
                        cell.set_fg(mix(fg, g.color, lit));
                    }
                }
            }
        }

        // Fish.
        for f in &self.fish {
            for (i, ch) in f.body.chars().enumerate() {
                let x = f.x as i32 + i as i32;
                if inside(x, f.y as i32) {
                    let mut tmp = [0u8; 4];
                    put(buf, x as u16, f.y, ch.encode_utf8(&mut tmp), f.color, false);
                }
            }
        }

        // Sweeps.
        for s in &self.sweeps {
            if s.age < 0.0 { continue }
            let t = s.age / s.life;
            let row = if s.up { 1.0 - t } else { t };
            let y = a.y + (row * (a.height.saturating_sub(1)) as f32) as u16;
            for x in text_x..a.x + a.width {
                if blank(buf, x, y) {
                    put(buf, x, y, s.glyph, mix(s.color, p.bg, t * 0.6), false);
                } else if let Some(cell) = buf.cell_mut((x, y)) {
                    // Text under the beam lights up.
                    cell.set_fg(mix(s.color, Color::Rgb(255, 255, 255), 0.3));
                }
            }
        }

        // Rings.
        for r in &self.rings {
            if r.age < 0.0 { continue }
            let t = r.age / r.life;
            let radius = r.reach * (1.0 - (1.0 - t).powi(3));
            let n = (radius * 7.0).max(12.0) as usize;
            let col = mix(r.color, p.bg, t.powf(1.5));
            for i in 0..n {
                let ang = i as f32 / n as f32 * std::f32::consts::TAU + self.clock * 0.6;
                let x = (r.x + ang.cos() * radius * 2.0) as i32;
                let y = (r.y + ang.sin() * radius) as i32;
                if inside(x, y) {
                    let glyph = if r.runes { RUNES[i % RUNES.len()] } else { r.glyph };
                    put(buf, x as u16, y as u16, glyph, col, false);
                }
            }
        }

        // Particles.
        for q in &self.particles {
            let (x, y) = (q.x.round() as i32, q.y.round() as i32);
            if !inside(x, y) { continue }
            let t = q.age / q.life;
            // Step through the glyph set as it ages (a ghost letter has one).
            let glyph = q.glyphs[((t * q.glyphs.len() as f32) as usize).min(q.glyphs.len() - 1)];
            let col = if q.motion == Motion::Wander {
                // Fireflies pulse.
                let pulse = ((q.age * 3.0 + q.seed).sin() * 0.5 + 0.5) * (1.0 - (2.0 * t - 1.0).powi(4));
                mix(p.bg, q.from, pulse)
            } else {
                mix(q.from, q.to, t.powf(1.4))
            };
            put(buf, x as u16, y as u16, glyph, col, false);
        }
    }

    /// Scenery for the empty rows after the end of the file.
    fn horizon(&self, buf: &mut Buffer, flavor: Flavor, p: Palette) {
        let a = self.area;
        let top = self.eof_row.max(a.y);
        let bottom = a.y + a.height;
        if top >= bottom || bottom - top < 6 || a.width < 30 {
            return;
        }
        let x0 = a.x + self.gutter + 1;
        let w = (a.x + a.width).saturating_sub(x0);
        let h = bottom - top;
        let cx = x0 as f32 + w as f32 / 2.0;
        let set = |buf: &mut Buffer, x: i32, y: i32, glyph: &str, color: Color| {
            if x < x0 as i32 || y < top as i32 || x >= (a.x + a.width) as i32 || y >= bottom as i32 {
                return;
            }
            if let Some(cell) = buf.cell_mut((x as u16, y as u16)) {
                if cell.symbol() == " " || cell.symbol() == "~" {
                    cell.set_symbol(glyph);
                    cell.set_fg(color);
                }
            }
        };
        // The scenery replaces vim's `~` filler.
        for y in top..bottom {
            for x in a.x + self.gutter..a.x + a.width {
                if let Some(cell) = buf.cell_mut((x, y)) {
                    if cell.symbol() == "~" {
                        cell.set_symbol(" ");
                    }
                }
            }
        }
        let t = self.clock;
        match flavor {
            Flavor::Neon => {
                // A synthwave sunset: a striped sun on the horizon, a grid
                // rushing towards you.
                let horizon = top + h / 2;
                let r = (h as f32 / 2.2).min(w as f32 / 6.0);
                for y in top..horizon {
                    let dy = (horizon - y) as f32 - 0.5;
                    if dy > r { continue }
                    // Stripes cut through the lower half, thickening downwards.
                    let stripe = dy < r * 0.55 && ((dy * 1.3 + t * 0.8) % 2.0) < 0.55 + (1.0 - dy / r) * 0.6;
                    if stripe { continue }
                    let half = ((r * r - dy * dy).max(0.0)).sqrt() * 2.0;
                    let col = mix(p.d, p.a, 1.0 - dy / r);
                    for x in (cx - half) as i32..=(cx + half) as i32 {
                        set(buf, x, y as i32, "█", col);
                    }
                }
                for x in x0..x0 + w {
                    set(buf, x as i32, horizon as i32, "━", p.b);
                }
                let depth = bottom - horizon - 1;
                // Horizontal lines rush towards you, bunching at the horizon.
                let phase = (t * 0.6) % 1.0;
                for k in 0..6 {
                    let z = ((k as f32 + phase) / 6.0).powi(2);
                    let y = horizon + 1 + (z * depth as f32) as u16;
                    let col = mix(p.bg, p.a, 0.3 + 0.7 * z);
                    for x in x0..x0 + w {
                        set(buf, x as i32, y as i32, "─", col);
                    }
                }
                for i in 1..=depth {
                    let y = horizon + i;
                    let z = i as f32 / depth as f32;
                    let col = mix(p.bg, p.a, 0.35 + 0.65 * z);
                    // Vertical lines fan out from the vanishing point.
                    for k in -9i32..=9 {
                        let spread = k as f32 * (2.0 + z * 9.0);
                        let x = (cx + spread) as i32;
                        set(buf, x, y as i32, if k < 0 { "╱" } else if k > 0 { "╲" } else { "│" }, col);
                    }
                }
            }
            Flavor::Arcane => {
                // A magic circle turning slowly on its side.
                let cy = top as f32 + h as f32 / 2.0;
                let r = (h as f32 / 2.0 - 0.5).min(w as f32 / 4.5);
                for (k, (ring, glyphs, speed, col)) in [
                    (1.0, RUNES, 0.15, p.a),
                    (0.72, &["·", "∘"][..], -0.25, p.c),
                    (0.45, RUNES, 0.35, mix(p.a, p.c, 0.5)),
                ].iter().enumerate() {
                    let rr = r * ring;
                    let n = (rr * 6.0).max(8.0) as usize;
                    for i in 0..n {
                        let ang = i as f32 / n as f32 * std::f32::consts::TAU + t * speed;
                        let x = (cx + ang.cos() * rr * 2.2) as i32;
                        let y = (cy + ang.sin() * rr) as i32;
                        let glow = 0.55 + 0.45 * ((t * 2.0 + i as f32 * 0.4 + k as f32).sin() * 0.5 + 0.5);
                        set(buf, x, y, glyphs[(i + k) % glyphs.len()], mix(p.bg, *col, glow));
                    }
                }
                // A star joining the outer ring.
                for i in 0..5 {
                    let a1 = i as f32 / 5.0 * std::f32::consts::TAU - t * 0.1;
                    let a2 = (i + 2) as f32 / 5.0 * std::f32::consts::TAU - t * 0.1;
                    let (x1, y1) = (cx + a1.cos() * r * 2.2, cy + a1.sin() * r);
                    let (x2, y2) = (cx + a2.cos() * r * 2.2, cy + a2.sin() * r);
                    let steps = ((x2 - x1).abs().max((y2 - y1).abs() * 2.0)) as usize;
                    for s in 0..steps {
                        let f = s as f32 / steps.max(1) as f32;
                        set(buf, (x1 + (x2 - x1) * f) as i32, (y1 + (y2 - y1) * f) as i32, "·", mix(p.bg, p.a, 0.5));
                    }
                }
            }
            Flavor::Eclipse => {
                // The eclipse: a black disc, the gold ring, the corona's
                // streamers breathing, a diamond flaring now and then.
                let cy = top as f32 + h as f32 / 2.0;
                let r = (h as f32 / 2.0 - 1.5).min(w as f32 / 6.0).max(2.0);
                for i in 0..(r * 12.0) as usize {
                    let ang = i as f32 / (r * 12.0) * std::f32::consts::TAU;
                    let x = (cx + ang.cos() * r * 2.0) as i32;
                    let y = (cy + ang.sin() * r) as i32;
                    set(buf, x, y, "●", p.a);
                }
                for i in 0..48 {
                    let ang = i as f32 / 48.0 * std::f32::consts::TAU;
                    let len = 1.0 + cell_hash(i, 3, 1) * 2.5 * (0.6 + 0.4 * (t * 0.8 + i as f32).sin());
                    let mut d = r + 0.8;
                    while d < r + len {
                        let x = (cx + ang.cos() * d * 2.0) as i32;
                        let y = (cy + ang.sin() * d) as i32;
                        let fade = 1.0 - (d - r) / (len + 0.5);
                        set(buf, x, y, if d < r + 1.4 { "∙" } else { "·" }, mix(p.bg, p.c, fade));
                        d += 0.5;
                    }
                }
                let flare = (t * 0.5).sin();
                if flare > 0.85 {
                    let ang = -0.8f32;
                    set(buf, (cx + ang.cos() * r * 2.0) as i32, (cy + ang.sin() * r) as i32, "✦", Color::Rgb(255, 255, 255));
                }
            }
            Flavor::Abyss => {
                // The seabed: sand, kelp swaying, a lantern fish's glow.
                for x in x0..x0 + w {
                    let sand = if cell_hash(x, 0, 3) < 0.3 { "∴" } else { "~" };
                    set(buf, x as i32, (bottom - 1) as i32, sand, mix(p.bg, p.dim, 0.9));
                }
                let mut k = 0u16;
                while k < w {
                    let x = x0 + k;
                    let height = 2 + (cell_hash(x, 1, 5) * (h as f32 * 0.7)) as u16;
                    for j in 1..height.min(h) {
                        let sway = ((t * 1.1 + x as f32 * 0.3 + j as f32 * 0.5).sin() * (j as f32 * 0.25)) as i32;
                        let glyph = if (j + (t * 2.0) as u16) % 2 == 0 { "(" } else { ")" };
                        set(buf, x as i32 + sway, (bottom - 1 - j) as i32, glyph, mix(p.bg, p.c, 0.35 + 0.4 * j as f32 / height as f32));
                    }
                    k += 5 + (cell_hash(x, 2, 6) * 9.0) as u16;
                }
            }
            Flavor::Stark => {
                // An arc reactor: rings and a turning triangle.
                let cy = top as f32 + h as f32 / 2.0;
                let r = (h as f32 / 2.0 - 0.5).min(w as f32 / 5.0);
                for (ring, col, glyph) in [(1.0, p.a, "◦"), (0.68, p.b, "·"), (0.3, p.d, "●")] {
                    let rr = r * ring;
                    let n = (rr * 7.0).max(8.0) as usize;
                    for i in 0..n {
                        let ang = i as f32 / n as f32 * std::f32::consts::TAU;
                        let pulse = 0.5 + 0.5 * ((t * 3.0 - i as f32 * 0.3).sin());
                        set(buf, (cx + ang.cos() * rr * 2.0) as i32, (cy + ang.sin() * rr) as i32, glyph, mix(p.bg, col, 0.4 + 0.6 * pulse));
                    }
                }
                for i in 0..3 {
                    let ang = i as f32 / 3.0 * std::f32::consts::TAU + t * 0.8;
                    for s in 0..((r * 0.68) as usize * 2) {
                        let d = s as f32 * 0.5;
                        set(buf, (cx + ang.cos() * d * 2.0) as i32, (cy + ang.sin() * d) as i32, "•", mix(p.bg, p.a, 0.7));
                    }
                }
            }
            Flavor::Forge => {
                // An anvil on a floor of lava, a fountain of sparks off its
                // face, and the forge's mouth burning to one side.
                let floor = bottom - 1;
                for x in x0..x0 + w {
                    let heat = 0.5 + 0.5 * (x as f32 * 0.37 + t * 2.2).sin() * (x as f32 * 0.11 - t * 0.7).cos();
                    let glyph = if heat > 0.7 { "≈" } else { "~" };
                    set(buf, x as i32, floor as i32, glyph, mix(p.d, p.b, heat));
                }
                const ANVIL: [&str; 4] = [
                    "▀▀▀▀▀▀██████████▀▀",
                    "      ▀████████▀  ",
                    "        ██████    ",
                    "      ▄████████▄  ",
                ];
                let ax = (cx - 9.0) as i32;
                let atop = floor as i32 - ANVIL.len() as i32;
                // struck every second or so: the face flashes
                let blow = (t / 1.1).fract();
                for (j, row) in ANVIL.iter().enumerate() {
                    for (i, ch) in row.chars().enumerate() {
                        if ch == ' ' { continue }
                        let face = if j == 0 { 1.0 - blow.min(0.4) / 0.4 } else { 0.0 };
                        let col = mix(mix(p.bg, p.dim, 0.8), p.a, 0.25 + 0.6 * face * (i as f32 / 18.0));
                        let mut tmp = [0u8; 4];
                        set(buf, ax + i as i32, atop + j as i32, ch.encode_utf8(&mut tmp), col);
                    }
                }
                if blow < 0.08 {
                    set(buf, ax + 11, atop - 1, "✦", Color::Rgb(255, 255, 255));
                }
                // the sparks: each on its own arc, starting at the blow
                for i in 0..16u16 {
                    let hx = cell_hash(i, 1, 41);
                    let phase = (blow + cell_hash(i, 2, 41) * 0.15).fract();
                    let vx = (hx - 0.5) * 26.0;
                    let vy = -(5.0 + cell_hash(i, 3, 41) * 6.0);
                    let x = ax as f32 + 11.0 + vx * phase;
                    let y = atop as f32 - 1.0 + vy * phase + 14.0 * phase * phase;
                    let glyph = if phase < 0.3 { "✶" } else if phase < 0.6 { "*" } else { "·" };
                    set(buf, x as i32, y as i32, glyph, mix(p.b, p.d, phase));
                }
                // the forge's mouth
                let fx = x0 as f32 + w as f32 * 0.84;
                for k in 0..6i32 {
                    let flick = ((t * 7.0 + k as f32 * 1.7).sin() * 0.5 + 0.5) * 3.0 + 1.0;
                    for j in 0..flick as i32 {
                        let col = mix(p.b, p.d, j as f32 / flick);
                        set(buf, fx as i32 + k, floor as i32 - 1 - j, if j + 1 >= flick as i32 { "^" } else { "▲" }, col);
                    }
                }
            }
            Flavor::Frost => {
                // The aurora rippling over a range of icy peaks, snow falling.
                for y in top..bottom {
                    for x in x0..x0 + w {
                        if cell_hash(x, y, 77) < 0.01 {
                            let tw = ((t * 1.3 + cell_hash(x, y, 78) * 40.0).sin() * 0.5 + 0.5).powf(2.0);
                            set(buf, x as i32, y as i32, "·", mix(p.bg, p.a, 0.3 + 0.6 * tw));
                        }
                    }
                }
                for x in x0..x0 + w {
                    let fx = x as f32;
                    let yc = top as f32 + 1.0 + h as f32 * 0.22
                        + (fx * 0.12 + t * 0.7).sin() * 1.2 + (fx * 0.05 - t * 0.4).sin() * 1.0;
                    let bright = 0.5 + 0.5 * (fx * 0.21 + t * 1.5).sin();
                    set(buf, x as i32, yc as i32, "▒", mix(p.bg, p.b, 0.35 + 0.5 * bright));
                    set(buf, x as i32, yc as i32 + 1, "░", mix(p.bg, p.b, 0.2 + 0.3 * bright));
                    if (fx * 0.3 + t).sin() > 0.2 {
                        set(buf, x as i32, yc as i32 - 1, "░", mix(p.bg, p.c, 0.25 + 0.35 * bright));
                    }
                }
                // the peaks: ridges rising and falling, the line unbroken on
                // the steep faces, snow just under it
                let peak = |x: f32| -> f32 {
                    let u = x * 0.07;
                    let tri = 1.0 - ((u.fract() - 0.5).abs() * 2.0);
                    let tall = 0.5 + 0.5 * cell_hash(u.floor() as u16, 4, 79);
                    tri.powf(1.3) * tall * h as f32 * 0.38 + 1.0
                };
                for x in x0..x0 + w {
                    let here = bottom as i32 - 1 - peak(x as f32).round() as i32;
                    let next = bottom as i32 - 1 - peak(x as f32 + 1.0).round() as i32;
                    let prev = bottom as i32 - 1 - peak(x as f32 - 1.0).round() as i32;
                    let ice = mix(p.a, Color::Rgb(255, 255, 255), 0.4);
                    if here < prev && here < next || (here <= prev && here <= next && prev != next) {
                        set(buf, x as i32, here, "▲", Color::Rgb(255, 255, 255));
                    } else if next < here {
                        // climbing: fill the face up to the next column's height
                        for y in next + 1..=here { set(buf, x as i32, y, "╱", ice); }
                    } else if next > here {
                        for y in here..next { set(buf, x as i32, y, "╲", ice); }
                    } else {
                        set(buf, x as i32, here, "─", ice);
                    }
                    set(buf, x as i32, here.max(next) + 1, "░", mix(p.bg, p.a, 0.3));
                }
                for i in 0..(w / 3) {
                    let hx = cell_hash(i, 5, 80);
                    let fall = (t * (0.08 + cell_hash(i, 6, 80) * 0.1) + cell_hash(i, 7, 80)).fract();
                    let x = x0 as f32 + hx * w as f32 + (fall * 9.0 + i as f32).sin() * 1.5;
                    let y = top as f32 + fall * h as f32;
                    set(buf, x as i32, y as i32, if i % 3 == 0 { "*" } else { "·" }, mix(p.bg, Color::Rgb(255, 255, 255), 0.7));
                }
            }
            Flavor::Phosphor => {
                // An oscilloscope in a ruled box: grid, a trace with its
                // afterglow, a line of hex along its foot, a cursor.
                let (l, r) = (x0 as i32 + 1, (x0 + w) as i32 - 2);
                let (tp, bt) = (top as i32, bottom as i32 - 1);
                let frame = mix(p.bg, p.a, 0.55);
                for x in l..=r {
                    set(buf, x, tp, "─", frame);
                    set(buf, x, bt, "─", frame);
                }
                for y in tp..=bt {
                    set(buf, l, y, "│", frame);
                    set(buf, r, y, "│", frame);
                }
                set(buf, l, tp, "┌", frame);
                set(buf, r, tp, "┐", frame);
                set(buf, l, bt, "└", frame);
                set(buf, r, bt, "┘", frame);
                for y in (tp + 2..bt - 1).step_by(2) {
                    for x in (l + 4..r).step_by(6) {
                        set(buf, x, y, "·", mix(p.bg, p.a, 0.25));
                    }
                }
                let mid = (tp + bt - 1) as f32 / 2.0;
                let amp = (bt - tp - 3) as f32 / 2.0 * (0.6 + 0.4 * (t * 0.7).sin());
                for x in l + 1..r {
                    let fx = x as f32;
                    for (lag, glyph, k) in [(0.12, "·", 0.35), (0.0, "•", 1.0)] {
                        let tt = t - lag;
                        let y = mid + (fx * 0.23 + tt * 3.0).sin() * amp * (fx * 0.05 + tt * 0.9).cos();
                        set(buf, x, y.round() as i32, glyph, mix(p.bg, p.a, k));
                    }
                }
                let tick = (t * 5.0) as u16;
                let row = bt - 1;
                if row > tp + 1 {
                    for x in l + 2..r - 2 {
                        let n = (cell_hash(x as u16, tick, 81) * HEX.len() as f32) as usize % HEX.len();
                        set(buf, x, row, HEX[n], mix(p.bg, p.b, 0.5));
                    }
                    if (t * 2.0) as u32 % 2 == 0 {
                        set(buf, r - 2, row, "█", p.a);
                    }
                }
            }
            Flavor::Sakura => {
                // A full moon, a flowering branch across it, petals falling
                // to a pond that holds the moon.
                let mx = x0 as f32 + w as f32 * 0.76;
                let my = top as f32 + h as f32 * 0.42;
                let mr = (h as f32 * 0.2).min(w as f32 * 0.06).max(1.5);
                let pale = mix(p.b, Color::Rgb(255, 255, 255), 0.7);
                for y in top..bottom {
                    let dy = y as f32 - my;
                    if dy.abs() > mr { continue }
                    let half = (mr * mr - dy * dy).max(0.0).sqrt() * 2.0;
                    for x in (mx - half) as i32..=(mx + half) as i32 {
                        set(buf, x, y as i32, "█", mix(p.bg, pale, 0.8 - 0.3 * (dy / mr).abs()));
                    }
                }
                // the branch, leaning in from the left
                let by = |x: f32| top as f32 + 1.0 + (x - x0 as f32) * 0.07 + (x * 0.2).sin() * 0.6;
                let reach = x0 as f32 + w as f32 * 0.82;
                let mut x = x0 as f32;
                while x < reach {
                    let y = by(x);
                    let dy = by(x + 1.0) - y;
                    set(buf, x as i32, y as i32, if dy > 0.35 { "╲" } else { "─" }, mix(p.bg, p.dim, 0.9));
                    let hx = cell_hash(x as u16, 8, 82);
                    if hx < 0.3 {
                        let off = if hx < 0.15 { -1 } else { 1 };
                        let open = ((t * 0.8 + hx * 20.0).sin() * 0.5 + 0.5) > 0.2;
                        set(buf, x as i32, y as i32 + off, if open { "❀" } else { "✿" }, mix(p.a, p.b, hx * 2.0));
                    }
                    x += 1.0;
                }
                // petals falling off it, drifting with the breeze
                for i in 0..(w / 4) {
                    let start = x0 as f32 + cell_hash(i, 9, 83) * (reach - x0 as f32);
                    let fall = (t * (0.07 + cell_hash(i, 10, 83) * 0.06) + cell_hash(i, 11, 83)).fract();
                    let x = start + fall * 10.0 + (fall * 7.0 + i as f32).sin() * 1.5;
                    let y = by(start) + fall * (bottom as f32 - by(start));
                    set(buf, x as i32, y as i32, PETALS[i as usize % 3], mix(p.a, p.bg, fall * 0.5));
                }
                // the pond, the moon in it
                let pond = bottom - 1;
                for x in x0..x0 + w {
                    let fx = x as f32;
                    let under = (fx - mx).abs() < mr * 1.6;
                    let ripple = (fx * 0.6 - t * 2.0).sin() > 0.0;
                    if under {
                        set(buf, x as i32, pond as i32, if ripple { "▬" } else { "═" }, mix(p.bg, pale, 0.6));
                    } else {
                        set(buf, x as i32, pond as i32, if ripple { "~" } else { "∽" }, mix(p.bg, p.d, 0.45));
                    }
                }
            }
            Flavor::Tempest => {
                // A storm at sea: cloud rolling overhead, rain slanting down,
                // a lighthouse sweeping its beam, and lightning now and then.
                let period = 4.5;
                let n = (t / period) as u16;
                let since = t - n as f32 * period;
                let flash = if since < 0.12 || (since > 0.2 && since < 0.28) { 1.0 } else { 0.0 };
                for j in 0..3u16.min(h / 2) {
                    for x in x0..x0 + w {
                        let fx = x as f32;
                        let v = (fx * 0.15 + t * 0.3 + j as f32).sin() + (fx * 0.07 - t * 0.2).sin() - j as f32 * 0.6;
                        let glyph = if v > 0.8 { "▓" } else if v > 0.0 { "▒" } else if v > -0.8 { "░" } else { continue };
                        let col = mix(mix(p.bg, p.dim, 0.7), p.b, flash * 0.8);
                        set(buf, x as i32, (top + j) as i32, glyph, col);
                    }
                }
                for i in 0..(w / 2) {
                    let hx = cell_hash(i, 12, 84);
                    let fall = (t * (0.9 + cell_hash(i, 13, 84) * 0.6) + cell_hash(i, 14, 84)).fract();
                    let x = x0 as f32 + hx * w as f32 + fall * h as f32 * 0.6;
                    let y = top as f32 + 2.0 + fall * (h as f32 - 3.0);
                    set(buf, x as i32, y as i32, "╲", mix(p.bg, p.a, 0.35 + 0.4 * flash));
                }
                // the sea
                for x in x0..x0 + w {
                    let fx = x as f32;
                    let crest = (fx * 0.5 - t * 3.0).sin() + (fx * 0.23 + t * 1.3).sin();
                    let col = mix(mix(p.bg, p.a, 0.35), p.b, flash * 0.6);
                    set(buf, x as i32, bottom as i32 - 1, if crest > 0.6 { "≈" } else { "~" }, col);
                }
                // the lighthouse, and its beam
                let lx = (x0 as f32 + w as f32 * 0.9) as i32;
                let base = bottom as i32 - 2;
                for j in 0..4 {
                    set(buf, lx, base - j, "█", if j % 2 == 0 { mix(p.bg, p.d, 0.6) } else { mix(p.bg, p.c, 0.5) });
                }
                set(buf, lx, base - 4, "◆", p.d);
                let sweep = (t * 0.9).cos();
                let len = (sweep.abs() * w as f32 * 0.35) as i32;
                let dir = if sweep > 0.0 { -1 } else { 1 };
                for k in 1..len {
                    let fade = 1.0 - k as f32 / len as f32;
                    set(buf, lx + dir * k, base - 4, "─", mix(p.bg, p.d, 0.2 + 0.5 * fade));
                }
                // the strike, the first moments of each period
                if since < 0.3 {
                    let mut x = (x0 as f32 + cell_hash(n, 15, 85) * w as f32 * 0.7) as i32;
                    for y in top as i32 + 2..bottom as i32 - 1 {
                        let step = (cell_hash(y as u16, n, 86) * 3.0) as i32 - 1;
                        let glyph = match step { 1 => "╲", -1 => "╱", _ => "│" };
                        set(buf, x, y, glyph, Color::Rgb(255, 255, 255));
                        x += step;
                    }
                }
            }
            Flavor::Dusk => {
                // The evening seen from orbit: a ringed planet lit from the
                // sunset side, a crescent moon beyond it, a satellite creeping
                // across, and the afterglow lying along the bottom.
                let r = ((h as f32 - 4.0) / 2.0).min(w as f32 / 16.0).clamp(1.5, 5.0);
                let cy = top as f32 + 1.0 + (h as f32 - 3.0) * 0.5;
                let pcx = x0 as f32 + w as f32 * 0.4;
                let inside = |x: i32, y: i32| x >= x0 as i32 && y >= top as i32 && x < (a.x + a.width) as i32 && y < bottom as i32;
                let paint = |buf: &mut Buffer, x: i32, y: i32, glyph: &str, color: Color| {
                    if !inside(x, y) { return }
                    if let Some(cell) = buf.cell_mut((x as u16, y as u16)) {
                        if cell.symbol() == " " || cell.symbol() == "~" || cell.symbol() == "─" {
                            cell.set_symbol(glyph);
                            cell.set_fg(color);
                        }
                    }
                };
                let on_planet = |x: f32, y: f32| {
                    let dx = (x - pcx) / 2.0;
                    let dy = y - cy;
                    dx * dx + dy * dy <= r * r
                };
                // the ring: a flat ellipse, its far side behind the planet
                let ring_a = r * 2.0 * 2.1;
                let ring_b = (r * 0.45).max(1.0);
                let ring = |buf: &mut Buffer, front: bool| {
                    let mut x = pcx - ring_a;
                    while x <= pcx + ring_a {
                        let u = (x - pcx) / ring_a;
                        let off = ring_b * (1.0 - u * u).max(0.0).sqrt();
                        let y = if front { cy + off * 0.6 } else { cy - off * 0.6 };
                        let lit = (0.5 + 0.5 * u).clamp(0.0, 1.0);
                        let col = mix(mix(p.bg, p.a, if front { 0.85 } else { 0.45 }), PEACH, lit * if front { 0.8 } else { 0.4 });
                        let (xi, yi) = (x.round() as i32, y.round() as i32);
                        if front || !on_planet(x, yi as f32) {
                            if front {
                                if inside(xi, yi) {
                                    if let Some(cell) = buf.cell_mut((xi as u16, yi as u16)) {
                                        cell.set_symbol(if u.abs() < 0.7 { "━" } else { "─" });
                                        cell.set_fg(col);
                                    }
                                }
                            } else {
                                paint(buf, xi, yi, "─", col);
                            }
                        }
                        x += 1.0;
                    }
                };
                ring(buf, false);
                // the planet, shaded from the sunset side (the right)
                for y in (cy - r).floor() as i32..=(cy + r).ceil() as i32 {
                    for x in (pcx - r * 2.0).floor() as i32..=(pcx + r * 2.0).ceil() as i32 {
                        if !on_planet(x as f32, y as f32) { continue }
                        let dx = (x as f32 - pcx) / 2.0 / r;
                        let dy = (y as f32 - cy) / r;
                        let nz = (1.0 - dx * dx - dy * dy).max(0.0).sqrt();
                        let light = (dx * 0.8 - dy * 0.3 + nz * 0.35).clamp(0.0, 1.0);
                        let glyph = if light > 0.62 { "█" } else if light > 0.4 { "▓" } else if light > 0.2 { "▒" } else { "░" };
                        let col = if light > 0.5 {
                            mix(ROSE, PEACH, (light - 0.5) * 2.0)
                        } else {
                            mix(mix(p.bg, p.a, 0.35), ROSE, light * 2.0)
                        };
                        paint(buf, x, y, glyph, col);
                    }
                }
                ring(buf, true);
                // a little moon going round on the ring
                let ang = t * 0.3;
                let (mx, my) = (pcx + ang.cos() * ring_a, cy + ang.sin() * ring_b * 0.6);
                if ang.sin() > 0.0 || !on_planet(mx, my) {
                    set(buf, mx.round() as i32, my.round() as i32, "●", p.b);
                }
                // the crescent moon off to the right
                let (moon_x, moon_y) = ((x0 as f32 + w as f32 * 0.82) as i32, top as i32 + 1);
                set(buf, moon_x, moon_y, "☽", p.b);
                // a satellite creeping over, glinting now and then
                let sx = x0 as f32 + ((t * 1.6) % (w as f32 + 20.0)) - 10.0;
                let sy = top as f32 + 1.0 + (h as f32 * 0.12);
                let glint = (t * 2.3).sin() > 0.92;
                set(buf, sx as i32, sy as i32, if glint { "✦" } else { "·" }, if glint { p.b } else { mix(p.bg, p.b, 0.6) });
                // the afterglow along the bottom, brightest in the middle
                let ground = bottom as i32 - 1;
                for x in x0..x0 + w {
                    let u = (x - x0) as f32 / w as f32 * 2.0 - 1.0;
                    let warm = (1.0 - u * u).max(0.0);
                    let shimmer = 0.85 + 0.15 * ((t * 0.7 + x as f32 * 0.21).sin());
                    set(buf, x as i32, ground, if warm > 0.6 { "━" } else { "─" },
                        mix(mix(p.bg, p.a, 0.3), mix(ROSE, PEACH, warm), warm * shimmer));
                }
            }
            Flavor::Obsidian => {
                // A knapped blade of obsidian lying over a bed of cracks:
                // its faces scalloped with flake scars, a slow light turning
                // over them, a glint running round its edge; under it,
                // fissures breathing ember.
                let ground = bottom as i32 - 1;
                let mid = top as f32 + (h as f32 - 1.0) * 0.45;
                let half_len = (w as f32 * 0.32).min(h as f32 * 4.2);
                let half_h = (half_len / 9.0).min(h as f32 * 0.32).max(1.6);
                // the leaf's half-height at u (-1 butt .. 1 tip): broad at the
                // butt, drawn out to a point
                let thick = |u: f32| -> f32 {
                    half_h * (1.0 - u * u).max(0.0).powf(0.6) * (1.0 - 0.4 * u)
                };
                let light = t * 0.35;
                let x_lo = (cx - half_len).floor() as i32;
                let x_hi = (cx + half_len).ceil() as i32;
                for x in x_lo..=x_hi {
                    let u = (x as f32 - cx) / half_len;
                    if u.abs() > 1.0 { continue }
                    let hv = thick(u);
                    for y in (mid - hv).ceil() as i32..=(mid + hv).floor() as i32 {
                        let vn = (y as f32 - mid) / hv.max(0.5);
                        // scars struck from the edge, a row of them per face
                        let lane = (u + 1.0) * 3.5 + if vn > 0.0 { 0.5 } else { 0.0 };
                        let f = lane.fract() - 0.5;
                        let from_edge = 1.0 - vn.abs();
                        let d = (f * f * 4.0 + from_edge * from_edge * 1.6).sqrt();
                        let ripple = (d * 9.0 - light * 2.0 + lane.floor() * 1.7).sin();
                        let facing = (f * 2.4 + light.sin() * 0.8 + vn * light.cos()).sin() * 0.5 + 0.5;
                        let shade = (0.07 + 0.16 * facing + 0.05 * ripple).clamp(0.0, 1.0);
                        let ridge = vn.abs() < 0.5 / hv.max(1.0) && hv > 1.0;
                        let (glyph, col) = if ridge {
                            ("─", mix(p.bg, p.a, 0.22 + 0.3 * facing))
                        } else {
                            ("█", mix(p.bg, p.a, shade))
                        };
                        set(buf, x, y, glyph, col);
                    }
                }
                // the edge, and a glint running round it
                let lap = 7.0;
                let g = (t / lap).fract() * 2.0;
                for x in x_lo..=x_hi {
                    let u = (x as f32 - cx) / half_len;
                    if u.abs() > 1.0 { continue }
                    let hv = thick(u);
                    let n = (u + 1.0) / 2.0;
                    for (y, along, glyph) in [
                        ((mid - hv).ceil() as i32 - 1, n, "▁"),
                        ((mid + hv).floor() as i32 + 1, 2.0 - n, "▔"),
                    ] {
                        let dist = (along - g).abs().min(2.0 - (along - g).abs());
                        let lit = (-dist * 40.0).exp();
                        let glyph = if lit > 0.7 { "✦" } else { glyph };
                        set(buf, x, y, glyph, mix(mix(p.bg, p.a, 0.45), p.b, lit));
                    }
                }
                // the ground under it, cracked, the heat breathing through
                for x in x0..x0 + w {
                    let i = x - x0;
                    let crack = cell_hash(i / 3, 21, 91);
                    let breath = ((t * 0.8 + cell_hash(i / 9, 22, 91) * 6.0).sin() * 0.5 + 0.5).powf(1.5);
                    let (glyph, col) = if crack < 0.22 {
                        (if cell_hash(i, 23, 91) < 0.5 { "╱" } else { "╲" }, mix(p.bg, p.d, 0.35 + 0.55 * breath))
                    } else if crack < 0.5 {
                        ("─", mix(mix(p.bg, p.dim, 0.5), p.d, 0.25 * breath))
                    } else {
                        ("▁", mix(p.bg, p.dim, 0.45))
                    };
                    set(buf, x as i32, ground, glyph, col);
                }
                // flecks in the dark around it, winking
                for y in top..bottom.saturating_sub(1) {
                    for x in x0..x0 + w {
                        let hh = cell_hash(x, y, 93);
                        if hh < 0.006 {
                            let tw = ((t * (0.6 + hh * 120.0) + hh * 400.0).sin() * 0.5 + 0.5).powf(6.0);
                            set(buf, x as i32, y as i32, if tw > 0.6 { "✦" } else { "·" }, mix(p.bg, p.b, 0.15 + 0.7 * tw));
                        }
                    }
                }
            }
        }
    }
}

/// A single character as a one-glyph set, for ghost letters.  Common ASCII
/// comes from a static table; anything else is leaked once and cached.
fn leak_char(ch: char) -> &'static [&'static str] {
    use std::sync::{Mutex, OnceLock};
    static ASCII: OnceLock<Vec<&'static [&'static str]>> = OnceLock::new();
    let table = ASCII.get_or_init(|| {
        (0u8..128)
            .map(|b| {
                let s: &'static str = Box::leak((b as char).to_string().into_boxed_str());
                let set: &'static [&'static str] = Box::leak(vec![s].into_boxed_slice());
                set
            })
            .collect()
    });
    if (ch as u32) < 128 {
        return table[ch as usize];
    }
    static OTHER: OnceLock<Mutex<HashMap<char, &'static [&'static str]>>> = OnceLock::new();
    let mut map = OTHER.get_or_init(|| Mutex::new(HashMap::new())).lock().unwrap();
    *map.entry(ch).or_insert_with(|| {
        let s: &'static str = Box::leak(ch.to_string().into_boxed_str());
        Box::leak(vec![s].into_boxed_slice())
    })
}

// ── hooking it into the editor ──────────────────────────────────

/// What the editor looked like before a key, to tell what the key did.
pub(super) struct Before {
    buffer: usize,
    mode: Mode,
    lines: usize,
    cy: usize,
    cx: usize,
    line: String,
    clip: u64,
    modified: bool,
    undo: usize,
    redo: usize,
    screen: Option<(u16, u16)>,
    written: Option<SystemTime>,
}

impl Editor {
    fn flair_on(&self) -> Option<Flavor> {
        if !self.animations || !self.flair.enabled {
            return None;
        }
        Flavor::of(self.theme)
    }

    /// The screen cell of a buffer position, as the last frame laid it out.
    pub(super) fn screen_cell(&self, row: usize, col: usize) -> Option<(u16, u16)> {
        let a = self.flair.area;
        if row < self.top || a.width == 0 {
            return None;
        }
        let y = a.y + self.screen_row_of(row)? as u16;
        if y >= a.y + a.height {
            return None;
        }
        let line = self.lines.get(row)?;
        let col = line.floor_char_boundary(col.min(line.len()));
        let left = line.floor_char_boundary(self.left.min(line.len()));
        let x = a.x + self.flair.gutter + col_width(&line[left..col.max(left)]) as u16;
        Some((x, y))
    }

    pub(super) fn flair_before(&self) -> Option<Before> {
        self.flair_on()?;
        Some(Before {
            buffer: self.current,
            mode: self.mode,
            lines: self.lines.len(),
            cy: self.cy,
            cx: self.cx,
            line: self.lines.get(self.cy).cloned().unwrap_or_default(),
            clip: self.clip_gen,
            modified: self.modified,
            undo: self.undo_stack.len(),
            redo: self.redo_stack.len(),
            screen: self.screen_cell(self.cy, self.cx),
            written: self.last_mtime,
        })
    }

    /// Compare against the state before a key and play whatever it did.
    pub(super) fn flair_after(&mut self, before: Option<Before>, key: &KeyEvent) {
        let (Some(b), Some(flavor)) = (before, self.flair_on()) else { return };
        // Another buffer came up: its lines, mtime and undo history differ
        // from the last one's, which isn't an edit (it read as a save).
        if self.current != b.buffer {
            return;
        }
        let theme = self.theme.theme();
        let mut beats = Vec::new();
        let here = self.screen_cell(self.cy, self.cx);
        let row_of = |ed: &Editor, r: usize| ed.screen_cell(r, 0).map(|c| c.1);

        // Undo / redo.
        if (self.undo_stack.len() < b.undo && self.redo_stack.len() > b.redo)
            || (self.redo_stack.len() < b.redo && self.undo_stack.len() > b.undo)
        {
            beats.push(Beat::Undo);
        } else if b.mode == Mode::Insert && self.mode == Mode::Insert {
            if let Some((x, y)) = here {
                match key.code {
                    KeyCode::Char(_) => beats.push(Beat::Type(x.saturating_sub(1), y)),
                    KeyCode::Enter => beats.push(Beat::Newline(x, y)),
                    KeyCode::Backspace | KeyCode::Delete => beats.push(Beat::Erase(x, y)),
                    _ => {}
                }
            }
        } else if b.mode == Mode::Normal && self.mode == Mode::Insert {
            if let Some((x, y)) = here {
                beats.push(Beat::Insert(x, y));
            }
        }
        // Text removed by a normal-mode command (it went to the clipboard).
        let removed_lines = self.lines.len() < b.lines;
        let removed_chars = !removed_lines && self.lines.len() == b.lines
            && self.lines.get(b.cy).map(String::len).unwrap_or(0) < b.line.len();
        if b.mode == Mode::Normal && self.clip_gen != b.clip && (removed_lines || removed_chars) {
            let text: Vec<String> = self.clipboard_text.lines().map(String::from).collect();
            let (x, y) = if removed_lines {
                let y = b.screen.map(|s| s.1).or_else(|| row_of(self, self.cy)).unwrap_or(0);
                (self.flair.area.x + self.flair.gutter, y)
            } else {
                b.screen.or(here).unwrap_or((0, 0))
            };
            // A charwise delete starts at the cursor's column, a linewise one at
            // the line's indent.
            let lines = if removed_lines {
                text
            } else {
                text.into_iter().take(1).collect()
            };
            beats.push(Beat::Delete(x, y, lines));
        } else if self.clip_gen != b.clip && self.undo_stack.len() == b.undo {
            // Yanked.
            let n = self.clipboard_text.matches('\n').count().max(1) as u16;
            if let Some(y) = row_of(self, self.cy) {
                beats.push(Beat::Yank(y, y + n - 1));
            }
        }
        // Lines put in from normal mode (p, P, a paste).
        if b.mode == Mode::Normal && self.mode == Mode::Normal && self.lines.len() > b.lines && self.undo_stack.len() > b.undo {
            let n = (self.lines.len() - b.lines) as u16;
            if let Some(y) = row_of(self, self.cy) {
                beats.push(Beat::Paste(y, y + n.saturating_sub(1)));
            }
        }
        // Saved.
        if self.filename.is_some() && ((b.modified && !self.modified) || self.last_mtime != b.written) {
            beats.push(Beat::Save);
        }
        // A long jump.
        if b.mode == Mode::Normal && self.mode == Mode::Normal && self.cy.abs_diff(b.cy) >= 6 && self.lines.len() == b.lines {
            if let (Some(from), Some(to)) = (b.screen, here) {
                beats.push(Beat::Jump(from, to));
            } else if let Some(to) = here {
                // The view scrolled: come in from the edge.
                let from = if self.cy > b.cy { (to.0, self.flair.area.y) } else { (to.0, self.flair.area.y + self.flair.area.height - 1) };
                beats.push(Beat::Jump(from, to));
            }
        }
        let _ = b.cx;
        for beat in beats {
            self.flair.beat(flavor, &theme, beat);
        }
    }

    /// Draw the flair over the text area (called from render).
    pub(super) fn render_flair(&mut self, buf: &mut Buffer, area: Rect, gutter: u16, theme: &Theme) {
        self.flair.area = area;
        self.flair.gutter = gutter;
        // The first screen row past the end of the buffer.
        let past_end = self
            .row_map
            .iter()
            .position(|r| r.is_some_and(|r| r >= self.lines.len()))
            .unwrap_or_else(|| self.lines.len().saturating_sub(self.top));
        self.flair.eof_row = area.y.saturating_add(past_end.min(u16::MAX as usize) as u16);
        let flavor = self.flair_on();
        let cursor = self.cursor_screen;
        // `transparent` blanks the backgrounds to Reset, which the palette
        // can't mix with (it falls back to light grey): fade toward the
        // theme's real background instead.
        let mut theme = theme.clone();
        let real = self.theme.theme();
        theme.bg = real.bg;
        theme.status_bg = real.status_bg;
        self.flair.draw(buf, flavor, &theme, cursor);
    }
}
