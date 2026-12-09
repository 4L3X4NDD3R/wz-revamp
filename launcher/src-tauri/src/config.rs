use crate::errors::{LauncherError, Result};
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;

#[derive(Debug, Serialize, Deserialize)]
pub struct LauncherConfig {
    pub server: ServerConfig,
    pub downloads: DownloadsConfig,
    pub social: SocialConfig,
    pub installation: InstallationConfig,
    #[serde(default)]
    pub ui: UiConfig,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct ServerConfig {
    pub ip: String,
    pub port: u16,
    pub name: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct DownloadsConfig {
    pub gta_rar_url: String,
    pub omp_client_url: String,
    #[serde(default = "default_cef_bundle_url")]
    pub cef_bundle_url: String,
    #[serde(default = "default_sa_essentials_url")]
    pub sa_essentials_url: String,
    pub mods_updates_url: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct SocialConfig {
    pub discord: String,
    pub facebook: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct InstallationConfig {
    pub gta_path: String,
    pub omp_version: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct UiConfig {
    #[serde(default = "default_loading_image")]
    pub loading_image: String,
    #[serde(default)]
    pub loading_image_path: String,
    #[serde(default = "default_background_image")]
    pub background_image: String,
}

fn default_loading_image() -> String {
    "warzone-logo.png".to_string()
}

fn default_background_image() -> String {
    "warzone-bg.jpg".to_string()
}

fn default_cef_bundle_url() -> String {
    "https://github.com/aurora-mp/omp-cef/releases/latest".to_string()
}

fn default_sa_essentials_url() -> String {
    "https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/essentials/ESSENTIALS.zip".to_string()
}

fn default_mods_updates_url() -> String {
    "https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/mods".to_string()
}

impl Default for UiConfig {
    fn default() -> Self {
        Self {
            loading_image: "warzone-logo.png".to_string(),
            loading_image_path: String::new(),
            background_image: "warzone-bg.jpg".to_string(),
        }
    }
}

/// Remote overrides published by the Warzone team (R2 bucket). Lets us move the
/// server to another IP/host or change download links without shipping a new
/// launcher. Override the URL with WZ_REMOTE_CONFIG_URL for local testing.
pub const REMOTE_CONFIG_URL: &str =
    "https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/launcher/config.json";
const REMOTE_CACHE_FILE: &str = "remote-config.json";
const REMOTE_TIMEOUT_SECS: u64 = 6;

/// Every field is optional: whatever the remote file sets wins over the local
/// config; anything it leaves out keeps the local value.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct RemoteConfig {
    #[serde(default)]
    pub server: Option<RemoteServer>,
    #[serde(default)]
    pub downloads: Option<RemoteDownloads>,
    #[serde(default)]
    pub social: Option<RemoteSocial>,
    /// Launchers older than this must update before playing.
    #[serde(default)]
    pub min_launcher_version: Option<String>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct RemoteServer {
    pub ip: Option<String>,
    pub port: Option<u16>,
    pub name: Option<String>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct RemoteDownloads {
    pub gta_rar_url: Option<String>,
    pub omp_client_url: Option<String>,
    pub cef_bundle_url: Option<String>,
    pub sa_essentials_url: Option<String>,
    pub mods_updates_url: Option<String>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct RemoteSocial {
    pub discord: Option<String>,
    pub facebook: Option<String>,
}

fn set_if_present(target: &mut String, value: &Option<String>) {
    if let Some(v) = value {
        let v = v.trim();
        if !v.is_empty() {
            *target = v.to_string();
        }
    }
}

impl RemoteConfig {
    fn url() -> String {
        std::env::var("WZ_REMOTE_CONFIG_URL")
            .ok()
            .map(|u| u.trim().to_string())
            .filter(|u| !u.is_empty())
            .unwrap_or_else(|| REMOTE_CONFIG_URL.to_string())
    }

    fn cache_path() -> Result<PathBuf> {
        let mut path = LauncherConfig::get_config_path()?;
        path.set_file_name(REMOTE_CACHE_FILE);
        Ok(path)
    }

    /// Last remote config fetched successfully (used when offline).
    pub fn load_cached() -> Option<Self> {
        let path = Self::cache_path().ok()?;
        let content = fs::read_to_string(path).ok()?;
        serde_json::from_str(&content).ok()
    }

    /// Downloads the remote config, validates it and stores it as the new cache.
    pub async fn fetch_and_cache() -> Result<Self> {
        let url = Self::url();
        let stamp = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs())
            .unwrap_or(0);
        let sep = if url.contains('?') { '&' } else { '?' };

        let client = reqwest::Client::builder()
            .timeout(std::time::Duration::from_secs(REMOTE_TIMEOUT_SECS))
            .user_agent("warzone-launcher")
            .build()
            .map_err(|e| LauncherError::Network(format!("http client: {}", e)))?;

        let response = client
            .get(format!("{}{}t={}", url, sep, stamp))
            .send()
            .await
            .map_err(|e| LauncherError::Network(format!("remote config: {}", e)))?;
        if !response.status().is_success() {
            return Err(LauncherError::Network(format!(
                "remote config: HTTP {}",
                response.status()
            )));
        }
        let body = response
            .text()
            .await
            .map_err(|e| LauncherError::Network(format!("remote config: {}", e)))?;
        let remote: Self = serde_json::from_str(&body)
            .map_err(|e| LauncherError::Parse(format!("remote config: {}", e)))?;

        if let Some(server) = &remote.server {
            if let Some(ip) = &server.ip {
                if ip.trim().is_empty() || ip.contains(char::is_whitespace) {
                    return Err(LauncherError::Parse("remote config: invalid server ip".into()));
                }
            }
            if server.port == Some(0) {
                return Err(LauncherError::Parse("remote config: invalid server port".into()));
            }
        }

        let cache = Self::cache_path()?;
        if let Some(parent) = cache.parent() {
            let _ = fs::create_dir_all(parent);
        }
        fs::write(&cache, &body)
            .map_err(|e| LauncherError::FileSystem(format!("remote config cache: {}", e)))?;
        log::info!("[config] remote config refreshed from {}", url);
        Ok(remote)
    }
}

impl LauncherConfig {
    fn apply_remote(&mut self, remote: &RemoteConfig) {
        if let Some(server) = &remote.server {
            set_if_present(&mut self.server.ip, &server.ip);
            if let Some(port) = server.port {
                self.server.port = port;
            }
            set_if_present(&mut self.server.name, &server.name);
        }
        if let Some(d) = &remote.downloads {
            set_if_present(&mut self.downloads.gta_rar_url, &d.gta_rar_url);
            set_if_present(&mut self.downloads.omp_client_url, &d.omp_client_url);
            set_if_present(&mut self.downloads.cef_bundle_url, &d.cef_bundle_url);
            set_if_present(&mut self.downloads.sa_essentials_url, &d.sa_essentials_url);
            set_if_present(&mut self.downloads.mods_updates_url, &d.mods_updates_url);
        }
        if let Some(s) = &remote.social {
            set_if_present(&mut self.social.discord, &s.discord);
            set_if_present(&mut self.social.facebook, &s.facebook);
        }
    }

    fn should_replace_gta_url(url: &str) -> bool {
        let url = url.trim();
        url.is_empty() || url.contains("1-6MYoM3uy2xDpfpw0WsJiGqFLb1DzQya")
    }

    fn should_replace_essentials_url(url: &str) -> bool {
        let url = url.trim();
        url.is_empty() || url.contains("1NggYe_P90_7QqYjvZBX6CtKW-0uXaP7c")
    }

    /// GTA folder saved by an older launcher build (old data folders), if it
    /// still contains gta_sa.exe.
    fn legacy_gta_path() -> Option<String> {
        let base = dirs_next::data_local_dir()?;
        for dir in ["omp-launcher", "mp.open.launcher"] {
            let file = base.join(dir).join("launcher-config.json");
            let Ok(content) = fs::read_to_string(&file) else { continue };
            let Ok(json) = serde_json::from_str::<serde_json::Value>(&content) else { continue };
            let path = json["installation"]["gta_path"].as_str().unwrap_or("").trim();
            if !path.is_empty() && std::path::Path::new(path).join("gta_sa.exe").is_file() {
                return Some(path.to_string());
            }
        }
        None
    }

    pub fn load() -> Result<Self> {
        let config_path = Self::get_config_path()?;

        let defaults = Self::default();
        let mut config = if !config_path.exists() {
            defaults.save()?;
            defaults
        } else {
            let content = fs::read_to_string(&config_path)
                .map_err(|e| LauncherError::FileSystem(format!("Failed to read config: {}", e)))?;

            let mut loaded: Self = serde_json::from_str(&content)
                .map_err(|e| LauncherError::Parse(format!("Failed to parse config: {}", e)))?;

            // Replace an empty or legacy Drive link with the current base archive.
            if Self::should_replace_gta_url(&loaded.downloads.gta_rar_url)
                && !defaults.downloads.gta_rar_url.is_empty()
            {
                loaded.downloads.gta_rar_url = defaults.downloads.gta_rar_url.clone();
                loaded.save()?;
            }
            if Self::should_replace_essentials_url(&loaded.downloads.sa_essentials_url)
                && !defaults.downloads.sa_essentials_url.is_empty()
            {
                loaded.downloads.sa_essentials_url = defaults.downloads.sa_essentials_url.clone();
                loaded.save()?;
            }
            if loaded.downloads.mods_updates_url.trim().is_empty()
                && !defaults.downloads.mods_updates_url.is_empty()
            {
                loaded.downloads.mods_updates_url = defaults.downloads.mods_updates_url.clone();
                loaded.save()?;
            }

            loaded
        };

        // Launchers before the identifier change kept their data under
        // %LOCALAPPDATA%\omp-launcher. Reuse that GTA install instead of
        // making the player download the game again.
        if config.installation.gta_path.trim().is_empty() {
            if let Some(path) = Self::legacy_gta_path() {
                log::info!("[config] migrated gta_path from legacy launcher: {}", path);
                config.installation.gta_path = path;
                config.save()?;
            }
        }

        // Remote values (last successful fetch) win over the local file;
        // env vars still win over both for dev builds.
        if let Some(remote) = RemoteConfig::load_cached() {
            config.apply_remote(&remote);
        }
        config.apply_env_overrides();
        Ok(config)
    }

    /// Dev/build mode override: when WZ_SERVER_IP / WZ_SERVER_PORT are set in the
    /// environment, they take precedence over the saved config. This lets the npm
    /// scripts point the same launcher build at a local or a production server
    /// without touching the persisted config in AppData. Applied in memory only.
    fn apply_env_overrides(&mut self) {
        if let Ok(ip) = std::env::var("WZ_SERVER_IP") {
            let ip = ip.trim();
            if !ip.is_empty() {
                self.server.ip = ip.to_string();
                log::info!("[config] server ip overridden by WZ_SERVER_IP: {}", ip);
            }
        }

        if let Ok(port) = std::env::var("WZ_SERVER_PORT") {
            if let Ok(parsed) = port.trim().parse::<u16>() {
                self.server.port = parsed;
                log::info!("[config] server port overridden by WZ_SERVER_PORT: {}", parsed);
            }
        }

        if let Ok(url) = std::env::var("WZ_GTA_RAR_URL") {
            let url = url.trim();
            if !url.is_empty() {
                self.downloads.gta_rar_url = url.to_string();
                log::info!("[config] gta_rar_url overridden by WZ_GTA_RAR_URL");
            }
        }
    }

    pub fn save(&self) -> Result<()> {
        let config_path = Self::get_config_path()?;
        
        if let Some(parent) = config_path.parent() {
            fs::create_dir_all(parent)
                .map_err(|e| LauncherError::FileSystem(format!("Failed to create config directory: {}", e)))?;
        }

        let content = serde_json::to_string_pretty(self)
            .map_err(|e| LauncherError::Parse(format!("Failed to serialize config: {}", e)))?;

        fs::write(&config_path, content)
            .map_err(|e| LauncherError::FileSystem(format!("Failed to write config: {}", e)))?;

        Ok(())
    }

    fn get_config_path() -> Result<PathBuf> {
        use dirs_next::data_local_dir;
        let mut path = data_local_dir()
            .ok_or_else(|| LauncherError::InternalError("Failed to get app data directory".to_string()))?;
        path.push(crate::constants::DATA_DIR_NAME);
        path.push("launcher-config.json");
        Ok(path)
    }
}

impl Default for LauncherConfig {
    fn default() -> Self {
        Self {
            server: ServerConfig {
                ip: "54.21.18.16".to_string(), // Elastic IP (sa-east-1); remote config can override
                port: 7777,
                name: "WARZONE 2026 | BETA TESTING".to_string(),
            },
            downloads: DownloadsConfig {
                gta_rar_url: "https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/gta/GTA.zip".to_string(),
                omp_client_url: "https://assets.open.mp/omp-client-6.dll".to_string(),
                cef_bundle_url: "https://github.com/aurora-mp/omp-cef/releases/latest".to_string(),
                sa_essentials_url: default_sa_essentials_url(),
                mods_updates_url: default_mods_updates_url(),
            },
            social: SocialConfig {
                discord: "https://discord.gg/wCVXTPS7".to_string(),
                facebook: String::new(),
            },
            installation: InstallationConfig {
                gta_path: String::new(),
                omp_version: "latest".to_string(),
            },
            ui: UiConfig::default(),
        }
    }
}

