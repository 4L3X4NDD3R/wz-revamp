//! Single-instance support over a local socket.
//!
//! The launcher used to register omp:// and samp:// in HKCU\Software\Classes and
//! send a synthetic keypress (SendInput) to grab focus from a second instance.
//! Both were removed: Warzone never used the URL schemes, and together with the
//! DLL drop they made Defender flag the release build as DefenseEvasion!ml.
use std::io::{BufRead, BufReader, Result, Write};

use interprocess::local_socket::{LocalSocketListener, LocalSocketStream};

use super::ID;

pub fn listen<F: FnMut(String) + Send + 'static>(mut handler: F) -> Result<()> {
    std::thread::spawn(move || {
        let socket_name = match ID.get() {
            Some(id) => id.as_str(),
            None => {
                log::error!("listen() called before prepare()");
                return;
            }
        };

        let listener = match LocalSocketListener::bind(socket_name) {
            Ok(l) => l,
            Err(e) => {
                log::warn!("Failed to create instance listener (another instance may be running): {}", e);
                return;
            }
        };

        for conn in listener.incoming().filter_map(|c| {
            c.map_err(|error| log::error!("Incoming connection failed: {}", error))
                .ok()
        }) {
            let mut conn = BufReader::new(conn);
            let mut buffer = String::new();
            if let Err(io_err) = conn.read_line(&mut buffer) {
                log::error!("Error reading incoming connection: {}", io_err);
            };
            buffer.pop();
            handler(buffer);
        }
    });

    Ok(())
}

pub fn prepare(identifier: &str) {
    let arg1 = std::env::args().nth(1).unwrap_or_default();
    if arg1 == "--elevated-restart" {
        // The previous process exits right after spawning us. Wait until its
        // listener is gone so this window is the only one and can take input.
        wait_for_previous_instance(identifier);
        ID.set(identifier.to_string())
            .expect("prepare() called more than once with different identifiers.");
        return;
    }
    if let Ok(mut conn) = LocalSocketStream::connect(identifier) {
        // Secondary instance: ask the primary to show itself, then quit.
        if let Err(io_err) = conn.write_all(arg1.as_bytes()) {
            log::error!("Error sending message to primary instance: {}", io_err);
        };
        let _ = conn.write_all(b"\n");
        // Command-line game launches (--host/--port...) still run on their own.
        if arg1.is_empty() {
            std::process::exit(0);
        }
    };
    ID.set(identifier.to_string())
        .expect("prepare() called more than once with different identifiers.");
}

fn wait_for_previous_instance(identifier: &str) {
    for _ in 0..100 {
        match LocalSocketStream::connect(identifier) {
            Ok(conn) => {
                drop(conn);
                std::thread::sleep(std::time::Duration::from_millis(50));
            }
            Err(_) => break,
        }
    }
    std::thread::sleep(std::time::Duration::from_millis(200));
}
