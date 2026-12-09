use crate::errors::{LauncherError, Result};
use md5::compute;
use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};

const EMBEDDED_WHITELIST: &str =
    include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/../script-whitelist.json"));

#[derive(Debug, Clone, Default, Deserialize, Serialize)]
pub struct ScriptWhitelistManifest {
    #[serde(default)]
    pub moonloader: Vec<String>,
    #[serde(default)]
    pub cleo: Vec<String>,
    #[serde(default)]
    pub asi: Vec<String>,
    #[serde(default)]
    pub cleo_plugins: Vec<String>,
}

/// CLEO loads every one of these as a script, not only `.cs`.
const CLEO_SCRIPT_EXTS: &[&str] = &["cs", "cm", "csa", "csi", "cs3", "cs4", "cs5"];
/// Folders the ASI loader reads besides the game root.
const ASI_LOADER_DIRS: &[&str] = &["scripts", "plugins"];

#[derive(Clone, Copy, PartialEq)]
enum FileKind {
    Lua,
    CleoScript,
    Asi,
    CleoPlugin,
}

fn file_kind(path: &Path) -> Option<FileKind> {
    let ext = path.extension()?.to_str()?.to_ascii_lowercase();
    match ext.as_str() {
        // MoonLoader also runs compiled LuaJIT bytecode (.luac).
        "lua" | "luac" => Some(FileKind::Lua),
        "asi" => Some(FileKind::Asi),
        "cleo" => Some(FileKind::CleoPlugin),
        e if CLEO_SCRIPT_EXTS.contains(&e) => Some(FileKind::CleoScript),
        _ => None,
    }
}

fn kind_label(kind: FileKind) -> &'static str {
    match kind {
        FileKind::Lua => "moonloader",
        FileKind::CleoScript => "cleo",
        FileKind::Asi => "asi",
        FileKind::CleoPlugin => "cleo-plugin",
    }
}

struct AllowLists {
    moonloader: HashSet<String>,
    cleo: HashSet<String>,
    asi: HashSet<String>,
    cleo_plugins: HashSet<String>,
}

impl AllowLists {
    fn for_kind(&self, kind: FileKind) -> &HashSet<String> {
        match kind {
            FileKind::Lua => &self.moonloader,
            FileKind::CleoScript => &self.cleo,
            FileKind::Asi => &self.asi,
            FileKind::CleoPlugin => &self.cleo_plugins,
        }
    }
}

#[derive(Debug, Clone, serde::Serialize)]
pub struct ScriptScanResult {
    pub ok: bool,
    pub violations: Vec<String>,
}

impl ScriptWhitelistManifest {
    fn repo_file_path() -> PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../script-whitelist.json")
    }

    /// Debug: read launcher/script-whitelist.json at runtime (no rebuild needed).
    /// Release: whitelist baked into the executable at compile time.
    pub fn load() -> Result<Self> {
        #[cfg(debug_assertions)]
        {
            let path = Self::repo_file_path();
            if path.exists() {
                let content = fs::read_to_string(&path).map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to read script whitelist: {}", e))
                })?;
                return serde_json::from_str(&content).map_err(|e| {
                    LauncherError::Parse(format!("Failed to parse script-whitelist.json: {}", e))
                });
            }
        }

        serde_json::from_str(EMBEDDED_WHITELIST).map_err(|e| {
            LauncherError::Parse(format!("Failed to parse embedded script-whitelist.json: {}", e))
        })
    }
}

pub fn scan_gta_scripts(gta_path: &str, manifest: &ScriptWhitelistManifest) -> ScriptScanResult {
    let gta = Path::new(gta_path);
    let mut violations = Vec::new();

    let mut merged = manifest.clone();
    if let Some(remote) = load_remote_allow() {
        merged.moonloader.extend(remote.moonloader);
        merged.cleo.extend(remote.cleo);
        merged.asi.extend(remote.asi);
        merged.cleo_plugins.extend(remote.cleo_plugins);
    }
    if let Some(cef) = load_trusted_cef() {
        merged.asi.push(cef.md5);
    }
    // warzone.asi shipped with this build (see build.rs); later versions come
    // in through the remote allow list from updates.json.
    let bundled_asi = env!("WZ_ASI_MD5");
    if !bundled_asi.is_empty() {
        merged.asi.push(bundled_asi.to_string());
    }
    let lists = AllowLists {
        moonloader: hash_set(&merged.moonloader),
        cleo: hash_set(&merged.cleo),
        asi: hash_set(&merged.asi),
        cleo_plugins: hash_set(&merged.cleo_plugins),
    };

    use FileKind::*;
    let mut scanned = HashSet::new();
    let mut scan = |dir: PathBuf, kinds: &[FileKind], recursive: bool, violations: &mut Vec<String>| {
        if !dir.is_dir() || !scanned.insert(canonical_dir_key(&dir)) {
            return;
        }
        walk(gta, &dir, kinds, recursive, &lists, violations);
    };

    scan(gta.to_path_buf(), &[Asi], false, &mut violations);
    for name in ASI_LOADER_DIRS {
        scan(gta.join(name), &[Asi], true, &mut violations);
    }
    scan(gta.join("moonloader"), &[Lua, CleoScript], true, &mut violations);
    for name in ["cleo", "CLEO"] {
        scan(gta.join(name), &[Lua, CleoScript, CleoPlugin], true, &mut violations);
    }
    // ModLoader feeds .asi to the ASI loader and CLEO scripts/plugins to CLEO from any
    // subfolder; Lua scripts (.lua/.luac) there are checked too so none slips past.
    scan(gta.join("modloader"), &[Asi, CleoScript, CleoPlugin, Lua], true, &mut violations);

    let unique_violations: Vec<String> = violations
        .into_iter()
        .collect::<HashSet<_>>()
        .into_iter()
        .collect();

    ScriptScanResult {
        ok: unique_violations.is_empty(),
        violations: unique_violations,
    }
}

