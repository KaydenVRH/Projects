//! Colour themes for ked.
//!
//! Each theme defines a palette of styles used by the editor and the
//! syntax highlighter.  The [`Theme`] struct holds a colour for every
//! token / UI element; palettes follow the canonical Neovim theme
//! colours (gruvbox, catppuccin, tokyonight, nord, dracula, …).
//!
//! [`ThemeKind`] is an enum over the built-in themes.  All
//! colours use ratatui's [`Color`] type, which supports named
//! colours, indexed (256-colour) codes, and true-colour RGB.

use ratatui::style::{Color, Style, Modifier};

/// The colour palette for one theme.
#[derive(Debug, Clone)]
pub struct Theme {
    // ── general UI ──
    pub fg:            Color,   // default foreground (plain text)
    pub bg:            Color,   // default background
    pub selection_bg:  Color,   // visual selection background
    pub line_number:   Style,   // gutter line numbers
    pub tilde:         Style,   // "~" for empty rows past EOF
    pub status_bg:     Color,   // status bar background
    pub status_fg:     Color,   // status bar text
    pub border:        Color,   // overlay / panel borders

    // ── syntax tokens ──
    pub keyword:       Style,   // `fn`, `let`, `match`, `return`, …
    pub builtin:       Style,   // `print`, `len`, `println!`, …
    pub rstype:        Style,   // type names `i32`, `String`, `Vec`, …
    pub function:      Style,   // function / method names
    pub lifetime:      Style,   // lifetime annotations `'a`, `'static`
    pub string:        Style,   // `"..."` and `'...'`
    pub fstring_prefix:Style,   // the `f` before an f-string
    pub comment:       Style,   // `#`, `//`, `///`, `//!`
    pub number:        Style,   // `42`, `3.14`
    pub constant:      Style,   // `true`, `false`, `null`, `None`
    pub decorator:     Style,   // `@property`, `#[…]`
    pub property:      Style,   // struct fields, object properties
    pub operator:      Style,   // `==`, `+=`, `->`, …
    pub punctuation:   Style,   // `(`, `)`, `:`, `,`
}

/// The built-in theme variants.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ThemeKind {
    Default,
    Mono,
    Monokai,
    Solarized,
    Nord,
    Gruvbox,
    Bi,
    BlueLagoon,
    Catppuccin,
    TokyoNight,
    Amber,
    Dracula,
    OneDark,
    Everforest,
    RosePine,
    Oxocarbon,
    Ayu,
    Kanagawa,
    Palenight,
    DarkPlus,
    Moonlight,
    OsakaJade,
    LastHorizon,
    Synthwave,
    // ── light-mode variants ──
    Latte,
    GruvboxLight,
    OneLight,
    GithubLight,
    TokyoNightDay,
    RosePineDawn,
    EverforestLight,
    Alabaster,
    AmethystLagoon,
    AyuLight,
    AzureGlow,
    CherryBlossom,
    Cobalt2,
    Ethereal,
    FieryOcean,
    FlexokiLight,
    Glow,
    Hackerman,
    Lumon,
    Lupine,
    MatteBlack,
    MonochromeLight,
    NightLagoon,
    Ristretto,
    Solitude,
    Sunset,
    Vantablack,
    ViceCity,
    Void,
    MacosDark,
    Stark,
    Arcane,
    ArcaneBloodmoon,
    ArcaneVerdant,
    ArcaneMoonsteel,
    Neon,
    NeonViolet,
    Eclipse,
    Abyss,
    Forge,
    Frost,
    Phosphor,
    PhosphorUltraviolet,
    Sakura,
    Tempest,
    Obsidian,
    Dusk,
    /// kshell's Chameleon: the wallpaper's own colours, read from the palette
    /// kshell writes, and read again when it changes.
    Chameleon,
}

impl ThemeKind {
    /// Return the colour palette for this variant.
    pub fn theme(&self) -> Theme {
        match self {
            ThemeKind::Default    => default(),
            ThemeKind::Mono       => mono(),
            ThemeKind::Monokai    => monokai(),
            ThemeKind::Solarized  => solarized(),
            ThemeKind::Nord       => nord(),
            ThemeKind::Gruvbox    => gruvbox(),
            ThemeKind::Bi         => bi(),
            ThemeKind::BlueLagoon => blue_lagoon(),
            ThemeKind::Catppuccin => catppuccin(),
            ThemeKind::TokyoNight => tokyo_night(),
            ThemeKind::Amber      => amber(),
            ThemeKind::Dracula    => dracula(),
            ThemeKind::OneDark    => one_dark(),
            ThemeKind::Everforest => everforest(),
            ThemeKind::RosePine   => rose_pine(),
            ThemeKind::Oxocarbon  => oxocarbon(),
            ThemeKind::Ayu        => ayu(),
            ThemeKind::Kanagawa   => kanagawa(),
            ThemeKind::Palenight  => palenight(),
            ThemeKind::DarkPlus   => dark_plus(),
            ThemeKind::Moonlight  => moonlight(),
            ThemeKind::OsakaJade  => osaka_jade(),
            ThemeKind::LastHorizon=> last_horizon(),
            ThemeKind::Synthwave => synthwave(),
            ThemeKind::Latte          => latte(),
            ThemeKind::GruvboxLight   => gruvbox_light(),
            ThemeKind::OneLight       => one_light(),
            ThemeKind::GithubLight    => github_light(),
            ThemeKind::TokyoNightDay  => tokyo_night_day(),
            ThemeKind::RosePineDawn   => rose_pine_dawn(),
            ThemeKind::EverforestLight=> everforest_light(),
            ThemeKind::Alabaster => alabaster(),
            ThemeKind::AmethystLagoon => amethyst_lagoon(),
            ThemeKind::AyuLight => ayu_light(),
            ThemeKind::AzureGlow => azure_glow(),
            ThemeKind::CherryBlossom => cherry_blossom(),
            ThemeKind::Cobalt2 => cobalt_2(),
            ThemeKind::Ethereal => ethereal(),
            ThemeKind::FieryOcean => fiery_ocean(),
            ThemeKind::FlexokiLight => flexoki_light(),
            ThemeKind::Glow => glow(),
            ThemeKind::Hackerman => hackerman(),
            ThemeKind::Lumon => lumon(),
            ThemeKind::Lupine => lupine(),
            ThemeKind::MatteBlack => matte_black(),
            ThemeKind::MonochromeLight => monochrome_light(),
            ThemeKind::NightLagoon => night_lagoon(),
            ThemeKind::Ristretto => ristretto(),
            ThemeKind::Solitude => solitude(),
            ThemeKind::Sunset => sunset(),
            ThemeKind::Vantablack => vantablack(),
            ThemeKind::ViceCity => vice_city(),
            ThemeKind::Void => void(),
            ThemeKind::MacosDark => macos_dark(),
            ThemeKind::Stark => stark(),
            ThemeKind::Arcane => arcane(),
            ThemeKind::ArcaneBloodmoon => arcane_bloodmoon(),
            ThemeKind::ArcaneVerdant => arcane_verdant(),
            ThemeKind::ArcaneMoonsteel => arcane_moonsteel(),
            ThemeKind::Neon => neon(),
            ThemeKind::NeonViolet => neon_violet(),
            ThemeKind::Eclipse => eclipse(),
            ThemeKind::Abyss => abyss(),
            ThemeKind::Forge => forge(),
            ThemeKind::Frost => frost(),
            ThemeKind::Phosphor => phosphor(),
            ThemeKind::PhosphorUltraviolet => phosphor_ultraviolet(),
            ThemeKind::Sakura => sakura(),
            ThemeKind::Tempest => tempest(),
            ThemeKind::Obsidian => obsidian(),
            ThemeKind::Dusk => dusk(),
            ThemeKind::Chameleon => chameleon(),
        }
    }

    /// Human-readable name for the `:themes` command.
    pub fn name(&self) -> &'static str {
        match self {
            ThemeKind::Default    => "default",
            ThemeKind::Mono       => "mono",
            ThemeKind::Monokai    => "monokai",
            ThemeKind::Solarized  => "solarized",
            ThemeKind::Nord       => "nord",
            ThemeKind::Gruvbox    => "gruvbox",
            ThemeKind::Bi         => "bi",
            ThemeKind::BlueLagoon => "blue-lagoon",
            ThemeKind::Catppuccin => "catppuccin",
            ThemeKind::TokyoNight => "tokyonight",
            ThemeKind::Amber      => "amber",
            ThemeKind::Dracula    => "dracula",
            ThemeKind::OneDark    => "onedark",
            ThemeKind::Everforest => "everforest",
            ThemeKind::RosePine   => "rosepine",
            ThemeKind::Oxocarbon  => "oxocarbon",
            ThemeKind::Ayu        => "ayu",
            ThemeKind::Kanagawa   => "kanagawa",
            ThemeKind::Palenight  => "palenight",
            ThemeKind::DarkPlus   => "darkplus",
            ThemeKind::Moonlight  => "moonlight",
            ThemeKind::OsakaJade  => "osaka-jade",
            ThemeKind::LastHorizon=> "last-horizon",
            ThemeKind::Synthwave => "synthwave",
            ThemeKind::Latte          => "latte",
            ThemeKind::GruvboxLight   => "gruvbox-light",
            ThemeKind::OneLight       => "one-light",
            ThemeKind::GithubLight    => "github-light",
            ThemeKind::TokyoNightDay  => "tokyonight-day",
            ThemeKind::RosePineDawn   => "rosepine-dawn",
            ThemeKind::EverforestLight=> "everforest-light",
            ThemeKind::Alabaster => "alabaster",
            ThemeKind::AmethystLagoon => "amethyst-lagoon",
            ThemeKind::AyuLight => "ayu-light",
            ThemeKind::AzureGlow => "azure-glow",
            ThemeKind::CherryBlossom => "cherry-blossom",
            ThemeKind::Cobalt2 => "cobalt-2",
            ThemeKind::Ethereal => "ethereal",
            ThemeKind::FieryOcean => "fiery-ocean",
            ThemeKind::FlexokiLight => "flexoki-light",
            ThemeKind::Glow => "glow",
            ThemeKind::Hackerman => "hackerman",
            ThemeKind::Lumon => "lumon",
            ThemeKind::Lupine => "lupine",
            ThemeKind::MatteBlack => "matte-black",
            ThemeKind::MonochromeLight => "monochrome-light",
            ThemeKind::NightLagoon => "night-lagoon",
            ThemeKind::Ristretto => "ristretto",
            ThemeKind::Solitude => "solitude",
            ThemeKind::Sunset => "sunset",
            ThemeKind::Vantablack => "vantablack",
            ThemeKind::ViceCity => "vice-city",
            ThemeKind::Void => "void",
            ThemeKind::MacosDark => "macos-dark",
            ThemeKind::Stark => "stark",
            ThemeKind::Arcane => "arcane",
            ThemeKind::ArcaneBloodmoon => "arcane-bloodmoon",
            ThemeKind::ArcaneVerdant => "arcane-verdant",
            ThemeKind::ArcaneMoonsteel => "arcane-moonsteel",
            ThemeKind::Neon => "neon",
            ThemeKind::NeonViolet => "neon-violet",
            ThemeKind::Eclipse => "eclipse",
            ThemeKind::Abyss => "abyss",
            ThemeKind::Forge => "forge",
            ThemeKind::Frost => "frost",
            ThemeKind::Phosphor => "phosphor",
            ThemeKind::PhosphorUltraviolet => "phosphor-ultraviolet",
            ThemeKind::Sakura => "sakura",
            ThemeKind::Tempest => "tempest",
            ThemeKind::Obsidian => "obsidian",
            ThemeKind::Dusk => "dusk",
            ThemeKind::Chameleon => "chameleon",
        }
    }

    /// Iterate over all variants (used by `:themes`).
    pub fn all() -> &'static [ThemeKind] {
        &[
            ThemeKind::Default,
            ThemeKind::Mono,
            ThemeKind::Monokai,
            ThemeKind::Solarized,
            ThemeKind::Nord,
            ThemeKind::Gruvbox,
            ThemeKind::Bi,
            ThemeKind::BlueLagoon,
            ThemeKind::Catppuccin,
            ThemeKind::TokyoNight,
            ThemeKind::Amber,
            ThemeKind::Dracula,
            ThemeKind::OneDark,
            ThemeKind::Everforest,
            ThemeKind::RosePine,
            ThemeKind::Oxocarbon,
            ThemeKind::Ayu,
            ThemeKind::Kanagawa,
            ThemeKind::Palenight,
            ThemeKind::DarkPlus,
            ThemeKind::Moonlight,
            ThemeKind::OsakaJade,
            ThemeKind::LastHorizon,
            ThemeKind::Synthwave,
            ThemeKind::Latte,
            ThemeKind::GruvboxLight,
            ThemeKind::OneLight,
            ThemeKind::GithubLight,
            ThemeKind::TokyoNightDay,
            ThemeKind::RosePineDawn,
            ThemeKind::Alabaster,
            ThemeKind::AmethystLagoon,
            ThemeKind::AyuLight,
            ThemeKind::AzureGlow,
            ThemeKind::CherryBlossom,
            ThemeKind::Cobalt2,
            ThemeKind::Ethereal,
            ThemeKind::FieryOcean,
            ThemeKind::FlexokiLight,
            ThemeKind::Glow,
            ThemeKind::Hackerman,
            ThemeKind::Lumon,
            ThemeKind::Lupine,
            ThemeKind::MatteBlack,
            ThemeKind::MonochromeLight,
            ThemeKind::NightLagoon,
            ThemeKind::Ristretto,
            ThemeKind::Solitude,
            ThemeKind::Sunset,
            ThemeKind::Vantablack,
            ThemeKind::ViceCity,
            ThemeKind::EverforestLight,
            ThemeKind::Void,
            ThemeKind::MacosDark,
            ThemeKind::Stark,
            ThemeKind::Arcane,
            ThemeKind::ArcaneBloodmoon,
            ThemeKind::ArcaneVerdant,
            ThemeKind::ArcaneMoonsteel,
            ThemeKind::Neon,
            ThemeKind::NeonViolet,
            ThemeKind::Eclipse,
            ThemeKind::Abyss,
            ThemeKind::Forge,
            ThemeKind::Frost,
            ThemeKind::Phosphor,
            ThemeKind::PhosphorUltraviolet,
            ThemeKind::Sakura,
            ThemeKind::Tempest,
            ThemeKind::Obsidian,
            ThemeKind::Dusk,
            ThemeKind::Chameleon,
        ]
    }

    /// Parse a case-insensitive theme name from a command.
    pub fn from_str(s: &str) -> Option<Self> {
        match s.to_lowercase().as_str() {
            "default"    => Some(ThemeKind::Default),
            "mono" | "monochrome" | "grayscale" | "greyscale" | "grey" | "gray" =>
                Some(ThemeKind::Mono),
            "monokai"    => Some(ThemeKind::Monokai),
            "solarized"  => Some(ThemeKind::Solarized),
            "nord"       => Some(ThemeKind::Nord),
            "gruvbox"    => Some(ThemeKind::Gruvbox),
            "bi"         => Some(ThemeKind::Bi),
            "bluelagoon" | "blue-lagoon" | "blue_lagoon" => Some(ThemeKind::BlueLagoon),
            "catppuccin" => Some(ThemeKind::Catppuccin),
            "tokyonight" => Some(ThemeKind::TokyoNight),
            "amber"      => Some(ThemeKind::Amber),
            "dracula"    => Some(ThemeKind::Dracula),
            "onedark"    => Some(ThemeKind::OneDark),
            "everforest" => Some(ThemeKind::Everforest),
            "rosepine"   => Some(ThemeKind::RosePine),
            "oxocarbon"  => Some(ThemeKind::Oxocarbon),
            "ayu"        => Some(ThemeKind::Ayu),
            "kanagawa"   => Some(ThemeKind::Kanagawa),
            "palenight"  => Some(ThemeKind::Palenight),
            "darkplus"   => Some(ThemeKind::DarkPlus),
            "moonlight"  => Some(ThemeKind::Moonlight),
            "osaka-jade" | "osakajade" | "osaka_jade" | "osaka" | "jade" =>
                Some(ThemeKind::OsakaJade),
            "last-horizon" | "lasthorizon" | "last_horizon" =>
                Some(ThemeKind::LastHorizon),
            "synthwave" | "synth" | "outrun" =>
                Some(ThemeKind::Synthwave),
            "latte" | "catppuccin-latte" | "catppuccinlatte" =>
                Some(ThemeKind::Latte),
            "gruvbox-light" | "gruvboxlight" | "gruvbox_light" =>
                Some(ThemeKind::GruvboxLight),
            "one-light" | "onelight" | "one_light" =>
                Some(ThemeKind::OneLight),
            "github-light" | "githublight" | "github_light" =>
                Some(ThemeKind::GithubLight),
            "tokyonight-day" | "tokyonightday" | "tokyonight-light" =>
                Some(ThemeKind::TokyoNightDay),
            "rosepine-dawn" | "rosepinedawn" | "rose-pine-dawn" | "dawn" =>
                Some(ThemeKind::RosePineDawn),
            "everforest-light" | "everforestlight" | "everforest_light" =>
                Some(ThemeKind::EverforestLight),
            "alabaster" =>
                Some(ThemeKind::Alabaster),
            "amethyst-lagoon" | "amethystlagoon" | "amethyst_lagoon" | "amethyst lagoon" =>
                Some(ThemeKind::AmethystLagoon),
            "ayu-light" | "ayulight" | "ayu_light" | "ayu light" =>
                Some(ThemeKind::AyuLight),
            "azure-glow" | "azureglow" | "azure_glow" | "azure glow" =>
                Some(ThemeKind::AzureGlow),
            "cherry-blossom" | "cherryblossom" | "cherry_blossom" | "cherry blossom" =>
                Some(ThemeKind::CherryBlossom),
            "cobalt-2" | "cobalt2" | "cobalt_2" | "cobalt 2" =>
                Some(ThemeKind::Cobalt2),
            "ethereal" =>
                Some(ThemeKind::Ethereal),
            "fiery-ocean" | "fieryocean" | "fiery_ocean" | "fiery ocean" =>
                Some(ThemeKind::FieryOcean),
            "flexoki-light" | "flexokilight" | "flexoki_light" | "flexoki light" =>
                Some(ThemeKind::FlexokiLight),
            "glow" =>
                Some(ThemeKind::Glow),
            "hackerman" =>
                Some(ThemeKind::Hackerman),
            "lumon" =>
                Some(ThemeKind::Lumon),
            "lupine" =>
                Some(ThemeKind::Lupine),
            "matte-black" | "matteblack" | "matte_black" | "matte black" =>
                Some(ThemeKind::MatteBlack),
            "monochrome-light" | "monochromelight" | "monochrome_light" | "monochrome light" =>
                Some(ThemeKind::MonochromeLight),
            "night-lagoon" | "nightlagoon" | "night_lagoon" | "night lagoon" =>
                Some(ThemeKind::NightLagoon),
            "ristretto" =>
                Some(ThemeKind::Ristretto),
            "solitude" =>
                Some(ThemeKind::Solitude),
            "sunset" =>
                Some(ThemeKind::Sunset),
            "vantablack" =>
                Some(ThemeKind::Vantablack),
            "vice-city" | "vicecity" | "vice_city" | "vice city" =>
                Some(ThemeKind::ViceCity),
            "void" =>
                Some(ThemeKind::Void),
            "macos-dark" | "macosdark" | "macos_dark" | "macos dark" | "macos" =>
                Some(ThemeKind::MacosDark),
            "stark" | "ironman" | "iron-man" | "iron_man" => Some(ThemeKind::Stark),
            "arcane" | "magic" => Some(ThemeKind::Arcane),
            "arcane-bloodmoon" | "arcane_bloodmoon" | "arcane bloodmoon" | "bloodmoon" => Some(ThemeKind::ArcaneBloodmoon),
            "arcane-verdant" | "arcane_verdant" | "arcane verdant" | "verdant" => Some(ThemeKind::ArcaneVerdant),
            "arcane-moonsteel" | "arcane_moonsteel" | "arcane moonsteel" | "moonsteel" => Some(ThemeKind::ArcaneMoonsteel),
            "neon" | "cyberpunk" => Some(ThemeKind::Neon),
            "neon-violet" | "neon_violet" | "neon violet" => Some(ThemeKind::NeonViolet),
            "eclipse" | "solar-slate" 
            // kshell's Eclipse variants: its other skies
            | "eclipse-blood-moon" | "eclipse-ring-of-fire" | "eclipse-aurora" | "eclipse-binary" | "eclipse-corona"
            | "eclipse blood moon" | "eclipse ring of fire" | "eclipse aurora" | "eclipse binary" | "eclipse corona"
            => Some(ThemeKind::Eclipse),
            "abyss" | "deep-sea" => Some(ThemeKind::Abyss),
            "forge" | "smithy" => Some(ThemeKind::Forge),
            "frost" | "aurora-night" => Some(ThemeKind::Frost),
            "phosphor" | "green-screen" | "crt" => Some(ThemeKind::Phosphor),
            "phosphor-ultraviolet" | "phosphor_ultraviolet" | "phosphor ultraviolet" | "ultraviolet" => Some(ThemeKind::PhosphorUltraviolet),
            "sakura" | "blossom" => Some(ThemeKind::Sakura),
            "tempest" | "storm" | "thunderstorm" => Some(ThemeKind::Tempest),
            "obsidian" | "volcanic-glass" => Some(ThemeKind::Obsidian),
            // kshell's Dusk variants are other skies, the same colours
            "dusk" | "evening" | "dusk-orbit" | "dusk-nebula" | "dusk-rings" | "dusk-lake"
            | "dusk orbit" | "dusk nebula" | "dusk rings" | "dusk lake" => Some(ThemeKind::Dusk),
            "chameleon" | "wallpaper" => Some(ThemeKind::Chameleon),
            _            => None,
        }
    }
}

// ── helper: shorthand for a plain fg colour (no bg, no modifier) ──
const fn fg(c: Color) -> Style {
    Style::new().fg(c)
}
const fn fg_bold(c: Color) -> Style {
    Style::new().fg(c).add_modifier(Modifier::BOLD)
}
const fn fg_italic(c: Color) -> Style {
    Style::new().fg(c).add_modifier(Modifier::ITALIC)
}

// ── theme definitions ────────────────────────────────────────────

