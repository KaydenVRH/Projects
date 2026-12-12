# Workspace notes

This repo (Projects) holds `ked/` — a vim-like TUI editor in Rust — its
prebuilt binaries in `ked-binaries/`, and the old Python lwp.

## Notifying, committing

The notes for every project in ~/programs — telling the user through kshell
when you are done or stuck, and when to commit and push — are in
`~/programs/AGENTS.md`. They apply here too.

## ked — build & release procedure

When work is done on ked, ALWAYS finish with:

1. `cargo test` (in `ked/`) — must be green
2. `cargo build --release` — the user's symlink `~/.local/bin/ked`
   points at `ked/target/release/ked`, so the release build is what
   they actually run
3. Cross-compile release binaries into `ked-binaries/` (the user wants
   these refreshed whenever ked is rebuilt):

```sh
cd ked
cargo build --release
cargo zigbuild --release --target x86_64-unknown-linux-musl
cargo zigbuild --release --target aarch64-unknown-linux-musl
cp target/release/ked                              ../ked-binaries/macos-arm64/ked
cp target/x86_64-unknown-linux-musl/release/ked    ../ked-binaries/linux-x86_64/ked
cp target/aarch64-unknown-linux-musl/release/ked   ../ked-binaries/linux-arm64/ked
chmod +x ../ked-binaries/*/ked
```

- Linux cross-builds use zig + cargo-zigbuild (both installed via
  brew/cargo). musl targets → static binaries that run on any distro.
- If `ked-binaries/README.md` changes are needed, update it too.

## Other projects

kshell, lwp (it was `lwp-rust/`), yt-tui, netsight, recall and homebrew-tap
are their own repos and, since 2026-12-12, live beside this one in
~/programs. The links of those names in this folder point there, for
anything still using the old paths. This repo (github.com/KaydenVRH/Projects,
branch `main`) holds ked, ked-binaries and the old Python lwp.
