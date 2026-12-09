//! SA-MP client commands (/headmove, /fpslimit, /dl, /save, /rcon, ...) typed in
//! the WZ chat.
//!
//! The WZ chat (server/cef/webviews/chat) replaces SA-MP's input, so SA-MP never
//! sees what the player types and its client-side commands stop working. When a
//! command is not a server command, the server sends it here (WZ-UI command 7:
//! u8 length, then the text without the leading '/'). We look it up in SA-MP's
//! own command table (CInput, the same table its input uses, including commands
//! other client mods registered) and call the handler, then tell the server what
//! happened (RPC 227) so it can print "command does not exist" when nobody ran it.
//!
//! CInput layout (0.3.7-R1 / R3, checked at run time on 0.3.DL-R1 before use):
//!   +0x00C  CMDPROC m_pCommandProc[144]        void __cdecl (const char* params)
//!   +0x24C  char    m_szCommandName[144][33]
//!   +0x14DC int     m_nCommandCount
//!
//! Runs from the Present hook (game thread), like the rest of ui.rs.

use crate::{log, net};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Mutex;

pub(crate) const WZ_CLIENT_CMD_RPC_ID: i32 = 227;
const REPLY_VERSION: u8 = 1;
const RESULT_NOT_FOUND: u8 = 0;
const RESULT_RAN: u8 = 1;
const RESULT_UNAVAILABLE: u8 = 2;

// samp.dll 0.3.DL-R1: CInput* global (next to CChat* at +0x2ACA10).
const OFF_INPUT: usize = 0x2ac_a14;
const MAX_CMDS: usize = 144;
const NAME_LEN: usize = 33;
const OFF_PROCS: usize = 0x00c;
const OFF_NAMES: usize = OFF_PROCS + MAX_CMDS * 4; // 0x24c
const OFF_COUNT: usize = OFF_NAMES + MAX_CMDS * NAME_LEN; // 0x14dc

type CmdProc = unsafe extern "C" fn(*const u8);

static PENDING: Mutex<Vec<Vec<u8>>> = Mutex::new(Vec::new());
static LOGGED_TABLE: AtomicBool = AtomicBool::new(false);

/// From the WZ-UI RPC handler: `data` = u8 length + text.
pub(crate) fn queue(data: &[u8]) {
    let Some((&len, rest)) = data.split_first() else {
        log::write("client_cmd: empty payload");
        return;
    };
    let text = rest[..(len as usize).min(rest.len()).min(127)].to_vec();
    if let Ok(mut q) = PENDING.lock() {
        if q.len() < 8 {
            q.push(text);
        }
    }
}

unsafe fn input_ptr(base: usize) -> Option<usize> {
    let p = *((base + OFF_INPUT) as *const usize);
    (p != 0).then_some(p)
}

unsafe fn name_at(input: usize, i: usize) -> &'static [u8] {
    let raw = std::slice::from_raw_parts((input + OFF_NAMES + i * NAME_LEN) as *const u8, NAME_LEN);
    let end = raw.iter().position(|&b| b == 0).unwrap_or(NAME_LEN);
    &raw[..end]
}

/// The table looks like what we expect: sane count, printable names, handlers set.
unsafe fn table_ok(input: usize) -> Option<usize> {
    let count = *((input + OFF_COUNT) as *const i32);
    if !(1..=MAX_CMDS as i32).contains(&count) {
        return None;
    }
    let count = count as usize;
    let mut has_known = false;
    for i in 0..count {
        let name = name_at(input, i);
        if name.is_empty() || name.len() >= NAME_LEN || !name.iter().all(|b| b.is_ascii_graphic()) {
            return None;
        }
        if *((input + OFF_PROCS + i * 4) as *const usize) == 0 {
            return None;
        }
        if name.eq_ignore_ascii_case(b"headmove") || name.eq_ignore_ascii_case(b"quit") {
            has_known = true;
        }
    }
    has_known.then_some(count)
}

unsafe fn log_table_once(input: usize, count: usize) {
    if LOGGED_TABLE.swap(true, Ordering::Relaxed) {
        return;
    }
    let names: Vec<String> = (0..count)
        .map(|i| String::from_utf8_lossy(name_at(input, i)).into_owned())
        .collect();
    log::write(&format!("client_cmd: {} SA-MP commands: {}", count, names.join(" ")));
}

unsafe fn reply(result: u8, name: &[u8]) {
    let name = &name[..name.len().min(32)];
    let mut payload = vec![REPLY_VERSION, result, name.len() as u8];
    payload.extend_from_slice(name);
    net::send_game_rpc(WZ_CLIENT_CMD_RPC_ID, &payload);
}

unsafe fn run(base: usize, text: &[u8]) {
    let split = text.iter().position(|&b| b == b' ').unwrap_or(text.len());
    let name = &text[..split];
    let params = if split < text.len() { &text[split + 1..] } else { &[][..] };

    let Some(input) = input_ptr(base) else {
        reply(RESULT_UNAVAILABLE, name);
        return;
    };
    let Some(count) = table_ok(input) else {
        log::write("client_cmd: SA-MP command table does not look right, not touching it");
        reply(RESULT_UNAVAILABLE, name);
        return;
    };
    log_table_once(input, count);

    let found = (0..count).find(|&i| name_at(input, i).eq_ignore_ascii_case(name));
    let Some(i) = found else {
        reply(RESULT_NOT_FOUND, name);
        return;
    };

    let proc_addr = *((input + OFF_PROCS + i * 4) as *const usize);
    let proc: CmdProc = std::mem::transmute(proc_addr);
    // SA-MP passes the rest of the line (after the space) as a C string.
    let mut arg: Vec<u8> = params.iter().copied().filter(|&b| b != 0).collect();
    arg.push(0);
    log::write(&format!(
        "client_cmd: running /{} ({} bytes of params)",
        String::from_utf8_lossy(name),
        arg.len() - 1
    ));
    proc(arg.as_ptr());
    reply(RESULT_RAN, name);
}

/// Called once per frame from the Present hook.
pub fn tick() {
    let pending: Vec<Vec<u8>> = match PENDING.lock() {
        Ok(mut q) if !q.is_empty() => std::mem::take(&mut *q),
        _ => return,
    };
    unsafe {
        let base = net::samp_base();
        if base == 0 || !net::samp_supported(base) {
            for text in &pending {
                let name: Vec<u8> = text.iter().copied().take_while(|&b| b != b' ').collect();
                reply(RESULT_UNAVAILABLE, &name);
            }
            return;
        }
        for text in &pending {
            run(base, text);
        }
    }
}