fn default() -> Theme {
    // VS Code Dark+ inspired: dark gray bg, blue keywords, warm strings
    Theme {
        fg:            Color::Rgb(0xd4, 0xd4, 0xd4),
        bg:            Color::Rgb(0x28, 0x28, 0x28),
        selection_bg:  Color::Rgb(0x3c, 0x3c, 0x3c),
        line_number:   Style::new().fg(Color::Rgb(0x6e, 0x6e, 0x6e)),
        tilde:         Style::new().fg(Color::Rgb(0x6e, 0x6e, 0x6e)),
        status_bg:     Color::Rgb(0x1e, 0x1e, 0x1e),
        status_fg:     Color::Rgb(0xd4, 0xd4, 0xd4),
        border:        Color::Rgb(0x6b, 0x8a, 0xa8),
        keyword:       fg(Color::Rgb(0x56, 0x9c, 0xd6)),  // blue
        builtin:       fg(Color::Rgb(0x4e, 0xc9, 0xb0)),  // teal
        rstype:        fg(Color::Rgb(0x4e, 0xc9, 0xb0)),  // teal
        function:      fg(Color::Rgb(0xdc, 0xdc, 0xaa)),  // yellow
        lifetime:      fg(Color::Rgb(0x4e, 0xc9, 0xb0)),
        string:        fg(Color::Rgb(0xce, 0x91, 0x78)),  // orange
        fstring_prefix:fg_bold(Color::Rgb(0xce, 0x91, 0x78)),
        comment:       fg(Color::Rgb(0x6a, 0x99, 0x56)),  // green
        number:        fg(Color::Rgb(0xb5, 0xce, 0xa8)),  // light green
        constant:      fg(Color::Rgb(0x4f, 0xc1, 0xff)),  // light blue
        decorator:     fg(Color::Rgb(0xdc, 0xdc, 0xaa)),
        property:      fg(Color::Rgb(0x9c, 0xdc, 0xfe)),  // VS Code property blue
        operator:      fg(Color::Rgb(0xd4, 0xd4, 0xd4)),
        punctuation:   fg(Color::Rgb(0xd4, 0xd4, 0xd4)),
    }
}

fn mono() -> Theme {
    // Monochrome: pure grayscale — no hue at all.  Because colour can't
    // separate tokens, the palette leans on two extra signals: a
    // lightness ramp (dim comments → bright keywords) and font style
    // (italic strings / lifetimes / decorators, bold keywords / types /
    // constants).  Every pair of token styles differs in shade *or*
    // modifier so syntax stays readable even in terminals without
    // italic support.
    Theme {
        fg:            Color::Rgb(0xc4, 0xc4, 0xc4),
        bg:            Color::Rgb(0x16, 0x16, 0x16),
        selection_bg:  Color::Rgb(0x36, 0x36, 0x36),
        line_number:   Style::new().fg(Color::Rgb(0x58, 0x58, 0x58)),
        tilde:         Style::new().fg(Color::Rgb(0x2e, 0x2e, 0x2e)),
        status_bg:     Color::Rgb(0x0d, 0x0d, 0x0d),
        status_fg:     Color::Rgb(0xe6, 0xe6, 0xe6),
        border:        Color::Rgb(0x6e, 0x6e, 0x6e),
        keyword:       fg_bold(Color::Rgb(0xff, 0xff, 0xff)),   // brightest, bold
        builtin:       fg(Color::Rgb(0xbc, 0xbc, 0xbc)),
        rstype:        fg_bold(Color::Rgb(0xd8, 0xd8, 0xd8)),   // light, bold
        function:      fg(Color::Rgb(0xf4, 0xf4, 0xf4)),        // near-white
        lifetime:      fg_italic(Color::Rgb(0x9c, 0x9c, 0x9c)),
        string:        fg_italic(Color::Rgb(0xe0, 0xe0, 0xe0)), // light, italic
        fstring_prefix:fg_bold(Color::Rgb(0xe0, 0xe0, 0xe0)),
        comment:       fg_italic(Color::Rgb(0x5c, 0x5c, 0x5c)), // dimmest, italic
        number:        fg(Color::Rgb(0xce, 0xce, 0xce)),
        constant:      fg_bold(Color::Rgb(0xec, 0xec, 0xec)),
        decorator:     fg_italic(Color::Rgb(0xd8, 0xd8, 0xd8)),
        property:      fg(Color::Rgb(0xb0, 0xb0, 0xb0)),
        operator:      fg(Color::Rgb(0x8e, 0x8e, 0x8e)),
        punctuation:   fg(Color::Rgb(0x76, 0x76, 0x76)),
    }
}

fn monokai() -> Theme {
    // Monokai: dark charcoal bg, bright pastels, clean
    Theme {
        fg:            Color::Rgb(0xf8, 0xf8, 0xf2),
        bg:            Color::Rgb(0x27, 0x28, 0x22),
        selection_bg:  Color::Rgb(0x49, 0x48, 0x3e),
        line_number:   Style::new().fg(Color::Rgb(0x90, 0x90, 0x80)),
        tilde:         Style::new().fg(Color::Rgb(0x3e, 0x3d, 0x32)),
        status_bg:     Color::Rgb(0x3e, 0x3d, 0x32),
        status_fg:     Color::Rgb(0xf8, 0xf8, 0xf2),
        border:        Color::Rgb(0x8a, 0x85, 0x70),
        keyword:       fg(Color::Rgb(0xf9, 0x26, 0x72)),  // hot pink
        builtin:       fg(Color::Rgb(0xae, 0x81, 0xff)),  // purple
        rstype:        fg(Color::Rgb(0x66, 0xd9, 0xef)),  // cyan
        function:      fg(Color::Rgb(0xa6, 0xe2, 0x2e)),  // lime green
        lifetime:      fg(Color::Rgb(0x66, 0xd9, 0xef)),  // cyan
        string:        fg(Color::Rgb(0xe6, 0xdb, 0x74)),  // warm yellow
        fstring_prefix:fg_bold(Color::Rgb(0xe6, 0xdb, 0x74)),
        comment:       fg(Color::Rgb(0x75, 0x71, 0x5e)),
        number:        fg(Color::Rgb(0xae, 0x81, 0xff)),  // purple
        constant:      fg(Color::Rgb(0xae, 0x81, 0xff)),  // purple
        decorator:     fg(Color::Rgb(0xa6, 0xe2, 0x2e)),  // green
        property:      fg(Color::Rgb(0xf8, 0xf8, 0xf2)),
        operator:      fg(Color::Rgb(0xf9, 0x26, 0x72)),  // pink
        punctuation:   fg(Color::Rgb(0xf8, 0xf8, 0xf2)),
    }
}

fn solarized() -> Theme {
    // Solarized Light: low-contrast, warm/cool balanced
    Theme {
        fg:            Color::Rgb(0x65, 0x7b, 0x83),
        bg:            Color::Rgb(0xfd, 0xf6, 0xe3),
        selection_bg:  Color::Rgb(0xee, 0xe8, 0xd5),
        line_number:   Style::new().fg(Color::Rgb(0x93, 0xa1, 0xa1)),
        tilde:         Style::new().fg(Color::Rgb(0x93, 0xa1, 0xa1)),
        status_bg:     Color::Rgb(0x07, 0x36, 0x42),
        status_fg:     Color::Rgb(0xfd, 0xf6, 0xe3),
        border:        Color::Rgb(0x97, 0xa8, 0xaa),
        keyword:       fg(Color::Rgb(0x85, 0x99, 0x00)),  // green
        builtin:       fg(Color::Rgb(0x26, 0x8b, 0xd2)),  // blue
        rstype:        fg(Color::Rgb(0xb5, 0x89, 0x00)),  // yellow
        function:      fg(Color::Rgb(0x26, 0x8b, 0xd2)),  // blue
        lifetime:      fg(Color::Rgb(0x2a, 0xa1, 0x98)),  // cyan
        string:        fg(Color::Rgb(0x2a, 0xa1, 0x98)),  // cyan
        fstring_prefix:fg_bold(Color::Rgb(0x2a, 0xa1, 0x98)),
        comment:       fg(Color::Rgb(0x93, 0xa1, 0xa1)),
        number:        fg(Color::Rgb(0xd3, 0x36, 0x82)),  // magenta
        constant:      fg(Color::Rgb(0x2a, 0xa1, 0x98)),  // cyan
        decorator:     fg(Color::Rgb(0x6c, 0x71, 0xc4)),  // violet
        property:      fg(Color::Rgb(0x58, 0x6e, 0x75)),
        operator:      fg(Color::Rgb(0x58, 0x6e, 0x75)),
        punctuation:   fg(Color::Rgb(0x65, 0x7b, 0x83)),
    }
}

fn nord() -> Theme {
    // Nord: arctic, bluish with high readability
    Theme {
        fg:            Color::Rgb(0xd8, 0xde, 0xe9),
        bg:            Color::Rgb(0x2e, 0x34, 0x40),
        selection_bg:  Color::Rgb(0x43, 0x4c, 0x5e),
        line_number:   Style::new().fg(Color::Rgb(0x4c, 0x56, 0x6a)),
        tilde:         Style::new().fg(Color::Rgb(0x4c, 0x56, 0x6a)),
        status_bg:     Color::Rgb(0x3b, 0x42, 0x52),
        status_fg:     Color::Rgb(0xd8, 0xde, 0xe9),
        border:        Color::Rgb(0x6a, 0x78, 0x91),
        keyword:       fg(Color::Rgb(0x81, 0xa1, 0xc1)),  // blue
        builtin:       fg(Color::Rgb(0x88, 0xc0, 0xd0)),  // light blue
        rstype:        fg(Color::Rgb(0xeb, 0xcb, 0x8b)),  // yellow
        function:      fg(Color::Rgb(0x88, 0xc0, 0xd0)),  // light blue
        lifetime:      fg(Color::Rgb(0x88, 0xc0, 0xd0)),
        string:        fg(Color::Rgb(0xa3, 0xbe, 0x8c)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0xa3, 0xbe, 0x8c)),
        comment:       fg(Color::Rgb(0x61, 0x6e, 0x88)),
        number:        fg(Color::Rgb(0xb4, 0x8e, 0xad)),  // purple
        constant:      fg(Color::Rgb(0x88, 0xc0, 0xd0)),  // light blue
        decorator:     fg(Color::Rgb(0xd0, 0x87, 0x70)),  // orange
        property:      fg(Color::Rgb(0xd8, 0xde, 0xe9)),
        operator:      fg(Color::Rgb(0xd8, 0xde, 0xe9)),
        punctuation:   fg(Color::Rgb(0xd8, 0xde, 0xe9)),
    }
}

fn gruvbox() -> Theme {
    // Gruvbox: warm retro, yellow/green/pink accents
    Theme {
        fg:            Color::Rgb(0xeb, 0xdb, 0xb2),
        bg:            Color::Rgb(0x28, 0x28, 0x28),
        selection_bg:  Color::Rgb(0x50, 0x49, 0x45),
        line_number:   Style::new().fg(Color::Rgb(0x50, 0x49, 0x45)),
        tilde:         Style::new().fg(Color::Rgb(0x50, 0x49, 0x45)),
        status_bg:     Color::Rgb(0x50, 0x49, 0x45),
        status_fg:     Color::Rgb(0xeb, 0xdb, 0xb2),
        border:        Color::Rgb(0x92, 0x83, 0x74),
        keyword:       fg(Color::Rgb(0xfb, 0x49, 0x34)),  // red
        builtin:       fg(Color::Rgb(0x8e, 0xc0, 0x7c)),  // green
        rstype:        fg(Color::Rgb(0xfa, 0xbd, 0x2f)),  // yellow
        function:      fg(Color::Rgb(0x8e, 0xc0, 0x7c)),  // green
        lifetime:      fg(Color::Rgb(0x83, 0xa5, 0x98)),  // aqua
        string:        fg(Color::Rgb(0xb8, 0xbb, 0x26)),  // yellow-green
        fstring_prefix:fg_bold(Color::Rgb(0xb8, 0xbb, 0x26)),
        comment:       fg(Color::Rgb(0x92, 0x83, 0x74)),
        number:        fg(Color::Rgb(0xd3, 0x86, 0x9b)),  // magenta
        constant:      fg(Color::Rgb(0xd3, 0x86, 0x9b)),  // magenta
        decorator:     fg(Color::Rgb(0xfe, 0x80, 0x19)),  // orange
        property:      fg(Color::Rgb(0x83, 0xa5, 0x98)),  // aqua
        operator:      fg(Color::Rgb(0xfe, 0x80, 0x19)),  // orange
        punctuation:   fg(Color::Rgb(0xeb, 0xdb, 0xb2)),
    }
}

fn bi() -> Theme {
    // Deep midnight blue-purple bg, vibrant blue/purple/magenta text
    Theme {
        fg:            Color::Rgb(0xd4, 0xd8, 0xee),
        bg:            Color::Rgb(0x14, 0x11, 0x24),
        selection_bg:  Color::Rgb(0x2e, 0x28, 0x52),
        line_number:   Style::new().fg(Color::Rgb(0x5a, 0x52, 0x82)),
        tilde:         Style::new().fg(Color::Rgb(0x5a, 0x52, 0x82)),
        status_bg:     Color::Rgb(0x0e, 0x0c, 0x1a),
        status_fg:     Color::Rgb(0xc0, 0xa0, 0xf0),
        border:        Color::Rgb(0x7a, 0x6c, 0xc4),
        keyword:       fg(Color::Rgb(0xb0, 0x80, 0xf0)),  // bright purple
        builtin:       fg(Color::Rgb(0x68, 0xa8, 0xf8)),  // vivid blue
        rstype:        fg(Color::Rgb(0xf0, 0x80, 0xc0)),  // magenta
        function:      fg(Color::Rgb(0x68, 0xa8, 0xf8)),  // blue
        lifetime:      fg(Color::Rgb(0x88, 0xc8, 0xf8)),  // light blue
        string:        fg(Color::Rgb(0x90, 0xd0, 0xc0)),  // teal
        fstring_prefix:fg_bold(Color::Rgb(0x90, 0xd0, 0xc0)),
        comment:       fg(Color::Rgb(0x5a, 0x52, 0x82)),
        number:        fg(Color::Rgb(0xf0, 0xa0, 0xd0)),  // pink
        constant:      fg(Color::Rgb(0xf0, 0xa0, 0xd0)),  // pink
        decorator:     fg(Color::Rgb(0xb0, 0x80, 0xf0)),  // purple
        property:      fg(Color::Rgb(0x68, 0xa8, 0xf8)),  // blue
        operator:      fg(Color::Rgb(0xc0, 0xa0, 0xf0)),
        punctuation:   fg(Color::Rgb(0xd4, 0xd8, 0xee)),
    }
}

fn blue_lagoon() -> Theme {
    // Blue Lagoon (kayden's kitty theme): baby-blue accents, mint
    // strings, peach numbers on a deep blue-black base.
    Theme {
        fg:            Color::Rgb(0xe8, 0xf0, 0xf8),
        bg:            Color::Rgb(0x0e, 0x14, 0x19),
        selection_bg:  Color::Rgb(0x1a, 0x2a, 0x38),
        line_number:   Style::new().fg(Color::Rgb(0x55, 0x70, 0x8c)),
        tilde:         Style::new().fg(Color::Rgb(0x26, 0x38, 0x4a)),
        status_bg:     Color::Rgb(0x14, 0x1e, 0x28),
        status_fg:     Color::Rgb(0xe8, 0xf0, 0xf8),
        border:        Color::Rgb(0x5a, 0x86, 0xb4),
        keyword:       fg(Color::Rgb(0x6b, 0xa3, 0xff)),  // blue
        builtin:       fg(Color::Rgb(0x7e, 0xcf, 0xd4)),  // teal
        rstype:        fg(Color::Rgb(0x89, 0xcf, 0xf0)),  // baby blue
        function:      fg(Color::Rgb(0x8b, 0xba, 0xff)),  // light blue
        lifetime:      fg(Color::Rgb(0x7e, 0xcf, 0xd4)),
        string:        fg(Color::Rgb(0xa8, 0xe6, 0xcf)),  // mint
        fstring_prefix:fg_bold(Color::Rgb(0xa8, 0xe6, 0xcf)),
        comment:       fg(Color::Rgb(0x56, 0x71, 0x8c)),  // muted slate
        number:        fg(Color::Rgb(0xff, 0xd3, 0xb6)),  // peach
        constant:      fg(Color::Rgb(0xff, 0xd3, 0xb6)),  // peach
        decorator:     fg(Color::Rgb(0xc3, 0xae, 0xdb)),  // lavender
        property:      fg(Color::Rgb(0x89, 0xcf, 0xf0)),  // baby blue
        operator:      fg(Color::Rgb(0xb9, 0xca, 0xdb)),
        punctuation:   fg(Color::Rgb(0x8b, 0xa0, 0xb0)),
    }
}

fn catppuccin() -> Theme {
    // Catppuccin Mocha: warm pastels on deep purple-brown bg
    Theme {
        fg:            Color::Rgb(0xcd, 0xd6, 0xf4),  // text
        bg:            Color::Rgb(0x1e, 0x1e, 0x2e),  // base
        selection_bg:  Color::Rgb(0x45, 0x47, 0x5a),
        line_number:   Style::new().fg(Color::Rgb(0x6c, 0x70, 0x86)),  // overlay1
        tilde:         Style::new().fg(Color::Rgb(0x6c, 0x70, 0x86)),
        status_bg:     Color::Rgb(0x31, 0x32, 0x44),  // surface0
        status_fg:     Color::Rgb(0xcd, 0xd6, 0xf4),
        border:        Color::Rgb(0x6c, 0x70, 0x86),
        keyword:       fg(Color::Rgb(0xcb, 0xa6, 0xf7)),  // mauve
        builtin:       fg(Color::Rgb(0x89, 0xb4, 0xfa)),  // blue
        rstype:        fg(Color::Rgb(0xf9, 0xe2, 0xaf)),  // yellow
        function:      fg(Color::Rgb(0x89, 0xb4, 0xfa)),  // blue
        lifetime:      fg(Color::Rgb(0x94, 0xe2, 0xd5)),  // teal
        string:        fg(Color::Rgb(0xa6, 0xe3, 0xa1)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0xa6, 0xe3, 0xa1)),
        comment:       fg(Color::Rgb(0x6c, 0x70, 0x86)),  // overlay1
        number:        fg(Color::Rgb(0xfa, 0xb3, 0x87)),  // peach
        constant:      fg(Color::Rgb(0xfa, 0xb3, 0x87)),  // peach
        decorator:     fg(Color::Rgb(0xf3, 0x8b, 0xa8)),  // red
        property:      fg(Color::Rgb(0xb4, 0xbe, 0xfe)),  // lavender
        operator:      fg(Color::Rgb(0x89, 0xb4, 0xfa)),  // blue
        punctuation:   fg(Color::Rgb(0xcd, 0xd6, 0xf4)),
    }
}

fn tokyo_night() -> Theme {
    // Tokyo Night: deep blue-black bg, cyan/blue/purple accents
    Theme {
        fg:            Color::Rgb(0xc0, 0xca, 0xf5),  // text
        bg:            Color::Rgb(0x1a, 0x1b, 0x26),  // bg
        selection_bg:  Color::Rgb(0x36, 0x3b, 0x54),
        line_number:   Style::new().fg(Color::Rgb(0x56, 0x5f, 0x89)),  // comment
        tilde:         Style::new().fg(Color::Rgb(0x56, 0x5f, 0x89)),
        status_bg:     Color::Rgb(0x2a, 0x2e, 0x3d),  // surface0
        status_fg:     Color::Rgb(0xc0, 0xca, 0xf5),
        border:        Color::Rgb(0x56, 0x5f, 0x89),
        keyword:       fg(Color::Rgb(0xbb, 0x9a, 0xf7)),  // purple
        builtin:       fg(Color::Rgb(0x7d, 0xcf, 0xff)),  // cyan
        rstype:        fg(Color::Rgb(0x7a, 0xa2, 0xf7)),  // blue
        function:      fg(Color::Rgb(0x7a, 0xa2, 0xf7)),  // blue
        lifetime:      fg(Color::Rgb(0x7d, 0xcf, 0xff)),  // cyan
        string:        fg(Color::Rgb(0x9e, 0xce, 0x6a)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x9e, 0xce, 0x6a)),
        comment:       fg(Color::Rgb(0x56, 0x5f, 0x89)),
        number:        fg(Color::Rgb(0xff, 0x9e, 0x64)),  // orange
        constant:      fg(Color::Rgb(0xff, 0x9e, 0x64)),  // orange
        decorator:     fg(Color::Rgb(0xf7, 0x76, 0x8e)),  // red
        property:      fg(Color::Rgb(0x7a, 0xa2, 0xf7)),  // blue
        operator:      fg(Color::Rgb(0x7d, 0xcf, 0xff)),  // cyan
        punctuation:   fg(Color::Rgb(0xc0, 0xca, 0xf5)),
    }
}

fn amber() -> Theme {
    // Amber Amethyst: deep purple base, purple accents, amber highlights
    Theme {
        fg:            Color::Rgb(0xe2, 0xe8, 0xf0),  // white
        bg:            Color::Rgb(0x1e, 0x1a, 0x2e),  // deep purple
        selection_bg:  Color::Rgb(0xa8, 0x55, 0xf7),  // purple
        line_number:   Style::new().fg(Color::Rgb(0x88, 0x80, 0xa0)),
        tilde:         Style::new().fg(Color::Rgb(0x88, 0x80, 0xa0)),
        status_bg:     Color::Rgb(0x2a, 0x24, 0x40),  // darker purple
        status_fg:     Color::Rgb(0xfb, 0xbf, 0x24),  // amber
        border:        Color::Rgb(0x6d, 0x5b, 0x99),
        keyword:       fg(Color::Rgb(0xa8, 0x55, 0xf7)),  // purple
        builtin:       fg(Color::Rgb(0x81, 0x8c, 0xf8)),  // blue
        rstype:        fg(Color::Rgb(0x22, 0xd3, 0xee)),  // cyan
        function:      fg(Color::Rgb(0x81, 0x8c, 0xf8)),  // blue
        lifetime:      fg(Color::Rgb(0x22, 0xd3, 0xee)),  // cyan
        string:        fg(Color::Rgb(0x34, 0xd3, 0x99)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x34, 0xd3, 0x99)),
        comment:       fg(Color::Rgb(0x88, 0x80, 0xa0)),
        number:        fg(Color::Rgb(0xfb, 0xbf, 0x24)),  // amber
        constant:      fg(Color::Rgb(0xfb, 0xbf, 0x24)),  // amber
        decorator:     fg(Color::Rgb(0xa8, 0x55, 0xf7)),  // purple
        property:      fg(Color::Rgb(0x81, 0x8c, 0xf8)),  // blue
        operator:      fg(Color::Rgb(0xe2, 0xe8, 0xf0)),
        punctuation:   fg(Color::Rgb(0xe2, 0xe8, 0xf0)),
    }
}

