use crate::errors::{LauncherError, Result};
use log::{info, warn};
use reqwest::Client;
use std::fs::{self, File};
use std::io::{Read, Write};
use std::path::{Component, Path, PathBuf};
use tauri::api::dialog::blocking::FileDialogBuilder;

const GTA_EXE_NAME: &str = "gta_sa.exe";
const WARZONE_INSTALL_MARKER: &str = ".warzone_install";
const SA_ESSENTIALS_MARKER: &str = ".warzone_essentials";
const SA_ESSENTIALS_FILES: &[&str] = &[
    "CLEO.asi",
    "modloader.asi",
    "modloader/_ESSENTIALS/SilentPatch/SilentPatchSA.asi",
];
const MAX_GTA_SEARCH_DEPTH: usize = 4;

pub struct InstallationManager {
    client: Client,
}

impl InstallationManager {
    pub fn new() -> Self {
        Self {
            client: Client::new(),
        }
    }

    pub fn check_gta_installed(path: &str) -> bool {
        let gta_path = Path::new(path).join(GTA_EXE_NAME);
        gta_path.exists() && gta_path.is_file()
    }

    pub fn is_warzone_install(path: &str) -> bool {
        if !Self::check_gta_installed(path) {
            return false;
        }
        Path::new(path).join(WARZONE_INSTALL_MARKER).is_file()
    }

    pub fn mark_warzone_install(path: &str) -> Result<()> {
        if !Self::check_gta_installed(path) {
            return Err(LauncherError::FileSystem(format!(
                "{} not found in {}",
                GTA_EXE_NAME, path
            )));
        }
        let marker = Path::new(path).join(WARZONE_INSTALL_MARKER);
        fs::write(&marker, b"warzone\n")
            .map_err(|e| LauncherError::FileSystem(format!("Failed to write install marker: {}", e)))?;
        Ok(())
    }

    /// Find the directory that contains gta_sa.exe under root (inclusive).
    pub fn find_gta_sa_root(root: &str) -> Option<String> {
        let root_path = Path::new(root);
        if !root_path.exists() {
            return None;
        }
        if Self::check_gta_installed(root) {
            return Some(root_path.to_string_lossy().to_string());
        }

        let mut stack: Vec<(PathBuf, usize)> = vec![(root_path.to_path_buf(), 0)];
        while let Some((dir, depth)) = stack.pop() {
            if depth >= MAX_GTA_SEARCH_DEPTH {
                continue;
            }
            let entries = match fs::read_dir(&dir) {
                Ok(entries) => entries,
                Err(_) => continue,
            };
            for entry in entries.flatten() {
                let path = entry.path();
                if path.is_dir() {
                    if path.join(GTA_EXE_NAME).is_file() {
                        return Some(path.to_string_lossy().to_string());
                    }
                    stack.push((path, depth + 1));
                }
            }
        }
        None
    }

    pub fn select_installation_folder() -> Result<Option<String>> {
        let default_dir = dirs_next::data_local_dir().map(|p| p.join("Warzone"));
        if let Some(ref dir) = default_dir {
            let _ = fs::create_dir_all(dir);
        }

        let mut dialog = FileDialogBuilder::new()
            .set_title("Select Warzone install folder");
        if let Some(dir) = default_dir {
            dialog = dialog.set_directory(dir);
        }

        match dialog.pick_folder() {
            Some(path) => Ok(Some(path.to_string_lossy().to_string())),
            None => Ok(None),
        }
    }

    pub async fn download_file(&self, url: &str, output_path: &Path) -> Result<()> {
        self.download_file_reporting(url, output_path, |_, _| {}).await
    }

    /// Download `url` to `output_path`. `report` receives `(downloaded, total)`
    /// at most every 250ms so the UI can move without an event per chunk.
    pub async fn download_file_reporting<F>(
        &self,
        url: &str,
        output_path: &Path,
        mut report: F,
    ) -> Result<()>
    where
        F: FnMut(u64, u64),
    {
        info!("Downloading {} to {:?}", url, output_path);

        if let Some(parent) = output_path.parent() {
            fs::create_dir_all(parent).map_err(|e| {
                LauncherError::FileSystem(format!("Failed to create download directory: {}", e))
            })?;
        }

        let response = self
            .client
            .get(url)
            .send()
            .await
            .map_err(|e| LauncherError::Network(format!("Failed to download {}: {}", url, e)))?;

        if !response.status().is_success() {
            return Err(LauncherError::Network(format!(
                "Failed to download {}: HTTP {}",
                url,
                response.status()
            )));
        }

        let total_size = response.content_length().unwrap_or(0);
        let mut file = File::create(output_path)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to create file: {}", e)))?;

        let mut downloaded: u64 = 0;
        let mut last_logged_mb: u64 = 0;
        let mut last_report = std::time::Instant::now()
            .checked_sub(std::time::Duration::from_secs(1))
            .unwrap_or_else(std::time::Instant::now);
        let mut stream = response.bytes_stream();

        use futures_util::StreamExt;
        while let Some(item) = stream.next().await {
            let chunk = item.map_err(|e| {
                LauncherError::Network(format!("Error while downloading: {}", e))
            })?;
            file.write_all(&chunk)
                .map_err(|e| LauncherError::FileSystem(format!("Failed to write: {}", e)))?;
            downloaded += chunk.len() as u64;

            if last_report.elapsed() >= std::time::Duration::from_millis(250) {
                report(downloaded, total_size);
                last_report = std::time::Instant::now();
            }

            let downloaded_mb = downloaded / (1024 * 1024);
            if total_size > 0 && downloaded_mb >= last_logged_mb + 10 {
                last_logged_mb = downloaded_mb;
                let percent = (downloaded * 100) / total_size;
                info!("Download progress: {}%", percent);
            }
        }

        report(downloaded, total_size);
        info!("Download completed: {:?}", output_path);
        Ok(())
    }

