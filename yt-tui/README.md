# yt-tui

Search and watch YouTube in the terminal — real video, at the resolution
of your window, with sound in sync. Written in **Rust** with ratatui.

```sh
cargo build --release
./target/release/yt-tui                      # search from inside
./target/release/yt-tui lofi hip hop         # start with a search
./target/release/yt-tui https://youtu.be/…   # play a link straight away
```

Needs `yt-dlp`, `ffmpeg` and `mpv` (`brew install yt-dlp ffmpeg mpv`), and
a terminal that speaks the kitty graphics protocol (kitty, Ghostty) for
the picture. Works inside tmux with `set -g allow-passthrough on`.
Anywhere else it plays audio only, with the same controls.

## Your feeds

With your YouTube login, yt-tui opens on **Home** — your recommendations —
with tabs for **Subscriptions**, **Watch later** and **History**, plus your
last search. The login is borrowed from a browser you're signed in to;
put it in `~/.config/yt-tui/config`:

```
cookies_from_browser = firefox   # or chrome, safari, brave…
```

That also gets past YouTube's "confirm you're not a bot" checks. Without
it, search still works.

## Look

yt-tui wears the ten trademark looks shared with kshell, in true colour
(`src/theme.rs`):

| | Neon | Stark | Arcane | Eclipse | Abyss |
|---|---|---|---|---|---|
| **Feel** | a cyberpunk city on tape | Tony Stark's HUD | magic | the sky at totality | the deep sea |
| **Colours** | magenta, cyan, sunset yellow | ice blue, white light, Iron Man gold | violet, rose, a spectral spark | gold, moonlight, corona ember | teal, jellyfish violet, plankton green |
| **Panels** | cut corners, `▸▸ READOUT` titles | heavy corner brackets, `[ READOUT ]` titles | rounded, `✦ Title ✦` | rounded, `☾ TITLE ✧` | rounded, `≋ Title ∘` |
| **Tags** | lean forward (`◢ … ◤`) | `[KEY]` readouts | glowing runestones | star-chart labels (`⟨ … ⟩`) | glowing pods |
| **Empty screens** | a synthwave sun over a grid floor | an arc reactor | a magic circle of runes | an eclipse and its diamond ring | a jellyfish over the sea floor |

| | Forge | Frost | Phosphor | Sakura | Tempest |
|---|---|---|---|---|---|
| **Feel** | a smithy at night | the polar night | a green-screen terminal | a garden in blossom | a thunderstorm at sea |
| **Colours** | molten orange, white-gold, ember red | glacier blue, aurora green and pink | phosphor green, its afterglow, amber | petal pink, lantern gold, wisteria | storm blue, the flash, bolt yellow |
| **Panels** | heavy plate, `▰ TITLE ▰` | faceted corners, `❄ Title ❅` | `+--+` boxes, `> TITLE█` | rounded, `❀ Title ✿` in italic | double-lined, `ϟ TITLE ϟ` |
| **Tags** | stamped plates (`▐…▌`) | ice (`◇ … ◇`) | inverse video | blossoms (`❀…`) | charged (`⟦ … ⟧`) |
| **Empty screens** | an anvil throwing sparks over lava | the aurora over icy peaks | a monitor with a trace and a hex dump | a branch across the moon over a pond | a storm, rain and a lighthouse |

The logo, the tab you're on, LIVE and the key hints are all tags; the selected
and playing titles and the progress bar run in the theme's gradient.

**Which one:** by default (`theme = auto`) yt-tui follows whichever of the
ten kshell is wearing, live: switch kshell's theme and yt-tui changes with
it within a second. Any other kshell theme keeps the last one. `theme = neon`
(or `stark`, `arcane`, `eclipse`, `abyss`, `forge`, `frost`, `phosphor`,
`sakura`, `tempest`) in the config, or `--theme`, keeps one; `t` cycles them
for the session.

The terminal's own background is left alone.

## Keys

| Results | | Player | |
|---|---|---|---|
| `/` | search (or paste a link) | `space` / `k` | pause |
| `j` `k` / `↑` `↓` | move | `←` `→` / `h` `l` | seek 5 s |
| `d` `u` | page | `H` `L` | seek 30 s |
| `g` `G` | top / bottom | `0`–`9` | jump to 0 %–90 % |
| `enter` | play | `↑` `↓` | volume |
| `a` | play audio only | `m` | mute |
| `A` | autoplay the next result | `f` | fullscreen |
| `1`–`5` / `[` `]` | Home, Subscriptions, Watch later, History, search | | |
| `r` | reload the tab | | |
| `t` | next theme: Neon, Stark, Arcane | | |
| `?` | help | `n` `p` | next / previous result |
| `q` | quit | `q` / `esc` | back to results |