fn dracula() -> Theme {
    Theme {
        fg:            Color::Rgb(0xf8, 0xf8, 0xf2),
        bg:            Color::Rgb(0x28, 0x2a, 0x36),
        selection_bg:  Color::Rgb(0x44, 0x47, 0x5a),
        line_number:   Style::new().fg(Color::Rgb(0x62, 0x72, 0xa4)),
        tilde:         Style::new().fg(Color::Rgb(0x62, 0x72, 0xa4)),
        status_bg:     Color::Rgb(0x62, 0x72, 0xa4),
        status_fg:     Color::Rgb(0xf8, 0xf8, 0xf2),
        border:        Color::Rgb(0x62, 0x72, 0xa4),
        keyword:       fg(Color::Rgb(0xff, 0x79, 0xc6)),  // pink
        builtin:       fg(Color::Rgb(0x8b, 0xe9, 0xfd)),  // cyan
        rstype:        fg(Color::Rgb(0x8b, 0xe9, 0xfd)),  // cyan
        function:      fg(Color::Rgb(0x50, 0xfa, 0x7b)),  // green
        lifetime:      fg(Color::Rgb(0x8b, 0xe9, 0xfd)),
        string:        fg(Color::Rgb(0xf1, 0xfa, 0x8c)),  // yellow
        fstring_prefix:fg_bold(Color::Rgb(0xf1, 0xfa, 0x8c)),
        comment:       fg(Color::Rgb(0x62, 0x72, 0xa4)),
        number:        fg(Color::Rgb(0xbd, 0x93, 0xf9)),  // purple
        constant:      fg(Color::Rgb(0xbd, 0x93, 0xf9)),  // purple
        decorator:     fg(Color::Rgb(0xff, 0x79, 0xc6)),  // pink
        property:      fg(Color::Rgb(0x8b, 0xe9, 0xfd)),  // cyan
        operator:      fg(Color::Rgb(0xff, 0x79, 0xc6)),  // pink
        punctuation:   fg(Color::Rgb(0xf8, 0xf8, 0xf2)),
    }
}

fn one_dark() -> Theme {
    Theme {
        fg:            Color::Rgb(0xab, 0xb2, 0xbf),
        bg:            Color::Rgb(0x28, 0x2c, 0x34),
        selection_bg:  Color::Rgb(0x3e, 0x44, 0x51),
        line_number:   Style::new().fg(Color::Rgb(0x5c, 0x63, 0x70)),
        tilde:         Style::new().fg(Color::Rgb(0x5c, 0x63, 0x70)),
        status_bg:     Color::Rgb(0x28, 0x2c, 0x34),
        status_fg:     Color::Rgb(0xab, 0xb2, 0xbf),
        border:        Color::Rgb(0x5c, 0x63, 0x70),
        keyword:       fg(Color::Rgb(0xc6, 0x78, 0xdd)),  // purple
        builtin:       fg(Color::Rgb(0x61, 0xaf, 0xef)),  // blue
        rstype:        fg(Color::Rgb(0xe5, 0xc0, 0x7b)),  // yellow
        function:      fg(Color::Rgb(0x61, 0xaf, 0xef)),  // blue
        lifetime:      fg(Color::Rgb(0x56, 0xb6, 0xc2)),  // cyan
        string:        fg(Color::Rgb(0x98, 0xc3, 0x79)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x98, 0xc3, 0x79)),
        comment:       fg(Color::Rgb(0x5c, 0x63, 0x70)),
        number:        fg(Color::Rgb(0xd1, 0x9a, 0x66)),  // orange
        constant:      fg(Color::Rgb(0xd1, 0x9a, 0x66)),  // orange
        decorator:     fg(Color::Rgb(0xe5, 0xc0, 0x7b)),  // yellow
        property:      fg(Color::Rgb(0xe0, 0x6c, 0x75)),  // red
        operator:      fg(Color::Rgb(0x56, 0xb6, 0xc2)),  // cyan
        punctuation:   fg(Color::Rgb(0xab, 0xb2, 0xbf)),
    }
}

fn everforest() -> Theme {
    Theme {
        fg:            Color::Rgb(0xd3, 0xc6, 0xaa),
        bg:            Color::Rgb(0x2d, 0x35, 0x3b),
        selection_bg:  Color::Rgb(0x38, 0x41, 0x48),
        line_number:   Style::new().fg(Color::Rgb(0x7d, 0x83, 0x79)),
        tilde:         Style::new().fg(Color::Rgb(0x7d, 0x83, 0x79)),
        status_bg:     Color::Rgb(0x38, 0x41, 0x48),
        status_fg:     Color::Rgb(0xd3, 0xc6, 0xaa),
        border:        Color::Rgb(0x7d, 0x83, 0x79),
        keyword:       fg(Color::Rgb(0xe6, 0x7e, 0x80)),  // red
        builtin:       fg(Color::Rgb(0x7f, 0xbb, 0xb3)),  // teal
        rstype:        fg(Color::Rgb(0xd6, 0x99, 0x9c)),  // pink-red
        function:      fg(Color::Rgb(0xa7, 0xc0, 0x80)),  // green
        lifetime:      fg(Color::Rgb(0x7f, 0xbb, 0xb3)),  // teal
        string:        fg(Color::Rgb(0xa7, 0xc0, 0x80)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0xa7, 0xc0, 0x80)),
        comment:       fg(Color::Rgb(0x7d, 0x83, 0x79)),
        number:        fg(Color::Rgb(0xdf, 0xb8, 0x69)),  // yellow
        constant:      fg(Color::Rgb(0xdf, 0xb8, 0x69)),  // yellow
        decorator:     fg(Color::Rgb(0xe6, 0x98, 0x75)),  // orange
        property:      fg(Color::Rgb(0xd3, 0xc6, 0xaa)),
        operator:      fg(Color::Rgb(0xd3, 0xc6, 0xaa)),
        punctuation:   fg(Color::Rgb(0xd3, 0xc6, 0xaa)),
    }
}

fn rose_pine() -> Theme {
    Theme {
        fg:            Color::Rgb(0xe0, 0xde, 0xf4),
        bg:            Color::Rgb(0x19, 0x17, 0x24),
        selection_bg:  Color::Rgb(0x26, 0x23, 0x33),
        line_number:   Style::new().fg(Color::Rgb(0x6f, 0x6a, 0x85)),
        tilde:         Style::new().fg(Color::Rgb(0x6f, 0x6a, 0x85)),
        status_bg:     Color::Rgb(0x26, 0x23, 0x33),
        status_fg:     Color::Rgb(0xe0, 0xde, 0xf4),
        border:        Color::Rgb(0x6f, 0x6a, 0x85),
        keyword:       fg(Color::Rgb(0xc4, 0xa7, 0xe7)),  // iris
        builtin:       fg(Color::Rgb(0x9c, 0xcf, 0xd8)),  // foam
        rstype:        fg(Color::Rgb(0xeb, 0xbc, 0xba)),  // rose
        function:      fg(Color::Rgb(0xea, 0x9a, 0x97)),  // rose
        lifetime:      fg(Color::Rgb(0x9c, 0xcf, 0xd8)),  // foam
        string:        fg(Color::Rgb(0x9c, 0xcf, 0xd8)),  // foam
        fstring_prefix:fg_bold(Color::Rgb(0x9c, 0xcf, 0xd8)),
        comment:       fg(Color::Rgb(0x6f, 0x6a, 0x85)),
        number:        fg(Color::Rgb(0xea, 0x9a, 0x97)),  // rose
        constant:      fg(Color::Rgb(0xeb, 0x6f, 0x92)),  // love
        decorator:     fg(Color::Rgb(0xc4, 0xa7, 0xe7)),  // iris
        property:      fg(Color::Rgb(0xf6, 0xc1, 0x77)),  // gold
        operator:      fg(Color::Rgb(0x90, 0x8c, 0xaa)),
        punctuation:   fg(Color::Rgb(0xe0, 0xde, 0xf4)),
    }
}

fn oxocarbon() -> Theme {
    Theme {
        fg:            Color::Rgb(0xd2, 0xd1, 0xd2),
        bg:            Color::Rgb(0x16, 0x16, 0x16),
        selection_bg:  Color::Rgb(0x26, 0x26, 0x26),
        line_number:   Style::new().fg(Color::Rgb(0x52, 0x52, 0x52)),
        tilde:         Style::new().fg(Color::Rgb(0x52, 0x52, 0x52)),
        status_bg:     Color::Rgb(0x26, 0x26, 0x26),
        status_fg:     Color::Rgb(0xd2, 0xd1, 0xd2),
        border:        Color::Rgb(0x52, 0x52, 0x52),
        keyword:       fg(Color::Rgb(0xbe, 0x95, 0xff)),  // purple
        builtin:       fg(Color::Rgb(0x33, 0xb0, 0xff)),  // blue
        rstype:        fg(Color::Rgb(0x08, 0xbd, 0xae)),  // teal
        function:      fg(Color::Rgb(0xbe, 0x95, 0xff)),  // purple
        lifetime:      fg(Color::Rgb(0x33, 0xb0, 0xff)),
        string:        fg(Color::Rgb(0x42, 0xbe, 0xa6)),  // teal
        fstring_prefix:fg_bold(Color::Rgb(0x42, 0xbe, 0xa6)),
        comment:       fg(Color::Rgb(0x52, 0x52, 0x52)),
        number:        fg(Color::Rgb(0xff, 0x7e, 0xb6)),  // pink
        constant:      fg(Color::Rgb(0xff, 0x7e, 0xb6)),  // pink
        decorator:     fg(Color::Rgb(0xbe, 0x95, 0xff)),  // purple
        property:      fg(Color::Rgb(0x33, 0xb0, 0xff)),  // blue
        operator:      fg(Color::Rgb(0xbe, 0x95, 0xff)),  // purple
        punctuation:   fg(Color::Rgb(0xd2, 0xd1, 0xd2)),
    }
}

fn ayu() -> Theme {
    Theme {
        fg:            Color::Rgb(0xbf, 0xba, 0xae),
        bg:            Color::Rgb(0x10, 0x10, 0x12),
        selection_bg:  Color::Rgb(0x19, 0x19, 0x1c),
        line_number:   Style::new().fg(Color::Rgb(0x6a, 0x67, 0x5f)),
        tilde:         Style::new().fg(Color::Rgb(0x6a, 0x67, 0x5f)),
        status_bg:     Color::Rgb(0x19, 0x19, 0x1c),
        status_fg:     Color::Rgb(0xbf, 0xba, 0xae),
        border:        Color::Rgb(0x6a, 0x67, 0x5f),
        keyword:       fg(Color::Rgb(0xff, 0x8d, 0x52)),  // orange
        builtin:       fg(Color::Rgb(0x73, 0xb6, 0xd1)),  // blue
        rstype:        fg(Color::Rgb(0xff, 0xc6, 0x6d)),  // yellow
        function:      fg(Color::Rgb(0xff, 0xc6, 0x6d)),  // yellow
        lifetime:      fg(Color::Rgb(0x73, 0xb6, 0xd1)),
        string:        fg(Color::Rgb(0xa6, 0xd2, 0x70)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0xa6, 0xd2, 0x70)),
        comment:       fg(Color::Rgb(0x6a, 0x67, 0x5f)),
        number:        fg(Color::Rgb(0xd2, 0xaf, 0x73)),  // orange-yellow
        constant:      fg(Color::Rgb(0xd2, 0xaf, 0x73)),
        decorator:     fg(Color::Rgb(0xff, 0xb5, 0x6a)),  // orange
        property:      fg(Color::Rgb(0xbf, 0xba, 0xae)),
        operator:      fg(Color::Rgb(0xed, 0x93, 0x66)),  // orange
        punctuation:   fg(Color::Rgb(0xbf, 0xba, 0xae)),
    }
}

fn kanagawa() -> Theme {
    Theme {
        fg:            Color::Rgb(0xcd, 0xd0, 0xbe),
        bg:            Color::Rgb(0x1d, 0x20, 0x27),
        selection_bg:  Color::Rgb(0x25, 0x28, 0x2f),
        line_number:   Style::new().fg(Color::Rgb(0x53, 0x56, 0x5a)),
        tilde:         Style::new().fg(Color::Rgb(0x53, 0x56, 0x5a)),
        status_bg:     Color::Rgb(0x25, 0x28, 0x2f),
        status_fg:     Color::Rgb(0xcd, 0xd0, 0xbe),
        border:        Color::Rgb(0x53, 0x56, 0x5a),
        keyword:       fg(Color::Rgb(0xcb, 0x94, 0x8f)),  // red
        builtin:       fg(Color::Rgb(0x8e, 0xa6, 0xb0)),  // blue
        rstype:        fg(Color::Rgb(0xe6, 0xb4, 0x80)),  // yellow
        function:      fg(Color::Rgb(0xe5, 0xc0, 0x80)),  // yellow
        lifetime:      fg(Color::Rgb(0x8e, 0xa6, 0xb0)),
        string:        fg(Color::Rgb(0x98, 0xbb, 0x79)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x98, 0xbb, 0x79)),
        comment:       fg(Color::Rgb(0x53, 0x56, 0x5a)),
        number:        fg(Color::Rgb(0xdc, 0x9e, 0x80)),  // orange
        constant:      fg(Color::Rgb(0xdc, 0x9e, 0x80)),  // orange
        decorator:     fg(Color::Rgb(0xc7, 0x92, 0x8e)),  // red
        property:      fg(Color::Rgb(0xe6, 0xb4, 0x80)),  // yellow
        operator:      fg(Color::Rgb(0x8e, 0xa6, 0xb0)),  // blue
        punctuation:   fg(Color::Rgb(0xcd, 0xd0, 0xbe)),
    }
}

fn palenight() -> Theme {
    // Material Palenight
    Theme {
        fg:            Color::Rgb(0xbf, 0xc7, 0xd5),
        bg:            Color::Rgb(0x29, 0x2d, 0x3e),
        selection_bg:  Color::Rgb(0x3e, 0x43, 0x57),
        line_number:   Style::new().fg(Color::Rgb(0x67, 0x6e, 0x95)),
        tilde:         Style::new().fg(Color::Rgb(0x67, 0x6e, 0x95)),
        status_bg:     Color::Rgb(0x1e, 0x21, 0x30),
        status_fg:     Color::Rgb(0xbf, 0xc7, 0xd5),
        border:        Color::Rgb(0x67, 0x6e, 0x95),
        keyword:       fg(Color::Rgb(0xc7, 0x92, 0xea)),  // purple
        builtin:       fg(Color::Rgb(0x82, 0xaa, 0xff)),  // blue
        rstype:        fg(Color::Rgb(0xff, 0xcb, 0x6b)),  // yellow
        function:      fg(Color::Rgb(0x82, 0xaa, 0xff)),  // blue
        lifetime:      fg(Color::Rgb(0x89, 0xdd, 0xff)),  // cyan
        string:        fg(Color::Rgb(0xc3, 0xe8, 0x8d)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0xc3, 0xe8, 0x8d)),
        comment:       fg(Color::Rgb(0x67, 0x6e, 0x95)),
        number:        fg(Color::Rgb(0xf7, 0x8c, 0x6c)),  // orange
        constant:      fg(Color::Rgb(0xf7, 0x8c, 0x6c)),  // orange
        decorator:     fg(Color::Rgb(0xc7, 0x92, 0xea)),  // purple
        property:      fg(Color::Rgb(0x82, 0xaa, 0xff)),  // blue
        operator:      fg(Color::Rgb(0x89, 0xdd, 0xff)),  // cyan
        punctuation:   fg(Color::Rgb(0xbf, 0xc7, 0xd5)),
    }
}

fn dark_plus() -> Theme {
    // VS Code Dark+ default
    Theme {
        fg:            Color::Rgb(0xd4, 0xd4, 0xd4),
        bg:            Color::Rgb(0x1e, 0x1e, 0x1e),
        selection_bg:  Color::Rgb(0x26, 0x4f, 0x78),
        line_number:   Style::new().fg(Color::Rgb(0x85, 0x85, 0x85)),
        tilde:         Style::new().fg(Color::Rgb(0x6a, 0x6a, 0x6a)),
        status_bg:     Color::Rgb(0x00, 0x73, 0x3e),
        status_fg:     Color::Rgb(0xff, 0xff, 0xff),
        border:        Color::Rgb(0x60, 0x60, 0x60),
        keyword:       fg(Color::Rgb(0x56, 0x9c, 0xd6)),  // blue
        builtin:       fg(Color::Rgb(0xdc, 0xdc, 0xaa)),  // yellow
        rstype:        fg(Color::Rgb(0x4e, 0xc9, 0xb0)),  // teal
        function:      fg(Color::Rgb(0xdc, 0xdc, 0xaa)),  // yellow
        lifetime:      fg(Color::Rgb(0x4e, 0xc9, 0xb0)),
        string:        fg(Color::Rgb(0xce, 0x91, 0x78)),  // orange
        fstring_prefix:fg_bold(Color::Rgb(0xce, 0x91, 0x78)),
        comment:       fg(Color::Rgb(0x6a, 0x99, 0x56)),  // green
        number:        fg(Color::Rgb(0xb5, 0xce, 0xa8)),  // light green
        constant:      fg(Color::Rgb(0x4f, 0xc1, 0xff)),  // light blue
        decorator:     fg(Color::Rgb(0xdc, 0xdc, 0xaa)),
        property:      fg(Color::Rgb(0x9c, 0xdc, 0xfe)),  // light blue
        operator:      fg(Color::Rgb(0xd4, 0xd4, 0xd4)),
        punctuation:   fg(Color::Rgb(0xd4, 0xd4, 0xd4)),
    }
}

fn moonlight() -> Theme {
    Theme {
        fg:            Color::Rgb(0xc8, 0xd3, 0xf5),
        bg:            Color::Rgb(0x22, 0x24, 0x36),
        selection_bg:  Color::Rgb(0x36, 0x38, 0x4e),
        line_number:   Style::new().fg(Color::Rgb(0x63, 0x65, 0x7e)),
        tilde:         Style::new().fg(Color::Rgb(0x63, 0x65, 0x7e)),
        status_bg:     Color::Rgb(0x19, 0x1a, 0x2a),
        status_fg:     Color::Rgb(0xc8, 0xd3, 0xf5),
        border:        Color::Rgb(0x63, 0x65, 0x7e),
        keyword:       fg(Color::Rgb(0xc7, 0x90, 0xe8)),  // purple
        builtin:       fg(Color::Rgb(0x82, 0xaa, 0xff)),  // blue
        rstype:        fg(Color::Rgb(0xff, 0xcc, 0x66)),  // yellow
        function:      fg(Color::Rgb(0x82, 0xaa, 0xff)),  // blue
        lifetime:      fg(Color::Rgb(0x86, 0xe1, 0xfc)),  // cyan
        string:        fg(Color::Rgb(0xc3, 0xe8, 0x8d)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0xc3, 0xe8, 0x8d)),
        comment:       fg(Color::Rgb(0x63, 0x65, 0x7e)),
        number:        fg(Color::Rgb(0xff, 0x96, 0x6c)),  // orange
        constant:      fg(Color::Rgb(0xff, 0x96, 0x6c)),  // orange
        decorator:     fg(Color::Rgb(0xc7, 0x90, 0xe8)),  // purple
        property:      fg(Color::Rgb(0x82, 0xaa, 0xff)),  // blue
        operator:      fg(Color::Rgb(0x86, 0xe1, 0xfc)),  // cyan
        punctuation:   fg(Color::Rgb(0xc8, 0xd3, 0xf5)),
    }
}

// ── osaka jade ───────────────────────────────────────────────────
//
// Canonical palette from Omarchy's osaka-jade theme (and the
// st-eez/osaka-jade.nvim port): jade/teal accents on near-black,
// warm paper text, muted green comments.

fn osaka_jade() -> Theme {
    // Named palette from the upstream theme, for reference:
    // bg #111C18 · fg #C1C497 · black #23372B · red #FF5345
    // green #549E6A · dark-green #459451 · jade #509475
    // magenta #D2689C · cyan #2DD5B7 · white #F6F5DD
    // bright_*: #53685B #DB9F9C #63B07A #E5C736 #ACD4CF #75BBB3
    //           #8CD3CB #9EEBB3 · bg1 #1A2520 · bg3 #2A3530
    Theme {
        fg:            Color::Rgb(0xc1, 0xc4, 0x97),  // paper
        bg:            Color::Rgb(0x11, 0x1c, 0x18),
        selection_bg:  Color::Rgb(0x23, 0x37, 0x2b),  // selection
        line_number:   Style::new().fg(Color::Rgb(0x53, 0x68, 0x5b)),
        tilde:         Style::new().fg(Color::Rgb(0x23, 0x37, 0x2b)),
        status_bg:     Color::Rgb(0x1a, 0x25, 0x20),  // bg1
        status_fg:     Color::Rgb(0xc1, 0xc4, 0x97),
        border:        Color::Rgb(0x53, 0x68, 0x5b),
        keyword:       fg(Color::Rgb(0x2d, 0xd5, 0xb7)),  // cyan
        builtin:       fg(Color::Rgb(0x2d, 0xd5, 0xb7)),  // builtin fns
        rstype:        fg(Color::Rgb(0xe5, 0xc7, 0x36)),  // bright yellow
        function:      fg(Color::Rgb(0x50, 0x94, 0x75)),  // jade
        lifetime:      fg(Color::Rgb(0xac, 0xd4, 0xcf)),  // bright blue
        string:        fg(Color::Rgb(0x54, 0x9e, 0x6a)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x54, 0x9e, 0x6a)),
        comment:       fg_italic(Color::Rgb(0x53, 0x68, 0x5b)),
        number:        fg(Color::Rgb(0xd2, 0x68, 0x9c)),  // magenta
        constant:      fg(Color::Rgb(0x75, 0xbb, 0xb3)),  // bright magenta
        decorator:     fg(Color::Rgb(0x8c, 0xd3, 0xcb)),  // bright cyan
        property:      fg(Color::Rgb(0x8c, 0xd3, 0xcb)),
        operator:      fg(Color::Rgb(0x2d, 0xd5, 0xb7)),  // cyan
        punctuation:   fg(Color::Rgb(0xc1, 0xc4, 0x97)),  // paper
    }
}

// ── last horizon ─────────────────────────────────────────────────
//
// Omarchy's "Last Horizon" theme (HANCORE-linux/omarchy-lasthorizon-theme),
// a warm twilight palette: crimson, gold and sand on deep dusk.

