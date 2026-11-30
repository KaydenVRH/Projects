# projects

Personal tools built for fun.

## ked

A vim‑like TUI text editor written in **Rust** with ratatui/crossterm.

- 53 themes, 14 syntax languages, multi‑buffer tabs
- Fuzzy file finder, file tree with Nerd Font icons
- Built‑in music player (mpv/afplay), PTY shell popup
- System dashboard with CPU/MEM/BATT gauges and log tail
- Configurable via `~/.config/ked/config.toml`
- Cross‑platform (macOS + Linux)

```sh
cd ked && cargo build --release
./target/release/ked [file]
```

[ked/README.md](ked/README.md)

---

## kshell · lwp · yt-tui — moved

These grew into projects of their own and now live in their own repos, with
their full history:

- **[kshell](https://github.com/KaydenVRH/kshell)** — a scriptable desktop
  shell for macOS: bars, launchers, panels, a notification centre and animated
  workspaces over AeroSpace. Swift.
- **[lwp](https://github.com/KaydenVRH/lwp)** — live wallpapers for macOS:
  looping videos and Metal shader skies. Rust (it was `lwp-rust/` here).
- **[yt-tui](https://github.com/KaydenVRH/yt-tui)** — search and watch
  YouTube in the terminal, with real video. Rust.

Their working copies still sit in this folder, ignored by this repo.

---

## lwp

*Superseded by [lwp](https://github.com/KaydenVRH/lwp); kept for reference.* The original **Python**
wallpaper engine — the proof of concept that lwp-rust was ported from. Uses PyObjC to reach AVFoundation/AppKit
and Python's built‑in curses for the TUI browser.

- Same feature set as lwp-rust
- Two‑process architecture: TUI/CLI spawns a detached background worker
- Requires `pip install PyObjC` and Python 3.14+

```sh
cd lwp
python3 -m venv .venv && source .venv/bin/activate
pip install PyObjC
./lwp tui
```

[lwp/README.md](lwp/README.md)

---

## License

Unlicense — public domain.