    pub async fn download_gta_rar(&self, url: &str, output_path: &Path) -> Result<()> {
        self.download_file(url, output_path).await
    }

    /// Prefer file magic over the filename. The downloader used to save every
    /// archive as `.rar`, including zip packs.
    fn archive_kind(archive_path: &Path) -> String {
        let ext = archive_path
            .extension()
            .and_then(|e| e.to_str())
            .unwrap_or("")
            .to_ascii_lowercase();

        let mut header = [0u8; 8];
        if let Ok(mut file) = File::open(archive_path) {
            if let Ok(n) = file.read(&mut header) {
                if n >= 4
                    && (header.starts_with(b"PK\x03\x04")
                        || header.starts_with(b"PK\x05\x06")
                        || header.starts_with(b"PK\x07\x08"))
                {
                    return "zip".to_string();
                }
                if n >= 7 && header.starts_with(b"Rar!\x1a\x07") {
                    return "rar".to_string();
                }
                if n >= 6 && header.starts_with(&[0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]) {
                    return "7z".to_string();
                }
            }
        }

        ext
    }

    pub async fn extract_archive(archive_path: &Path, output_dir: &Path) -> Result<()> {
        info!("Extracting {:?} to {:?}", archive_path, output_dir);

        if !output_dir.exists() {
            fs::create_dir_all(output_dir).map_err(|e| {
                LauncherError::FileSystem(format!("Failed to create directory: {}", e))
            })?;
        }

        let kind = Self::archive_kind(archive_path);

        match kind.as_str() {
            "rar" => Self::extract_rar(archive_path, output_dir)?,
            "7z" => {
                use sevenz_rust::decompress_file;
                decompress_file(archive_path, output_dir).map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to extract 7z: {}", e))
                })?;
            }
            "zip" => Self::extract_zip(archive_path, output_dir)?,
            _ => {
                // Try RAR first (common for GTA packs), then 7z.
                if Self::extract_rar(archive_path, output_dir).is_err() {
                    use sevenz_rust::decompress_file;
                    decompress_file(archive_path, output_dir).map_err(|e| {
                        LauncherError::FileSystem(format!(
                            "Failed to extract archive (unsupported format): {}",
                            e
                        ))
                    })?;
                }
            }
        }

        Self::hoist_single_wrapper(output_dir)?;
        info!("Extraction completed");
        Ok(())
    }

    /// If the archive unpacked into a single folder (for example
    /// `Warzone GTA/GTA San Andreas FULL 2/gta_sa.exe`), move those files up
    /// so `gta_sa.exe` sits directly in `output_dir`.
    pub fn hoist_single_wrapper(output_dir: &Path) -> Result<()> {
        for _ in 0..4 {
            if output_dir.join(GTA_EXE_NAME).is_file() {
                return Ok(());
            }

            let mut dirs: Vec<PathBuf> = Vec::new();
            let entries = fs::read_dir(output_dir).map_err(|e| {
                LauncherError::FileSystem(format!("Failed to read {}: {}", output_dir.display(), e))
            })?;
            for entry in entries {
                let entry = entry.map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to read install entry: {}", e))
                })?;
                let path = entry.path();
                if path.is_dir() {
                    dirs.push(path);
                }
            }

            if dirs.len() != 1 {
                return Ok(());
            }

            let wrapper = &dirs[0];
            info!("hoisting install wrapper {}", wrapper.display());
            let children = fs::read_dir(wrapper).map_err(|e| {
                LauncherError::FileSystem(format!(
                    "Failed to read {}: {}",
                    wrapper.display(),
                    e
                ))
            })?;
            for child in children {
                let child = child.map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to read wrapper entry: {}", e))
                })?;
                let from = child.path();
                let name = child.file_name();
                let to = output_dir.join(&name);
                if to.exists() {
                    return Err(LauncherError::FileSystem(format!(
                        "Cannot move {} because {} already exists",
                        from.display(),
                        to.display()
                    )));
                }
                fs::rename(&from, &to).map_err(|e| {
                    LauncherError::FileSystem(format!(
                        "Failed to move {} to {}: {}",
                        from.display(),
                        to.display(),
                        e
                    ))
                })?;
            }
            fs::remove_dir(wrapper).map_err(|e| {
                LauncherError::FileSystem(format!(
                    "Failed to remove wrapper {}: {}",
                    wrapper.display(),
                    e
                ))
            })?;
        }
        Ok(())
    }

    fn extract_rar(rar_path: &Path, output_dir: &Path) -> Result<()> {
        let archive_str = rar_path.to_string_lossy().to_string();
        let dest_str = output_dir.to_string_lossy().to_string();

        let mut archive = unrar::Archive::new(&archive_str)
            .open_for_processing()
            .map_err(|e| LauncherError::FileSystem(format!("Failed to open RAR: {}", e)))?;

        while let Some(header) = archive
            .read_header()
            .map_err(|e| LauncherError::FileSystem(format!("Failed to read RAR header: {}", e)))?
        {
            archive = if header.entry().is_file() {
                header
                    .extract_with_base(Path::new(&dest_str))
                    .map_err(|e| {
                        LauncherError::FileSystem(format!("Failed to extract RAR entry: {}", e))
                    })?
            } else {
                header.skip().map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to skip RAR entry: {}", e))
                })?
            };
        }

        Ok(())
    }

    /// Backward-compatible name used by existing Tauri command.
    pub async fn extract_rar_async(rar_path: &Path, output_dir: &Path) -> Result<()> {
        Self::extract_archive(rar_path, output_dir).await
    }

    pub fn check_omp_installed(gta_path: &str) -> bool {
        let omp_dll = Path::new(gta_path).join("omp-client.dll");
        omp_dll.exists() && omp_dll.is_file()
    }

    pub fn check_cef_installed(gta_path: &str) -> bool {
        let cef_asi = Path::new(gta_path).join("cef.asi");
        let cef_lib = Path::new(gta_path).join("cef").join("libcef.dll");
        cef_asi.is_file() && cef_lib.is_file()
    }

    fn read_local_cef_version(gta_path: &str) -> Option<String> {
        let version_path = Path::new(gta_path).join("cef").join(".warzone_version");
        fs::read_to_string(version_path).ok().map(|s| s.trim().to_string())
    }

    /// CEF files are present and match the bundle this launcher installed and hashed.
    fn has_trusted_cef_install(gta_path: &str) -> bool {
        if !Self::check_cef_installed(gta_path) {
            return false;
        }
        let local = match Self::read_local_cef_version(gta_path) {
            Some(v) => v,
            None => return false,
        };
        crate::script_whitelist::load_trusted_cef()
            .map(|t| t.tag == local)
            .unwrap_or(false)
    }

    fn write_local_cef_version(gta_path: &str, version: &str) -> Result<()> {
        let cef_dir = Path::new(gta_path).join("cef");
        fs::create_dir_all(&cef_dir)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to create cef dir: {}", e)))?;
        fs::write(cef_dir.join(".warzone_version"), version)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to write cef version: {}", e)))
    }

    async fn resolve_github_release_zip(
        &self,
        url: &str,
        preferred_names: &[&str],
    ) -> Result<(String, String)> {
        if url.contains("github.com") && url.contains("/releases/") {
            let api_url = url
                .replace("https://github.com/", "https://api.github.com/repos/")
                .replace("/releases/latest", "/releases/latest");

            let response = self
                .client
                .get(&api_url)
                .header("User-Agent", "warzone-launcher")
                .send()
                .await
                .map_err(|e| LauncherError::Network(format!("Failed to resolve release: {}", e)))?;

            if !response.status().is_success() {
                return Err(LauncherError::Network(format!(
                    "Failed to resolve GitHub release: HTTP {}",
                    response.status()
                )));
            }

            let release: serde_json::Value = response.json().await.map_err(|e| {
                LauncherError::Network(format!("Failed to parse release JSON: {}", e))
            })?;

            let tag = release
                .get("tag_name")
                .and_then(|t| t.as_str())
                .unwrap_or("unknown")
                .to_string();

            if let Some(assets) = release.get("assets").and_then(|a| a.as_array()) {
                for preferred in preferred_names {
                    for asset in assets {
                        if let Some(name) = asset.get("name").and_then(|n| n.as_str()) {
                            if name.ends_with(".zip") && name.contains(preferred) {
                                if let Some(download_url) =
                                    asset.get("browser_download_url").and_then(|u| u.as_str())
                                {
                                    return Ok((download_url.to_string(), tag));
                                }
                            }
                        }
                    }
                }

                for asset in assets {
                    if let Some(name) = asset.get("name").and_then(|n| n.as_str()) {
                        if name.ends_with(".zip") {
                            if let Some(download_url) =
                                asset.get("browser_download_url").and_then(|u| u.as_str())
                            {
                                return Ok((download_url.to_string(), tag));
                            }
                        }
                    }
                }
            }

            return Err(LauncherError::Network(
                "No zip asset found in GitHub release".to_string(),
            ));
        }

        Ok((url.to_string(), Self::tag_from_direct_url(url)))
    }

    /// Version tag for a direct zip URL, taken from its file name so it matches the
    /// GitHub tag ("client-files-v1.4.0.zip" -> "v1.4.0"). Installs made from the
    /// GitHub release then stay valid when the bundle moves to R2.
    fn tag_from_direct_url(url: &str) -> String {
        let file = url
            .split(['?', '#'])
            .next()
            .unwrap_or(url)
            .rsplit('/')
            .next()
            .unwrap_or("")
            .trim_end_matches(".zip");
        for (i, _) in file.match_indices('v') {
            let rest = &file[i + 1..];
            let version: String = rest
                .chars()
                .take_while(|c| c.is_ascii_digit() || *c == '.')
                .collect();
            let version = version.trim_end_matches('.');
            if version.contains('.') && version.chars().next().map_or(false, |c| c.is_ascii_digit()) {
                return format!("v{}", version);
            }
        }
        if file.is_empty() {
            "direct".to_string()
        } else {
            file.to_string()
        }
    }

    async fn resolve_download_url(&self, url: &str) -> Result<String> {
        if url.contains("github.com") && url.contains("/releases/") {
            let api_url = url
                .replace("https://github.com/", "https://api.github.com/repos/")
                .replace("/releases/latest", "/releases/latest");

            let response = self
                .client
                .get(&api_url)
                .header("User-Agent", "omp-launcher")
                .send()
                .await
                .map_err(|e| LauncherError::Network(format!("Failed to resolve release: {}", e)))?;

            if !response.status().is_success() {
                return Err(LauncherError::Network(format!(
                    "Failed to resolve GitHub release: HTTP {}",
                    response.status()
                )));
            }

            let release: serde_json::Value = response
                .json()
                .await
                .map_err(|e| LauncherError::Network(format!("Failed to parse release JSON: {}", e)))?;

            if let Some(assets) = release.get("assets").and_then(|a| a.as_array()) {
                for asset in assets {
                    if let Some(name) = asset.get("name").and_then(|n| n.as_str()) {
                        if name.ends_with(".zip") {
                            if let Some(download_url) =
                                asset.get("browser_download_url").and_then(|u| u.as_str())
                            {
                                return Ok(download_url.to_string());
                            }
                        }
                    }
                }
            }

            return Err(LauncherError::Network(
                "No zip asset found in GitHub release".to_string(),
            ));
        }

        Ok(url.to_string())
    }

    fn extract_zip(zip_path: &Path, output_dir: &Path) -> Result<()> {
        let file = File::open(zip_path)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to open zip: {}", e)))?;
        let mut archive = zip::ZipArchive::new(std::io::BufReader::new(file))
            .map_err(|e| LauncherError::FileSystem(format!("Failed to read zip: {}", e)))?;

        for i in 0..archive.len() {
            let mut file = archive
                .by_index(i)
                .map_err(|e| LauncherError::FileSystem(format!("Failed to read zip entry: {}", e)))?;
            let outpath = match file.enclosed_name() {
                Some(path) => output_dir.join(path),
                None => continue,
            };

            if file.name().ends_with('/') {
                fs::create_dir_all(&outpath).map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to create directory: {}", e))
                })?;
            } else {
                if let Some(parent) = outpath.parent() {
                    fs::create_dir_all(parent).map_err(|e| {
                        LauncherError::FileSystem(format!("Failed to create directory: {}", e))
                    })?;
                }
                let mut outfile = File::create(&outpath).map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to create file: {}", e))
                })?;
                std::io::copy(&mut file, &mut outfile).map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to extract file: {}", e))
                })?;
            }
        }

        Ok(())
    }

    fn is_direct_dll_url(url: &str) -> bool {
        url.split('?')
            .next()
            .unwrap_or(url)
            .to_ascii_lowercase()
            .ends_with(".dll")
    }

    pub async fn download_omp_client(&self, url: &str, gta_path: &str) -> Result<()> {
        let dest = Path::new(gta_path).join("omp-client.dll");

        // The GitHub server archive does not ship omp-client.dll. A direct DLL
        // URL is the client plugin the game actually loads.
        if Self::is_direct_dll_url(url) {
            info!("Downloading omp-client.dll from {}", url);
            self.download_file(url, &dest).await?;
            info!("omp-client.dll installed at {}", dest.display());
            return Ok(());
        }

        let temp_dir = std::env::temp_dir();
        let zip_path = temp_dir.join("omp-client.zip");
        let download_url = self.resolve_download_url(url).await?;

        info!("Downloading open.mp client from {}", download_url);
        self.download_file(&download_url, &zip_path).await?;

        info!("Extracting open.mp client to {}", gta_path);
        Self::extract_zip(&zip_path, Path::new(gta_path))?;

        let _ = fs::remove_file(&zip_path);

        if !dest.is_file() {
            return Err(LauncherError::FileSystem(
                "omp-client.dll was not in the downloaded archive".to_string(),
            ));
        }

        info!("open.mp client installed successfully");
        Ok(())
    }

    /// Manifest published next to a direct CEF zip: "<name>.zip" -> "<name>.manifest.json".
    fn cef_manifest_url(url: &str) -> Option<String> {
        let base = url.split(['?', '#']).next().unwrap_or(url);
        if base.contains("github.com") || !base.to_ascii_lowercase().ends_with(".zip") {
            return None;
        }
        Some(format!("{}.manifest.json", &base[..base.len() - 4]))
    }

    /// Lists CEF files that are missing or differ from the published bundle manifest
    /// (size + md5). Without a manifest it can only check that the key files exist.
    pub async fn verify_cef_bundle(&self, url: &str, gta_path: &str) -> Result<Vec<String>> {
        let root = Path::new(gta_path);
        let manifest = match Self::cef_manifest_url(url) {
            Some(manifest_url) => self.fetch_optional_json(&manifest_url).await,
            None => None,
        };

        let Some(files) = manifest
            .as_ref()
            .and_then(|m| m.get("files"))
            .and_then(|f| f.as_array())
        else {
            warn!("no cef manifest for {}, checking key files only", url);
            let mut bad = Vec::new();
            if !root.join("cef.asi").is_file() {
                bad.push("cef.asi".to_string());
            }
            if !root.join("cef").join("libcef.dll").is_file() {
                bad.push("cef/libcef.dll".to_string());
            }
            return Ok(bad);
        };

        let mut bad = Vec::new();
        for file in files {
            let Some(rel) = file.get("path").and_then(|p| p.as_str()) else {
                continue;
            };
            let Ok(rel_path) = safe_mod_rel(rel) else {
                continue;
            };
            let local = root.join(&rel_path);
            let meta = match fs::metadata(&local) {
                Ok(meta) if meta.is_file() => meta,
                _ => {
                    bad.push(rel.to_string());
                    continue;
                }
            };
            if let Some(size) = file.get("size").and_then(|s| s.as_u64()) {
                if meta.len() != size {
                    bad.push(rel.to_string());
                    continue;
                }
            }
            if let Some(expected) = file.get("md5").and_then(|h| h.as_str()) {
                match Self::stream_md5(&local) {
                    Ok(actual) if actual.eq_ignore_ascii_case(expected) => {}
                    _ => bad.push(rel.to_string()),
                }
            }
        }
        Ok(bad)
    }

    /// md5 without loading the whole file (libcef.dll is >100 MB).
    fn stream_md5(path: &Path) -> Result<String> {
        let mut file = File::open(path)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to open file: {}", e)))?;
        let mut ctx = md5::Context::new();
        let mut buf = vec![0u8; 1 << 20];
        loop {
            let n = file
                .read(&mut buf)
                .map_err(|e| LauncherError::FileSystem(format!("Failed to read file: {}", e)))?;
            if n == 0 {
                break;
            }
            ctx.consume(&buf[..n]);
        }
        Ok(format!("{:x}", ctx.compute()))
    }

    pub async fn download_cef_bundle(&self, url: &str, gta_path: &str, force: bool) -> Result<()> {
        if url.is_empty() {
            return Ok(());
        }

        let preferred = ["cef-warzone", "client-files"];
        let (download_url, tag) = match self.resolve_github_release_zip(url, &preferred).await {
            Ok(resolved) => resolved,
            Err(e) => {
                // GitHub rate-limits anonymous API calls (60/h per IP, often shared by
                // the ISP). A working install must not be blocked by a version check.
                if !force && Self::has_trusted_cef_install(gta_path) {
                    warn!("cef version check failed, keeping installed bundle: {}", e);
                    return Ok(());
                }
                return Err(e);
            }
        };

        if !force && Self::check_cef_installed(gta_path) {
            let trusted = crate::script_whitelist::load_trusted_cef()
                .map(|t| t.tag == tag)
                .unwrap_or(false);
            if let Some(local) = Self::read_local_cef_version(gta_path) {
                if local == tag && trusted {
                    info!("cef bundle up to date ({})", tag);
                    return Ok(());
                }
            }
        }

        let temp_dir = std::env::temp_dir();
        let zip_path = temp_dir.join("cef-warzone.zip");

        info!("downloading cef bundle from {}", download_url);
        self.download_file(&download_url, &zip_path).await?;

        info!("extracting cef bundle to {}", gta_path);
        Self::extract_zip(&zip_path, Path::new(gta_path))?;
        Self::write_local_cef_version(gta_path, &tag)?;
        crate::script_whitelist::save_trusted_cef(&tag, &Path::new(gta_path).join("cef.asi"))?;

        let _ = fs::remove_file(&zip_path);
        info!("cef bundle installed ({})", tag);
        Ok(())
    }

    fn essentials_stamp(url: &str) -> String {
        if let Some(rest) = url.split("id=").nth(1) {
            let id = rest.split(['&', '#']).next().unwrap_or("").trim();
            if !id.is_empty() {
                return id.to_string();
            }
        }
        url.trim().to_string()
    }

    pub fn sa_essentials_ready(gta_path: &str, url: &str) -> bool {
        let root = Path::new(gta_path);
        let marker = fs::read_to_string(root.join(SA_ESSENTIALS_MARKER)).unwrap_or_default();
        if marker.trim() != Self::essentials_stamp(url) {
            return false;
        }
        Self::missing_sa_essentials(gta_path).is_empty()
    }

    pub fn missing_sa_essentials(gta_path: &str) -> Vec<String> {
        let root = Path::new(gta_path);
        SA_ESSENTIALS_FILES
            .iter()
            .filter(|rel| !root.join(rel).is_file())
            .map(|rel| (*rel).to_string())
            .collect()
    }

    fn looks_like_zip(path: &Path) -> bool {
        let mut file = match File::open(path) {
            Ok(file) => file,
            Err(_) => return false,
        };
        let mut magic = [0u8; 2];
        file.read_exact(&mut magic).is_ok() && magic == *b"PK"
    }

    /// Download the SA Essentials pack and extract it into the GTA folder.
    /// Skips the download when the same archive was already applied.
    pub async fn install_sa_essentials<F>(
        &self,
        url: &str,
        gta_path: &str,
        report: F,
    ) -> Result<()>
    where
        F: FnMut(u64, u64),
    {
        let url = url.trim();
        if url.is_empty() {
            return Err(LauncherError::FileSystem(
                "missing sa essentials download url".to_string(),
            ));
        }

        if Self::sa_essentials_ready(gta_path, url) {
            info!("sa essentials already installed");
            return Ok(());
        }

        let zip_path = std::env::temp_dir().join("sa-essentials.zip");
        info!("downloading sa essentials from {}", url);
        self.download_file_reporting(url, &zip_path, report).await?;

        if !Self::looks_like_zip(&zip_path) {
            let _ = fs::remove_file(&zip_path);
            return Err(LauncherError::FileSystem(
                "sa essentials download is not a zip archive".to_string(),
            ));
        }

        info!("extracting sa essentials to {}", gta_path);
        let extracted = Self::extract_zip(&zip_path, Path::new(gta_path));
        let _ = fs::remove_file(&zip_path);
        extracted?;

        let missing = Self::missing_sa_essentials(gta_path);
        if !missing.is_empty() {
            return Err(LauncherError::FileSystem(format!(
                "sa essentials archive is missing {}",
                missing.join(", ")
            )));
        }

        fs::write(
            Path::new(gta_path).join(SA_ESSENTIALS_MARKER),
            Self::essentials_stamp(url),
        )
        .map_err(|e| {
            LauncherError::FileSystem(format!("failed to write essentials marker: {}", e))
        })?;

        info!("sa essentials installed");
        Ok(())
    }

    async fn fetch_optional_json(&self, url: &str) -> Option<serde_json::Value> {
        match self.client.get(url).send().await {
            Ok(response) if response.status().is_success() => response.json().await.ok(),
            Ok(_) => {
                warn!("no manifest at {}", url);
                None
            }
            Err(e) => {
                warn!("failed to fetch {}: {}", url, e);
                None
            }
        }
    }

    pub async fn check_mods_updates(&self, mods_url: &str, gta_path: &str) -> Result<Vec<String>> {
        if mods_url.is_empty() {
            return Ok(Vec::new());
        }

        let base = mods_url.trim().trim_end_matches('/');
        let response = self
            .client
            .get(format!("{}/updates/updates.json", base))
            .send()
            .await
            .map_err(|e| LauncherError::Network(format!("Failed to check mods updates: {}", e)))?;

        let updates = if response.status().is_success() {
            Some(response.json::<serde_json::Value>().await.map_err(|e| {
                LauncherError::Network(format!("Failed to parse updates.json: {}", e))
            })?)
        } else {
            warn!("No updates/updates.json found, skipping required mod downloads");
            None
        };

        let suggested = self
            .fetch_optional_json(&format!("{}/suggested/suggested.json", base))
            .await;
        if updates.is_some() || suggested.is_some() {
            let allow = crate::script_whitelist::hashes_from_mod_manifests(
                updates.as_ref(),
                suggested.as_ref(),
            );
            if let Err(e) = crate::script_whitelist::save_remote_allow(&allow) {
                warn!("failed to save remote script allow: {}", e);
            }
        }

        let mut files_to_update = Vec::new();
        if let Some(files) = updates.as_ref().and_then(|u| u.get("files")).and_then(|f| f.as_array()) {
            for file in files {
                // Older hashes kept only so the script allow list accepts files a
                // player has not re-synced yet; never a download target.
                if file.get("allow_only").and_then(|v| v.as_bool()).unwrap_or(false) {
                    continue;
                }
                if let Some(path) = file.get("path").and_then(|p| p.as_str()) {
                    let local_path = Path::new(gta_path).join(path);
                    if !local_path.exists() {
                        files_to_update.push(path.to_string());
                    } else if let Some(remote_hash) = file.get("hash").and_then(|h| h.as_str()) {
                        if let Ok(local_hash) = Self::calculate_file_hash(&local_path) {
                            if local_hash != remote_hash {
                                files_to_update.push(path.to_string());
                            }
                        }
                    }
                }
            }
        }

        // Dev only (npm run start:dev sets WZ_SKIP_MODS_SYNC=1): keep the locally built
        // warzone.asi instead of replacing it with the one published on R2. The allow
        // lists above are still refreshed. Release builds ignore the variable.
        if cfg!(debug_assertions) && std::env::var("WZ_SKIP_MODS_SYNC").map(|v| v == "1").unwrap_or(false) {
            if !files_to_update.is_empty() {
                warn!("dev: skipping mods sync of {:?} (WZ_SKIP_MODS_SYNC)", files_to_update);
            }
            return Ok(Vec::new());
        }

        Ok(files_to_update)
    }

    pub async fn download_mods_update(
        &self,
        mods_url: &str,
        files: Vec<String>,
        gta_path: &str,
    ) -> Result<()> {
        let base = mods_url.trim().trim_end_matches('/');
        for file in files {
            let url = format!("{}/updates/{}", base, file);
            let output_path = Path::new(gta_path).join(&file);

            if let Some(parent) = output_path.parent() {
                fs::create_dir_all(parent)
                    .map_err(|e| LauncherError::FileSystem(format!("Failed to create directory: {}", e)))?;
            }

            info!("Downloading mod update: {}", file);
            self.download_file(&url, &output_path).await?;
        }

        Ok(())
    }

    pub async fn list_suggested_mods(
        &self,
        mods_url: &str,
        gta_path: &str,
    ) -> Result<Vec<SuggestedModInfo>> {
        if mods_url.trim().is_empty() {
            return Ok(Vec::new());
        }

        let base = mods_url.trim().trim_end_matches('/');
        let Some(manifest) = self
            .fetch_optional_json(&format!("{}/suggested/suggested.json", base))
            .await
        else {
            return Ok(Vec::new());
        };

        let Some(mods) = manifest.get("mods").and_then(|m| m.as_array()) else {
            return Ok(Vec::new());
        };

        let mut listed = Vec::new();
        for entry in mods {
            let id = entry.get("id").and_then(|v| v.as_str()).unwrap_or("").trim();
            if id.is_empty() {
                continue;
            }
            let files = suggested_files(entry.get("files"));
            let installed = !files.is_empty()
                && files.iter().all(|file| suggested_file_matches(gta_path, file));
            listed.push(SuggestedModInfo {
                id: id.to_string(),
                name: entry
                    .get("name")
                    .and_then(|v| v.as_str())
                    .unwrap_or(id)
                    .to_string(),
                description: entry
                    .get("description")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string(),
                version: entry
                    .get("version")
                    .and_then(|v| v.as_str())
                    .unwrap_or("")
                    .to_string(),
                files,
                installed,
            });
        }

        Ok(listed)
    }

    pub async fn install_suggested_mod(
        &self,
        mods_url: &str,
        files: Vec<String>,
        gta_path: &str,
    ) -> Result<()> {
        if !Self::check_gta_installed(gta_path) {
            return Err(LauncherError::FileSystem(
                "gta is not installed".to_string(),
            ));
        }
        let base = mods_url.trim().trim_end_matches('/');
        for file in files {
            let rel = safe_mod_rel(&file)?;
            let url = format!("{}/suggested/{}", base, file.trim().trim_start_matches('/'));
            let output_path = Path::new(gta_path).join(&rel);
            if let Some(parent) = output_path.parent() {
                fs::create_dir_all(parent).map_err(|e| {
                    LauncherError::FileSystem(format!("Failed to create directory: {}", e))
                })?;
            }
            info!("downloading suggested mod: {}", file);
            self.download_file(&url, &output_path).await?;
        }
        Ok(())
    }

    pub fn remove_suggested_files(files: Vec<String>, gta_path: &str) -> Result<()> {
        let root = fs::canonicalize(gta_path).map_err(|e| {
            LauncherError::FileSystem(format!("Failed to resolve GTA folder: {}", e))
        })?;
        for file in files {
            let rel = safe_mod_rel(&file)?;
            let target = root.join(&rel);
            if !target.exists() {
                continue;
            }
            let canon = fs::canonicalize(&target).map_err(|e| {
                LauncherError::FileSystem(format!("Failed to resolve {}: {}", file, e))
            })?;
            if !canon.starts_with(&root) || !canon.is_file() {
                return Err(LauncherError::FileSystem(format!(
                    "Refusing to delete {}",
                    file
                )));
            }
            fs::remove_file(&canon).map_err(|e| {
                LauncherError::FileSystem(format!("Failed to delete {}: {}", file, e))
            })?;
            info!("removed suggested mod file: {}", file);
        }
        Ok(())
    }

    fn calculate_file_hash(path: &Path) -> Result<String> {
        use md5::compute;

        let mut file = File::open(path)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to open file: {}", e)))?;

        let mut contents = Vec::new();
        file.read_to_end(&mut contents)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to read file: {}", e)))?;

        let digest = compute(&contents);
        Ok(format!("{:x}", digest))
    }
}