fn last_horizon() -> Theme {
    // Canonical base00–base0F from the theme's aether.nvim config:
    // 00 #1F211B  01 #3A3C35  02 #2B2E27  03 #7A7C72
    // 04 #EBD9C6  05 #FFFFFF  06 #FDF8F3  07 #F5E8D8
    // 08 #D8746B  09 #EBAA93  0A #F5C89C  0B #F7D8B2
    // 0C #F3BE8D  0D #D89B90  0E #C8AFA8  0F #F4E6DC
    // Terminal ANSI: red #d75450 · green #F7D1AB · yellow #F5C498
    //   blue #d7857f · magenta #c6a49f · cyan #F3B788 · white #FADFC1
    Theme {
        fg:            Color::Rgb(0xff, 0xff, 0xff),  // base05
        bg:            Color::Rgb(0x1f, 0x21, 0x1b),  // base00
        selection_bg:  Color::Rgb(0x3a, 0x3c, 0x35),  // base01
        line_number:   Style::new().fg(Color::Rgb(0x52, 0x55, 0x4d)),
        tilde:         Style::new().fg(Color::Rgb(0x3a, 0x3c, 0x35)),
        status_bg:     Color::Rgb(0x2b, 0x2e, 0x27),  // base02
        status_fg:     Color::Rgb(0xff, 0xff, 0xff),
        border:        Color::Rgb(0x7a, 0x7c, 0x72),  // base03
        keyword:       fg(Color::Rgb(0xc8, 0xaf, 0xa8)),  // mauve
        builtin:       fg(Color::Rgb(0xf3, 0xbe, 0x8d)),  // peach
        rstype:        fg(Color::Rgb(0xf5, 0xc8, 0x9c)),  // amber
        function:      fg(Color::Rgb(0xd8, 0x9b, 0x90)),  // faded rose
        lifetime:      fg(Color::Rgb(0xf4, 0xe6, 0xdc)),  // cream
        string:        fg(Color::Rgb(0xf7, 0xd8, 0xb2)),  // calm sand
        fstring_prefix:fg_bold(Color::Rgb(0xf7, 0xd8, 0xb2)),
        comment:       fg_italic(Color::Rgb(0x7a, 0x7c, 0x72)),
        number:        fg(Color::Rgb(0xeb, 0xaa, 0x93)),  // coral
        constant:      fg(Color::Rgb(0xeb, 0xaa, 0x93)),
        decorator:     fg(Color::Rgb(0xf3, 0xbe, 0x8d)),  // peach
        property:      fg(Color::Rgb(0xd8, 0x74, 0x6b)),  // gentle red
        operator:      fg(Color::Rgb(0xff, 0xff, 0xff)),
        punctuation:   fg(Color::Rgb(0xff, 0xff, 0xff)),
    }
}

// ── synthwave ────────────────────────────────────────────────────
//
// Kayden's Synthwave theme (dotfiles/nvim/colors/synthwave.lua):
// neon outrun — hot pink, cyan and violet on deep purple-black.

fn synthwave() -> Theme {
    // Palette from the nvim colorscheme:
    // bg #100018 · bg_dark #0A0012 · bg_light #1A0028
    // fg #E0D0F0 · fg_dim #9A80AA · selection #3A0050
    // red #FF2A85 · green #00D4FF · amber #FFB347
    // blue #7000FF · purple #D400FF · cyan #00FFCC · white #F5EEFF
    // bright: #FF6BA5 #66E3FF #FFC773 #9933FF #E666FF #66FFDD
    Theme {
        fg:            Color::Rgb(0xe0, 0xd0, 0xf0),
        bg:            Color::Rgb(0x10, 0x00, 0x18),
        selection_bg:  Color::Rgb(0x3a, 0x00, 0x50),
        line_number:   Style::new().fg(Color::Rgb(0x9a, 0x80, 0xaa)),
        tilde:         Style::new().fg(Color::Rgb(0x1a, 0x00, 0x28)),
        status_bg:     Color::Rgb(0x0a, 0x00, 0x12),
        status_fg:     Color::Rgb(0xe0, 0xd0, 0xf0),
        border:        Color::Rgb(0x9a, 0x80, 0xaa),
        keyword:       fg(Color::Rgb(0xd4, 0x00, 0xff)),  // purple
        builtin:       fg(Color::Rgb(0xe6, 0x66, 0xff)),  // bright purple
        rstype:        fg(Color::Rgb(0x00, 0xff, 0xcc)),  // cyan
        function:      fg(Color::Rgb(0xd4, 0x00, 0xff)),  // purple
        lifetime:      fg(Color::Rgb(0xff, 0xb3, 0x47)),  // amber
        string:        fg(Color::Rgb(0x00, 0xd4, 0xff)),  // neon blue
        fstring_prefix:fg_bold(Color::Rgb(0x00, 0xd4, 0xff)),
        comment:       fg_italic(Color::Rgb(0x9a, 0x80, 0xaa)),
        number:        fg(Color::Rgb(0xff, 0xb3, 0x47)),  // amber
        constant:      fg(Color::Rgb(0x00, 0xff, 0xcc)),  // cyan
        decorator:     fg(Color::Rgb(0x00, 0xff, 0xcc)),
        property:      fg(Color::Rgb(0x00, 0xff, 0xcc)),
        operator:      fg(Color::Rgb(0x00, 0xff, 0xcc)),
        punctuation:   fg(Color::Rgb(0x9a, 0x80, 0xaa)),
    }
}

// ── light themes ─────────────────────────────────────────────────
//
// Light backgrounds, dark text.  Accents use the "deep" end of each
// palette so token colours keep enough contrast on a bright bg.  The
// status bar / mode block pick their text colour via `contrast_fg`,
// so these read correctly without per-theme tweaks.

fn latte() -> Theme {
    // Catppuccin Latte: soft pastels on a pale lavender-white base
    Theme {
        fg:            Color::Rgb(0x4c, 0x4f, 0x69),  // text
        bg:            Color::Rgb(0xef, 0xf1, 0xf5),  // base
        selection_bg:  Color::Rgb(0xcc, 0xd0, 0xda),  // surface0
        line_number:   Style::new().fg(Color::Rgb(0xbc, 0xc0, 0xcc)),  // surface1
        tilde:         Style::new().fg(Color::Rgb(0xcc, 0xd0, 0xda)),
        status_bg:     Color::Rgb(0xe6, 0xe9, 0xef),  // mantle
        status_fg:     Color::Rgb(0x4c, 0x4f, 0x69),
        border:        Color::Rgb(0x9c, 0xa0, 0xb0),  // overlay0
        keyword:       fg(Color::Rgb(0x88, 0x39, 0xef)),  // mauve
        builtin:       fg(Color::Rgb(0x1e, 0x66, 0xf5)),  // blue
        rstype:        fg(Color::Rgb(0xdf, 0x8e, 0x1d)),  // yellow
        function:      fg(Color::Rgb(0x1e, 0x66, 0xf5)),  // blue
        lifetime:      fg(Color::Rgb(0x17, 0x92, 0x99)),  // teal
        string:        fg(Color::Rgb(0x40, 0xa0, 0x2b)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x40, 0xa0, 0x2b)),
        comment:       fg(Color::Rgb(0x8c, 0x8f, 0xa1)),  // overlay1
        number:        fg(Color::Rgb(0xfe, 0x64, 0x0b)),  // peach
        constant:      fg(Color::Rgb(0xfe, 0x64, 0x0b)),
        decorator:     fg(Color::Rgb(0xd2, 0x0f, 0x39)),  // red
        property:      fg(Color::Rgb(0x72, 0x87, 0xfd)),  // lavender
        operator:      fg(Color::Rgb(0x04, 0xa5, 0xe5)),  // sky
        punctuation:   fg(Color::Rgb(0x7c, 0x7f, 0x93)),  // overlay2
    }
}

fn gruvbox_light() -> Theme {
    // Gruvbox Light: warm cream bg, retro earth tones
    Theme {
        fg:            Color::Rgb(0x3c, 0x38, 0x36),
        bg:            Color::Rgb(0xfb, 0xf1, 0xc7),
        selection_bg:  Color::Rgb(0xeb, 0xdb, 0xb2),
        line_number:   Style::new().fg(Color::Rgb(0xa8, 0x99, 0x84)),
        tilde:         Style::new().fg(Color::Rgb(0xd5, 0xc4, 0xa1)),
        status_bg:     Color::Rgb(0xeb, 0xdb, 0xb2),
        status_fg:     Color::Rgb(0x3c, 0x38, 0x36),
        border:        Color::Rgb(0xa8, 0x99, 0x84),
        keyword:       fg(Color::Rgb(0x9d, 0x00, 0x06)),  // red
        builtin:       fg(Color::Rgb(0x42, 0x7b, 0x58)),  // aqua
        rstype:        fg(Color::Rgb(0xb5, 0x76, 0x14)),  // yellow
        function:      fg(Color::Rgb(0x79, 0x74, 0x0e)),  // green
        lifetime:      fg(Color::Rgb(0x42, 0x7b, 0x58)),  // aqua
        string:        fg(Color::Rgb(0x79, 0x74, 0x0e)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x79, 0x74, 0x0e)),
        comment:       fg(Color::Rgb(0x92, 0x83, 0x74)),
        number:        fg(Color::Rgb(0x8f, 0x3f, 0x71)),  // purple
        constant:      fg(Color::Rgb(0x8f, 0x3f, 0x71)),
        decorator:     fg(Color::Rgb(0xaf, 0x3a, 0x03)),  // orange
        property:      fg(Color::Rgb(0x07, 0x66, 0x78)),  // blue
        operator:      fg(Color::Rgb(0xaf, 0x3a, 0x03)),  // orange
        punctuation:   fg(Color::Rgb(0x3c, 0x38, 0x36)),
    }
}

fn one_light() -> Theme {
    // Atom One Light: crisp near-white bg, saturated accents
    Theme {
        fg:            Color::Rgb(0x38, 0x3a, 0x42),
        bg:            Color::Rgb(0xfa, 0xfa, 0xfa),
        selection_bg:  Color::Rgb(0xe5, 0xe5, 0xe6),
        line_number:   Style::new().fg(Color::Rgb(0x9d, 0x9d, 0x9f)),
        tilde:         Style::new().fg(Color::Rgb(0xd4, 0xd4, 0xd5)),
        status_bg:     Color::Rgb(0xea, 0xea, 0xeb),
        status_fg:     Color::Rgb(0x38, 0x3a, 0x42),
        border:        Color::Rgb(0xc2, 0xc2, 0xc3),
        keyword:       fg(Color::Rgb(0xa6, 0x26, 0xa4)),  // purple
        builtin:       fg(Color::Rgb(0xc1, 0x84, 0x01)),  // yellow
        rstype:        fg(Color::Rgb(0xc1, 0x84, 0x01)),  // yellow
        function:      fg(Color::Rgb(0x40, 0x78, 0xf2)),  // blue
        lifetime:      fg(Color::Rgb(0x01, 0x84, 0xbc)),  // cyan
        string:        fg(Color::Rgb(0x50, 0xa1, 0x4f)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x50, 0xa1, 0x4f)),
        comment:       fg(Color::Rgb(0xa0, 0xa1, 0xa7)),
        number:        fg(Color::Rgb(0x98, 0x68, 0x01)),  // brown/orange
        constant:      fg(Color::Rgb(0x98, 0x68, 0x01)),
        decorator:     fg(Color::Rgb(0xa6, 0x26, 0xa4)),  // purple
        property:      fg(Color::Rgb(0xe4, 0x56, 0x49)),  // red
        operator:      fg(Color::Rgb(0x01, 0x84, 0xbc)),  // cyan
        punctuation:   fg(Color::Rgb(0x38, 0x3a, 0x42)),
    }
}

fn github_light() -> Theme {
    // GitHub Light (default): high-contrast, mostly warm accents
    Theme {
        fg:            Color::Rgb(0x24, 0x29, 0x2f),
        bg:            Color::Rgb(0xff, 0xff, 0xff),
        selection_bg:  Color::Rgb(0xd0, 0xd7, 0xde),
        line_number:   Style::new().fg(Color::Rgb(0x8c, 0x95, 0x9f)),
        tilde:         Style::new().fg(Color::Rgb(0xd8, 0xde, 0xe4)),
        status_bg:     Color::Rgb(0xf6, 0xf8, 0xfa),
        status_fg:     Color::Rgb(0x24, 0x29, 0x2f),
        border:        Color::Rgb(0xd0, 0xd7, 0xde),
        keyword:       fg(Color::Rgb(0xcf, 0x22, 0x2e)),  // red
        builtin:       fg(Color::Rgb(0x05, 0x50, 0xae)),  // blue
        rstype:        fg(Color::Rgb(0x95, 0x38, 0x00)),  // orange
        function:      fg(Color::Rgb(0x82, 0x50, 0xdf)),  // purple
        lifetime:      fg(Color::Rgb(0x05, 0x50, 0xae)),  // blue
        string:        fg(Color::Rgb(0x0a, 0x30, 0x69)),  // navy
        fstring_prefix:fg_bold(Color::Rgb(0x0a, 0x30, 0x69)),
        comment:       fg(Color::Rgb(0x6e, 0x77, 0x81)),
        number:        fg(Color::Rgb(0x05, 0x50, 0xae)),  // blue
        constant:      fg(Color::Rgb(0x05, 0x50, 0xae)),
        decorator:     fg(Color::Rgb(0x82, 0x50, 0xdf)),  // purple
        property:      fg(Color::Rgb(0x95, 0x38, 0x00)),  // orange
        operator:      fg(Color::Rgb(0xcf, 0x22, 0x2e)),  // red
        punctuation:   fg(Color::Rgb(0x24, 0x29, 0x2f)),
    }
}

fn tokyo_night_day() -> Theme {
    // Tokyo Night "Day": cool blue-grey bg, blue-forward accents
    Theme {
        fg:            Color::Rgb(0x37, 0x60, 0xbf),
        bg:            Color::Rgb(0xe1, 0xe2, 0xe7),
        selection_bg:  Color::Rgb(0xc4, 0xc8, 0xda),
        line_number:   Style::new().fg(Color::Rgb(0x99, 0xa4, 0xc5)),
        tilde:         Style::new().fg(Color::Rgb(0xc4, 0xc8, 0xda)),
        status_bg:     Color::Rgb(0xd0, 0xd5, 0xe3),
        status_fg:     Color::Rgb(0x37, 0x60, 0xbf),
        border:        Color::Rgb(0xa8, 0xb3, 0xd0),
        keyword:       fg(Color::Rgb(0x98, 0x54, 0xf1)),  // purple
        builtin:       fg(Color::Rgb(0x2e, 0x7d, 0xe9)),  // blue
        rstype:        fg(Color::Rgb(0xb1, 0x5c, 0x00)),  // orange
        function:      fg(Color::Rgb(0x2e, 0x7d, 0xe9)),  // blue
        lifetime:      fg(Color::Rgb(0x00, 0x71, 0x97)),  // teal
        string:        fg(Color::Rgb(0x58, 0x75, 0x39)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x58, 0x75, 0x39)),
        comment:       fg(Color::Rgb(0x84, 0x8c, 0xb5)),
        number:        fg(Color::Rgb(0x96, 0x50, 0x27)),  // burnt orange
        constant:      fg(Color::Rgb(0x96, 0x50, 0x27)),
        decorator:     fg(Color::Rgb(0x98, 0x54, 0xf1)),  // purple
        property:      fg(Color::Rgb(0x00, 0x71, 0x97)),  // teal
        operator:      fg(Color::Rgb(0x2e, 0x7d, 0xe9)),  // blue
        punctuation:   fg(Color::Rgb(0x37, 0x60, 0xbf)),
    }
}

fn rose_pine_dawn() -> Theme {
    // Rosé Pine Dawn: warm rosy paper, muted jewel tones
    Theme {
        fg:            Color::Rgb(0x57, 0x52, 0x79),  // text
        bg:            Color::Rgb(0xfa, 0xf4, 0xed),  // base
        selection_bg:  Color::Rgb(0xdf, 0xda, 0xd9),  // highlight med
        line_number:   Style::new().fg(Color::Rgb(0x98, 0x93, 0xa5)),  // subtle
        tilde:         Style::new().fg(Color::Rgb(0xce, 0xca, 0xcd)),
        status_bg:     Color::Rgb(0xf2, 0xe9, 0xe1),  // highlight low
        status_fg:     Color::Rgb(0x57, 0x52, 0x79),
        border:        Color::Rgb(0xce, 0xca, 0xcd),
        keyword:       fg(Color::Rgb(0x28, 0x69, 0x83)),  // pine
        builtin:       fg(Color::Rgb(0x90, 0x7a, 0xa9)),  // iris
        rstype:        fg(Color::Rgb(0x56, 0x94, 0x9f)),  // foam
        function:      fg(Color::Rgb(0xd7, 0x82, 0x7e)),  // rose
        lifetime:      fg(Color::Rgb(0xea, 0x9d, 0x34)),  // gold
        string:        fg(Color::Rgb(0xea, 0x9d, 0x34)),  // gold
        fstring_prefix:fg_bold(Color::Rgb(0xea, 0x9d, 0x34)),
        comment:       fg(Color::Rgb(0x98, 0x93, 0xa5)),  // subtle
        number:        fg(Color::Rgb(0xb4, 0x63, 0x7a)),  // love
        constant:      fg(Color::Rgb(0xb4, 0x63, 0x7a)),  // love
        decorator:     fg(Color::Rgb(0x90, 0x7a, 0xa9)),  // iris
        property:      fg(Color::Rgb(0x56, 0x94, 0x9f)),  // foam
        operator:      fg(Color::Rgb(0x28, 0x69, 0x83)),  // pine
        punctuation:   fg(Color::Rgb(0x57, 0x52, 0x79)),
    }
}

fn everforest_light() -> Theme {
    // Everforest Light (medium): soft beige paper, forest greens
    Theme {
        fg:            Color::Rgb(0x5c, 0x6a, 0x72),  // fg
        bg:            Color::Rgb(0xfd, 0xf6, 0xe3),  // bg0
        selection_bg:  Color::Rgb(0xef, 0xeb, 0xd4),  // bg2
        line_number:   Style::new().fg(Color::Rgb(0xa6, 0xb0, 0xa0)),  // gray0
        tilde:         Style::new().fg(Color::Rgb(0xe0, 0xdc, 0xc7)),  // bg4
        status_bg:     Color::Rgb(0xf4, 0xf0, 0xd9),  // bg1
        status_fg:     Color::Rgb(0x5c, 0x6a, 0x72),
        border:        Color::Rgb(0xa6, 0xb0, 0xa0),  // gray0
        keyword:       fg(Color::Rgb(0xf8, 0x55, 0x52)),  // red
        builtin:       fg(Color::Rgb(0x35, 0xa7, 0x7c)),  // aqua
        rstype:        fg(Color::Rgb(0xdf, 0x69, 0xba)),  // purple
        function:      fg(Color::Rgb(0x8d, 0xa1, 0x01)),  // green
        lifetime:      fg(Color::Rgb(0x3a, 0x94, 0xc5)),  // blue
        string:        fg(Color::Rgb(0x8d, 0xa1, 0x01)),  // green
        fstring_prefix:fg_bold(Color::Rgb(0x8d, 0xa1, 0x01)),
        comment:       fg(Color::Rgb(0x93, 0x9f, 0x91)),  // gray1
        number:        fg(Color::Rgb(0xdf, 0xa0, 0x00)),  // yellow
        constant:      fg(Color::Rgb(0xdf, 0xa0, 0x00)),  // yellow
        decorator:     fg(Color::Rgb(0xf5, 0x7d, 0x26)),  // orange
        property:      fg(Color::Rgb(0x5c, 0x6a, 0x72)),
        operator:      fg(Color::Rgb(0xf5, 0x7d, 0x26)),  // orange
        punctuation:   fg(Color::Rgb(0x5c, 0x6a, 0x72)),
    }
}

/// Pick a readable foreground (near-black or near-white) for text
/// drawn on top of `bg`.  Used by the status-bar mode block and the
/// selected-row highlight, which paint text onto a theme accent — so
/// light themes get dark-on-accent or light-on-accent automatically.
pub fn contrast_fg(bg: Color) -> Color {
    let lum = match bg {
        Color::Rgb(r, g, b) => relative_luminance(r, g, b),
        _ => 0.0,
    };
    // 0.179 is the luminance where black and white are equally readable.
    if lum > 0.179 {
        Color::Rgb(0x1a, 0x1a, 0x1a)
    } else {
        Color::Rgb(0xf5, 0xf5, 0xf5)
    }
}

fn relative_luminance(r: u8, g: u8, b: u8) -> f64 {
    fn channel(c: u8) -> f64 {
        let c = c as f64 / 255.0;
        if c <= 0.03928 {
            c / 12.92
        } else {
            ((c + 0.055) / 1.055).powf(2.4)
        }
    }
    0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
}

/// Convert HSL to RGB, each 0‑255.  `h` in degrees, `s`/`l` in 0..1.
pub fn hsl_to_rgb(h: f64, s: f64, l: f64) -> (u8, u8, u8) {
    let c = (1.0 - (2.0 * l - 1.0).abs()) * s;
    let x = c * (1.0 - ((h / 60.0) % 2.0 - 1.0).abs());
    let m = l - c / 2.0;

    let (r1, g1, b1) = if h < 60.0 {
        (c, x, 0.0)
    } else if h < 120.0 {
        (x, c, 0.0)
    } else if h < 180.0 {
        (0.0, c, x)
    } else if h < 240.0 {
        (0.0, x, c)
    } else if h < 300.0 {
        (x, 0.0, c)
    } else {
        (c, 0.0, x)
    };

    (
        ((r1 + m) * 255.0).round() as u8,
        ((g1 + m) * 255.0).round() as u8,
        ((b1 + m) * 255.0).round() as u8,
    )
}

