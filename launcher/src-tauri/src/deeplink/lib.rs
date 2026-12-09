//! Single-instance guard (local socket). No URL scheme registration: see windows.rs.
use std::io::Result;

use once_cell::sync::OnceCell;

#[cfg(target_os = "windows")]
#[path = "windows.rs"]
mod platform_impl;

static ID: OnceCell<String> = OnceCell::new();

/// Starts the listener that receives messages from later launches.
pub fn listen<F: FnMut(String) + Send + 'static>(handler: F) -> Result<()> {
    platform_impl::listen(handler)
}

/// Must run first in main(). If another instance is running, notifies it and
/// exits (unless this launch carries command-line game arguments).
pub fn prepare(identifier: &str) {
    platform_impl::prepare(identifier)
}
