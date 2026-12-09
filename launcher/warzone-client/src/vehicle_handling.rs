//! Per-model handling for custom vehicles (WZ-UI command 6).
//!
//! The vehicle constructors compute 0xC2B9DC + handlingId * 0xE0 inline in several
//! places and the id is one byte, so new handling ids are not possible. Like the
//! CHandling plugin, each custom model gets its own tHandlingData copy and its
//! vehicles are pointed at it after they are created (CVehicle+0x384), refreshing
//! what the constructor copied from the handling (CAutomobile ctor, 0x6B1045 to
//! 0x6B10B3) and the suspension lines (CAutomobile::SetupSuspensionLines, 0x6A65D0).
//!
//! The line is a handling.cfg car line, read the way GTA's loader does (35 values
//! after the identifier) and converted by GTA itself
//! (cHandlingDataMgr::ConvertDataToGameUnits, 0x6F5080). Before the first use the
//! same path runs on the parent's line from data/handling.cfg and the result is
//! compared with GTA's own entry; any difference turns this feature off.

use crate::{log, vehicles};
use std::ffi::{c_char, CStr};
use std::sync::Mutex;

const HANDLING_MGR: usize = 0xC2_B9C8;
const HANDLING_ARRAY: usize = 0xC2_B9DC;
const HANDLING_SIZE: usize = 0xE0;
const HANDLING_COUNT: usize = 210;
const HANDLING_NAMES: usize = 0x8D_3978; // char[210][14]
const CONVERT_TO_GAME_UNITS: usize = 0x6F_5080;
const CONVERT_PROLOGUE: [u8; 5] = [0x51, 0x8B, 0x4C, 0x24, 0x08];
const SETUP_SUSPENSION_LINES: usize = 0x6A_65D0;
const SETUP_SUSPENSION_PROLOGUE: [u8; 3] = [0x83, 0xEC, 0x5C];
const MI_HANDLING_ID: usize = 0x4A;
// Drag -> air resistance, as in the CAutomobile ctor (0x6B1083):
// drag > LIMIT ? drag / DIV * MUL : drag.
const AIR_RES_LIMIT: usize = 0x85_8C58;
const AIR_RES_DIV: usize = 0x87_0FCC;
const AIR_RES_MUL: usize = 0x85_8B8C;

const VEHICLE_POOL: usize = 0xB7_4494; // CPool<CVehicle>*: objects +0, flags +4, size +8
const VEHICLE_SIZE: usize = 0xA18;
const ENT_MODEL: usize = 0x22;
const VEH_HANDLING: usize = 0x384;
const VEH_HANDLING_FLAGS: usize = 0x38C;
const PHYS_MASS: usize = 0x8C;
const PHYS_TURN_MASS: usize = 0x90;
const PHYS_AIR_RES: usize = 0x98;
const PHYS_BUOYANCY: usize = 0xA0;
const PHYS_CENTRE_OF_MASS: usize = 0xA4;

/// handling.cfg value index -> tHandlingData offset, for the float fields.
const FLOAT_FIELDS: [(usize, usize); 24] = [
    (1, 0x04), (2, 0x0C), (3, 0x10), (4, 0x14), (5, 0x18), (6, 0x1C), (8, 0x28), (9, 0xA4),
    (10, 0xA8), (12, 0x84), (13, 0x7C), (14, 0x80), (17, 0x94), (18, 0x98), (20, 0xA0),
    (21, 0xAC), (22, 0xB0), (23, 0xB4), (24, 0xB8), (25, 0xBC), (26, 0xC0), (27, 0xC4),
    (28, 0xD4), (29, 0xC8),
];

struct CustomHandling {
    model: i32,
    line: String,
    parent_type: i32,
    data: usize, // leaked HANDLING_SIZE buffer
}

struct State {
    checked: bool,
    ok: bool,
    list: Vec<CustomHandling>,
}

static PENDING: Mutex<Vec<(i32, String)>> = Mutex::new(Vec::new());
static STATE: Mutex<State> = Mutex::new(State { checked: false, ok: false, list: Vec::new() });

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

