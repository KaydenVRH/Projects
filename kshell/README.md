# kshell

A scriptable, moldable desktop shell for macOS — the closest thing to
[Quickshell](https://quickshell.org) that macOS allows. Written in **Swift**
(AppKit + SwiftUI), configured with **TOML**, scriptable with **JavaScriptCore**.

The goal is a shell you own: bars, widgets, panels and launchers that you
describe in a config file and drive with scripts — not a fixed status bar.

## Status

In daily use as a full sketchybar replacement: one bar per display with
built-in and JavaScript widgets, live-reloading config, overlay panels and
launchers (apps, themes, wallpapers), a music player with playlists, a
Bluetooth menu, a media island and a notification centre that agents post to.
What is left is packaging — see the roadmap.

## Build & run

```sh
./scripts/build.sh          # release build
./scripts/run.sh            # build + run (seeds ~/.config/kshell/config.toml)
```

`build.sh` signs the binary with your Apple Development identity when there is
one. An ad-hoc signature changes with every build and macOS forgets the
permissions it gave the old one (calendar access, Accessibility). The binary
carries its own Info.plist (`Support/Info.plist`, linked into `__TEXT`) with
the bundle id and the reason it gives for wanting the calendar.

Or directly:

```sh
swift build && swift run kshell
```

`swift run` / `.build/debug/kshell` runs as an accessory app (no Dock icon)
with one bar per display. Ctrl-C to quit.

## Configuration

`~/.config/kshell/config.toml` (copied from `config/config.example.toml` on
first run). The file is watched — saving reloads the bar live.

```toml
[bar]
height    = 34
edge      = "top"        # top | bottom
margin_x  = 0
blur      = true
background = "#2d353bAA" # RRGGBBAA (alpha last), or 0xAARRGGBB
font      = "Hack Nerd Font"
font_size = 14

[theme]
name       = "Synthwave"  # written by the theme switcher
accent     = "#83c092"    # icons  (primary accent)
highlight  = "#7fbbb3"    # labels (secondary accent)
foreground = "#d3c6aa"
dim        = "#859289"    # muted text
mid        = "#7fbbb3"
background = "#2d353bAA"  # bar background

[[bar.left]]
type = "apple"
icon_hex = "f8ff"
icon_color = "$accent"    # any [theme] color, as a $token

[[bar.right]]
type = "clock"
format = "EEE h:mm a"
```

Colors accept `#RRGGBB`, `#RRGGBBAA` (alpha last) or `0xAARRGGBB` (alpha
first). Icons can be written as a literal `icon = ""` or as an ASCII
codepoint `icon_hex = "f8ff"` (handy because Private-Use glyphs are awkward to
paste).

Any color may instead be a **token** — `$accent`, `$highlight`, `$foreground`,
`$dim`, `$mid`, `$background` — resolved from `[theme]`. That way re-colouring
the whole bar only means rewriting that one section, which is what the theme
switcher does.

## Widgets

| type | fields | notes |
|---|---|---|
| `apple` | `icon_hex`, `icon_font` | Apple logo, drawn from `SF Pro Display` |
| `workspaces` | `workspaces` = "1,2,…", `focused_color`, `unfocused_color`, `hide_empty` | aerospace; click to switch. Discovered live from aerospace when no list is given. `hide_empty` (default `true`) shows only the focused workspace and those holding windows, like sketchybar |
| `chevron` | `icon_hex` | separator glyph |
| `spacer` | — | flexible gap |
| `text` | `icon`, `text`, colors | static |
| `front_app` | — | frontmost app name |
| `clock` | `format`, `interval` | DateFormatter pattern; click opens the calendar (unless `action` is set) |
| `cpu` / `ram` | `interval` | percent |
| `battery` | `interval` | percent + charge icon |
| `wifi` | `interval` | power-state icon (+ SSID if permitted) |
| `volume` | `interval`, `action` | percent + mute, via CoreAudio |
| `bluetooth` | `interval` | controller power state |
| `caffeine` | `icon_color`, `on_color` | keep-awake: click to keep the Mac and display from sleeping; the cup lights up (`on_color`) and reads "awake" while on |
| `js` | `file`/`source`, `interval`, `events` | user JavaScript widget (see below) |
| `script` | `command`, `interval`, `icon`, `separator`, `action` | runs a shell command; stdout becomes the label (or `icon<sep>label`) |

Per-widget overrides: `icon`, `icon_hex`, `icon_color`, `label_color`,
`color`, `padding`, `spacing`, `icon_font`.

Scrolling over a widget: `volume` turns it up and down (3% a mouse-wheel notch,
smooth on a trackpad, unmuting as it goes up), and `workspaces` steps to the
next or previous workspace, one per flick. SwiftUI on macOS has no scroll-wheel
modifier and a view laid over a widget would take its clicks, so the hovered
widget registers itself with `BarScroll` and one app-wide monitor hands it the
bar's scroll events.

Built-in events: `app_launcher_{toggle,open,close}`,
`script_launcher_{toggle,open,close}`, `wallpaper_launcher_{toggle,open,close}`,
`bluetooth_menu_{toggle,open,close}`, `bluetooth_toggle <name>`, `bluetooth_power on|off`,
`theme_launcher_{toggle,open,close}`, `media_center_{toggle,open,close}`,
`media_{play_pause,next,previous}`, `bar_{hide,show,toggle}`, `config_reload`,
`clipboard_{toggle,open,close,clear}`, `power_menu_{toggle,open,close}`,
`calendar_{toggle,open,close}`, `claude_{toggle,open,close}`, `keep_awake_toggle`.

## Events (IPC)

Push events into the running shell from scripts or your window manager:

```sh
kshell trigger media_changed
kshell trigger aerospace_workspace_change FOCUSED_WORKSPACE=2
```

Notifications can be posted the same way, which is how scripts put something in
the shell's own centre:

```sh
kshell notify "Download finished" "Song.m4a" --app=Music --bundle=com.apple.Music
kshell notify "Build failed" --tone=error --action="open -a Terminal"
kshell trigger notify '{"title":"Hi","body":"posted straight to the socket"}'
kshell trigger notification_center_toggle
```

`--tone` is `info` (default), `success`, `warning` or `error`; `--bundle` lets the
card borrow an app's icon; `--action` runs a command when the card is chosen.
The events are `notify`, `notification_center_{toggle,open,close}` and
`notification_clear`.

The socket lives at `~/Library/Application Support/kshell/kshell.sock`. The
`workspaces` widget already listens for `aerospace_workspace_change` (and polls
as a fallback). To make workspace switches instant, point aerospace at kshell
instead of sketchybar:

```toml
# ~/.aerospace.toml
exec-on-workspace-change = ['/bin/bash', '-c',
  'kshell trigger aerospace_workspace_change FOCUSED_WORKSPACE=$AEROSPACE_FOCUSED_WORKSPACE']
```

## Workspace transitions (`[workspaces]`)

aerospace switches a workspace in one frame: the old windows jump to a corner,
the new ones jump into place. Route the switch through kshell and the windows
slide instead: the old workspace slides out to one side and the new one comes
in from the other, over a wallpaper that stays still. Windows lean into the
motion and their edges glow in the theme's colours while they move.

```toml
# ~/.aerospace.toml
alt-1   = 'exec-and-forget $HOME/.local/bin/kshell workspace 1'
alt-tab = 'exec-and-forget $HOME/.local/bin/kshell workspace back-and-forth'
```

`kshell workspace` takes a workspace name, `next`, `prev` or `back-and-forth`.
`kshell move <workspace>` sends the focused window there (bind it to
`alt-shift-<n>`): the window flies off towards that workspace, shrinking into
the distance, and the windows it leaves behind grow from where they were into
the room it made, cross-fading from how they looked to how they look now.
Clicking or scrolling the `workspaces` widget goes the same way. If kshell
isn't running, the command runs aerospace itself, so the keys never go dead.

```toml
[workspaces]
transition = "slide"   # slide | none
duration   = 0.42      # seconds for a window to settle
glow       = true      # neon edges while moving
slant      = true      # lean into the motion
glass_blur = 12        # translucent windows' blur: your terminal's background_blur
```

How it works: macOS gives no other app the compositor, so a window manager
can only place windows, and they jump. kshell covers the display with a picture
of it (ScreenCaptureKit, leaving out its own bar and frame, which stay live on
top), has aerospace switch underneath, waits for the new windows to land, and
takes a picture of those. Each window is cut out of a picture of the whole
display, so translucent windows keep the blur behind them. The pictures slide,
and when they come to rest the overlay fades into the real windows, which by
then are in exactly those positions.

**Live wallpapers.** With an lwp shader wallpaper running (the Eclipse theme's,
say), the desktop doesn't freeze for the switch: lwp lifts its wallpaper over the
display's windows (`/tmp/lwp/cover`), hiding the real ones, and the pictures
slide over a wallpaper that keeps moving. The theme's own desktop decoration is
lifted with it. Translucent windows (a terminal with `background_opacity`)
can't be captured on their own — every capture API returns their see-through
background as opaque grey — so lwp puts a black backdrop and then a white one
under them, and the difference between the two pictures gives each pixel's own
colour and alpha (`Matte`). They then slide as real glass: the live wallpaper
through them, blurred as macOS blurs it. At the end the glass is frozen for a
moment while the wallpaper drops back, because macOS only refreshes a covered
window's blur a frame or two after it shows again.

Needs **Screen Recording** permission for kshell (macOS asks the first time).
Without it, with Reduce Motion on, or for a workspace that is already showing
on another display, it switches without the animation. Motion starts about
75 ms after the key.

## Panels & launchers

`OverlayPanel` is a reusable, key-capable panel that grows out of a screen edge;
`OverlayLauncher` drives it. Opening is a fluid morph rather than a slide: the
panel starts as a small pill resting on the edge it is anchored to and swells
into its full size — widening about its centre and reaching away from the edge —
with its outline and its glass travelling with it. The contents keep their final
size and stay pinned to that edge, so the growing outline *reveals* them instead
of reflowing them. A panel is anchored to one edge (`OverlayEdge`) and sits clear
of the screen's edge by the panel margin, which puts it flush against the frame's
inner edge.

While the frame is on, a panel has no material of its own: its glass and tint are
another piece of the frame's, in the frame's own window (two material views in one
window render alike; in different windows they never do), so a panel meets the
frame with no seam. The panel's outline carries caelestia-style concave fillets on
the corners that touch the frame, so it reads as attached, and its own window
draws only content, masked to the same outline. With the frame off, a panel goes
back to its own frosted material and convex corners (`SheetShape`), flush with the
screen's edge.

### Motion

Everything moves on springs, in the spirit of the Quickshell rices (caelestia
especially). `Surfaces/Motion.swift` is the one place they are tuned:

- **Panels are two springs** (`PanelMotion`). One widens the pill along its
  edge. The other reaches it out from the edge, and once the panel has arrived
  that spring's swing becomes a **jelly wobble**. The panel stretches out and
  narrows, then squashes and bulges, a few times over and smaller each time.
  The content inside is squished along with it, so the whole thing reads as one
  soft body (`PanelPose`, `Jelly`). The wobble is a fixed depth in points (up to
  about 28), not a fraction of the panel, so tall panels don't fling. A spring
  keeps its velocity, so a panel closed half-way through opening turns round
  mid-flight. While a panel grows, the content drifts in from the edge and
  fades up.
- **The jelly needs room past the panel.** While a panel moves, its window
  carries slack out from the edge and a little on each side. Once it is at
  rest, the window shrinks back to exactly the panel, so no invisible strip is
  left to swallow clicks meant for the app behind. That strip was why panels
  stopped bouncing in the first place.
- **The springs are stepped on the display's own refresh** (a `CADisplayLink`,
  60–120 Hz). They are integrated in 1 ms slices, so they move identically at
  any frame rate. The media island moves the same way.