#[derive(Debug, Clone, serde::Serialize)]
pub struct SuggestedModFile {
    pub path: String,
    pub hash: String,
}

#[derive(Debug, Clone, serde::Serialize)]
pub struct SuggestedModInfo {
    pub id: String,
    pub name: String,
    pub description: String,
    pub version: String,
    pub files: Vec<SuggestedModFile>,
    pub installed: bool,
}

fn suggested_files(value: Option<&serde_json::Value>) -> Vec<SuggestedModFile> {
    let Some(files) = value.and_then(|v| v.as_array()) else {
        return Vec::new();
    };
    files
        .iter()
        .filter_map(|file| {
            let path = file.get("path").and_then(|p| p.as_str())?.trim().to_string();
            if path.is_empty() {
                return None;
            }
            let hash = file
                .get("hash")
                .and_then(|h| h.as_str())
                .unwrap_or("")
                .trim()
                .to_ascii_lowercase();
            Some(SuggestedModFile { path, hash })
        })
        .collect()
}

fn suggested_file_matches(gta_path: &str, file: &SuggestedModFile) -> bool {
    let Ok(rel) = safe_mod_rel(&file.path) else {
        return false;
    };
    let local = Path::new(gta_path).join(rel);
    if !local.is_file() {
        return false;
    }
    if file.hash.len() != 32 {
        return true;
    }
    InstallationManager::calculate_file_hash(&local)
        .map(|hash| hash == file.hash)
        .unwrap_or(false)
}