fn walk(
    gta: &Path,
    dir: &Path,
    kinds: &[FileKind],
    recursive: bool,
    lists: &AllowLists,
    violations: &mut Vec<String>,
) {
    let entries = match fs::read_dir(dir) {
        Ok(entries) => entries,
        Err(e) => {
            violations.push(format!("{}: cannot read folder ({})", rel_display(gta, dir), e));
            return;
        }
    };

    for entry in entries.flatten() {
        let path = entry.path();
        if path.is_dir() {
            if recursive {
                walk(gta, &path, kinds, recursive, lists, violations);
            }
            continue;
        }
        if !path.is_file() {
            continue;
        }
        let kind = match file_kind(&path) {
            Some(kind) if kinds.contains(&kind) => kind,
            _ => continue,
        };

        let rel = rel_display(gta, &path);
        let label = kind_label(kind);
        let md5 = match file_md5(&path) {
            Ok(hash) => hash,
            Err(e) => {
                violations.push(format!("{}\\{}: {}", label, rel, e));
                continue;
            }
        };
        if !is_hash_allowed(&md5, lists.for_kind(kind)) {
            violations.push(format!("{} ({})", rel, label));
        }
    }
}

fn canonical_dir_key(dir: &Path) -> String {
    fs::canonicalize(dir)
        .map(|p| p.to_string_lossy().to_ascii_lowercase())
        .unwrap_or_else(|_| dir.to_string_lossy().to_ascii_lowercase())
}

fn hash_set(hashes: &[String]) -> HashSet<String> {
    hashes
        .iter()
        .map(|h| h.to_ascii_lowercase())
        .collect()
}

fn is_hash_allowed(md5: &str, allowed_hashes: &HashSet<String>) -> bool {
    if allowed_hashes.is_empty() {
        return false;
    }
    allowed_hashes.contains(&md5.to_ascii_lowercase())
}

fn rel_display(gta: &Path, path: &Path) -> String {
    path.strip_prefix(gta)
        .unwrap_or(path)
        .to_string_lossy()
        .replace('/', "\\")
}

fn remote_allow_path() -> Option<PathBuf> {
    let mut path = dirs_next::data_local_dir()?;
    path.push(crate::constants::DATA_DIR_NAME);
    path.push("remote-script-allow.json");
    Some(path)
}

fn load_remote_allow() -> Option<ScriptWhitelistManifest> {
    let read = |path: PathBuf| -> Option<ScriptWhitelistManifest> {
        let content = fs::read_to_string(path).ok()?;
        serde_json::from_str(&content).ok()
    };
    if let Some(current) = remote_allow_path().and_then(read) {
        return Some(current);
    }
    // Copy written by launchers before the identifier change (offline fallback;
    // the frontend refreshes the current one from R2 before every scan).
    let legacy = dirs_next::data_local_dir()?
        .join("omp-launcher")
        .join("remote-script-allow.json");
    read(legacy)
}

/// Hashes published in mods/updates and mods/suggested. Written on each mods sync.
pub fn save_remote_allow(manifest: &ScriptWhitelistManifest) -> Result<()> {
    let path = remote_allow_path().ok_or_else(|| {
        LauncherError::InternalError("Failed to get app data directory".to_string())
    })?;
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| {
            LauncherError::FileSystem(format!("Failed to create allowlist directory: {}", e))
        })?;
    }
    let content = serde_json::to_string_pretty(manifest).map_err(|e| {
        LauncherError::Parse(format!("Failed to serialize remote script allow: {}", e))
    })?;
    fs::write(path, content).map_err(|e| {
        LauncherError::FileSystem(format!("Failed to write remote script allow: {}", e))
    })?;
    Ok(())
}