- **Inside panels, the shared SwiftUI springs are** `.kSelect`, `.kHover`,
  `.kLayout` and `.kBouncy`:
  - Rows cascade in one after another, rising out of a blur, when a panel opens
    or a list is swapped (a new filter, a new tab). Rows that only scroll into
    view are left alone.
  - The armed highlight in the launchers is one shape that glides from row to
    row.
  - Grid icons hop on hover, and buttons squash and bounce when pressed.
  - In the bar, the focused workspace sits in a pill that springs from
    workspace to workspace, and workspaces that appear or empty out pop in and
    out.
- **The menus share one look** (`Surfaces/Kit.swift`):
  - **Header:** an icon on an accent tile that pops in, with a live subtitle.
  - **Rows:** soft cards, with one glowing highlight that glides between them.
  - **Devices and toggles:** round icon bubbles that pulse while a device is
    connected, and a toggle whose knob stretches as it travels.
  - **Key hints:** drawn as keycaps along the foot of each menu.
  - **Wallpapers:** the picker shows the armed wallpaper big, drifting slowly,
    over a two-column grid.
  - **Themes:** the picker fans each theme's colours out as discs.
  - **Media island:** takes the cover's colour, with the same wave line and
    controls as the music panel.
- **The Stark HUD** (`Surfaces/Hud.swift`) is the trademark theme's own look,
  which no other theme gets. It turns on for the theme named Stark, or any
  theme with `effects = "hud"` in `[theme]`:
  - **Switching to it** plays a boot sequence across every display: the screen
    dims, rings blossom out of a hex core, a status log types itself out, and
    a scan line sweeps down. `kshell trigger hud_boot` replays it.
  - **Panels have their own shape and motion.** Each is a HUD readout: the
    free corners chamfered evenly, a raised tab in the middle of the edge
    furthest from the frame, straight flanges where it meets the frame
    (`PanelStyle.hud`).
  - **Opening is a projection** (`StarkPanelMotion`): four corner brackets
    slam in from outside and lock onto where the panel will be, a wireframe of
    its outline traces itself round, and the panel resolves inside it as a
    hologram — interlaced scanlines thickening into a solid surface
    (`PanelStyle.interlace`, which glass and content share) while a scan beam
    sweeps it from the far edge and the content flickers on. "◢ LINK
    ESTABLISHED" flashes beside it. The panel never moves or grows: a
    projection appears where it's aimed. Header titles type themselves out
    behind a block cursor.
  - **Closing derezzes it:** the picture thins back into scanlines,
    flickering, and is gone; the wireframe holds the shape a moment longer and
    erases itself; the brackets let go.
  - **Open menus** carry scanlines, a slow falling scan band and a glowing
    outline.
  - **Inside menus**, rows are hard-edged cells with cut corners, and the
    selection is a targeting reticle that glides between them. Headers put
    their icon in a hexagon inside a turning ring, with titles in spaced
    capitals. Key hints read `[KEY] LABEL`, and icons and toggles go hexagonal
    and angular.
  - **The frame** gets glowing corner brackets and a light that runs round the
    screen's edge.
  - **The bar** gets a ruled, glowing baseline with a periodic sweep, and the
    focused workspace sits in a bracket.
  - **The music card** turns the cover into a disc inside counter-rotating
    rings, with the spectrum flaring out of it as a ring of bars and a
    hexagonal play button.
  - Everything that loops is a Core Animation animation, so it runs in the
    render server instead of redrawing the shell every frame.
  - `kshell trigger theme_apply <name>` applies any theme by name, as the
    picker would.