unsafe fn wr<T: Copy>(addr: usize, v: T) {
    std::ptr::write_unaligned(addr as *mut T, v)
}

/// WZ-UI command 6 payload after the command byte: u16 model id, u8 length, line bytes.
pub(crate) fn queue(data: &[u8]) {
    if data.len() < 3 {
        return;
    }
    let model = u16::from_le_bytes([data[0], data[1]]) as i32;
    let len = data[2] as usize;
    let Some(line) = data.get(3..3 + len) else {
        log::write("vehicle_handling: payload too short");
        return;
    };
    let line = String::from_utf8_lossy(line).into_owned();
    log::write(&format!("vehicle_handling: line for {}: {}", model, line));
    if let Ok(mut p) = PENDING.lock() {
        p.push((model, line));
    }
}

/// The raw values of a handling.cfg car line, checked, in tHandlingData order.
pub(crate) struct Parsed {
    floats: Vec<(usize, f32)>,
    bytes: Vec<(usize, u8)>,
    words: Vec<(usize, u32)>,
}

pub(crate) fn parse_line(line: &str) -> Result<Parsed, String> {
    let tok: Vec<&str> = line.split_whitespace().collect();
    if tok.len() != 36 {
        return Err(format!("{} values, expected identifier + 35", tok.len()));
    }
    let f = |i: usize| tok[i].parse::<f32>().map_err(|_| format!("value {} ({}) is not a number", i, tok[i]));
    let u = |i: usize| tok[i].parse::<u32>().map_err(|_| format!("value {} ({}) is not an integer", i, tok[i]));
    let x = |i: usize| u32::from_str_radix(tok[i], 16).map_err(|_| format!("value {} ({}) is not hex", i, tok[i]));
    let c = |i: usize| tok[i].bytes().next().ok_or_else(|| format!("value {} is empty", i));

    let mut floats = Vec::with_capacity(FLOAT_FIELDS.len());
    for (i, off) in FLOAT_FIELDS {
        floats.push((off, f(i)?));
    }
    let bytes = vec![
        (0x20, u(7)? as u8),  // percent submerged
        (0x76, u(11)? as u8), // number of gears
        (0x74, c(15)?),       // drive type F/R/4
        (0x75, c(16)?),       // engine type P/D/E
        (0x9C, u(19)? as u8), // ABS
        (0xDC, u(33)? as u8), // front lights
        (0xDD, u(34)? as u8), // rear lights
        (0xDE, u(35)? as u8), // anim group
    ];
    let words = vec![(0xD8, u(30)?), (0xCC, x(31)?), (0xD0, x(32)?)];
    let mass = floats[0].1;
    if !(mass > 0.0) || bytes[0].1 == 0 || !(1..=6).contains(&bytes[1].1) {
        return Err("mass, percent submerged and gears (1-6) must be valid".into());
    }
    Ok(Parsed { floats, bytes, words })
}

/// Writes a parsed line into `h` (a copy of the parent's entry) and lets GTA
/// convert it to game units, exactly as its loader does.
unsafe fn fill(h: usize, p: &Parsed) {
    for (off, v) in &p.floats {
        wr::<f32>(h + off, *v);
    }
    for (off, v) in &p.bytes {
        wr::<u8>(h + off, *v);
    }
    for (off, v) in &p.words {
        wr::<u32>(h + off, *v);
    }
    // Done by GTA's loader before converting: copy the handling flags into the
    // transmission and scale the engine acceleration.
    wr::<u32>(h + 0x2C + 0x4C, rd::<u32>(h + 0xD0));
    wr::<f32>(h + 0x7C, rd::<f32>(h + 0x7C) * 0.4);
    let convert: unsafe extern "thiscall" fn(usize, usize) = std::mem::transmute(CONVERT_TO_GAME_UNITS);
    convert(HANDLING_MGR, h);
}