The mouse does everything too:

| Browsing | | Playing | |
|---|---|---|---|
| click a result | select it | click the video | pause / play |
| click it again, or double click | play | double click the video | fullscreen |
| right click a result | play just the audio | scroll on the video | volume |
| click the thumbnail | play | click or drag along the bar | seek |
| click the search box | type a search | scroll on the bar | seek 5 s |
| click a tab | open it | right click | back to results |
| scroll | move through the list | click ▶ / ❚❚ | pause / play |

Every key hint along the bottom is a button for its key, and a click closes
the help.

## Options

All of these can also go in `~/.config/yt-tui/config` (`fps = 60`,
`quality = 720`, `volume = 50`, …); options on the command line win.

```
--fps N          highest frame rate to play (default 30)
--quality H      highest stream height, e.g. 720 or 1080 (default 1080)
--max-width W    widest frame to decode before kitty scales it (default 1920)
--results N      search results to fetch (default 30)
--volume N       starting volume, 0-100 (default 80)
```

| Environment | |
|---|---|
| `YT_TUI_GRAPHICS=on\|off` | force kitty graphics on or off |
| `YT_TUI_TRANSFER=shm\|direct` | how pixels reach the terminal (direct is automatic over SSH) |
| `YT_TUI_PLAYER_CLIENT=name` | yt-dlp player client (default: yt-dlp's own choice) |
| `YT_TUI_COOKIES_FROM_BROWSER=name` | use a browser's YouTube login when YouTube asks to "confirm you're not a bot" (firefox, chrome, safari…) |
| `YT_TUI_YTDLP_ARGS="…"` | extra arguments for every yt-dlp call, e.g. `--remote-components ejs:github` |
| `YT_TUI_LOG=path` | write a debug log |

## How it works

```
yt-dlp ──► stream URLs ──┬─► ffmpeg ──► RGB frames ──► shared memory ──► kitty
                         │      (sized to the window)        ▲
                         └─► mpv (audio) ── position ───────┘ clock
```

- **yt-dlp** searches and resolves streams. Resolution wins over frame
  rate (a 1080p60 stream beats 480p30 — ffmpeg drops the extra frames),
  then h264, which decodes in hardware on every Mac. yt-tui asks for
  yt-dlp's default player clients, so a `player_client` in your yt-dlp
  config can't leave it with storyboards only.
- **Logged in**, the streams come from YouTube's TV client and stay
  locked (403 Forbidden) for the few seconds a TV would spend on an ad;
  yt-tui waits that out, as yt-dlp does, before it starts playing.
- **Downloads** go in 10 MB range requests, as yt-dlp does. YouTube throttles
  a single long download to roughly playback speed, which made long videos
  stutter.
- **ffmpeg** decodes with VideoToolbox and scales each frame to the exact
  pixel size of the picture on screen (capped by `--max-width`; kitty
  upscales the rest on the GPU).
- **Shared memory** carries the pixels: each frame is a POSIX shm object,
  and only a ~100 byte escape sequence crosses the tty. That is what makes
  full resolution at full frame rate possible; base64 over the tty would
  be ~100 MB/s at 1080p30. Over SSH it falls back to chunked base64.
- **Unicode placeholders** place the picture. The image gets a *virtual*
  placement, and the cells it covers are ordinary text (U+10EEEE plus two
  diacritics for row and column, coloured with the image id). tmux treats
  them like any other text, so the video stays in its pane and never
  fights the interface for the cursor.
- **mpv** plays the audio and is the master clock. A frame is shown once
  mpv's position reaches its timestamp; frames that fall behind are
  dropped rather than shown late, so a slow moment costs smoothness,
  never sync. Live streams, which can't seek, run on a wall clock.
- Every graphics command carries `q=2`, so the terminal never replies —
  replies would otherwise arrive on stdin as stray text and phantom keys.

## Layout

```
src/
  main.rs     terminal setup, options, the event loop
  app.rs      state, background jobs, key and mouse handling
  ui.rs       drawing: search, results, preview, player, help
  theme.rs    the looks: Neon, Stark, Arcane — palettes, panels, tags, scenes
  youtube.rs  yt-dlp: search, link lookup, stream selection
  player.rs   playback: clock, frame pacing, seeking, picture fitting
  video.rs    ffmpeg decoder thread with recycled frame buffers
  audio.rs    mpv over its JSON IPC socket
  gfx.rs      kitty graphics: shm / chunked transfer, tmux, placeholders
  thumbs.rs   thumbnail fetching for the preview pane
  config.rs   ~/.config/yt-tui/config
  log.rs      opt-in debug log
```

`cargo test` covers the protocol encoding, placeholder layout, picture
fitting, stream selection parsing and the mpv state machine.