- **Arcane** (`Surfaces/Arcane.swift`) is the second trademark theme: glow and
  particles where Stark has hard light. It turns on for the theme named Arcane,
  or `effects = "arcane"`. The particles are `CAEmitterLayer`s, so the render
  server simulates them:
  - **Switching to it** casts a magic circle across every display. Rings,
    runes and stars draw themselves, then flare and burst into sparks.
    `kshell trigger arcane_cast` replays it.
  - **The pointer** sheds sparks as it moves, more the faster it goes, and none
    while it rests. The pointer position is sampled, so this needs no input
    monitoring or permissions.
  - **Panels have their own shape and motion.** Free corners are scooped out
    in concave quarter-circles, like an ornate charm, while the corners that
    meet the frame keep their curved fillets (`PanelStyle.notch`).
  - **Opening is a summoning** (`ArcanePanelMotion`): a circle of runes — two
    counter-turning dashed rings and a star — spins open where the panel will
    stand, motes streaming into it. The panel materialises out of its heart as
    an orb and swells a little past its size, unfurling into its scooped shape
    (one corner value slides from round through square to the scoop, so it
    never pops), and latches onto the frame only once it's whole. It appears
    in place rather than growing out of its edge. Header titles write
    themselves in behind a glowing nib.
  - **Closing is a dispel:** the panel rounds back into an orb and implodes
    through the circle as it tightens and spins harder, then bursts into
    sparks that drift down as they fade.
  - **Open menus** keep a few motes drifting up from their foot and breathe a
    violet glow, with a shimmer passing across now and then.
  - **Inside menus:**
    - headers put their icon in a turning magic circle, with a gradient
      italic title and twinkling sparkles;
    - the selection is a violet-to-rose aura with a sparkle on its corner;
    - icons are glowing orbs with a spark in orbit;
    - key hints are glowing runestones.
  - **The frame** breathes violet-to-rose, with motes rising off its bottom
    edge and drifting up its sides.
  - **The bar** twinkles along its foot.
  - **The music card's** cover sits in a magic circle with orbiting sparks and
    a spectrum aura, and the play button is an orb of light.
  - **The wallpaper** is lwp's `arcane` shader: a summoning circle in
    perspective, a pillar of light, orbiting orbs and spiralling sparks.
- Stark's, Arcane's and Neon's motion are all `PanelTimeline`s
  (`Surfaces/PanelTimeline.swift`): each frame the timeline says where the
  panel is, its outline and how its content is drawn, and places the light it
  throws; `OverlayPanel` and `MediaIsland` just apply that, glass included.
- **Neon** (`Surfaces/Neon.swift`) is the third trademark theme: a cyberpunk
  city on tape, with neon tubes and tape glitches where Stark has holograms and
  Arcane has particles. It turns on for the theme named Neon, or
  `effects = "neon"`:
  - **Switching to it** glitches it in across every display. Slices of colour
    tear across the screen, a big KSHELL title splits into magenta and cyan,
    and a tape-rewind wipe clears it. `kshell trigger neon_boot` replays it.
  - **Menus** strike up like neon tubes, stuttering before they light, and
    jolt sideways through a glitch with colour slices flashing across them.
    Their outline is doubled, magenta with a cyan tube a hair off it like
    misregistered tape. They carry scanlines and a tracking band that rolls
    down now and then.
  - **Inside menus**, shapes lean forward:
    - headers put their icon on a slanted magenta tile, with heavy italic
      capitals split into colour fringes that jump now and then, and a
      blinking cursor;
    - the selection is a slanted magenta cell with a cyan echo and a ▶;
    - key hints are slanted tags.
  - **Panels have their own shape and motion.** Free corners are cut off
    straight — one big cut, one small — and they meet the frame with straight
    flanges instead of curved fillets (`PanelStyle.cut`; the glass, the mask
    and the tubes all share the one outline).
  - **Opening** is a timeline, not jelly (`NeonPanelMotion`): a line ignites
    along the edge, spreading from its centre; the panel extrudes out of it on
    a snappy spring with a scan head riding its leading edge; it lands with a
    few hard digital steps sideways, a signal locking on. Header titles decode
    out of noise left to right, and list rows cut in from alternating sides
    with a flicker instead of rising out of a blur.
  - **Closing** is an old CRT switching off: the picture runs white as it
    squashes into a line through its middle, the line pinches into a dot, the
    dot flashes out. The launchers, menus, notification cards and the media
    island all go this way. While a menu is open, a bad patch of tape tears
    across it now and then.
  - **The frame** is two neon tubes, with flickering signs in its corners.
  - **The desktop** has street signs behind the windows: ネオン街 ("neon town")
    down the right in a cyan box, one character buzzing now and then like a
    failing tube, and "Open 24H" in script low on the left.
  - **The pointer** leaves a short magenta streak with a cyan echo when it moves
    quickly; careful pointing leaves nothing.
  - **The bar** has a magenta-to-cyan tube along its foot with a glint running
    it, and the focused workspace sits in a slanted tag that strikes up with a
    stutter wherever it lands. Hovering a widget splits its label into colour
    fringes and jolts it.
  - **Notifications** take the tubes' colours (success cyan, warning yellow,
    error red, info magenta), with the app as a slanted tag, the title in
    colour fringes and the tone as slanted dashes down the edge.
  - **The music card's** cover stands in front of a synthwave sun and splits
    into cyan and magenta copies on the bass. The play button is a slanted
    block.
  - **The wallpaper** is lwp's `neon` shader: a striped sun behind a skyline
    with flickering windows and roof signs, wireframe mountains, a rolling
    grid floor, and VHS tracking.
  - As with the others, nothing animates on a screen-sized layer. Idle GPU
    measured about 50% with Neon, against about 65% with Arcane.
- **Eclipse** and **Abyss** (`Surfaces/Eclipse.swift`, `Surfaces/Abyss.swift`)
  are the fourth and fifth: the sky at totality, and the deep sea.
