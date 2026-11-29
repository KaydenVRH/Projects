//! Git change marks: the buffer against the file as it was last committed.
//!
//! The gutter's bar turns green beside added lines and amber beside changed
//! ones, and the context bar shows the branch with the counts.  The committed
//! text is read with `git show HEAD:<file>` when the file is opened and again
//! every few seconds (so a commit clears the marks); the buffer is diffed
//! against it in-process a moment after each edit, without touching the disk.

use super::*;

/// How often the committed text is re-read.
const REFRESH: Duration = Duration::from_secs(5);
/// How long after an edit the marks are recomputed.
const SETTLE: Duration = Duration::from_millis(200);

#[derive(Default)]
pub struct GitMarks {
    /// The file the rest describes.
    file: Option<String>,
    /// Its text at HEAD; `None` outside a repository or for a new file.
    base: Option<Vec<String>>,
    pub branch: Option<String>,
    pub(super) fetched: Option<Instant>,
    /// The buffer the marks were computed from (a hash), and when.
    seen: u64,
    checked: Option<Instant>,
    pub marks: Vec<LineChange>,
    pub added: usize,
    pub changed: usize,
}

impl GitMarks {
    pub fn mark(&self, row: usize) -> LineChange {
        self.marks.get(row).copied().unwrap_or(LineChange::None)
    }
}

/// Run git in `dir`, returning stdout when it succeeds.
fn git(dir: &Path, args: &[&str]) -> Option<String> {
    let out = ProcCmd::new("git")
        .arg("-C")
        .arg(dir)
        .args(args)
        .stdin(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .output()
        .ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

impl Editor {
    /// Keep the marks current; called every frame, cheap when nothing changed.
    pub(super) fn update_git(&mut self) {
        let file = self.filename.clone();
        let stale = self.git.file != file
            || self.git.fetched.map_or(true, |t| t.elapsed() >= REFRESH);
        if stale {
            let fresh = self.git.file != file;
            self.git.file = file.clone();
            self.git.fetched = Some(Instant::now());
            let (base, branch) = file.as_deref().map(load_base).unwrap_or((None, None));
            let moved = base != self.git.base;
            self.git.base = base;
            self.git.branch = branch;
            if fresh || moved {
                self.git.seen = 0;
                self.git.checked = None;
            }
        }
        if self.git.checked.is_some_and(|t| t.elapsed() < SETTLE) {
            return;
        }
        self.git.checked = Some(Instant::now());
        let hash = {
            use std::hash::{Hash, Hasher};
            let mut h = std::collections::hash_map::DefaultHasher::new();
            self.lines.hash(&mut h);
            h.finish()
        };
        if hash == self.git.seen {
            return;
        }
        self.git.seen = hash;
        self.git.marks = match &self.git.base {
            Some(base) => diff_lines(base, &self.lines),
            None => Vec::new(),
        };
        self.git.added = self.git.marks.iter().filter(|m| **m == LineChange::Added).count();
        self.git.changed = self.git.marks.iter().filter(|m| **m == LineChange::Changed).count();
    }
}

/// The file's text at HEAD and the branch it's on.
fn load_base(file: &str) -> (Option<Vec<String>>, Option<String>) {
    let path = Path::new(file);
    let dir = match path.parent() {
        Some(d) if !d.as_os_str().is_empty() => d.to_path_buf(),
        _ => PathBuf::from("."),
    };
    let Some(name) = path.file_name().and_then(|n| n.to_str()) else { return (None, None) };
    let Some(branch) = git(&dir, &["rev-parse", "--abbrev-ref", "HEAD"]) else { return (None, None) };
    let branch = Some(branch.trim().to_string());
    let base = git(&dir, &["show", &format!("HEAD:./{name}")]).map(|text| {
        // Split like the editor does when it opens a file.
        let mut lines: Vec<String> = text.lines().map(String::from).collect();
        if text.ends_with('\n') {
            lines.push(String::new());
        }
        lines
    });
    (base, branch)
}