/// Runs the parent's own line from data/handling.cfg through `fill` and compares the
/// result with GTA's entry: proves the field layout and the conversion.
unsafe fn self_check(handling_id: usize) -> bool {
    let head = std::slice::from_raw_parts(CONVERT_TO_GAME_UNITS as *const u8, CONVERT_PROLOGUE.len());
    let susp = std::slice::from_raw_parts(SETUP_SUSPENSION_LINES as *const u8, SETUP_SUSPENSION_PROLOGUE.len());
    if head != CONVERT_PROLOGUE || susp != SETUP_SUSPENSION_PROLOGUE {
        log::write("vehicle_handling: GTA functions look different, custom handling off");
        return false;
    }
    let name = CStr::from_ptr((HANDLING_NAMES + handling_id * 14) as *const c_char)
        .to_string_lossy()
        .into_owned();
    let Ok(cfg) = std::fs::read_to_string("data\\handling.cfg") else {
        log::write("vehicle_handling: cannot read data\\handling.cfg, custom handling off");
        return false;
    };
    let Some(line) = cfg.lines().find(|l| l.split_whitespace().next() == Some(name.as_str())) else {
        log::write(&format!("vehicle_handling: {} not in handling.cfg, custom handling off", name));
        return false;
    };
    let parsed = match parse_line(line) {
        Ok(p) => p,
        Err(e) => {
            log::write(&format!("vehicle_handling: self-check cannot read {}: {}", name, e));
            return false;
        }
    };
    let game = HANDLING_ARRAY + handling_id * HANDLING_SIZE;
    let mut buf = vec![0u8; HANDLING_SIZE];
    std::ptr::copy_nonoverlapping(game as *const u8, buf.as_mut_ptr(), HANDLING_SIZE);
    let h = buf.as_mut_ptr() as usize;
    fill(h, &parsed);
    let mut bad = Vec::new();
    for off in (0x04..0xDC).step_by(4) {
        let (ai, bi): (u32, u32) = (rd(h + off), rd(game + off));
        let (a, b) = (f32::from_bits(ai), f32::from_bits(bi));
        let close = a.is_finite() && b.is_finite() && (a - b).abs() <= 1e-4 * b.abs().max(1.0);
        if ai != bi && !close {
            bad.push(format!("+{:#x}", off));
        }
    }
    if bad.is_empty() {
        log::write(&format!("vehicle_handling: self-check ok ({})", name));
        true
    } else {
        log::write(&format!(
            "vehicle_handling: self-check failed for {} at {:?}, custom handling off",
            name, bad
        ));
        false
    }
}

unsafe fn build(state: &mut State, model: i32, line: &str) {
    // The server resends the list on reconnect/spawn: rebuilding the same line would
    // re-point (and recompute the suspension of) every such vehicle for nothing.
    if state.list.iter().any(|c| c.model == model && c.line == line) {
        return;
    }
    let Some(parent) = vehicles::parent_of(model) else {
        log::write(&format!("vehicle_handling: {} is not a registered custom model", model));
        return;
    };
    let pmi = vehicles::model_info(parent);
    let handling_id = rd::<u8>(pmi + MI_HANDLING_ID) as usize;
    if pmi == 0 || handling_id >= HANDLING_COUNT {
        return;
    }
    if !state.checked {
        state.checked = true;
        state.ok = self_check(handling_id);
    }
    if !state.ok {
        return;
    }
    let parsed = match parse_line(line) {
        Ok(p) => p,
        Err(e) => {
            log::write(&format!("vehicle_handling: line for {} rejected: {}", model, e));
            return;
        }
    };
    let data = Box::leak(vec![0u8; HANDLING_SIZE].into_boxed_slice()).as_mut_ptr() as usize;
    std::ptr::copy_nonoverlapping((HANDLING_ARRAY + handling_id * HANDLING_SIZE) as *const u8, data as *mut u8, HANDLING_SIZE);
    fill(data, &parsed);
    state.list.retain(|c| c.model != model);
    state.list.push(CustomHandling { model, line: line.to_string(), parent_type: rd(pmi + vehicles::MI_VEHICLE_TYPE), data });
    log::write(&format!("vehicle_handling: custom handling ready for {}", model));
}

static APPLIED: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