- **Eclipse menus come out of the sky.** With the Solar Slate wallpaper up,
  a centred menu is pulled out of the wallpaper: kshell works out where every
  floating slate is right now (`Surfaces/EclipseSlate.swift` repeats the
  shader's arithmetic, on the clock lwp publishes in `/tmp/lwp/clock`), picks
  a near one bitten at the same corner as a menu and close to its shape, asks
  lwp to lift it out of the picture (`/tmp/lwp/pull`), and flies a copy of it
  forward — off the sky, turning toward you, growing to the menu's size — until
  gold light rolls over it and it gives way to the menu beneath. Closing throws
  it back: the menu turns to slate glass, falls back to where that slate has
  drifted to, and the wallpaper takes it back as it lands.
- **Forge, Frost, Phosphor, Sakura and Tempest** are the newest five, each a
  whole look of its own — `Surfaces/<Name>.swift` for the theme and its kit,
  `Surfaces/<Name>Motion.swift` for how its panels come and go — turned on by
  the theme's name or `effects = "<name>"`. Each one has its own panel outline
  (a `PanelStyle` field, shared by the glass, the mask and the chrome), its own
  open and close timeline, menu chrome, frame, bar trim, pointer trail, switch
  animation, header, armed row, icon, toggle, pill, key hints, empty state,
  music cover and play button, theme-picker row, and an lwp wallpaper shader of
  the same name.
  - **Forge** — a smithy at night: molten orange and white-gold on soot.
    - *Panels* have free corners cut in two steps like a machined plate
      (`PanelStyle.step`). They are hammered out of a white-hot slab: it swells
      in and takes two blows, squashing flat, ringing a shock out and throwing
      a spray of sparks and slag off its edges each time, and cools from white
      through gold to its colours. Closing, it heats again, its top edge slumps
      molten (`PanelStyle.molten`) and it sinks into a spreading pool with
      embers lifting off.
    - *Menus* glow at the rim like fresh metal, riveted at the corners, coals
      along the foot and heat rising through them; the header's title comes
      out of the fire white-hot and cools.
    - *Switching to it* splits the screen with a molten crack that widens and
      erupts in a fountain of sparks. *The frame* glows like a bed of coals and
      a pour runs up both sides from the bottom; *the pointer* throws sparks
      that fall.
  - **Frost** — the polar night: glacier blue and starlight, the aurora's green
    and pink.
    - *Panels* have faceted corners like a cut gem (`PanelStyle.facet`). They
      freeze into being: a spiky front of ice grows out of the big corner
      (`PanelStyle.freeze`), glitter along it, and a glint crosses the pane.
      Closing, they crack from a point, the cracks flash out to the edges and
      open into gaps (`PanelStyle.shatter`) as the shards drop and tumble away.
    - *Menus* have frost ferns grown into their far corners, an aurora ribbon
      along the top and snow sifting through; the header's title freezes in
      from its corner under a rippling aurora.
    - *Switching to it* freezes the screen in from every edge with frost
      dendrites while the aurora unrolls across the top. *The frame* has ferns
      in its corners and snow behind the windows; *the pointer* trails glitter
      and snowflakes.
  - **Phosphor** — a green-screen terminal: P1 green, its pale afterglow, a
    warning lamp's amber.
    - *Panels* have the bulging glass of a picture tube (`PanelStyle.bulge`).
      They print onto the screen a raster line at a time from the edge they
      hang from, a scan head on the newest line, then degauss with a shudder.
      Closing, they clear line by line back to the edge and leave a cursor
      that blinks twice and goes out.
    - *Menus* wear scanlines, a vignette and a rolling refresh bar, and flicker
      as they switch on; titles are typed after a `>` prompt; the armed row is
      inverse video; toggles read `[ON ]` and `[OFF]`.
    - *Switching to it* boots the machine: a boot log types itself out, the
      tube degausses and flashes. *The frame* is a bezel with hex dumps
      scrolling up behind the windows; *the pointer* leaves glyphs.
  - **Sakura** — a garden at dusk in blossom season: petal pink, lantern gold,
    wisteria.
    - *Panels* are generously rounded with a petal's cleft in the far edge
      (`PanelStyle.petal`). They unroll like hanging scrolls: two gilt rollers
      part from the middle and the picture opens between them, shaking petals
      loose. Closing, the rollers roll it up again and a gust carries the
      petals off.
    - *Menus* are lit as if by a lantern below, petals drifting across; the
      header sits on a gilt crest with a blossom turning behind it, a brush
      stroke under its serif title; the armed row has a blossom opening at its
      corner; status words are stamped like seals.
    - *Switching to it* brings a full moon up behind a flowering branch and a
      gust of petals across every display. *The frame* grows flowering branches
      up from its lower corners; *the pointer* sheds petals.
  - **Tempest** — a thunderstorm over a black sea: storm blue, the flash, bolt
    yellow.
    - *Panels* have a lightning fracture cut into their far edge
      (`PanelStyle.bolt`). They are struck in: a bolt comes down onto the spot,
      the flash leaves the panel there, flickering, its edges crackling.
      Closing, the charge builds, arcs climb its edges, and it flickers out as
      the bolt goes back up.
    - *Menus* hum with charge and crawl with arcs every few seconds, rain
      running down behind; titles flicker like a failing light over a line of
      current.
    - *Switching to it* brings the storm in: a downpour and two great strikes
      with full-screen flashes. *The frame* crawls with current and the sky
      behind the windows flashes; *the pointer* crackles.
- **Reduce motion** in macOS's Accessibility settings is respected: panels then
  appear in place.

A surface's blur — and SwiftUI's adaptive text on top of it — follow the
*window's appearance*, not the tint painted over it. So every window takes the
appearance its theme's background implies (`RGBA.vibrancyAppearance`), which is
what stops a light theme from keeping the dark system material under a light tint
and reading muddy. The theme decides, not the system.

Either way the morph is stepped frame by frame rather than handed to Core
Animation, with the decelerating curve the media centre uses: the window server
renders an effect view's blur from model geometry, so an animating view frame
would not move it. For the same reason a panel's glass is its own view rather than
part of the frame's mask — a masked backdrop is refreshed lazily, which made the
glass lag the content and snap into place at the end of the animation. Five panels are built on it:

**App launcher** — search + grid of applications (bottom sheet).
- Open with the Apple logo, or `kshell trigger app_launcher_toggle`.
- `Enter` launches the first match, click to launch, `Esc` closes.
- It's a calculator too: `=12*7.5`, or just `12*7.5`, puts the answer first
  (`+ - * / % ^`, brackets, `sqrt`, `pi`, `e`); `Enter` copies it. The parser
  is kshell's own, so half-typed sums show nothing rather than crashing.
- No app by that name: the row offers to search the web for it.

**Script launcher** — search + grid of `.sh` files (bottom sheet).
- Open with `kshell trigger script_launcher_toggle`.
- Configure the directory:
  ```toml
  [script_launcher]
  directory = "~/dotfiles/scripts"
  ```
- A script can keep itself out of the grid with a `# kshell-launcher: hidden`
  line in its header — for helpers that are called by something else rather than
  clicked (see `agent-notify.sh` in the dotfiles).
- A selection runs `bash <script>` **detached**: it outlives the panel — and the
  shell — and its output is appended to `~/Library/Logs/kshell/scripts.log`
  (rotated at 2 MB). Running it as a plain child is what used to kill scripts the
  moment the overlay closed: the `Process` went away, taking the pipes nobody had
  read with it, and the script's next write took it down.

**Clipboard history** — what you've copied lately, newest first.
- Open with `kshell trigger clipboard_toggle` (alt-v in the dotfiles).
- The search matches each entry's whole text; rows show the first line, the
  app it came from, its size and its age, with an icon for links, paths and
  numbers.
- `⏎` copies the entry again and, if kshell has Accessibility access, pastes it
  into the app you were in (⌘V once that app has the front back).
- The last 80 text copies, **in memory only**: copied secrets never reach a
  file, so the history starts empty with the shell. Anything a password manager
  marks as concealed or transient (the nspasteboard.org types) is never
  recorded. `clipboard_clear` empties it.

**Power menu** — lock, sleep, display off, restart, shut down, log out.
- Open with `kshell trigger power_menu_toggle` (alt-x in the dotfiles).
- Lock is immediate (what the Apple menu's Lock Screen does). Restart, shut
  down and log out go through loginwindow, so macOS asks "Are you sure…?" with
  its usual countdown: a stray Enter can't take the machine down.

**Calendar** — the month big, with today lit and a dot under each day that
has something on; beside it a big clock and the armed day's events.
- Open by clicking the clock, or `kshell trigger calendar_toggle`.
- The arrows walk the days (a week at a time up and down), `h`/`l` or `[`/`]`
  step through months, `t` comes back to today, a click arms a day. Weeks start
  on the system's first weekday; the header has the week and day of the year,
  and a line under the clock fills as the day goes.
- Events come from EventKit with the access the dashboard asks for; without it
  the agenda says so.

**Dashboard** — the day at a glance, in the middle of the screen.
- Open with `kshell trigger dashboard_toggle` (alt-d in the dotfiles); `r`
  refreshes, `space` plays/pauses, `esc` closes.
- Six cards in the theme's own geometry: the time and how much of the day has
  gone; the weather (wttr.in, found by your network address unless
  `[dashboard] location` names a place; kept for 15 minutes); what's left of
  today and tomorrow in your calendars (EventKit — the card asks for access
  the first time); now playing, with controls; the git repositories under
  `[dashboard] repos`, the ones with changes or unpushed commits first; and
  batteries — the Mac, connected Bluetooth devices, and the iPhone and Watch,
  which report theirs to FlickLock's server (`GET /devices`) when they check in.
  Below them the Mac's CPU, memory and disk.
- Nothing polls while it is closed. The media monitor is shared with the island
  and the media centre and counts who is watching, so closing one doesn't stop
  the others.

**Where menus open.** Every menu — apps, scripts, clipboard, power, music,
the dashboard, Bluetooth, the calendar, notifications, wallpapers and themes —
opens in the middle of the screen, free of the frame, in one of two shared sizes
(`MenuSize.large` for the two-pane ones, `.medium` for single lists), and opens
downward with the theme's motion. Only the media island (part of the bar) and
notification cards stay at an edge.

**Claude** — a conversation with Claude Code, one that keeps going.
- Open with `kshell trigger claude_toggle` (alt-c in the dotfiles).
- One headless `claude` process carries it (`-p` with stream-json in and out,
  `--permission-mode auto`, run in your home directory through a login shell),
  started on the first message and kept alive while kshell runs — closing and
  opening the menu never starts anything new. The session id is kept in
  `~/.local/state/kshell/claude-session`, so after a restart the conversation
  is resumed (`--resume`) and its history read back from Claude Code's own
  transcript.
- Replies stream in as they're written, with inline markdown and code blocks;
  each tool call shows as a chip with what it was given and whether it worked.
- **Remote Control** (`⌃R`, or the pill in the header): the same conversation
  on claude.ai/code and in the Claude app, to carry on from the phone. A card
  shows a QR code and the link; what's said there shows up here, marked with a
  phone. It stays on across restarts (the process comes up with kshell) and
  comes back to the same claude.ai session. Saved with the model and mode in
  `~/.local/state/kshell/claude.json`.
- `⌃S` switches model (opus, sonnet, haiku, fable), `⌃X` the permission mode
  (auto, accept edits, plan). The footer shows the mode and how much of the
  context window and the five-hour and weekly limits is used.
- All of that goes over the control protocol the Agent SDK speaks, on the same
  stdin and stdout as the messages — `⌃C` is an `interrupt` there too, so
  stopping a turn no longer ends the process (or Remote Control).
- `⏎` sends, `⇧⏎` adds a line, `⌃C` stops the turn, `⌃N` puts the conversation
  away and starts a new one, `Esc` closes.

**Bluetooth menu** — paired devices, connect/disconnect, radio power.
- Open with `kshell trigger bluetooth_menu_toggle`.
- A centred menu like the others: the devices as cards two to a row, beside a
  close look at the armed one (its icon big, status, kind, address and a
  Connect/Disconnect button). `⏎` connects or disconnects it, `p` turns the
  radio on/off, `r` refreshes, the arrows or `j`/`k` walk.
- Driven by `IOBluetooth` directly (no `blueutil`): the paired list is read from
  `IOBluetoothDevice.pairedDevices()` and the action is `openConnection()` /
  `closeConnection()`. Connecting blocks until the device answers or pages out,
  so it runs off the main thread and the row shows a spinner; failures come back
  as a line in the panel's footer ("didn't answer — it may be asleep").
- The list polls only while the panel is open, and connected devices sort first.
- Scriptable: `kshell trigger bluetooth_toggle "AirPods"` (name or address),
  `kshell trigger bluetooth_power on|off|toggle`.
- `[bluetooth] enabled = false` removes it.

**Wallpaper launcher** — a centred menu: the armed wallpaper big on the left,
drifting slowly, sharp (decoded off the main thread at preview size), and every
wallpaper in a three-column grid beside it.
- Open with `kshell trigger wallpaper_launcher_toggle`.
- The arrows browse, `⏎` applies, `Esc` closes; click a tile to select it,
  click it again to apply.
- Images are set natively (`NSWorkspace.setDesktopImageURL` on every display);
  videos (`.mp4`/`.mov`) are handed to `lwp` if present.
- Configure the scanned directories:
  ```toml
  [wallpaper_launcher]
  directories = ["~/dotfiles/wallpapers", "~/wallpapers", "~/dotfiles/live-wallpapers"]
  ```

Both accept `*_open` / `*_close` events, scan on open, and use the same `[bar]`
background/blur/corner radius and `[theme]` colors as the bar.

**Theme launcher** — a centred menu that re-colours your whole setup at once:
kitty, neovim, kshell itself, and the desktop wallpaper. Every theme is a card,
two to a row, with its wallpaper and its colours; beside them the armed theme
is shown big — its wallpaper drifting, its palette with the values, what it
dresses, and a button to wear it.
- Open with `kshell trigger theme_launcher_toggle`.
- The arrows browse, `⏎` or a second click applies, `Esc` closes. It stays
  open after applying so you can flip through themes and try them.
- Applying rewrites only the relevant values in each config (comments and
  layout are preserved): the kitty `include` line (then `SIGUSR1`s kitty to
  reload), `vim.cmd.colorscheme(...)` plus the lualine palette in `init.lua`,
  the `[theme]` section of `~/.config/kshell/config.toml`, and the wallpaper
  via `NSWorkspace` (or `lwp` for videos). A theme may also set
  `live_wallpaper`, a video played *on top of* its still wallpaper; themes
  without one stop any live wallpaper that is running.
- Define themes in config:
  ```toml
  [theme_launcher]
  kitty_config = "~/dotfiles/kitty/.config/kitty/kitty.conf"
  nvim_init    = "~/dotfiles/nvim/.config/nvim/init.lua"
  shell_config = "~/.config/kshell/config.toml"
  opacity      = 0.7                 # kitty background_opacity default
  blur         = 40                  # kitty background_blur default

  [[theme_launcher.themes]]
  name           = "Synthwave"
  kitty          = "synthwave.conf"                      # kitty include target
  nvim           = "synthwave"                           # nvim colorscheme
  wallpaper      = "~/dotfiles/wallpapers/synthwave.jpg" # optional still image
  live_wallpaper = "~/dotfiles/live-wallpapers/glow.mp4" # optional, played on top
  accent         = "#ff2a85"
  highlight      = "#00d4ff"
  foreground     = "#e0d0f0"
  dim            = "#9a80aa"
  mid            = "#00d4ff"
  background     = "#100018AA"         # bar colour; lower the alpha for more glass
  opacity        = 0.45                # optional per-theme kitty glass
  blur           = 64
  ```
  Any target may be omitted (say, a theme with no wallpaper) and it is skipped.
  `opacity`/`blur` fall back to the `[theme_launcher]` values, so switching away
  from a glassy theme restores the default.

  Shipped in the example config: the ten flagships — **Stark**, **Arcane**,
  **Neon**, **Eclipse**, **Abyss**, **Forge**, **Frost**, **Phosphor**,
  **Sakura** and **Tempest** — each with a kitty theme
  (`~/.config/kitty/<name>.conf`), an nvim colorscheme
  (`~/.config/nvim/colors/<name>.lua`), a Claude Code theme
  (`~/.claude/themes/<name>.json`), a still wallpaper in
  `~/dotfiles/wallpapers/` and a live one from lwp. Any theme without effects
  works too: it is just another `[[theme_launcher.themes]]` block with its
  colours and whichever of those files it has.

  None of the theme files set `cursor_trail` (or any other kitty behaviour like
  it): a theme carries colours and the cursor's glass, and anything the user sets
  in `kitty.conf` for themselves survives switching themes. The include sits at
  the top of that file, so a theme's settings would silently win — a theme should
  not have an opinion about a trail.
  The flagships' still wallpapers are frames of their own lwp shaders —
  `lwp shader-check --builtin <name> --size 2940x1912 --out <file>.bmp`, then
  `sips -s format png` — so the picture under the live one is the same scene.

**Media centre** — a dynamic island: a 260×44 pill flush under the bar that
grows, widening about its own centre and dropping away from the bar, into the
full 460×300 centre. The pill's contents crossfade into the full centre on the
way, so the artwork carries across the morph rather than being replaced.

It is its own panel rather than a sheet inside the bar's window, because the
island's *outline* changes as it grows. Its glass is still a piece of the frame's
surface — the same vibrancy view the frame, the bar and the launchers are cut
from — so it is the same material as everything it touches.

The geometry is stepped frame by frame from one clock (rectangle, outline and
glass together) rather than handed to Core Animation. That is deliberate: the
window server renders an effect view's blur from the layer's *model* geometry,
so an animated frame or mask does not move the blur — the glass would be left
behind, and the island would float during the morph and snap into place at the
end.
- Shows the current track's artwork, title/artist/album, a progress bar and
  transport controls. `Space`, `←`/`→` and `Esc` work while it is open.
- Open with `kshell trigger media_center_toggle` (bound to `alt-n` in the
  example aerospace config), or click the bar's now-playing widget (the example
  config wires that widget's `action` to it).
- It hangs off the display the pointer's bar is on, and steps aside when a
  full-screen window takes that display.
- Alignment and the termusic helper live in config:
  ```toml
  [media]
  termusic = "~/programs/projects/kshell/scripts/termusic/termusic.sh"
  align    = "leading"        # leading | center | trailing
  ```
- **termusic** is supported directly. It plays through its own Rust backend and
  never registers with macOS' now-playing, so kshell talks to it over its gRPC
  unix socket (`$TMPDIR/termusic.socket`) using `grpcurl` and the protobuf in
  `scripts/termusic/proto/`. That helper also reads tags and album art out of
  the audio file and caches them per track, and drives play/pause/skip. Needs
  `grpcurl` (`brew install grpcurl`) plus `jq` and `ffmpeg` for tags/artwork.
- When termusic is idle the macOS now-playing APIs are used instead
  (`nowplaying-cli`, or Spotify/Music via AppleScript for the widget).
- Bindable on their own: `kshell trigger media_play_pause`, `media_next`,
  `media_previous`.

**Music panel** — the shell's own music player. It is a bottom panel with a
now-playing card on the left and tabs on the right: **Search** (YouTube Music,
or paste a link), **Library**, **Queue** and **Playlists**. It replaces an
external player rather than driving one.

- **The now-playing card** takes its colour from the cover. The cover's most
  vivid colour becomes the card's accent, so the player re-colours itself for
  every song. Each part of the card:
  - **Cover:** shown big, and it swells and glows on the bass of the live
    spectrum. A new song is dealt in like a card, swinging in from the right
    while the old one swings out.
  - **Glow:** a blurred copy of the cover fills the card behind everything and
    turns slowly while the music plays.
  - **Progress line:** a running wave that lies flat when paused. Drag it to
    scrub; the times follow the handle.
  - **Spectrum ribbon:** a mirrored ribbon, with the bass in the middle.
  - **Controls:** shuffle, previous, play/pause, next, repeat. The play button
    rounds into a circle while playing.
  - **Volume line**, plus a peek at the song **up next**. Click the peek to skip
    to it.
- **Shuffle** walks the queue in a random order and is remembered across
  launches. The queue itself keeps its order, so turning shuffle off carries on
  from the same song.

- Searching runs `yt-dlp` and lists results with thumbnails and durations.
  Downloading extracts audio (`m4a` by default), embeds the cover and tags, and
  streams its progress into the panel. Finished tracks appear in the Library.
- Playback happens **inside kshell** through AVFoundation, so the bar's
  now-playing widget, the media centre and this panel all read the same state,
  with real position, seeking and volume. Music keeps playing with the panel
  closed. (The player also mirrors its state to
  `~/Library/Caches/kshell/now-playing.json`, which is how the bar's
  shell-script widget sees it.)
- Playing is AVFoundation's business, so codecs it cannot open (opus, webm) are
  skipped rather than listed — hence m4a as the download format.
- **Queue** is yours to build: `a` on a library track lines it up (or the `+`
  on the row), `x` takes it back out, `J`/`K` slide it up and down the order, and
  ⏎ plays the queue from the armed song. It is kept in
  `~/Library/Caches/kshell/queue.json`, so a mood survives a restart, and
  anything deleted since is dropped when it loads. Playing it hands the list to
  the player, which then walks it with next/previous as usual.
- Keyboard, like the other pickers: **↑/↓** arm a row, **⏎** acts on it — play a
  library track, play the queue, or download a search result — and **Esc**
  closes. **Space** plays or pauses. Holding **⌘** turns the arrows into
  transport: ⌘↑/⌘↓ volume, ⌘←/⌘→ seek ±5s. The arrows keep working while the
  search field has the keyboard; space does not, so it stays a space.
- Vim movement everywhere a list is armed: **j**/**k** step, **g**/**G** jump to
  the ends, **h**/**l** walk the tabs, and **/** puts the keyboard back in the
  search field. All of them stand down while a text field has the keyboard —
  `j` has to stay a `j` in a search box. The same keys drive the app, script,
  theme and wallpaper pickers.
- The player also registers as the system's now-playing app, so the **media
  keys**, Control Centre and headphone controls drive it. macOS routes those to
  whichever app is currently playing, though, so the explicit bindings are the
  ones that always work: `alt-shift-m` play/pause, `alt-ctrl-m` next,
  `alt-ctrl-shift-m` previous.
  ```toml
  [music]
  directory      = "~/Music/kshell"   # where downloads land
  search_results = 15
  format         = "m4a"
  ytdlp          = "yt-dlp"
  ```
- Bindable: `kshell trigger music_launcher_toggle` (or `_open` / `_close`), and
  `music_play_library` to start the whole library. `music_play_pause`,
  `music_next` and `music_previous` drive it directly.

**Screen border** — a bezel around the screen's edges (caelestia style): a frame
that reaches the screen's edge on every side, bounded inside by a rounded
opening, so it thickens into its corners. The bar nests inside the opening at the
top — its margins and corner radius are raised to the frame's thickness and
radius, and all four of its corners are rounded, so they hug the opening's — and
the launcher panels sit flush against the opening's inner edge, leaving no sliver
of wallpaper between them and the border. It lives in the window
manager's outer gap. A sheet hanging off the bar is inset far enough to clear the
bar's rounded corners.

The frame, the bar and any sheet hanging off the bar are cut from **one** vibrancy
view (held by the border's window, with a mask), not several materials that
happen to be configured alike. Two nearby material views never render the same,
which is what used to leave a visible seam where they met.
- Decoration only: its window ignores mouse events, so it never intercepts a
  click meant for something behind it.
- On by default; toggle it at runtime with `kshell trigger border_toggle`
  (or `border_show` / `border_hide`). With it off, the bar goes back to its own
  material view, flush with the screen's edges.
- The shell steps out of the way of full-screen windows: its windows do not join
  a full-screen space, and a window that fills a display within the current space
  (how window managers such as aerospace do full screen) hides the shell on that
  display until it goes away. A merely maximised window keeps the window
  manager's gaps, so it does not count.
- One per display, and it follows `[bar] display`. Config:
  ```toml
  [border]
  enabled   = true
  inset     = 5              # the frame's thickness is inset + thickness
  thickness = 3
  radius    = 20             # rounds the frame's inner opening
  color     = "$background"  # tokens work; "$accent" gives a brighter frame
  blur      = true           # frost the frame with whatever is behind it
  ```

**Audio visualiser** — cava-style bars along the bottom of the screen that rise
while kshell is playing music and fade away when it stops. Purely decoration: the
window ignores the mouse.

- The levels are real: playback runs through an `AVAudioEngine`, and a tap on its
  main mixer is FFT'd into log-spaced bands. Nothing is captured from the
  system, so there is no recording permission and no loopback device — it reacts
  to what kshell itself is playing, which is the shell's own player.
- The analysis window is 4096 samples, slid along in 512-frame hops — an FFT per
  tap callback, each one covering the last eight buffers. The size matters at the
  bottom of the range: at 1024 samples the lowest dozen bands were closer
  together than one FFT bin, so they read the same number and moved as a single
  slab. Each band now takes several interpolated samples across its range too, so
  neighbours stay distinct even where a band is narrower than a bin.
- Responsiveness comes from the small hop rather than a short window: a band is
  the peak across the window, so a transient shows up within one ~11 ms hop of it
  starting, and the smoothing rises fast and falls quickly.
- The bars are drawn with CoreGraphics as a handful of passes over the whole
  strip — one path holds every bar, so the gradient, the glow and the reflection
  are three draws regardless of how many bars there are. The levels are pushed
  straight into the view, with no SwiftUI update hop between the tap and the
  pixels, and AppKit coalesces the redraws to the display's refresh.
- `layout = "centered"` mirrors the bands about the middle of the screen — the
  lowest frequencies innermost, each band drawn once per side, so the two halves
  move as one symmetric shape. `layout = "sweep"` runs low to high, left to
  right.
- Each bar is drawn on a `Canvas` fed by the tap (roughly 40 frames a second),
  with a fast attack and a slow release so bars leap and settle like cava's.
  Colours come from `$accent` (the body) and `$highlight` (the tips), so switching
  theme re-colours the bars without the strip blinking.
- `layer = "background"` puts it on the desktop, behind windows — so a window
  tiled to the bottom edge will cover it; widen the window manager's bottom gap
  to give it room. `layer = "overlay"` draws it just below the frame's surface
  instead, above ordinary windows, which keeps it visible under a tiling window
  manager.
- Quiet detail reaches further up the bars than a plain dB mapping would: the
  levels run through a gentle response curve, and the bars rise fast and fall
  slow. Silence still sits at zero.
- It steps aside for full-screen windows with the rest of the shell.
- Toggle at runtime with `kshell trigger visualiser_toggle` (or `visualiser_show`
  / `visualiser_hide`). Config:
  ```toml
  [visualiser]
  enabled = true
  layer   = "background"  # background | overlay
  layout  = "centered"    # centered (mirrored) | sweep (low->high)
  bars    = 64            # bands; centered draws each one twice
  height  = 140           # how tall the bars can get, in points
  gap     = 2             # gap between bars
  inset   = 0             # extra gap above the frame's bottom edge
  opacity = 0.8
  mirror  = 0.35          # reflection under the baseline; 0 turns it off
  fade    = 0.5           # seconds to fade in and out
  display = "all"         # all | main
  placement   = "screen"  # screen | bar
  bar_opacity = 0.2       # how strong the bars are inside the bar
  ```
- `placement = "bar"` draws the bars inside the bar instead of along the bottom
  of the screen. They rise from the bar's bottom edge, over its background and
  behind its widgets, faint enough (`bar_opacity`) that the text stays
  readable. They fade in with the music and out when it stops. The levels go
  straight into an AppKit view, as they do for the strip, so the bar's SwiftUI
  content is not redrawn on every frame.

### Notification centre (`[notifications]`)

A centred menu, built from the same `OverlayLauncher` as the theme launcher —
so it opens with the theme's motion, borrows the frame's glass and takes the
keyboard — plus a card that slides out of the right edge, under the bar, when
something arrives.

Two sources feed one list (`NotificationStore`):

- **macOS.** The system records every delivered notification in
  `~/Library/Group Containers/group.com.apple.usernoted/db2/db`; a watcher polls
  it and reads each payload, which is an ordinary binary property list under
  `req`. Nothing is re-delivered, nothing private is linked — it is read-only.
  The first pass seeds a day of history without popping cards.
- **kshell.** `kshell notify` (or the `notify` event) posts a card directly.

Agents use the same path: `~/dotfiles/scripts/agent-notify.sh` wraps `kshell
notify` with the policy that matters for them — stay silent while a terminal is
frontmost, speak up when blocked, don't announce a five-second turn, and fall back
to a macOS banner if the shell isn't running. OpenCode and Claude Code call it
from their own hooks; anything else can call it directly (see the workspace
`AGENTS.md`).

Both are display only. Showing a notification in kshell does **not** suppress
macOS's own banner — no public API can intercept another app's notification. To
make kshell the only place notifications appear, set the apps to "None" in
System Settings → Notifications (or use a Focus); the system still records what
it delivers, and the centre still mirrors it. That, rather than any trick in the
shell, is what "replacing Notification Center" amounts to. The system database
is an implementation detail: if a future macOS changes its shape, the mirror
goes quiet and the shell keeps working.

The card is a trailing-edge panel too, so it is flush with the frame and carries
the same concave fillets; it sits just below the bar rather than moving it. Like
the menus it now overshoots slightly on the way out. It is deliberately
non-activating (`OverlayPanel(takesKeyboard: false)`):
it appears above other windows without taking the keyboard, so a notification
cannot interrupt typing. Hovering pauses its countdown; clicking opens the
centre. The centre walks with `j`/`k`, `g`/`G`, `⏎` opens, `x` dismisses,
`C` clears and `esc` closes.

## JavaScript widgets

A widget with `type = "js"` renders whatever a user script produces. Point it at
a file or inline it:

```toml
[[bar.right]]
type     = "js"
file     = "~/programs/projects/kshell/scripts/widgets/git_branch.js"  # or source = "..."
interval = 1                 # how often render() is called (seconds)
events   = "media_changed"   # optional: forward events to onEvent(name, payload)
```

The script defines `render()` (and optionally `onEvent`):

```js
var branch = "";
exec("git rev-parse --abbrev-ref HEAD", 5, function (out) { branch = out; });

function render() {
  return { icon: "\uf126", label: branch, iconColor: "#ff2a85", labelColor: "#00d4ff" };
}
```

**Host API:** `exec(cmd, interval, cb)`, `execOnce(cmd, cb)`, `shell(cmd)`,
`post(event, payload)`, `battery()`, `ram()`, `volume()`, `date(pattern)`,
`log(msg)`.

**`render()` may return:** `icon`, `label`, `iconColor`, `labelColor`, `action`
(shell command on click), `actionEvent` (event on click), `padding`, `flexible`.

Scripts hot-reload when the file changes.

## CLI

```sh
kshell                             # run the shell
kshell trigger <event> [payload]   # push an event (IPC)
kshell reload                      # reload the config
kshell notify <title> [body]       # post a notification into the shell
kshell notifications               # open the notification centre
kshell workspace <name>            # switch aerospace workspace, animated
kshell move <workspace>            # send the focused window there, animated
kshell --diagnose                  # screens, notch, sensors
kshell --version | --help
```

Debug helpers: `kshell --render <file.png> [height]` renders the bar offscreen
(handy for checking layout without eyeballing the screen), `kshell --glyphs`
checks each icon codepoint exists in the font, and `kshell --icons` renders the
icon set large.

## Restarting

`scripts/restart.sh` restarts the launch agent after a rebuild. It unloads and
reloads it rather than `launchctl kickstart -k`, which can leave kshell dead
after the binary changes (launchd keeps the old binary's code requirement and
the spawn fails with `OS_REASON_CODESIGNING`).

**Window borders** follow the theme too, when JankyBorders is set up: applying
a theme rewrites `active_color` (the accent running into the highlight) and
`inactive_color` (the dim colour) in `~/.config/borders/bordersrc`
(`[theme_launcher] borders_config` to move it) and recolours a running
`borders` in place.

Music survives a restart: the queue is saved when the track changes, and on
launch music that was playing in the last 15 minutes carries on from the same
moment. Anything else from the last 12 hours comes back cued and paused.

## Auto-hide & displays

```toml
[bar]
display        = "all"    # all | main — which displays get a bar
autohide       = true     # slide off the edge until the pointer nears it
autohide_peek  = 2        # pixels left visible while hidden
autohide_zone  = 6        # distance from the edge that reveals it
autohide_delay = 0.4      # seconds before hiding after the pointer leaves
```

Bars can also be toggled at runtime: `kshell trigger bar_hide`, `bar_show`,
`bar_toggle`; the frame likewise with `border_toggle`, `border_show`,
`border_hide`, and the visualiser with `visualiser_toggle`, `visualiser_show`,
`visualiser_hide`. The music panel likewise with `music_launcher_toggle`, and its
player with `music_play_pause`, `music_next`, `music_previous` and
`music_play_library`. Full-screen apps are left alone: the shell hides on a
display while a window fills it, and returns when it does not. Auto-hide applies per bar; the launcher opens on the display the
pointer is on.

## macOS notes

- **Notch:** on notched displays the bar spans the full width (background runs
  behind the notch) while the left/right widget runs are clamped to the two
  areas beside it, so nothing renders behind the cutout. The notch width is
  auto-detected from `NSScreen`; override with `notch_width` in `[bar]`
  (`0` disables the gap). Run `kshell --diagnose` to print per-screen notch info.
- macOS has no layer-shell `exclusiveZone`; the bar floats and the window
  manager must reserve space. With aerospace, set `gaps.outer.top` to the bar
  height.
- Bars are non-activating panels on every Space, including over full-screen
  apps.
- **Notifications:** the shell mirrors what macOS delivers by reading
  Notification Center's database read-only; it cannot suppress the system's own
  banner, which is a per-app setting. See the notification centre section above.
  A card never takes the keyboard.

## Architecture

```
Sources/KShellCore/
  App/AppController.swift        NSApplication lifecycle (.accessory)
  Shell/ShellController.swift    one bar per screen; config + display changes
  Shell/BarViewModel.swift       appearance + widget runtimes (observable)
  Surfaces/BarPanel.swift        NSPanel: borderless, non-activating
  Surfaces/WindowLevel.swift     levels 17–20: above windows, under notifications
  Surfaces/BarView.swift         SwiftUI left/center/right widget rows
  Surfaces/Motion.swift          springs, display-synced clock, shared animations
  Surfaces/MusicNowPlaying.swift the music panel's now-playing card
  Surfaces/Kit.swift             shared menu components (soft and HUD styles)
  Surfaces/Hud.swift             the Stark HUD: chrome, frame, bar trim, boot
  Surfaces/Arcane.swift          Arcane: particles, pointer trail, casting
  Surfaces/Neon.swift            Neon: tubes, glitches, slants, glitch-in
  Surfaces/VisualiserPanel.swift cava-style bars on the desktop (Canvas, tap-fed)
  Music/AudioSpectrum.swift      mixer tap -> FFT -> smoothed log-spaced bands
  Bluetooth/                     paired devices + connect/disconnect (IOBluetooth)
  Notifications/                 system mirror, store, popup, centre panel
  Widgets/                       Widget protocol, factory, runtimes
  Services/                      ProcessRunner, Shell, SystemMetrics
  Config/                        TOML models, loader + file watching, colors
Sources/kshell/main.swift        entry point
```

## Roadmap

- **M1** bar + widgets + live reload (done)
- **M2** click actions, `kshell trigger` IPC event bus, overlay panels + app launcher (done)
- **M3** native system widgets (volume, bluetooth) + live aerospace workspace discovery (done)
- **M4** JavaScriptCore widget scripting with hot reload (done)
- **M5** display selection, auto-hide, launcher on active display, CLI polish (done)
- **M6** `.app` bundle + LaunchAgent + `kshell` CLI

## License

Unlicense — public domain.