/// cef.asi installed by the launcher from the CEF bundle. Its hash changes with every
/// omp-cef release, so it is recorded at extraction time instead of being embedded.
#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct TrustedCef {
    pub tag: String,
    pub md5: String,
}

fn trusted_cef_path() -> Option<PathBuf> {
    let mut path = dirs_next::data_local_dir()?;
    path.push(crate::constants::DATA_DIR_NAME);
    path.push("trusted-cef.json");
    Some(path)
}

pub fn load_trusted_cef() -> Option<TrustedCef> {
    let content = fs::read_to_string(trusted_cef_path()?).ok()?;
    serde_json::from_str(&content).ok()
}

pub fn save_trusted_cef(tag: &str, cef_asi: &Path) -> Result<()> {
    let path = trusted_cef_path().ok_or_else(|| {
        LauncherError::InternalError("Failed to get app data directory".to_string())
    })?;
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| {
            LauncherError::FileSystem(format!("Failed to create allowlist directory: {}", e))
        })?;
    }
    let record = TrustedCef {
        tag: tag.to_string(),
        md5: file_md5(cef_asi)?,
    };
    let content = serde_json::to_string_pretty(&record).map_err(|e| {
        LauncherError::Parse(format!("Failed to serialize trusted cef: {}", e))
    })?;
    fs::write(path, content).map_err(|e| {
        LauncherError::FileSystem(format!("Failed to write trusted cef: {}", e))
    })?;
    Ok(())
}

pub fn hashes_from_mod_manifests(
    updates: Option<&serde_json::Value>,
    suggested: Option<&serde_json::Value>,
) -> ScriptWhitelistManifest {
    let mut manifest = ScriptWhitelistManifest::default();
    if let Some(updates) = updates {
        if let Some(files) = updates.get("files").and_then(|f| f.as_array()) {
            for file in files {
                push_script_hash(&mut manifest, file);
            }
        }
    }
    if let Some(suggested) = suggested {
        if let Some(mods) = suggested.get("mods").and_then(|m| m.as_array()) {
            for entry in mods {
                if let Some(files) = entry.get("files").and_then(|f| f.as_array()) {
                    for file in files {
                        push_script_hash(&mut manifest, file);
                    }
                }
            }
        }
    }
    manifest
}

fn push_script_hash(manifest: &mut ScriptWhitelistManifest, file: &serde_json::Value) {
    let path = match file.get("path").and_then(|p| p.as_str()) {
        Some(path) => path,
        None => return,
    };
    let hash = match file.get("hash").and_then(|h| h.as_str()) {
        Some(hash) => hash.trim().to_ascii_lowercase(),
        None => return,
    };
    if hash.len() != 32 || !hash.chars().all(|c| c.is_ascii_hexdigit()) {
        return;
    }
    match file_kind(Path::new(path)) {
        Some(FileKind::Lua) => manifest.moonloader.push(hash),
        Some(FileKind::CleoScript) => manifest.cleo.push(hash),
        Some(FileKind::Asi) => manifest.asi.push(hash),
        Some(FileKind::CleoPlugin) => manifest.cleo_plugins.push(hash),
        None => {}
    }
}

fn file_md5(path: &Path) -> Result<String> {
    let mut file = File::open(path)
        .map_err(|e| LauncherError::FileSystem(format!("failed to open file: {}", e)))?;

    let mut contents = Vec::new();
    file.read_to_end(&mut contents)
        .map_err(|e| LauncherError::FileSystem(format!("failed to read file: {}", e)))?;

    Ok(format!("{:x}", compute(&contents)))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn embedded_manifest_parses() {
        assert!(ScriptWhitelistManifest::load().is_ok());
    }

    #[test]
    fn empty_whitelist_blocks_any_hash() {
        let allowed = hash_set(&[]);
        assert!(!is_hash_allowed("abc123", &allowed));
    }

    #[test]
    fn hash_match_ignores_filename() {
        let allowed = hash_set(&["deadbeef".to_string()]);
        assert!(is_hash_allowed("deadbeef", &allowed));
        assert!(is_hash_allowed("DEADBEEF", &allowed));
        assert!(!is_hash_allowed("other", &allowed));
    }

    #[test]
    fn classifies_cleo_variants() {
        assert!(file_kind(Path::new("a.CS")) == Some(FileKind::CleoScript));
        assert!(file_kind(Path::new("a.csa")) == Some(FileKind::CleoScript));
        assert!(file_kind(Path::new("a.cleo")) == Some(FileKind::CleoPlugin));
        assert!(file_kind(Path::new("a.asi")) == Some(FileKind::Asi));
        assert!(file_kind(Path::new("a.txt")).is_none());
        assert!(file_kind(Path::new("a.lua")) == Some(FileKind::Lua));
        assert!(file_kind(Path::new("a.LUAC")) == Some(FileKind::Lua));
    }
}