unsafe fn apply_to_vehicle(v: usize, c: &CustomHandling) {
    // Diagnostic: once per vehicle is expected; a growing count means something
    // keeps resetting the handling pointer and we re-apply every frame.
    let n = APPLIED.fetch_add(1, std::sync::atomic::Ordering::Relaxed) + 1;
    if n <= 20 || n % 500 == 0 {
        log::write(&format!("vehicle_handling: applied to vehicle {:#x} (model {}, total {})", v, c.model, n));
    }
    let h = c.data;
    wr::<usize>(v + VEH_HANDLING, h);
    wr::<u32>(v + VEH_HANDLING_FLAGS, rd(h + 0xD0));
    wr::<f32>(v + PHYS_MASS, rd(h + 0x04));
    wr::<f32>(v + PHYS_TURN_MASS, rd(h + 0x0C));
    wr::<[f32; 3]>(v + PHYS_CENTRE_OF_MASS, rd(h + 0x14));
    wr::<f32>(v + PHYS_BUOYANCY, rd(h + 0x24));
    let drag: f32 = rd(h + 0x10);
    let air = if drag > rd::<f32>(AIR_RES_LIMIT) {
        drag / rd::<f32>(AIR_RES_DIV) * rd::<f32>(AIR_RES_MUL)
    } else {
        drag
    };
    wr::<f32>(v + PHYS_AIR_RES, air);
    if c.parent_type == 0 {
        // Automobiles only: the suspension lines depend on the handling limits.
        let setup: unsafe extern "thiscall" fn(usize) = std::mem::transmute(SETUP_SUSPENSION_LINES);
        setup(v);
    }
}

/// Points every custom vehicle in the world at its handling (cheap, every frame).
unsafe fn apply_all(state: &State) {
    if state.list.is_empty() {
        return;
    }
    let pool: usize = rd(VEHICLE_POOL);
    if pool == 0 {
        return;
    }
    let (objects, flags, size): (usize, usize, i32) = (rd(pool), rd(pool + 4), rd(pool + 8));
    if objects == 0 || flags == 0 || !(1..=1024).contains(&size) {
        return;
    }
    for i in 0..size as usize {
        if rd::<u8>(flags + i) & 0x80 != 0 {
            continue; // free slot
        }
        let v = objects + i * VEHICLE_SIZE;
        let model = rd::<i16>(v + ENT_MODEL) as i32;
        if let Some(c) = state.list.iter().find(|c| c.model == model) {
            if rd::<usize>(v + VEH_HANDLING) != c.data {
                apply_to_vehicle(v, c);
            }
        }
    }
}

/// Called once per frame from the Present hook (game main thread).
pub(crate) fn tick() {
    let pending: Vec<(i32, String)> = PENDING.lock().map(|mut p| std::mem::take(&mut *p)).unwrap_or_default();
    let Ok(mut state) = STATE.lock() else {
        return;
    };
    unsafe {
        for (model, line) in pending {
            build(&mut state, model, &line);
        }
        apply_all(&state);
    }
}

#[cfg(test)]
mod tests {
    use super::parse_line;

    const TURISMO_R: &str = "TURISMO 1400.0 3000.0 2.0 0.0 -0.3 -0.2 70 0.75 0.85 0.45 5 240.0 30.0 10.0 4 P 11.0 0.51 0 30.0 0.8 300 0.0 -0.075 -0.17 0.7 0.4 0.17 0.72 95000 00002004 00C08401 1 1 1";

    #[test]
    fn reads_the_readme_line() {
        let p = parse_line(TURISMO_R).unwrap();
        assert_eq!(p.floats[0], (0x04, 1400.0)); // mass
        assert_eq!(p.floats[9], (0x84, 240.0)); // max velocity
        assert!(p.bytes.contains(&(0x74, b'4')) && p.bytes.contains(&(0x75, b'P')));
        assert!(p.words.contains(&(0xD0, 0x00C0_8401)) && p.words.contains(&(0xD8, 95000)));
    }

    #[test]
    fn rejects_short_or_broken_lines() {
        assert!(parse_line("TURISMO 1400.0 3000.0").is_err());
        assert!(parse_line(&TURISMO_R.replace(" 5 240.0", " 9 240.0")).is_err()); // 9 gears
        assert!(parse_line(&TURISMO_R.replace("00C08401", "ZZ")).is_err());
    }
}