fn safe_mod_rel(path: &str) -> Result<PathBuf> {
    let trimmed = path.trim().trim_start_matches(['/', '\\']);
    if trimmed.is_empty() || trimmed.contains(':') {
        return Err(LauncherError::FileSystem(format!(
            "Invalid mod path: {}",
            path
        )));
    }
    let rel = PathBuf::from(trimmed);
    if rel.components().any(|component| {
        !matches!(component, Component::Normal(_))
    }) {
        return Err(LauncherError::FileSystem(format!(
            "Invalid mod path: {}",
            path
        )));
    }
    Ok(rel)
}

impl Default for InstallationManager {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod verify_tests {
    use super::InstallationManager;

    #[test]
    fn tag_from_direct_url_reads_version() {
        assert_eq!(
            InstallationManager::tag_from_direct_url(
                "https://x.r2.dev/launcher/cef/client-files-v1.4.0.zip"
            ),
            "v1.4.0"
        );
        assert_eq!(InstallationManager::tag_from_direct_url("https://x/a/bundle.zip"), "bundle");
    }

    #[test]
    fn manifest_url_only_for_direct_zips() {
        assert_eq!(
            InstallationManager::cef_manifest_url("https://x/cef/client-files-v1.4.0.zip").as_deref(),
            Some("https://x/cef/client-files-v1.4.0.manifest.json")
        );
        assert!(InstallationManager::cef_manifest_url("https://github.com/a/b/releases/latest").is_none());
    }

    /// Manual: WZ_TEST_GTA=<gta folder> cargo test verify_real_install -- --ignored --nocapture
    #[test]
    #[ignore]
    fn verify_real_install() {
        let gta = std::env::var("WZ_TEST_GTA").expect("WZ_TEST_GTA");
        let rt = tokio::runtime::Runtime::new().unwrap();
        let bad = rt
            .block_on(InstallationManager::new().verify_cef_bundle(
                "https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/launcher/cef/client-files-v1.4.0.zip",
                &gta,
            ))
            .unwrap();
        println!("bad cef files: {:?}", bad);
    }
}