fn alabaster() -> Theme {
    // Synced from the kshell "Alabaster" theme (accent #325cc0, highlight #aa3731).
    Theme {
        fg:            Color::Rgb(0x43, 0x43, 0x43),
        bg:            Color::Rgb(0xf7, 0xf7, 0xf7),
        selection_bg:  Color::Rgb(0xcb, 0xe2, 0xeb),
        line_number:   Style::new().fg(Color::Rgb(0x77, 0x77, 0x77)),
        tilde:         Style::new().fg(Color::Rgb(0xb1, 0xb1, 0xb1)),
        status_bg:     Color::Rgb(0xe3, 0xe3, 0xe3),
        status_fg:     Color::Rgb(0x43, 0x43, 0x43),
        border:        Color::Rgb(0x00, 0x83, 0xb2),
        keyword:       fg_bold(Color::Rgb(0x32, 0x5c, 0xc0)),
        builtin:       fg(Color::Rgb(0xaa, 0x37, 0x31)),
        rstype:        fg_bold(Color::Rgb(0xaa, 0x37, 0x31)),
        function:      fg(Color::Rgb(0x38, 0x53, 0x94)),
        lifetime:      fg_italic(Color::Rgb(0x77, 0x77, 0x77)),
        string:        fg_italic(Color::Rgb(0x8d, 0x3a, 0x36)),
        fstring_prefix:fg_bold(Color::Rgb(0x8d, 0x3a, 0x36)),
        comment:       fg_italic(Color::Rgb(0x77, 0x77, 0x77)),
        number:        fg(Color::Rgb(0x6e, 0x4a, 0x78)),
        constant:      fg_bold(Color::Rgb(0x35, 0x58, 0xad)),
        decorator:     fg_italic(Color::Rgb(0x7a, 0x46, 0x6a)),
        property:      fg(Color::Rgb(0x2c, 0x59, 0x6a)),
        operator:      fg(Color::Rgb(0x00, 0x83, 0xb2)),
        punctuation:   fg(Color::Rgb(0x70, 0x70, 0x70)),
    }
}
fn amethyst_lagoon() -> Theme {
    // Synced from the kshell "Amethyst Lagoon" theme (accent #a78bfa, highlight #b8a4f0).
    Theme {
        fg:            Color::Rgb(0xe8, 0xe0, 0xf0),
        bg:            Color::Rgb(0x12, 0x0e, 0x1a),
        selection_bg:  Color::Rgb(0x40, 0x38, 0x56),
        line_number:   Style::new().fg(Color::Rgb(0x8a, 0x80, 0xa0)),
        tilde:         Style::new().fg(Color::Rgb(0x54, 0x4d, 0x64)),
        status_bg:     Color::Rgb(0x0d, 0x0a, 0x12),
        status_fg:     Color::Rgb(0xe8, 0xe0, 0xf0),
        border:        Color::Rgb(0xb8, 0xa4, 0xf0),
        keyword:       fg_bold(Color::Rgb(0xa7, 0x8b, 0xfa)),
        builtin:       fg(Color::Rgb(0xb8, 0xa4, 0xf0)),
        rstype:        fg_bold(Color::Rgb(0xb8, 0xa4, 0xf0)),
        function:      fg(Color::Rgb(0xbe, 0xa9, 0xf6)),
        lifetime:      fg_italic(Color::Rgb(0x8a, 0x80, 0xa0)),
        string:        fg_italic(Color::Rgb(0xc5, 0xb5, 0xf0)),
        fstring_prefix:fg_bold(Color::Rgb(0xc5, 0xb5, 0xf0)),
        comment:       fg_italic(Color::Rgb(0x8a, 0x80, 0xa0)),
        number:        fg(Color::Rgb(0xb0, 0x98, 0xf5)),
        constant:      fg_bold(Color::Rgb(0xb1, 0x98, 0xf8)),
        decorator:     fg_italic(Color::Rgb(0xb1, 0x9a, 0xf4)),
        property:      fg(Color::Rgb(0xd7, 0xcb, 0xf0)),
        operator:      fg(Color::Rgb(0xb8, 0xa4, 0xf0)),
        punctuation:   fg(Color::Rgb(0xb2, 0xac, 0xba)),
    }
}
fn ayu_light() -> Theme {
    // Synced from the kshell "Ayu Light" theme (accent #fa8d3e, highlight #3199e1).
    Theme {
        fg:            Color::Rgb(0x5c, 0x61, 0x66),
        bg:            Color::Rgb(0xf8, 0xf9, 0xfa),
        selection_bg:  Color::Rgb(0xd8, 0xee, 0xe8),
        line_number:   Style::new().fg(Color::Rgb(0x9a, 0xa0, 0xa6)),
        tilde:         Style::new().fg(Color::Rgb(0xc4, 0xc8, 0xcc)),
        status_bg:     Color::Rgb(0xe4, 0xe5, 0xe6),
        status_fg:     Color::Rgb(0x5c, 0x61, 0x66),
        border:        Color::Rgb(0x46, 0xba, 0x94),
        keyword:       fg_bold(Color::Rgb(0xfa, 0x8d, 0x3e)),
        builtin:       fg(Color::Rgb(0x31, 0x99, 0xe1)),
        rstype:        fg_bold(Color::Rgb(0x31, 0x99, 0xe1)),
        function:      fg(Color::Rgb(0xc3, 0x7e, 0x4c)),
        lifetime:      fg_italic(Color::Rgb(0x9a, 0xa0, 0xa6)),
        string:        fg_italic(Color::Rgb(0x3d, 0x89, 0xbf)),
        fstring_prefix:fg_bold(Color::Rgb(0x3d, 0x89, 0xbf)),
        comment:       fg_italic(Color::Rgb(0x9a, 0xa0, 0xa6)),
        number:        fg(Color::Rgb(0x96, 0x93, 0x90)),
        constant:      fg_bold(Color::Rgb(0xe2, 0x86, 0x44)),
        decorator:     fg_italic(Color::Rgb(0x81, 0x94, 0xa0)),
        property:      fg(Color::Rgb(0x54, 0x80, 0x76)),
        operator:      fg(Color::Rgb(0x46, 0xba, 0x94)),
        punctuation:   fg(Color::Rgb(0x83, 0x87, 0x8b)),
    }
}
fn azure_glow() -> Theme {
    // Synced from the kshell "Azure Glow" theme (accent #00aaff, highlight #66e0ff).
    Theme {
        fg:            Color::Rgb(0xa8, 0xdf, 0xff),
        bg:            Color::Rgb(0x0a, 0x0f, 0x1a),
        selection_bg:  Color::Rgb(0x15, 0x44, 0x5a),
        line_number:   Style::new().fg(Color::Rgb(0x4a, 0x6b, 0x80)),
        tilde:         Style::new().fg(Color::Rgb(0x2d, 0x42, 0x52)),
        status_bg:     Color::Rgb(0x07, 0x0a, 0x12),
        status_fg:     Color::Rgb(0xa8, 0xdf, 0xff),
        border:        Color::Rgb(0x33, 0xcc, 0xff),
        keyword:       fg_bold(Color::Rgb(0x00, 0xaa, 0xff)),
        builtin:       fg(Color::Rgb(0x66, 0xe0, 0xff)),
        rstype:        fg_bold(Color::Rgb(0x66, 0xe0, 0xff)),
        function:      fg(Color::Rgb(0x3b, 0xbd, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0x4a, 0x6b, 0x80)),
        string:        fg_italic(Color::Rgb(0x78, 0xe0, 0xff)),
        fstring_prefix:fg_bold(Color::Rgb(0x78, 0xe0, 0xff)),
        comment:       fg_italic(Color::Rgb(0x4a, 0x6b, 0x80)),
        number:        fg(Color::Rgb(0x33, 0xc5, 0xff)),
        constant:      fg_bold(Color::Rgb(0x19, 0xb2, 0xff)),
        decorator:     fg_italic(Color::Rgb(0x3d, 0xca, 0xff)),
        property:      fg(Color::Rgb(0x7f, 0xd8, 0xff)),
        operator:      fg(Color::Rgb(0x33, 0xcc, 0xff)),
        punctuation:   fg(Color::Rgb(0x80, 0xab, 0xc6)),
    }
}
fn cherry_blossom() -> Theme {
    // Synced from the kshell "Cherry Blossom" theme (accent #f8a5c2, highlight #c3aedb).
    Theme {
        fg:            Color::Rgb(0xf5, 0xe6, 0xe8),
        bg:            Color::Rgb(0x1c, 0x11, 0x16),
        selection_bg:  Color::Rgb(0x4b, 0x3d, 0x4d),
        line_number:   Style::new().fg(Color::Rgb(0xa8, 0x8a, 0x92)),
        tilde:         Style::new().fg(Color::Rgb(0x69, 0x54, 0x5a)),
        status_bg:     Color::Rgb(0x14, 0x0c, 0x0f),
        status_fg:     Color::Rgb(0xf5, 0xe6, 0xe8),
        border:        Color::Rgb(0xc3, 0xae, 0xdb),
        keyword:       fg_bold(Color::Rgb(0xf8, 0xa5, 0xc2)),
        builtin:       fg(Color::Rgb(0xc3, 0xae, 0xdb)),
        rstype:        fg_bold(Color::Rgb(0xc3, 0xae, 0xdb)),
        function:      fg(Color::Rgb(0xf7, 0xbc, 0xcf)),
        lifetime:      fg_italic(Color::Rgb(0xa8, 0x8a, 0x92)),
        string:        fg_italic(Color::Rgb(0xd1, 0xbe, 0xdf)),
        fstring_prefix:fg_bold(Color::Rgb(0xd1, 0xbe, 0xdf)),
        comment:       fg_italic(Color::Rgb(0xa8, 0x8a, 0x92)),
        number:        fg(Color::Rgb(0xde, 0xaa, 0xce)),
        constant:      fg_bold(Color::Rgb(0xf8, 0xaf, 0xc8)),
        decorator:     fg_italic(Color::Rgb(0xd8, 0xaa, 0xd1)),
        property:      fg(Color::Rgb(0xe4, 0xd2, 0xe3)),
        operator:      fg(Color::Rgb(0xc3, 0xae, 0xdb)),
        punctuation:   fg(Color::Rgb(0xbf, 0xb1, 0xb4)),
    }
}
fn cobalt_2() -> Theme {
    // Synced from the kshell "Cobalt 2" theme (accent #ffc600, highlight #80fcff).
    Theme {
        fg:            Color::Rgb(0xff, 0xff, 0xff),
        bg:            Color::Rgb(0x12, 0x27, 0x38),
        selection_bg:  Color::Rgb(0x0d, 0x42, 0x70),
        line_number:   Style::new().fg(Color::Rgb(0x7f, 0xa4, 0xbd)),
        tilde:         Style::new().fg(Color::Rgb(0x4e, 0x6c, 0x81)),
        status_bg:     Color::Rgb(0x0d, 0x1b, 0x27),
        status_fg:     Color::Rgb(0xff, 0xff, 0xff),
        border:        Color::Rgb(0x00, 0x88, 0xff),
        keyword:       fg_bold(Color::Rgb(0xff, 0xc6, 0x00)),
        builtin:       fg(Color::Rgb(0x80, 0xfc, 0xff)),
        rstype:        fg_bold(Color::Rgb(0x80, 0xfc, 0xff)),
        function:      fg(Color::Rgb(0xff, 0xda, 0x59)),
        lifetime:      fg_italic(Color::Rgb(0x7f, 0xa4, 0xbd)),
        string:        fg_italic(Color::Rgb(0xa4, 0xfd, 0xff)),
        fstring_prefix:fg_bold(Color::Rgb(0xa4, 0xfd, 0xff)),
        comment:       fg_italic(Color::Rgb(0x7f, 0xa4, 0xbd)),
        number:        fg(Color::Rgb(0xc0, 0xe1, 0x80)),
        constant:      fg_bold(Color::Rgb(0xff, 0xcf, 0x26)),
        decorator:     fg_italic(Color::Rgb(0xb3, 0xe6, 0x99)),
        property:      fg(Color::Rgb(0xa6, 0xd5, 0xff)),
        operator:      fg(Color::Rgb(0x00, 0x88, 0xff)),
        punctuation:   fg(Color::Rgb(0xc4, 0xc9, 0xcd)),
    }
}
fn ethereal() -> Theme {
    // Synced from the kshell "Ethereal" theme (accent #7d82d9, highlight #eb8b54).
    Theme {
        fg:            Color::Rgb(0xff, 0xce, 0xad),
        bg:            Color::Rgb(0x06, 0x0b, 0x1e),
        selection_bg:  Color::Rgb(0x46, 0x2f, 0x2d),
        line_number:   Style::new().fg(Color::Rgb(0x6d, 0x7d, 0xb6)),
        tilde:         Style::new().fg(Color::Rgb(0x3f, 0x4a, 0x72)),
        status_bg:     Color::Rgb(0x04, 0x08, 0x15),
        status_fg:     Color::Rgb(0xff, 0xce, 0xad),
        border:        Color::Rgb(0xeb, 0x8b, 0x54),
        keyword:       fg_bold(Color::Rgb(0x7d, 0x82, 0xd9)),
        builtin:       fg(Color::Rgb(0xeb, 0x8b, 0x54)),
        rstype:        fg_bold(Color::Rgb(0xeb, 0x8b, 0x54)),
        function:      fg(Color::Rgb(0xaa, 0x9d, 0xca)),
        lifetime:      fg_italic(Color::Rgb(0x6d, 0x7d, 0xb6)),
        string:        fg_italic(Color::Rgb(0xf1, 0x9e, 0x6d)),
        fstring_prefix:fg_bold(Color::Rgb(0xf1, 0x9e, 0x6d)),
        comment:       fg_italic(Color::Rgb(0x6d, 0x7d, 0xb6)),
        number:        fg(Color::Rgb(0xb4, 0x86, 0x96)),
        constant:      fg_bold(Color::Rgb(0x90, 0x8d, 0xd2)),
        decorator:     fg_italic(Color::Rgb(0xbf, 0x87, 0x89)),
        property:      fg(Color::Rgb(0xf8, 0xb7, 0x8e)),
        operator:      fg(Color::Rgb(0xeb, 0x8b, 0x54)),
        punctuation:   fg(Color::Rgb(0xc1, 0x9d, 0x89)),
    }
}
fn fiery_ocean() -> Theme {
    // Synced from the kshell "Fiery Ocean" theme (accent #fca311, highlight #90e0ef).
    Theme {
        fg:            Color::Rgb(0xfd, 0xf0, 0xd5),
        bg:            Color::Rgb(0x00, 0x21, 0x30),
        selection_bg:  Color::Rgb(0x0c, 0x44, 0x4b),
        line_number:   Style::new().fg(Color::Rgb(0x59, 0x69, 0x6a)),
        tilde:         Style::new().fg(Color::Rgb(0x31, 0x49, 0x50)),
        status_bg:     Color::Rgb(0x00, 0x17, 0x22),
        status_fg:     Color::Rgb(0xfd, 0xf0, 0xd5),
        border:        Color::Rgb(0x2a, 0x9d, 0x8f),
        keyword:       fg_bold(Color::Rgb(0xfc, 0xa3, 0x11)),
        builtin:       fg(Color::Rgb(0x90, 0xe0, 0xef)),
        rstype:        fg_bold(Color::Rgb(0x90, 0xe0, 0xef)),
        function:      fg(Color::Rgb(0xfc, 0xbe, 0x56)),
        lifetime:      fg_italic(Color::Rgb(0x59, 0x69, 0x6a)),
        string:        fg_italic(Color::Rgb(0xaf, 0xe4, 0xe8)),
        fstring_prefix:fg_bold(Color::Rgb(0xaf, 0xe4, 0xe8)),
        comment:       fg_italic(Color::Rgb(0x59, 0x69, 0x6a)),
        number:        fg(Color::Rgb(0xc6, 0xc2, 0x80)),
        constant:      fg_bold(Color::Rgb(0xfc, 0xaf, 0x2e)),
        decorator:     fg_italic(Color::Rgb(0xbb, 0xc8, 0x96)),
        property:      fg(Color::Rgb(0xb3, 0xd3, 0xbc)),
        operator:      fg(Color::Rgb(0x2a, 0x9d, 0x8f)),
        punctuation:   fg(Color::Rgb(0xbe, 0xbc, 0xac)),
    }
}
fn flexoki_light() -> Theme {
    // Synced from the kshell "Flexoki Light" theme (accent #205ea6, highlight #ce5d97).
    Theme {
        fg:            Color::Rgb(0x10, 0x0f, 0x0f),
        bg:            Color::Rgb(0xff, 0xfc, 0xf0),
        selection_bg:  Color::Rgb(0xdc, 0xed, 0xe1),
        line_number:   Style::new().fg(Color::Rgb(0xb7, 0xb5, 0xac)),
        tilde:         Style::new().fg(Color::Rgb(0xd7, 0xd5, 0xcb)),
        status_bg:     Color::Rgb(0xeb, 0xe8, 0xdd),
        status_fg:     Color::Rgb(0x10, 0x0f, 0x0f),
        border:        Color::Rgb(0x3a, 0xa9, 0x9f),
        keyword:       fg_bold(Color::Rgb(0x20, 0x5e, 0xa6)),
        builtin:       fg(Color::Rgb(0xce, 0x5d, 0x97)),
        rstype:        fg_bold(Color::Rgb(0xce, 0x5d, 0x97)),
        function:      fg(Color::Rgb(0x1a, 0x42, 0x71)),
        lifetime:      fg_italic(Color::Rgb(0xb7, 0xb5, 0xac)),
        string:        fg_italic(Color::Rgb(0x99, 0x47, 0x71)),
        fstring_prefix:fg_bold(Color::Rgb(0x99, 0x47, 0x71)),
        comment:       fg_italic(Color::Rgb(0xb7, 0xb5, 0xac)),
        number:        fg(Color::Rgb(0x77, 0x5e, 0x9e)),
        constant:      fg_bold(Color::Rgb(0x1e, 0x52, 0x8f)),
        decorator:     fg_italic(Color::Rgb(0x88, 0x5d, 0x9d)),
        property:      fg(Color::Rgb(0x1f, 0x45, 0x41)),
        operator:      fg(Color::Rgb(0x3a, 0xa9, 0x9f)),
        punctuation:   fg(Color::Rgb(0x4c, 0x4a, 0x47)),
    }
}
fn glow() -> Theme {
    // Synced from the kshell "Glow" theme (accent #8a8ff8, highlight #8aa4f0).
    Theme {
        fg:            Color::Rgb(0xe6, 0xe8, 0xf4),
        bg:            Color::Rgb(0x0c, 0x0e, 0x18),
        selection_bg:  Color::Rgb(0x2f, 0x38, 0x54),
        line_number:   Style::new().fg(Color::Rgb(0x86, 0x8a, 0xa4)),
        tilde:         Style::new().fg(Color::Rgb(0x4f, 0x52, 0x65)),
        status_bg:     Color::Rgb(0x08, 0x0a, 0x11),
        status_fg:     Color::Rgb(0xe6, 0xe8, 0xf4),
        border:        Color::Rgb(0x8a, 0xa4, 0xf0),
        keyword:       fg_bold(Color::Rgb(0x8a, 0x8f, 0xf8)),
        builtin:       fg(Color::Rgb(0x8a, 0xa4, 0xf0)),
        rstype:        fg_bold(Color::Rgb(0x8a, 0xa4, 0xf0)),
        function:      fg(Color::Rgb(0xaa, 0xae, 0xf7)),
        lifetime:      fg_italic(Color::Rgb(0x86, 0x8a, 0xa4)),
        string:        fg_italic(Color::Rgb(0xa4, 0xb7, 0xf1)),
        fstring_prefix:fg_bold(Color::Rgb(0xa4, 0xb7, 0xf1)),
        comment:       fg_italic(Color::Rgb(0x86, 0x8a, 0xa4)),
        number:        fg(Color::Rgb(0x8a, 0x9a, 0xf4)),
        constant:      fg_bold(Color::Rgb(0x98, 0x9c, 0xf7)),
        decorator:     fg_italic(Color::Rgb(0x8a, 0x9c, 0xf3)),
        property:      fg(Color::Rgb(0xc6, 0xd0, 0xf3)),
        operator:      fg(Color::Rgb(0x8a, 0xa4, 0xf0)),
        punctuation:   fg(Color::Rgb(0xb0, 0xb2, 0xbd)),
    }
}
fn hackerman() -> Theme {
    // Synced from the kshell "Hackerman" theme (accent #82fb9c, highlight #7cf8f7).
    Theme {
        fg:            Color::Rgb(0xdd, 0xf7, 0xff),
        bg:            Color::Rgb(0x0b, 0x0c, 0x16),
        selection_bg:  Color::Rgb(0x2b, 0x4e, 0x55),
        line_number:   Style::new().fg(Color::Rgb(0x2d, 0x34, 0x50)),
        tilde:         Style::new().fg(Color::Rgb(0x1e, 0x22, 0x36)),
        status_bg:     Color::Rgb(0x08, 0x08, 0x0f),
        status_fg:     Color::Rgb(0xdd, 0xf7, 0xff),
        border:        Color::Rgb(0x7c, 0xf8, 0xf7),
        keyword:       fg_bold(Color::Rgb(0x82, 0xfb, 0x9c)),
        builtin:       fg(Color::Rgb(0x7c, 0xf8, 0xf7)),
        rstype:        fg_bold(Color::Rgb(0x7c, 0xf8, 0xf7)),
        function:      fg(Color::Rgb(0xa2, 0xfa, 0xbf)),
        lifetime:      fg_italic(Color::Rgb(0x2d, 0x34, 0x50)),
        string:        fg_italic(Color::Rgb(0x97, 0xf8, 0xf9)),
        fstring_prefix:fg_bold(Color::Rgb(0x97, 0xf8, 0xf9)),
        comment:       fg_italic(Color::Rgb(0x2d, 0x34, 0x50)),
        number:        fg(Color::Rgb(0x7f, 0xfa, 0xca)),
        constant:      fg_bold(Color::Rgb(0x90, 0xfa, 0xab)),
        decorator:     fg_italic(Color::Rgb(0x7e, 0xf9, 0xd3)),
        property:      fg(Color::Rgb(0xbb, 0xf7, 0xfc)),
        operator:      fg(Color::Rgb(0x7c, 0xf8, 0xf7)),
        punctuation:   fg(Color::Rgb(0xa8, 0xbc, 0xc5)),
    }
}
fn lumon() -> Theme {
    // Synced from the kshell "Lumon" theme (accent #8bc9eb, highlight #6fb8e3).
    Theme {
        fg:            Color::Rgb(0xd6, 0xe2, 0xee),
        bg:            Color::Rgb(0x16, 0x24, 0x2d),
        selection_bg:  Color::Rgb(0x2f, 0x4d, 0x60),
        line_number:   Style::new().fg(Color::Rgb(0x30, 0x48, 0x60)),
        tilde:         Style::new().fg(Color::Rgb(0x24, 0x38, 0x49)),
        status_bg:     Color::Rgb(0x0f, 0x19, 0x20),
        status_fg:     Color::Rgb(0xd6, 0xe2, 0xee),
        border:        Color::Rgb(0x6f, 0xb8, 0xe3),
        keyword:       fg_bold(Color::Rgb(0x8b, 0xc9, 0xeb)),
        builtin:       fg(Color::Rgb(0x6f, 0xb8, 0xe3)),
        rstype:        fg_bold(Color::Rgb(0x6f, 0xb8, 0xe3)),
        function:      fg(Color::Rgb(0xa5, 0xd2, 0xec)),
        lifetime:      fg_italic(Color::Rgb(0x30, 0x48, 0x60)),
        string:        fg_italic(Color::Rgb(0x8c, 0xc4, 0xe6)),
        fstring_prefix:fg_bold(Color::Rgb(0x8c, 0xc4, 0xe6)),
        comment:       fg_italic(Color::Rgb(0x30, 0x48, 0x60)),
        number:        fg(Color::Rgb(0x7d, 0xc0, 0xe7)),
        constant:      fg_bold(Color::Rgb(0x96, 0xcd, 0xeb)),
        decorator:     fg_italic(Color::Rgb(0x7a, 0xbf, 0xe6)),
        property:      fg(Color::Rgb(0xb2, 0xd3, 0xea)),
        operator:      fg(Color::Rgb(0x6f, 0xb8, 0xe3)),
        punctuation:   fg(Color::Rgb(0xa6, 0xb2, 0xbe)),
    }
}
fn lupine() -> Theme {
    // Synced from the kshell "Lupine" theme (accent #3264eb, highlight #8a4ad7).
    Theme {
        fg:            Color::Rgb(0x21, 0x21, 0x21),
        bg:            Color::Rgb(0xfa, 0xfa, 0xfa),
        selection_bg:  Color::Rgb(0xcf, 0xe0, 0xf5),
        line_number:   Style::new().fg(Color::Rgb(0x9e, 0x9e, 0x9e)),
        tilde:         Style::new().fg(Color::Rgb(0xc7, 0xc7, 0xc7)),
        status_bg:     Color::Rgb(0xe6, 0xe6, 0xe6),
        status_fg:     Color::Rgb(0x21, 0x21, 0x21),
        border:        Color::Rgb(0x0c, 0x67, 0xde),
        keyword:       fg_bold(Color::Rgb(0x32, 0x64, 0xeb)),
        builtin:       fg(Color::Rgb(0x8a, 0x4a, 0xd7)),
        rstype:        fg_bold(Color::Rgb(0x8a, 0x4a, 0xd7)),
        function:      fg(Color::Rgb(0x2c, 0x4d, 0xa4)),
        lifetime:      fg_italic(Color::Rgb(0x9e, 0x9e, 0x9e)),
        string:        fg_italic(Color::Rgb(0x6d, 0x3f, 0xa4)),
        fstring_prefix:fg_bold(Color::Rgb(0x6d, 0x3f, 0xa4)),
        comment:       fg_italic(Color::Rgb(0x9e, 0x9e, 0x9e)),
        number:        fg(Color::Rgb(0x5e, 0x57, 0xe1)),
        constant:      fg_bold(Color::Rgb(0x2f, 0x5a, 0xcd)),
        decorator:     fg_italic(Color::Rgb(0x67, 0x54, 0xdf)),
        property:      fg(Color::Rgb(0x1a, 0x3a, 0x63)),
        operator:      fg(Color::Rgb(0x0c, 0x67, 0xde)),
        punctuation:   fg(Color::Rgb(0x57, 0x57, 0x57)),
    }
}
fn matte_black() -> Theme {
    // Synced from the kshell "Matte Black" theme (accent #e68e0d, highlight #ffc107).
    Theme {
        fg:            Color::Rgb(0xbe, 0xbe, 0xbe),
        bg:            Color::Rgb(0x12, 0x12, 0x12),
        selection_bg:  Color::Rgb(0x54, 0x43, 0x0f),
        line_number:   Style::new().fg(Color::Rgb(0x55, 0x55, 0x55)),
        tilde:         Style::new().fg(Color::Rgb(0x37, 0x37, 0x37)),
        status_bg:     Color::Rgb(0x0d, 0x0d, 0x0d),
        status_fg:     Color::Rgb(0xbe, 0xbe, 0xbe),
        border:        Color::Rgb(0xff, 0xc1, 0x07),
        keyword:       fg_bold(Color::Rgb(0xe6, 0x8e, 0x0d)),
        builtin:       fg(Color::Rgb(0xff, 0xc1, 0x07)),
        rstype:        fg_bold(Color::Rgb(0xff, 0xc1, 0x07)),
        function:      fg(Color::Rgb(0xd8, 0x9f, 0x4b)),
        lifetime:      fg_italic(Color::Rgb(0x55, 0x55, 0x55)),
        string:        fg_italic(Color::Rgb(0xed, 0xc0, 0x3a)),
        fstring_prefix:fg_bold(Color::Rgb(0xed, 0xc0, 0x3a)),
        comment:       fg_italic(Color::Rgb(0x55, 0x55, 0x55)),
        number:        fg(Color::Rgb(0xf2, 0xa8, 0x0a)),
        constant:      fg_bold(Color::Rgb(0xe0, 0x95, 0x28)),
        decorator:     fg_italic(Color::Rgb(0xf5, 0xad, 0x09)),
        property:      fg(Color::Rgb(0xd5, 0xbf, 0x7e)),
        operator:      fg(Color::Rgb(0xff, 0xc1, 0x07)),
        punctuation:   fg(Color::Rgb(0x93, 0x93, 0x93)),
    }
}
fn monochrome_light() -> Theme {
    // Synced from the kshell "Monochrome Light" theme (accent #6e6e6e, highlight #2a2a2a).
    Theme {
        fg:            Color::Rgb(0x00, 0x00, 0x00),
        bg:            Color::Rgb(0xff, 0xff, 0xff),
        selection_bg:  Color::Rgb(0xdc, 0xdc, 0xdc),
        line_number:   Style::new().fg(Color::Rgb(0x80, 0x80, 0x80)),
        tilde:         Style::new().fg(Color::Rgb(0xb9, 0xb9, 0xb9)),
        status_bg:     Color::Rgb(0xeb, 0xeb, 0xeb),
        status_fg:     Color::Rgb(0x00, 0x00, 0x00),
        border:        Color::Rgb(0x3a, 0x3a, 0x3a),
        keyword:       fg_bold(Color::Rgb(0x6e, 0x6e, 0x6e)),
        builtin:       fg(Color::Rgb(0x2a, 0x2a, 0x2a)),
        rstype:        fg_bold(Color::Rgb(0x2a, 0x2a, 0x2a)),
        function:      fg(Color::Rgb(0x48, 0x48, 0x48)),
        lifetime:      fg_italic(Color::Rgb(0x80, 0x80, 0x80)),
        string:        fg_italic(Color::Rgb(0x1e, 0x1e, 0x1e)),
        fstring_prefix:fg_bold(Color::Rgb(0x1e, 0x1e, 0x1e)),
        comment:       fg_italic(Color::Rgb(0x80, 0x80, 0x80)),
        number:        fg(Color::Rgb(0x4c, 0x4c, 0x4c)),
        constant:      fg_bold(Color::Rgb(0x5e, 0x5e, 0x5e)),
        decorator:     fg_italic(Color::Rgb(0x45, 0x45, 0x45)),
        property:      fg(Color::Rgb(0x14, 0x14, 0x14)),
        operator:      fg(Color::Rgb(0x3a, 0x3a, 0x3a)),
        punctuation:   fg(Color::Rgb(0x40, 0x40, 0x40)),
    }
}
fn night_lagoon() -> Theme {
    // Synced from the kshell "Night Lagoon" theme (accent #8c6ad8, highlight #b098e8).
    Theme {
        fg:            Color::Rgb(0xe4, 0xde, 0xf0),
        bg:            Color::Rgb(0x0a, 0x08, 0x12),
        selection_bg:  Color::Rgb(0x38, 0x30, 0x4e),
        line_number:   Style::new().fg(Color::Rgb(0x7a, 0x74, 0x90)),
        tilde:         Style::new().fg(Color::Rgb(0x48, 0x43, 0x57)),
        status_bg:     Color::Rgb(0x07, 0x06, 0x0d),
        status_fg:     Color::Rgb(0xe4, 0xde, 0xf0),
        border:        Color::Rgb(0xb0, 0x98, 0xe8),
        keyword:       fg_bold(Color::Rgb(0x8c, 0x6a, 0xd8)),
        builtin:       fg(Color::Rgb(0xb0, 0x98, 0xe8)),
        rstype:        fg_bold(Color::Rgb(0xb0, 0x98, 0xe8)),
        function:      fg(Color::Rgb(0xab, 0x93, 0xe0)),
        lifetime:      fg_italic(Color::Rgb(0x7a, 0x74, 0x90)),
        string:        fg_italic(Color::Rgb(0xbf, 0xac, 0xea)),
        fstring_prefix:fg_bold(Color::Rgb(0xbf, 0xac, 0xea)),
        comment:       fg_italic(Color::Rgb(0x7a, 0x74, 0x90)),
        number:        fg(Color::Rgb(0x9e, 0x81, 0xe0)),
        constant:      fg_bold(Color::Rgb(0x99, 0x7b, 0xdc)),
        decorator:     fg_italic(Color::Rgb(0xa2, 0x86, 0xe2)),
        property:      fg(Color::Rgb(0xd2, 0xc6, 0xed)),
        operator:      fg(Color::Rgb(0xb0, 0x98, 0xe8)),
        punctuation:   fg(Color::Rgb(0xae, 0xa8, 0xb8)),
    }
}
fn ristretto() -> Theme {
    // Synced from the kshell "Ristretto" theme (accent #f38d70, highlight #a8a9eb).
    Theme {
        fg:            Color::Rgb(0xe6, 0xd9, 0xdb),
        bg:            Color::Rgb(0x2c, 0x25, 0x25),
        selection_bg:  Color::Rgb(0x4f, 0x4a, 0x5c),
        line_number:   Style::new().fg(Color::Rgb(0x72, 0x69, 0x6a)),
        tilde:         Style::new().fg(Color::Rgb(0x52, 0x4a, 0x4b)),
        status_bg:     Color::Rgb(0x1f, 0x1a, 0x1a),
        status_fg:     Color::Rgb(0xe6, 0xd9, 0xdb),
        border:        Color::Rgb(0xa8, 0xa9, 0xeb),
        keyword:       fg_bold(Color::Rgb(0xf3, 0x8d, 0x70)),
        builtin:       fg(Color::Rgb(0xa8, 0xa9, 0xeb)),
        rstype:        fg_bold(Color::Rgb(0xa8, 0xa9, 0xeb)),
        function:      fg(Color::Rgb(0xee, 0xa8, 0x95)),
        lifetime:      fg_italic(Color::Rgb(0x72, 0x69, 0x6a)),
        string:        fg_italic(Color::Rgb(0xb9, 0xb6, 0xe7)),
        fstring_prefix:fg_bold(Color::Rgb(0xb9, 0xb6, 0xe7)),
        comment:       fg_italic(Color::Rgb(0x72, 0x69, 0x6a)),
        number:        fg(Color::Rgb(0xce, 0x9b, 0xae)),
        constant:      fg_bold(Color::Rgb(0xf1, 0x98, 0x80)),
        decorator:     fg_italic(Color::Rgb(0xc6, 0x9e, 0xba)),
        property:      fg(Color::Rgb(0xd0, 0xc8, 0xe1)),
        operator:      fg(Color::Rgb(0xa8, 0xa9, 0xeb)),
        punctuation:   fg(Color::Rgb(0xb8, 0xac, 0xae)),
    }
}
fn solitude() -> Theme {
    // kshell's Solitude: flat dark slate and one warm colour, a bone white
    // taken from its ink-drawing wallpaper. Each kind of token gets its own
    // muted hue so code reads at a glance: bone keywords, steel-blue
    // functions, pale silver types, sage strings, gold numbers, dusty rose
    // constants, comments greyed back but still legible.
    Theme {
        fg:            Color::Rgb(0xca, 0xcc, 0xcc),
        bg:            Color::Rgb(0x10, 0x13, 0x15),
        selection_bg:  Color::Rgb(0x34, 0x3d, 0x41),
        line_number:   Style::new().fg(Color::Rgb(0x55, 0x5d, 0x62)),
        tilde:         Style::new().fg(Color::Rgb(0x2c, 0x33, 0x37)),
        status_bg:     Color::Rgb(0x0c, 0x0e, 0x10),
        status_fg:     Color::Rgb(0xca, 0xcc, 0xcc),
        border:        Color::Rgb(0xa8, 0xad, 0xb0),
        keyword:       fg_bold(Color::Rgb(0xd9, 0xcc, 0xaf)),
        builtin:       fg(Color::Rgb(0x7f, 0xb3, 0xae)),
        rstype:        fg_bold(Color::Rgb(0xc4, 0xd0, 0xd8)),
        function:      fg(Color::Rgb(0x9c, 0xbb, 0xd2)),
        lifetime:      fg_italic(Color::Rgb(0x92, 0xa6, 0xbb)),
        string:        fg(Color::Rgb(0xa3, 0xc2, 0x9c)),
        fstring_prefix:fg_bold(Color::Rgb(0xb8, 0xd3, 0xb1)),
        comment:       fg_italic(Color::Rgb(0x76, 0x7e, 0x84)),
        number:        fg(Color::Rgb(0xdb, 0xb7, 0x74)),
        constant:      fg_bold(Color::Rgb(0xd6, 0x97, 0xa0)),
        decorator:     fg_italic(Color::Rgb(0xa9, 0x9f, 0xd3)),
        property:      fg(Color::Rgb(0xb7, 0xc0, 0xc5)),
        operator:      fg(Color::Rgb(0xa8, 0xad, 0xb0)),
        punctuation:   fg(Color::Rgb(0x84, 0x8c, 0x91)),
    }
}
fn sunset() -> Theme {
    // Synced from the kshell "Sunset" theme (accent #6ba3ff, highlight #f5c842).
    Theme {
        fg:            Color::Rgb(0xe8, 0xf0, 0xf8),
        bg:            Color::Rgb(0x0e, 0x14, 0x19),
        selection_bg:  Color::Rgb(0x4f, 0x46, 0x24),
        line_number:   Style::new().fg(Color::Rgb(0x8b, 0xa0, 0xb0)),
        tilde:         Style::new().fg(Color::Rgb(0x53, 0x61, 0x6c)),
        status_bg:     Color::Rgb(0x0a, 0x0e, 0x12),
        status_fg:     Color::Rgb(0xe8, 0xf0, 0xf8),
        border:        Color::Rgb(0xf5, 0xc8, 0x42),
        keyword:       fg_bold(Color::Rgb(0x6b, 0xa3, 0xff)),
        builtin:       fg(Color::Rgb(0xf5, 0xc8, 0x42)),
        rstype:        fg_bold(Color::Rgb(0xf5, 0xc8, 0x42)),
        function:      fg(Color::Rgb(0x97, 0xbe, 0xfd)),
        lifetime:      fg_italic(Color::Rgb(0x8b, 0xa0, 0xb0)),
        string:        fg_italic(Color::Rgb(0xf1, 0xd3, 0x75)),
        fstring_prefix:fg_bold(Color::Rgb(0xf1, 0xd3, 0x75)),
        comment:       fg_italic(Color::Rgb(0x8b, 0xa0, 0xb0)),
        number:        fg(Color::Rgb(0xb0, 0xb6, 0xa0)),
        constant:      fg_bold(Color::Rgb(0x7e, 0xaf, 0xfe)),
        decorator:     fg_italic(Color::Rgb(0xbe, 0xb9, 0x8e)),
        property:      fg(Color::Rgb(0xed, 0xe2, 0xb8)),
        operator:      fg(Color::Rgb(0xf5, 0xc8, 0x42)),
        punctuation:   fg(Color::Rgb(0xb2, 0xb9, 0xc0)),
    }
}
fn vantablack() -> Theme {
    // Synced from the kshell "Vantablack" theme (accent #8d8d8d, highlight #cecece).
    Theme {
        fg:            Color::Rgb(0xff, 0xff, 0xff),
        bg:            Color::Rgb(0x00, 0x00, 0x00),
        selection_bg:  Color::Rgb(0x31, 0x31, 0x31),
        line_number:   Style::new().fg(Color::Rgb(0x7a, 0x7a, 0x7a)),
        tilde:         Style::new().fg(Color::Rgb(0x43, 0x43, 0x43)),
        status_bg:     Color::Rgb(0x00, 0x00, 0x00),
        status_fg:     Color::Rgb(0xff, 0xff, 0xff),
        border:        Color::Rgb(0xb0, 0xb0, 0xb0),
        keyword:       fg_bold(Color::Rgb(0x8d, 0x8d, 0x8d)),
        builtin:       fg(Color::Rgb(0xce, 0xce, 0xce)),
        rstype:        fg_bold(Color::Rgb(0xce, 0xce, 0xce)),
        function:      fg(Color::Rgb(0xb5, 0xb5, 0xb5)),
        lifetime:      fg_italic(Color::Rgb(0x7a, 0x7a, 0x7a)),
        string:        fg_italic(Color::Rgb(0xdc, 0xdc, 0xdc)),
        fstring_prefix:fg_bold(Color::Rgb(0xdc, 0xdc, 0xdc)),
        comment:       fg_italic(Color::Rgb(0x7a, 0x7a, 0x7a)),
        number:        fg(Color::Rgb(0xae, 0xae, 0xae)),
        constant:      fg_bold(Color::Rgb(0x9e, 0x9e, 0x9e)),
        decorator:     fg_italic(Color::Rgb(0xb4, 0xb4, 0xb4)),
        property:      fg(Color::Rgb(0xe3, 0xe3, 0xe3)),
        operator:      fg(Color::Rgb(0xb0, 0xb0, 0xb0)),
        punctuation:   fg(Color::Rgb(0xbf, 0xbf, 0xbf)),
    }
}
fn vice_city() -> Theme {
    // Synced from the kshell "Vice City" theme (accent #ff6ec7, highlight #00ffff).
    Theme {
        fg:            Color::Rgb(0xf7, 0x93, 0xd9),
        bg:            Color::Rgb(0x0a, 0x0a, 0x14),
        selection_bg:  Color::Rgb(0x07, 0x36, 0x56),
        line_number:   Style::new().fg(Color::Rgb(0x8a, 0x6a, 0x9a)),
        tilde:         Style::new().fg(Color::Rgb(0x50, 0x3f, 0x5e)),
        status_bg:     Color::Rgb(0x07, 0x07, 0x0e),
        status_fg:     Color::Rgb(0xf7, 0x93, 0xd9),
        border:        Color::Rgb(0x00, 0xa8, 0xff),
        keyword:       fg_bold(Color::Rgb(0xff, 0x6e, 0xc7)),
        builtin:       fg(Color::Rgb(0x00, 0xff, 0xff)),
        rstype:        fg_bold(Color::Rgb(0x00, 0xff, 0xff)),
        function:      fg(Color::Rgb(0xfc, 0x7b, 0xcd)),
        lifetime:      fg_italic(Color::Rgb(0x8a, 0x6a, 0x9a)),
        string:        fg_italic(Color::Rgb(0x45, 0xe1, 0xf4)),
        fstring_prefix:fg_bold(Color::Rgb(0x45, 0xe1, 0xf4)),
        comment:       fg_italic(Color::Rgb(0x8a, 0x6a, 0x9a)),
        number:        fg(Color::Rgb(0x80, 0xb6, 0xe3)),
        constant:      fg_bold(Color::Rgb(0xfe, 0x74, 0xca)),
        decorator:     fg_italic(Color::Rgb(0x66, 0xc5, 0xe9)),
        property:      fg(Color::Rgb(0xa1, 0x9a, 0xe6)),
        operator:      fg(Color::Rgb(0x00, 0xa8, 0xff)),
        punctuation:   fg(Color::Rgb(0xbc, 0x71, 0xa8)),
    }
}
fn void() -> Theme {
    // Synced from the kshell "Void" theme (accent #bb9af7, highlight #a6b8ff).
    Theme {
        fg:            Color::Rgb(0xff, 0xff, 0xff),
        bg:            Color::Rgb(0x05, 0x01, 0x0c),
        selection_bg:  Color::Rgb(0x36, 0x2c, 0x49),
        line_number:   Style::new().fg(Color::Rgb(0x6b, 0x57, 0x8f)),
        tilde:         Style::new().fg(Color::Rgb(0x3d, 0x30, 0x54)),
        status_bg:     Color::Rgb(0x04, 0x01, 0x08),
        status_fg:     Color::Rgb(0xff, 0xff, 0xff),
        border:        Color::Rgb(0xb4, 0x9a, 0xe6),
        keyword:       fg_bold(Color::Rgb(0xbb, 0x9a, 0xf7)),
        builtin:       fg(Color::Rgb(0xa6, 0xb8, 0xff)),
        rstype:        fg_bold(Color::Rgb(0xa6, 0xb8, 0xff)),
        function:      fg(Color::Rgb(0xd3, 0xbd, 0xfa)),
        lifetime:      fg_italic(Color::Rgb(0x6b, 0x57, 0x8f)),
        string:        fg_italic(Color::Rgb(0xbf, 0xcc, 0xff)),
        fstring_prefix:fg_bold(Color::Rgb(0xbf, 0xcc, 0xff)),
        comment:       fg_italic(Color::Rgb(0x6b, 0x57, 0x8f)),
        number:        fg(Color::Rgb(0xb0, 0xa9, 0xfb)),
        constant:      fg_bold(Color::Rgb(0xc5, 0xa9, 0xf8)),
        decorator:     fg_italic(Color::Rgb(0xae, 0xac, 0xfc)),
        property:      fg(Color::Rgb(0xe5, 0xdc, 0xf6)),
        operator:      fg(Color::Rgb(0xb4, 0x9a, 0xe6)),
        punctuation:   fg(Color::Rgb(0xc0, 0xc0, 0xc2)),
    }
}

