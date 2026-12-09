use std::fs::OpenOptions;
use std::io::Write;
use std::path::PathBuf;
use std::sync::Mutex;

static LOG_PATH: Mutex<Option<PathBuf>> = Mutex::new(None);

fn log_path() -> Option<PathBuf> {
    let mut guard = LOG_PATH.lock().ok()?;
    if guard.is_some() {
        return guard.clone();
    }
    if let Ok(path) = std::env::var("WARZONE_SPLASH_PATH") {
        let p = PathBuf::from(path);
        if let Some(dir) = p.parent() {
            let log = dir.join("warzone-client.log");
            *guard = Some(log);
            return guard.clone();
        }
    }
    if let Ok(local) = std::env::var("LOCALAPPDATA") {
        let log = PathBuf::from(local)
            .join(crate::LAUNCHER_DATA_DIR)
            .join("warzone")
            .join("warzone-client.log");
        *guard = Some(log);
        return guard.clone();
    }
    None
}

pub fn write(msg: &str) {
    let Some(path) = log_path() else {
        return;
    };
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    if let Ok(mut file) = OpenOptions::new().create(true).append(true).open(&path) {
        let _ = writeln!(file, "{}", msg);
        let _ = file.flush();
    }
}