fn macos_dark() -> Theme {
    // macOS dark mode, monochrome: windowBackgroundColor #1E1E1E, labelColor at
    // 85%, and a lightness ramp for syntax. systemGreen #30D158 marks keywords
    // and nothing else — the one hue in the scheme, so a screen of code reads as
    // grey with a green thread through it. Same numbers as kitty and nvim.
    Theme {
        fg:            Color::Rgb(0xdf, 0xdf, 0xe0),
        bg:            Color::Rgb(0x1e, 0x1e, 0x1e),
        selection_bg:  Color::Rgb(0x3a, 0x3a, 0x3a),
        line_number:   Style::new().fg(Color::Rgb(0x7f, 0x7f, 0x7f)),
        tilde:         Style::new().fg(Color::Rgb(0x35, 0x35, 0x35)),
        status_bg:     Color::Rgb(0x28, 0x28, 0x28),
        status_fg:     Color::Rgb(0xdf, 0xdf, 0xe0),
        border:        Color::Rgb(0x8c, 0x8c, 0x8c),
        keyword:       fg_bold(Color::Rgb(0x30, 0xd1, 0x58)),
        builtin:       fg(Color::Rgb(0xc8, 0xc8, 0xc8)),
        rstype:        fg_bold(Color::Rgb(0xc8, 0xc8, 0xc8)),
        function:      fg(Color::Rgb(0xe8, 0xe8, 0xe8)),
        lifetime:      fg_italic(Color::Rgb(0x7f, 0x7f, 0x7f)),
        string:        fg(Color::Rgb(0xb8, 0xb8, 0xb8)),
        fstring_prefix:fg_bold(Color::Rgb(0xb8, 0xb8, 0xb8)),
        comment:       fg_italic(Color::Rgb(0x7f, 0x7f, 0x7f)),
        number:        fg(Color::Rgb(0xa0, 0xa0, 0xa0)),
        constant:      fg_bold(Color::Rgb(0xa0, 0xa0, 0xa0)),
        decorator:     fg_italic(Color::Rgb(0x9a, 0x9a, 0x9a)),
        property:      fg(Color::Rgb(0xdf, 0xdf, 0xe0)),
        operator:      fg(Color::Rgb(0x9a, 0x9a, 0x9a)),
        punctuation:   fg(Color::Rgb(0x7f, 0x7f, 0x7f)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Every colour the theme uses (UI chrome + token foregrounds).
    fn theme_colors(t: &Theme) -> Vec<Color> {
        let mut v = vec![t.fg, t.bg, t.selection_bg, t.status_bg, t.status_fg, t.border];
        v.push(t.line_number.fg.unwrap_or(t.fg));
        v.push(t.tilde.fg.unwrap_or(t.fg));
        for s in [
            &t.keyword, &t.builtin, &t.rstype, &t.function, &t.lifetime,
            &t.string, &t.fstring_prefix, &t.comment, &t.number, &t.constant,
            &t.decorator, &t.property, &t.operator, &t.punctuation,
        ] {
            if let Some(c) = s.fg {
                v.push(c);
            }
            if let Some(c) = s.bg {
                v.push(c);
            }
        }
        v
    }

    fn token_styles(t: &Theme) -> Vec<(&'static str, Style)> {
        vec![
            ("keyword", t.keyword),
            ("builtin", t.builtin),
            ("type", t.rstype),
            ("function", t.function),
            ("lifetime", t.lifetime),
            ("string", t.string),
            ("fstring_prefix", t.fstring_prefix),
            ("comment", t.comment),
            ("number", t.number),
            ("constant", t.constant),
            ("decorator", t.decorator),
            ("property", t.property),
            ("operator", t.operator),
            ("punctuation", t.punctuation),
        ]
    }

    #[test]
    fn every_theme_is_constructible_and_named() {
        assert_eq!(ThemeKind::all().len(), 72);
        for k in ThemeKind::all() {
            let _ = k.theme();
            assert_eq!(ThemeKind::from_str(k.name()), Some(*k), "{}", k.name());
        }
    }

    #[test]
    fn mono_is_pure_grayscale() {
        for c in theme_colors(&mono()) {
            match c {
                Color::Rgb(r, g, b) => {
                    assert_eq!(r, g, "non-gray colour {c:?} in mono theme");
                    assert_eq!(g, b, "non-gray colour {c:?} in mono theme");
                }
                other => panic!("mono theme should only use RGB, got {other:?}"),
            }
        }
    }

    #[test]
    fn mono_tokens_are_distinguishable() {
        let styles = token_styles(&mono());
        for i in 0..styles.len() {
            for j in (i + 1)..styles.len() {
                let (na, sa) = styles[i];
                let (nb, sb) = styles[j];
                assert!(
                    (sa.fg, sa.add_modifier) != (sb.fg, sb.add_modifier),
                    "mono tokens `{na}` and `{nb}` are visually identical"
                );
            }
        }
    }

    #[test]
    fn every_theme_has_fg_bg_contrast() {
        for k in ThemeKind::all() {
            let t = k.theme();
            if let (Color::Rgb(fr, fg, fb), Color::Rgb(br, bg, bb)) = (t.fg, t.bg) {
                let diff = (fr as i32 + fg as i32 + fb as i32)
                    - (br as i32 + bg as i32 + bb as i32);
                assert!(diff.abs() > 60, "{}: weak fg/bg contrast", k.name());
            }
        }
    }

    #[test]
    fn kshell_arcane_variants_have_their_own_colours() {
        // kshell names them "Arcane Moonsteel" and so on; ked looks them up
        // lower-cased with dashes.
        for (name, kind) in [
            ("arcane-bloodmoon", ThemeKind::ArcaneBloodmoon),
            ("arcane-verdant", ThemeKind::ArcaneVerdant),
            ("arcane-moonsteel", ThemeKind::ArcaneMoonsteel),
        ] {
            assert_eq!(ThemeKind::from_str(name), Some(kind));
            assert_eq!(kind.name(), name);
            assert_ne!(kind.theme().keyword, ThemeKind::Arcane.theme().keyword);
        }
    }

    #[test]
    fn kshell_neon_violet_has_its_own_colours() {
        let kind = ThemeKind::NeonViolet;
        assert_eq!(ThemeKind::from_str("neon-violet"), Some(kind));
        assert_eq!(ThemeKind::from_str("neon violet"), Some(kind));
        assert_eq!(kind.name(), "neon-violet");
        assert_eq!(kind.theme().border, Color::Rgb(0xa8, 0x3a, 0xff));
    }

    #[test]
    fn kshell_phosphor_ultraviolet_has_its_own_colours() {
        let kind = ThemeKind::PhosphorUltraviolet;
        assert_eq!(ThemeKind::from_str("phosphor-ultraviolet"), Some(kind));
        assert_eq!(kind.name(), "phosphor-ultraviolet");
        assert_eq!(kind.theme().border, Color::Rgb(0xff, 0x4f, 0xd8));
    }

    #[test]
    fn light_themes_really_are_light() {
        for k in [
            ThemeKind::Solarized,
            ThemeKind::Latte,
            ThemeKind::GruvboxLight,
            ThemeKind::OneLight,
            ThemeKind::GithubLight,
            ThemeKind::TokyoNightDay,
            ThemeKind::RosePineDawn,
            ThemeKind::Alabaster,
            ThemeKind::AyuLight,
            ThemeKind::FlexokiLight,
            ThemeKind::Lupine,
            ThemeKind::MonochromeLight,
        ] {
            let t = k.theme();
            if let Color::Rgb(r, g, b) = t.bg {
                assert!(
                    relative_luminance(r, g, b) > 0.5,
                    "{} should have a light background",
                    k.name()
                );
            }
        }
    }

    #[test]
    fn contrast_fg_picks_readable_text() {
        let dark = Color::Rgb(0x1a, 0x1a, 0x1a);
        let light = Color::Rgb(0xf5, 0xf5, 0xf5);
        assert_eq!(contrast_fg(Color::Rgb(0xff, 0xff, 0xff)), dark);
        assert_eq!(contrast_fg(Color::Rgb(0x00, 0x00, 0x00)), light);
        // Catppuccin Latte mauve (dark accent) -> light text.
        assert_eq!(contrast_fg(Color::Rgb(0x88, 0x39, 0xef)), light);
        // Solarized olive (mid-light accent) -> dark text.
        assert_eq!(contrast_fg(Color::Rgb(0x85, 0x99, 0x00)), dark);
    }
}

fn stark() -> Theme {
    // Iron Man holographic: near-black blue field, reactor cyan for anything
    // that moves, arc gold for numbers, red left for errors. Same palette as
    // kitty and nvim, so a ked buffer next to a terminal reads as one surface.
    Theme {
        fg:            Color::Rgb(0xcf, 0xe9, 0xf7),
        bg:            Color::Rgb(0x05, 0x09, 0x0f),
        selection_bg:  Color::Rgb(0x10, 0x30, 0x3c),
        line_number:   Style::new().fg(Color::Rgb(0x4a, 0x6b, 0x7c)),
        tilde:         Style::new().fg(Color::Rgb(0x14, 0x22, 0x2c)),
        status_bg:     Color::Rgb(0x0b, 0x14, 0x1c),
        status_fg:     Color::Rgb(0xcf, 0xe9, 0xf7),
        border:        Color::Rgb(0x37, 0xd8, 0xff),
        keyword:       fg_bold(Color::Rgb(0x37, 0xd8, 0xff)),
        builtin:       fg(Color::Rgb(0x8f, 0xb6, 0xc9)),
        rstype:        fg_bold(Color::Rgb(0xb6, 0xd6, 0xe6)),
        function:      fg(Color::Rgb(0xe6, 0xf6, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0x4a, 0x6b, 0x7c)),
        string:        fg(Color::Rgb(0x7f, 0xa8, 0xb8)),
        fstring_prefix:fg_bold(Color::Rgb(0xa8, 0xcb, 0xd8)),
        comment:       fg_italic(Color::Rgb(0x4a, 0x6b, 0x7c)),
        number:        fg(Color::Rgb(0xa8, 0xe9, 0xff)),
        constant:      fg_bold(Color::Rgb(0xe6, 0xf6, 0xff)),
        decorator:     fg_italic(Color::Rgb(0x6e, 0x93, 0xa6)),
        property:      fg(Color::Rgb(0xcf, 0xe9, 0xf7)),
        operator:      fg(Color::Rgb(0x8f, 0xb6, 0xc9)),
        punctuation:   fg(Color::Rgb(0x4a, 0x6b, 0x7c)),
    }
}

fn arcane() -> Theme {
    // Violet spellglow on an indigo night: violet for keywords and anything that
    // moves, rose for strings, spectral cyan for numbers, crimson for errors.
    // Same palette as the kitty and nvim Arcane themes.
    Theme {
        fg:            Color::Rgb(0xec, 0xdf, 0xff),
        bg:            Color::Rgb(0x0d, 0x07, 0x16),
        selection_bg:  Color::Rgb(0x2a, 0x17, 0x45),
        line_number:   Style::new().fg(Color::Rgb(0x6f, 0x5a, 0x8f)),
        tilde:         Style::new().fg(Color::Rgb(0x22, 0x15, 0x33)),
        status_bg:     Color::Rgb(0x17, 0x0d, 0x26),
        status_fg:     Color::Rgb(0xec, 0xdf, 0xff),
        border:        Color::Rgb(0xb5, 0x6c, 0xff),
        keyword:       fg_bold(Color::Rgb(0xb5, 0x6c, 0xff)),
        builtin:       fg(Color::Rgb(0x9d, 0x8c, 0xff)),
        rstype:        fg_bold(Color::Rgb(0xc2, 0xb6, 0xff)),
        function:      fg(Color::Rgb(0xf2, 0xe6, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0x6f, 0x5a, 0x8f)),
        string:        fg(Color::Rgb(0xff, 0x9f, 0xdc)),
        fstring_prefix:fg_bold(Color::Rgb(0xff, 0xc6, 0xec)),
        comment:       fg_italic(Color::Rgb(0x6f, 0x5a, 0x8f)),
        number:        fg(Color::Rgb(0x7d, 0xf0, 0xff)),
        constant:      fg_bold(Color::Rgb(0xb8, 0xf8, 0xff)),
        decorator:     fg_italic(Color::Rgb(0x95, 0x7c, 0xb8)),
        property:      fg(Color::Rgb(0xec, 0xdf, 0xff)),
        operator:      fg(Color::Rgb(0x9d, 0x8c, 0xff)),
        punctuation:   fg(Color::Rgb(0x6f, 0x5a, 0x8f)),
    }
}

fn arcane_bloodmoon() -> Theme {
    // Arcane Bloodmoon: crimson spellfire on a wine-dark night, amber highlights, lilac sparks.
    // Arcane recoloured the way kshell's scripts/theme-variants.py does it;
    // same palette as the kitty and nvim arcane-bloodmoon themes.
    Theme {
        fg:            Color::Rgb(0xff, 0xe3, 0xe8),
        bg:            Color::Rgb(0x16, 0x06, 0x0b),
        selection_bg:  Color::Rgb(0x45, 0x14, 0x2a),
        line_number:   Style::new().fg(Color::Rgb(0x8f, 0x5a, 0x68)),
        tilde:         Style::new().fg(Color::Rgb(0x33, 0x15, 0x1a)),
        status_bg:     Color::Rgb(0x24, 0x0c, 0x14),
        status_fg:     Color::Rgb(0xff, 0xe3, 0xe8),
        border:        Color::Rgb(0xff, 0x4f, 0x6e),
        keyword:       fg_bold(Color::Rgb(0xff, 0x4f, 0x6e)),
        builtin:       fg(Color::Rgb(0xff, 0x8f, 0x7a)),
        rstype:        fg_bold(Color::Rgb(0xff, 0xc0, 0xb3)),
        function:      fg(Color::Rgb(0xff, 0xed, 0xf0)),
        lifetime:      fg_italic(Color::Rgb(0x8f, 0x5a, 0x68)),
        string:        fg(Color::Rgb(0xff, 0xb8, 0x6b)),
        fstring_prefix:fg_bold(Color::Rgb(0xff, 0xd6, 0xa6)),
        comment:       fg_italic(Color::Rgb(0x8f, 0x5a, 0x68)),
        number:        fg(Color::Rgb(0xb9, 0x8c, 0xff)),
        constant:      fg_bold(Color::Rgb(0xd9, 0xc2, 0xff)),
        decorator:     fg_italic(Color::Rgb(0xb4, 0x7f, 0x8c)),
        property:      fg(Color::Rgb(0xff, 0xe3, 0xe8)),
        operator:      fg(Color::Rgb(0xff, 0x8f, 0x7a)),
        punctuation:   fg(Color::Rgb(0x8f, 0x5a, 0x68)),
    }
}

fn arcane_verdant() -> Theme {
    // Arcane Verdant: fey jade on a forest night, gold highlights, rose sparks.
    // Arcane recoloured the way kshell's scripts/theme-variants.py does it;
    // same palette as the kitty and nvim arcane-verdant themes.
    Theme {
        fg:            Color::Rgb(0xdd, 0xfb, 0xee),
        bg:            Color::Rgb(0x05, 0x12, 0x0d),
        selection_bg:  Color::Rgb(0x14, 0x3a, 0x2b),
        line_number:   Style::new().fg(Color::Rgb(0x4f, 0x7d, 0x6b)),
        tilde:         Style::new().fg(Color::Rgb(0x18, 0x30, 0x26)),
        status_bg:     Color::Rgb(0x0b, 0x1f, 0x17),
        status_fg:     Color::Rgb(0xdd, 0xfb, 0xee),
        border:        Color::Rgb(0x3f, 0xe0, 0xa0),
        keyword:       fg_bold(Color::Rgb(0x3f, 0xe0, 0xa0)),
        builtin:       fg(Color::Rgb(0x7f, 0xd0, 0xff)),
        rstype:        fg_bold(Color::Rgb(0xb8, 0xe6, 0xff)),
        function:      fg(Color::Rgb(0xee, 0xff, 0xf7)),
        lifetime:      fg_italic(Color::Rgb(0x4f, 0x7d, 0x6b)),
        string:        fg(Color::Rgb(0xf5, 0xc7, 0x6b)),
        fstring_prefix:fg_bold(Color::Rgb(0xfa, 0xe0, 0xa8)),
        comment:       fg_italic(Color::Rgb(0x4f, 0x7d, 0x6b)),
        number:        fg(Color::Rgb(0xff, 0x9f, 0xcf)),
        constant:      fg_bold(Color::Rgb(0xff, 0xc6, 0xe2)),
        decorator:     fg_italic(Color::Rgb(0x7f, 0xa7, 0x96)),
        property:      fg(Color::Rgb(0xdd, 0xfb, 0xee)),
        operator:      fg(Color::Rgb(0x7f, 0xd0, 0xff)),
        punctuation:   fg(Color::Rgb(0x4f, 0x7d, 0x6b)),
    }
}

fn arcane_moonsteel() -> Theme {
    // Arcane Moonsteel: steel-blue spellglow on a graphite night, sand highlights, sage sparks.
    // Arcane recoloured the way kshell's scripts/theme-variants.py does it;
    // same palette as the kitty and nvim arcane-moonsteel themes.
    Theme {
        fg:            Color::Rgb(0xe1, 0xe7, 0xee),
        bg:            Color::Rgb(0x0a, 0x0d, 0x12),
        selection_bg:  Color::Rgb(0x1f, 0x2a, 0x38),
        line_number:   Style::new().fg(Color::Rgb(0x58, 0x66, 0x7a)),
        tilde:         Style::new().fg(Color::Rgb(0x20, 0x23, 0x28)),
        status_bg:     Color::Rgb(0x12, 0x18, 0x21),
        status_fg:     Color::Rgb(0xe1, 0xe7, 0xee),
        border:        Color::Rgb(0x6f, 0x9f, 0xd8),
        keyword:       fg_bold(Color::Rgb(0x6f, 0x9f, 0xd8)),
        builtin:       fg(Color::Rgb(0x6f, 0xc2, 0xc6)),
        rstype:        fg_bold(Color::Rgb(0xb3, 0xe1, 0xe3)),
        function:      fg(Color::Rgb(0xee, 0xf2, 0xf6)),
        lifetime:      fg_italic(Color::Rgb(0x58, 0x66, 0x7a)),
        string:        fg(Color::Rgb(0xd9, 0xb9, 0x8c)),
        fstring_prefix:fg_bold(Color::Rgb(0xea, 0xd5, 0xb2)),
        comment:       fg_italic(Color::Rgb(0x58, 0x66, 0x7a)),
        number:        fg(Color::Rgb(0x9c, 0xcf, 0x9f)),
        constant:      fg_bold(Color::Rgb(0xc9, 0xe8, 0xca)),
        decorator:     fg_italic(Color::Rgb(0x85, 0x93, 0xa6)),
        property:      fg(Color::Rgb(0xe1, 0xe7, 0xee)),
        operator:      fg(Color::Rgb(0x6f, 0xc2, 0xc6)),
        punctuation:   fg(Color::Rgb(0x58, 0x66, 0x7a)),
    }
}

fn neon() -> Theme {
    // A city at night in a synthwave sunset: hot magenta keywords, electric cyan
    // types, sunset yellow strings, orange numbers, red errors. Same palette as
    // the kitty, nvim and kshell Neon themes.
    Theme {
        fg:            Color::Rgb(0xf5, 0xe6, 0xff),
        bg:            Color::Rgb(0x0b, 0x04, 0x18),
        selection_bg:  Color::Rgb(0x3a, 0x12, 0x50),
        line_number:   Style::new().fg(Color::Rgb(0x7a, 0x5c, 0x99)),
        tilde:         Style::new().fg(Color::Rgb(0x26, 0x12, 0x3a)),
        status_bg:     Color::Rgb(0x16, 0x0a, 0x2b),
        status_fg:     Color::Rgb(0xf5, 0xe6, 0xff),
        border:        Color::Rgb(0xff, 0x2e, 0x97),
        keyword:       fg_bold(Color::Rgb(0xff, 0x2e, 0x97)),
        builtin:       fg(Color::Rgb(0x7a, 0xf8, 0xff)),
        rstype:        fg_bold(Color::Rgb(0x00, 0xf0, 0xff)),
        function:      fg(Color::Rgb(0xff, 0xf0, 0xfa)),
        lifetime:      fg_italic(Color::Rgb(0x7a, 0x5c, 0x99)),
        string:        fg(Color::Rgb(0xff, 0xd2, 0x3f)),
        fstring_prefix:fg_bold(Color::Rgb(0xff, 0xe4, 0x8a)),
        comment:       fg_italic(Color::Rgb(0x7a, 0x5c, 0x99)),
        number:        fg(Color::Rgb(0xff, 0x9e, 0x3d)),
        constant:      fg_bold(Color::Rgb(0xff, 0xc2, 0x7a)),
        decorator:     fg_italic(Color::Rgb(0x9d, 0x7f, 0xbf)),
        property:      fg(Color::Rgb(0xf5, 0xe6, 0xff)),
        operator:      fg(Color::Rgb(0xff, 0x6b, 0xb5)),
        punctuation:   fg(Color::Rgb(0x7a, 0x5c, 0x99)),
    }
}

fn neon_violet() -> Theme {
    // Neon Violet: the street's signs in electric violet and orchid on a
    // violet-black night, the sunset's yellow kept. Same palette as the kitty,
    // nvim and kshell Neon Violet themes.
    Theme {
        fg:            Color::Rgb(0xf1, 0xe4, 0xff),
        bg:            Color::Rgb(0x0d, 0x03, 0x20),
        selection_bg:  Color::Rgb(0x3d, 0x10, 0x70),
        line_number:   Style::new().fg(Color::Rgb(0x80, 0x60, 0xa8)),
        tilde:         Style::new().fg(Color::Rgb(0x2f, 0x14, 0x50)),
        status_bg:     Color::Rgb(0x1a, 0x0a, 0x33),
        status_fg:     Color::Rgb(0xf1, 0xe4, 0xff),
        border:        Color::Rgb(0xa8, 0x3a, 0xff),
        keyword:       fg_bold(Color::Rgb(0xa8, 0x3a, 0xff)),
        builtin:       fg(Color::Rgb(0xf0, 0xb3, 0xff)),
        rstype:        fg_bold(Color::Rgb(0xe4, 0x79, 0xff)),
        function:      fg(Color::Rgb(0xf8, 0xf0, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0x80, 0x60, 0xa8)),
        string:        fg(Color::Rgb(0xff, 0xd2, 0x3f)),
        fstring_prefix:fg_bold(Color::Rgb(0xff, 0xe4, 0x8a)),
        comment:       fg_italic(Color::Rgb(0x80, 0x60, 0xa8)),
        number:        fg(Color::Rgb(0xff, 0x9e, 0x3d)),
        constant:      fg_bold(Color::Rgb(0xff, 0xc2, 0x7a)),
        decorator:     fg_italic(Color::Rgb(0xa3, 0x87, 0xcc)),
        property:      fg(Color::Rgb(0xf1, 0xe4, 0xff)),
        operator:      fg(Color::Rgb(0xc4, 0x7b, 0xff)),
        punctuation:   fg(Color::Rgb(0x80, 0x60, 0xa8)),
    }
}

fn eclipse() -> Theme {
    // Totality: gold corona keywords, moonlit blue types, Baily's-bead amber
    // numbers on the deep night sky. Same palette as the kitty, nvim and
    // kshell Eclipse themes.
    Theme {
        fg:            Color::Rgb(0xe6, 0xe9, 0xf5),
        bg:            Color::Rgb(0x07, 0x0a, 0x18),
        selection_bg:  Color::Rgb(0x1c, 0x23, 0x40),
        line_number:   Style::new().fg(Color::Rgb(0x6a, 0x71, 0x93)),
        tilde:         Style::new().fg(Color::Rgb(0x1c, 0x23, 0x40)),
        status_bg:     Color::Rgb(0x0f, 0x14, 0x26),
        status_fg:     Color::Rgb(0xe6, 0xe9, 0xf5),
        border:        Color::Rgb(0xe9, 0xc4, 0x6a),
        keyword:       fg_bold(Color::Rgb(0xe9, 0xc4, 0x6a)),
        builtin:       fg(Color::Rgb(0x9e, 0xe7, 0xff)),
        rstype:        fg_bold(Color::Rgb(0xc8, 0xd3, 0xf5)),
        function:      fg(Color::Rgb(0x8f, 0xa8, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0xc9, 0xa0, 0xff)),
        string:        fg(Color::Rgb(0x9f, 0xe0, 0xb0)),
        fstring_prefix:fg_bold(Color::Rgb(0xc4, 0xf0, 0xd0)),
        comment:       fg_italic(Color::Rgb(0x6a, 0x71, 0x93)),
        number:        fg(Color::Rgb(0xff, 0x9e, 0x5e)),
        constant:      fg_bold(Color::Rgb(0xf5, 0xdc, 0x9c)),
        decorator:     fg_italic(Color::Rgb(0xc9, 0xa0, 0xff)),
        property:      fg(Color::Rgb(0xb8, 0xc8, 0xff)),
        operator:      fg(Color::Rgb(0xf5, 0xdc, 0x9c)),
        punctuation:   fg(Color::Rgb(0x6a, 0x71, 0x93)),
    }
}

fn abyss() -> Theme {
    // The deep sea: bioluminescent teal keywords, violet types, seafoam
    // strings, coral numbers in near-black water. Same palette as the kitty,
    // nvim and kshell Abyss themes.
    Theme {
        fg:            Color::Rgb(0xd2, 0xf4, 0xf1),
        bg:            Color::Rgb(0x02, 0x0c, 0x14),
        selection_bg:  Color::Rgb(0x0f, 0x2f, 0x3d),
        line_number:   Style::new().fg(Color::Rgb(0x3f, 0x6e, 0x7a)),
        tilde:         Style::new().fg(Color::Rgb(0x0f, 0x2f, 0x3d)),
        status_bg:     Color::Rgb(0x0a, 0x1a, 0x26),
        status_fg:     Color::Rgb(0xd2, 0xf4, 0xf1),
        border:        Color::Rgb(0x2e, 0xe6, 0xd6),
        keyword:       fg_bold(Color::Rgb(0x2e, 0xe6, 0xd6)),
        builtin:       fg(Color::Rgb(0x7f, 0xf3, 0xe9)),
        rstype:        fg_bold(Color::Rgb(0x8c, 0x7b, 0xff)),
        function:      fg(Color::Rgb(0x8c, 0xc6, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0xb3, 0xa8, 0xff)),
        string:        fg(Color::Rgb(0x5c, 0xff, 0xb8)),
        fstring_prefix:fg_bold(Color::Rgb(0x9d, 0xff, 0xd6)),
        comment:       fg_italic(Color::Rgb(0x3f, 0x6e, 0x7a)),
        number:        fg(Color::Rgb(0xff, 0x8f, 0xa3)),
        constant:      fg_bold(Color::Rgb(0xff, 0xb8, 0x6b)),
        decorator:     fg_italic(Color::Rgb(0xb3, 0xa8, 0xff)),
        property:      fg(Color::Rgb(0xd2, 0xf4, 0xf1)),
        operator:      fg(Color::Rgb(0x7f, 0xf3, 0xe9)),
        punctuation:   fg(Color::Rgb(0x3f, 0x6e, 0x7a)),
    }
}

fn forge() -> Theme {
    // A smithy at night: molten orange keywords, white-gold types, cooled
    // steel strings, ember-red numbers on soot. Same palette as the kitty,
    // nvim and kshell Forge themes.
    Theme {
        fg:            Color::Rgb(0xf6, 0xe7, 0xd8),
        bg:            Color::Rgb(0x14, 0x0d, 0x09),
        selection_bg:  Color::Rgb(0x3a, 0x24, 0x14),
        line_number:   Style::new().fg(Color::Rgb(0x7d, 0x61, 0x52)),
        tilde:         Style::new().fg(Color::Rgb(0x2e, 0x1e, 0x14)),
        status_bg:     Color::Rgb(0x24, 0x17, 0x0f),
        status_fg:     Color::Rgb(0xf6, 0xe7, 0xd8),
        border:        Color::Rgb(0xff, 0x7a, 0x1a),
        keyword:       fg_bold(Color::Rgb(0xff, 0x7a, 0x1a)),
        builtin:       fg(Color::Rgb(0xff, 0xa4, 0x5c)),
        rstype:        fg_bold(Color::Rgb(0xff, 0xd2, 0x7a)),
        function:      fg(Color::Rgb(0xff, 0xf3, 0xe0)),
        lifetime:      fg_italic(Color::Rgb(0xe0, 0x7a, 0x9a)),
        string:        fg(Color::Rgb(0x8f, 0xb4, 0xd0)),
        fstring_prefix:fg_bold(Color::Rgb(0xb4, 0xcf, 0xe3)),
        comment:       fg_italic(Color::Rgb(0x7d, 0x61, 0x52)),
        number:        fg(Color::Rgb(0xff, 0x4a, 0x3d)),
        constant:      fg_bold(Color::Rgb(0xff, 0xe4, 0xab)),
        decorator:     fg_italic(Color::Rgb(0xb8, 0xd4, 0x6a)),
        property:      fg(Color::Rgb(0xf6, 0xe7, 0xd8)),
        operator:      fg(Color::Rgb(0xff, 0xa4, 0x5c)),
        punctuation:   fg(Color::Rgb(0x7d, 0x61, 0x52)),
    }
}

fn frost() -> Theme {
    // The polar night: glacier-blue keywords, aurora-green types, aurora-pink
    // strings, low-sun gold numbers. Same palette as the kitty, nvim and
    // kshell Frost themes.
    Theme {
        fg:            Color::Rgb(0xe6, 0xf4, 0xff),
        bg:            Color::Rgb(0x07, 0x10, 0x1b),
        selection_bg:  Color::Rgb(0x1c, 0x35, 0x50),
        line_number:   Style::new().fg(Color::Rgb(0x5a, 0x75, 0x90)),
        tilde:         Style::new().fg(Color::Rgb(0x1a, 0x2a, 0x3e)),
        status_bg:     Color::Rgb(0x12, 0x20, 0x33),
        status_fg:     Color::Rgb(0xe6, 0xf4, 0xff),
        border:        Color::Rgb(0xa6, 0xe1, 0xff),
        keyword:       fg_bold(Color::Rgb(0xa6, 0xe1, 0xff)),
        builtin:       fg(Color::Rgb(0x7f, 0xe7, 0xf2)),
        rstype:        fg_bold(Color::Rgb(0x74, 0xf7, 0xb5)),
        function:      fg(Color::Rgb(0xff, 0xff, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0xc7, 0x9b, 0xff)),
        string:        fg(Color::Rgb(0xff, 0x9b, 0xd2)),
        fstring_prefix:fg_bold(Color::Rgb(0xff, 0xc2, 0xe3)),
        comment:       fg_italic(Color::Rgb(0x5a, 0x75, 0x90)),
        number:        fg(Color::Rgb(0xf2, 0xe3, 0x9a)),
        constant:      fg_bold(Color::Rgb(0xff, 0xf2, 0xc2)),
        decorator:     fg_italic(Color::Rgb(0xc7, 0x9b, 0xff)),
        property:      fg(Color::Rgb(0xcd, 0xee, 0xff)),
        operator:      fg(Color::Rgb(0xa6, 0xe1, 0xff)),
        punctuation:   fg(Color::Rgb(0x5a, 0x75, 0x90)),
    }
}

fn phosphor() -> Theme {
    // A green-screen terminal: P1 phosphor keywords, pale afterglow types,
    // cool green strings, the amber warning lamp for numbers. Same palette
    // as the kitty, nvim and kshell Phosphor themes.
    Theme {
        fg:            Color::Rgb(0xb4, 0xf5, 0xc6),
        bg:            Color::Rgb(0x02, 0x0a, 0x05),
        selection_bg:  Color::Rgb(0x0f, 0x3a, 0x1e),
        line_number:   Style::new().fg(Color::Rgb(0x2e, 0x6b, 0x44)),
        tilde:         Style::new().fg(Color::Rgb(0x0f, 0x2a, 0x18)),
        status_bg:     Color::Rgb(0x0a, 0x1f, 0x12),
        status_fg:     Color::Rgb(0xb4, 0xf5, 0xc6),
        border:        Color::Rgb(0x39, 0xff, 0x7a),
        keyword:       fg_bold(Color::Rgb(0x39, 0xff, 0x7a)),
        builtin:       fg(Color::Rgb(0x8c, 0xff, 0xb0)),
        rstype:        fg_bold(Color::Rgb(0xc8, 0xff, 0xd8)),
        function:      fg(Color::Rgb(0xe8, 0xff, 0xef)),
        lifetime:      fg_italic(Color::Rgb(0xb4, 0xe8, 0x5a)),
        string:        fg(Color::Rgb(0x7a, 0xff, 0xc8)),
        fstring_prefix:fg_bold(Color::Rgb(0xb8, 0xff, 0xe2)),
        comment:       fg_italic(Color::Rgb(0x2e, 0x6b, 0x44)),
        number:        fg(Color::Rgb(0xff, 0xb0, 0x00)),
        constant:      fg_bold(Color::Rgb(0xff, 0xd0, 0x66)),
        decorator:     fg_italic(Color::Rgb(0x4a, 0xd6, 0xc2)),
        property:      fg(Color::Rgb(0xb4, 0xf5, 0xc6)),
        operator:      fg(Color::Rgb(0x8c, 0xff, 0xb0)),
        punctuation:   fg(Color::Rgb(0x2e, 0x6b, 0x44)),
    }
}

fn phosphor_ultraviolet() -> Theme {
    // Phosphor Ultraviolet: a hot-pink phosphor on a violet-black tube,
    // blush afterglow types, lavender strings, the ultraviolet lamp for numbers.
    // Phosphor recoloured the way kshell's scripts/theme-variants.py does it;
    // same palette as the kitty and nvim phosphor-ultraviolet themes.
    Theme {
        fg:            Color::Rgb(0xf5, 0xc6, 0xec),
        bg:            Color::Rgb(0x0a, 0x02, 0x09),
        selection_bg:  Color::Rgb(0x3a, 0x0f, 0x34),
        line_number:   Style::new().fg(Color::Rgb(0x6b, 0x2e, 0x63)),
        tilde:         Style::new().fg(Color::Rgb(0x2a, 0x0f, 0x26)),
        status_bg:     Color::Rgb(0x1f, 0x0a, 0x1c),
        status_fg:     Color::Rgb(0xf5, 0xc6, 0xec),
        border:        Color::Rgb(0xff, 0x4f, 0xd8),
        keyword:       fg_bold(Color::Rgb(0xff, 0x4f, 0xd8)),
        builtin:       fg(Color::Rgb(0xff, 0x9c, 0xe8)),
        rstype:        fg_bold(Color::Rgb(0xff, 0xd0, 0xf4)),
        function:      fg(Color::Rgb(0xfd, 0xea, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0xff, 0x4f, 0xd8)),
        string:        fg(Color::Rgb(0xc0, 0x8c, 0xff)),
        fstring_prefix:fg_bold(Color::Rgb(0xe0, 0xc8, 0xff)),
        comment:       fg_italic(Color::Rgb(0x6b, 0x2e, 0x63)),
        number:        fg(Color::Rgb(0xa0, 0x70, 0xff)),
        constant:      fg_bold(Color::Rgb(0xc9, 0xa8, 0xff)),
        decorator:     fg_italic(Color::Rgb(0x8c, 0x9c, 0xff)),
        property:      fg(Color::Rgb(0xf5, 0xc6, 0xec)),
        operator:      fg(Color::Rgb(0xff, 0x9c, 0xe8)),
        punctuation:   fg(Color::Rgb(0x6b, 0x2e, 0x63)),
    }
}

fn sakura() -> Theme {
    // A garden at dusk in blossom season: petal-pink keywords, lantern-gold
    // types, young-leaf strings, wisteria numbers on plum. Same palette as
    // the kitty, nvim and kshell Sakura themes.
    Theme {
        fg:            Color::Rgb(0xfb, 0xef, 0xf4),
        bg:            Color::Rgb(0x15, 0x0b, 0x12),
        selection_bg:  Color::Rgb(0x3a, 0x1f, 0x30),
        line_number:   Style::new().fg(Color::Rgb(0x8c, 0x6b, 0x80)),
        tilde:         Style::new().fg(Color::Rgb(0x2e, 0x1a, 0x28)),
        status_bg:     Color::Rgb(0x24, 0x13, 0x1f),
        status_fg:     Color::Rgb(0xfb, 0xef, 0xf4),
        border:        Color::Rgb(0xff, 0x8f, 0xb8),
        keyword:       fg_bold(Color::Rgb(0xff, 0x8f, 0xb8)),
        builtin:       fg(Color::Rgb(0xff, 0xb8, 0xd2)),
        rstype:        fg_bold(Color::Rgb(0xff, 0xcb, 0x7a)),
        function:      fg(Color::Rgb(0xff, 0xf6, 0xfa)),
        lifetime:      fg_italic(Color::Rgb(0xc9, 0xb6, 0xff)),
        string:        fg(Color::Rgb(0xa8, 0xd8, 0xa0)),
        fstring_prefix:fg_bold(Color::Rgb(0xc8, 0xeb, 0xc2)),
        comment:       fg_italic(Color::Rgb(0x8c, 0x6b, 0x80)),
        number:        fg(Color::Rgb(0xa9, 0x8b, 0xff)),
        constant:      fg_bold(Color::Rgb(0xff, 0xe1, 0xac)),
        decorator:     fg_italic(Color::Rgb(0x8e, 0xd8, 0xd8)),
        property:      fg(Color::Rgb(0xfb, 0xef, 0xf4)),
        operator:      fg(Color::Rgb(0xff, 0xb8, 0xd2)),
        punctuation:   fg(Color::Rgb(0x8c, 0x6b, 0x80)),
    }
}

fn tempest() -> Theme {
    // A thunderstorm at sea: storm-blue keywords, flash-white types, rain
    // cyan strings, bolt-yellow numbers. Same palette as the kitty, nvim and
    // kshell Tempest themes.
    Theme {
        fg:            Color::Rgb(0xe1, 0xe8, 0xf5),
        bg:            Color::Rgb(0x08, 0x0a, 0x11),
        selection_bg:  Color::Rgb(0x23, 0x2b, 0x48),
        line_number:   Style::new().fg(Color::Rgb(0x56, 0x61, 0x7a)),
        tilde:         Style::new().fg(Color::Rgb(0x1c, 0x22, 0x34)),
        status_bg:     Color::Rgb(0x14, 0x1a, 0x28),
        status_fg:     Color::Rgb(0xe1, 0xe8, 0xf5),
        border:        Color::Rgb(0x8f, 0xa3, 0xff),
        keyword:       fg_bold(Color::Rgb(0x8f, 0xa3, 0xff)),
        builtin:       fg(Color::Rgb(0xb8, 0xc5, 0xff)),
        rstype:        fg_bold(Color::Rgb(0xe6, 0xeb, 0xff)),
        function:      fg(Color::Rgb(0xff, 0xff, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0xc5, 0x9b, 0xff)),
        string:        fg(Color::Rgb(0x7f, 0xd6, 0xff)),
        fstring_prefix:fg_bold(Color::Rgb(0xb0, 0xe7, 0xff)),
        comment:       fg_italic(Color::Rgb(0x56, 0x61, 0x7a)),
        number:        fg(Color::Rgb(0xff, 0xe4, 0x5c)),
        constant:      fg_bold(Color::Rgb(0xff, 0xf0, 0x9a)),
        decorator:     fg_italic(Color::Rgb(0xc5, 0x9b, 0xff)),
        property:      fg(Color::Rgb(0xe1, 0xe8, 0xf5)),
        operator:      fg(Color::Rgb(0xb8, 0xc5, 0xff)),
        punctuation:   fg(Color::Rgb(0x56, 0x61, 0x7a)),
    }
}

fn obsidian() -> Theme {
    // Volcanic glass: violet-grey sheen keywords, cold white types, pale
    // ice strings and one ember orange for numbers, on near-pure black.
    // Same palette as the kitty, nvim and kshell Obsidian themes.
    Theme {
        fg:            Color::Rgb(0xde, 0xdc, 0xe6),
        bg:            Color::Rgb(0x05, 0x05, 0x06),
        selection_bg:  Color::Rgb(0x26, 0x23, 0x2f),
        line_number:   Style::new().fg(Color::Rgb(0x5e, 0x5a, 0x6e)),
        tilde:         Style::new().fg(Color::Rgb(0x1c, 0x1b, 0x22)),
        status_bg:     Color::Rgb(0x14, 0x13, 0x18),
        status_fg:     Color::Rgb(0xde, 0xdc, 0xe6),
        border:        Color::Rgb(0xab, 0xa3, 0xc9),
        keyword:       fg_bold(Color::Rgb(0xab, 0xa3, 0xc9)),
        builtin:       fg(Color::Rgb(0xd4, 0xce, 0xe8)),
        rstype:        fg_bold(Color::Rgb(0xf1, 0xf3, 0xfa)),
        function:      fg(Color::Rgb(0xff, 0xff, 0xff)),
        lifetime:      fg_italic(Color::Rgb(0x8e, 0x9c, 0xde)),
        string:        fg(Color::Rgb(0xa9, 0xc6, 0xe8)),
        fstring_prefix:fg_bold(Color::Rgb(0xcc, 0xde, 0xf2)),
        comment:       fg_italic(Color::Rgb(0x5e, 0x5a, 0x6e)),
        number:        fg(Color::Rgb(0xff, 0x6a, 0x2b)),
        constant:      fg_bold(Color::Rgb(0xff, 0x9a, 0x6a)),
        decorator:     fg_italic(Color::Rgb(0x8e, 0x9c, 0xde)),
        property:      fg(Color::Rgb(0xde, 0xdc, 0xe6)),
        operator:      fg(Color::Rgb(0xd4, 0xce, 0xe8)),
        punctuation:   fg(Color::Rgb(0x5e, 0x5a, 0x6e)),
    }
}

fn dusk() -> Theme {
    // The sky just after sunset: lavender keywords, peach functions, mint
    // strings and honey numbers on a plum-indigo ground. Same palette as the
    // kitty, nvim and kshell Dusk themes (kshell's scripts/calm-themes.py).
    Theme {
        fg:            Color::Rgb(0xe4, 0xdc, 0xf3),
        bg:            Color::Rgb(0x16, 0x12, 0x2a),
        selection_bg:  Color::Rgb(0x34, 0x2b, 0x57),
        line_number:   Style::new().fg(Color::Rgb(0x8a, 0x80, 0xa6)),
        tilde:         Style::new().fg(Color::Rgb(0x21, 0x1b, 0x3a)),
        status_bg:     Color::Rgb(0x11, 0x0e, 0x21),
        status_fg:     Color::Rgb(0xe4, 0xdc, 0xf3),
        border:        Color::Rgb(0xb3, 0x9d, 0xf2),
        keyword:       fg_bold(Color::Rgb(0xb3, 0x9d, 0xf2)),
        builtin:       fg(Color::Rgb(0x8f, 0xb0, 0xf5)),
        rstype:        fg_bold(Color::Rgb(0xed, 0xe7, 0xfa)),
        function:      fg(Color::Rgb(0xf4, 0xae, 0x8a)),
        lifetime:      fg_italic(Color::Rgb(0x8f, 0xb0, 0xf5)),
        string:        fg(Color::Rgb(0x9e, 0xd4, 0xb8)),
        fstring_prefix:fg_bold(Color::Rgb(0xb9, 0xe5, 0xcf)),
        comment:       fg_italic(Color::Rgb(0x6f, 0x66, 0x8f)),
        number:        fg(Color::Rgb(0xeb, 0xc9, 0x7f)),
        constant:      fg_bold(Color::Rgb(0xf0, 0x9a, 0x8a)),
        decorator:     fg_italic(Color::Rgb(0xf0, 0x8f, 0xa5)),
        property:      fg(Color::Rgb(0xe5, 0x8f, 0xb6)),
        operator:      fg(Color::Rgb(0xb4, 0xac, 0xcb)),
        punctuation:   fg(Color::Rgb(0x98, 0x90, 0xb5)),
    }
}

/// kshell's Chameleon: the palette kshell builds from the wallpaper
/// (`~/.config/kshell/chameleon.json`, from the same table as the calm
/// themes), mapped the way Dusk's is. Read again whenever the file changes —
/// a stat a call, the file only when it's new. Dusk's until there is one.
fn chameleon() -> Theme {
    use std::sync::Mutex;
    use std::time::SystemTime;
    static CACHE: Mutex<Option<(SystemTime, Theme)>> = Mutex::new(None);

    let Some(path) = std::env::var_os("HOME").map(|h| std::path::PathBuf::from(h).join(".config/kshell/chameleon.json")) else {
        return dusk();
    };
    let Ok(modified) = std::fs::metadata(&path).and_then(|m| m.modified()) else { return dusk() };
    let mut cache = CACHE.lock().unwrap_or_else(|e| e.into_inner());
    if let Some((seen, theme)) = cache.as_ref() {
        if *seen == modified {
            return theme.clone();
        }
    }
    let read = || -> Option<Theme> {
        let text = std::fs::read_to_string(&path).ok()?;
        let json: serde_json::Value = serde_json::from_str(&text).ok()?;
        let p = json.get("palette")?;
        let c = |key: &str| -> Option<Color> {
            let hex = p.get(key)?.as_str()?.trim_start_matches('#');
            let v = u32::from_str_radix(hex.get(..6)?, 16).ok()?;
            Some(Color::Rgb((v >> 16) as u8, (v >> 8) as u8, v as u8))
        };
        Some(Theme {
            fg:            c("text")?,
            bg:            c("bg")?,
            selection_bg:  c("selection")?,
            line_number:   fg(c("dim")?),
            tilde:         fg(c("bg_light")?),
            status_bg:     c("bg_dark")?,
            status_fg:     c("text")?,
            border:        c("accent")?,
            keyword:       fg_bold(c("keyword")?),
            builtin:       fg(c("kind")?),
            rstype:        fg_bold(c("type")?),
            function:      fg(c("func")?),
            lifetime:      fg_italic(c("kind")?),
            string:        fg(c("string")?),
            fstring_prefix:fg_bold(c("string_b")?),
            comment:       fg_italic(c("comment")?),
            number:        fg(c("number")?),
            constant:      fg_bold(c("boolean")?),
            decorator:     fg_italic(c("special")?),
            property:      fg(c("property")?),
            operator:      fg(c("operator")?),
            punctuation:   fg(c("punct")?),
        })
    };
    match read() {
        Some(theme) => {
            *cache = Some((modified, theme.clone()));
            theme
        }
        None => dusk(),
    }
}
