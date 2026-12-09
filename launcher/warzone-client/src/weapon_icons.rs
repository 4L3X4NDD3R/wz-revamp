//! HUD weapon icon of custom weapon variants (server-driven).
//!
//! GTA's HUD draws the icon of the weapon in hand in CHud::DrawWeaponIcon
//! (gta_sa.exe 1.0 US, 0x58D7D0): it takes the weapon's model, its TXD and looks
//! up the texture "<model name>icon" there (CKeyGen::AppendStringToKey +
//! RwTexDictionaryFindHashNamedTexture, called at 0x58D84B), then draws that
//! texture's raster. A custom variant is the vanilla weapon underneath, so the HUD
//! kept showing GTA's icon.
//!
//! The server sends the whole table for the local player (WZ-UI command 10): for
//! each base weapon whose variant has its own icon, the CRC32 of that variant's TXD.
//! prepare_weapon.py keeps the mod's icon in that TXD as "wzicon". 0.3.DL already
//! downloaded the TXD on connect (cache/<server>/0x<CRC>.txd, same as the custom
//! vehicles), so we load every TXD of the table as soon as it arrives, each into its
//! own TXD slot (kept forever). The HUD call site then gets our texture whenever the
//! weapon in hand is one of those bases. Having the table (not just "the weapon in
//! hand") before GTA switches weapons is what keeps the vanilla icon from flashing
//! for a frame. Nothing else is touched: the vanilla TXD, the weapon model and every
//! other ped keep their textures.
//!
//! If the call site does not look like 1.0 US, the TXD is not in the cache or it has
//! no "wzicon", the HUD keeps GTA's icon.

use crate::log;
use std::ffi::{c_char, c_void, CString};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::Mutex;
use std::time::{Duration, Instant};
use windows::Win32::System::Memory::{VirtualProtect, PAGE_EXECUTE_READWRITE, PAGE_PROTECTION_FLAGS};

/// `call RwTexDictionaryFindHashNamedTexture` inside CHud::DrawWeaponIcon.
const ICON_LOOKUP_CALL: usize = 0x58_D84B;
const FIND_HASH_NAMED_TEXTURE: usize = 0x73_4E50;

const ADD_TXD_SLOT: usize = 0x73_1C80;
/// mov ecx,[0xC8800C] (CTxdStore::ms_pTxdPool).
const ADD_TXD_SLOT_PROLOGUE: [u8; 6] = [0x8B, 0x0D, 0x0C, 0x80, 0xC8, 0x00];
/// CTxdStore::LoadTxd(int slot, RwStream*): finds the 0x16 chunk and reads it.
const LOAD_TXD: usize = 0x73_1DD0;
/// mov eax,[0xC8800C] / mov ecx,[eax+4] / push ebx.
const LOAD_TXD_PROLOGUE: [u8; 9] = [0xA1, 0x0C, 0x80, 0xC8, 0x00, 0x8B, 0x48, 0x04, 0x53];
const TXD_ADD_REF: usize = 0x73_1A00;
const RW_STREAM_OPEN: usize = 0x7E_CEF0;
const RW_STREAM_CLOSE: usize = 0x7E_CE20;
const RW_STREAM_MEMORY: i32 = 3;
const RW_STREAM_READ: i32 = 1;
const RW_TEX_DICTIONARY_FIND_NAMED: usize = 0x7F_39F0;
const TXD_POOL: usize = 0xC8_800C;
const TXD_DEF_SIZE: usize = 0xC;
const RW_TEXDICTIONARY: u32 = 0x16;

/// Name prepare_weapon.py gives the mod's icon inside the variant's TXD.
const ICON_TEXTURE: &str = "wzicon";

// Local player's weapon in hand (same fields as weapon_stats.rs).
const LOCAL_PED: usize = 0xB7_CD98;
const PED_ACTIVE_SLOT: usize = 0x718;
const PED_WEAPONS: usize = 0x5A0;
const WEAPON_SIZE: usize = 0x1C;

/// GTA's char[256] user-files path; 0.3.DL keeps its cache under it.
const GTA_USER_DIR: usize = 0xC9_2368;
const RETRY_EVERY: Duration = Duration::from_secs(5);

#[repr(C)]
struct RwMemory {
    start: *const u8,
    length: u32,
}

type FindHashFn = unsafe extern "C" fn(usize, u32) -> usize;

const MAX_WEAPON: usize = 64;

/// RwTexture* to draw per weapon type (0 = GTA's icon). Read by the HUD hook.
static TEXTURES: [AtomicUsize; MAX_WEAPON] = [const { AtomicUsize::new(0) }; MAX_WEAPON];
static PATCHED: AtomicBool = AtomicBool::new(false);
static PATCH_TRIED: AtomicBool = AtomicBool::new(false);
static LOGGED_SWAP: AtomicBool = AtomicBool::new(false);

struct State {
    /// The server's table: (base weapon, txd crc).
    wanted: Vec<(u32, u32)>,
    /// Some entry is not loaded yet (file not in the cache).
    incomplete: bool,
    /// Loaded icons by TXD CRC (0 = the TXD has no icon: keep GTA's).
    loaded: Vec<(u32, usize)>,
    /// Last failed attempt per CRC.
    failed: Vec<(u32, Instant)>,
}

static STATE: Mutex<State> =
    Mutex::new(State { wanted: Vec::new(), incomplete: false, loaded: Vec::new(), failed: Vec::new() });

/// WZ-UI command 10 payload after the command byte: u8 count, then count x
/// (u8 base weapon, u32 TXD CRC32 little endian). Bases not listed keep GTA's icon.
pub(crate) fn parse(data: &[u8]) -> Option<Vec<(u32, u32)>> {
    let count = *data.first()? as usize;
    let body = data.get(1..1 + count * 5)?;
    Some(
        body.chunks_exact(5)
            .map(|c| (c[0] as u32, u32::from_le_bytes([c[1], c[2], c[3], c[4]])))
            .filter(|&(base, crc)| (base as usize) < MAX_WEAPON && base > 0 && crc != 0)
            .collect(),
    )
}

/// Called from the WZ-UI RPC handler (game main thread). Applied right away, like
/// the weapon stats: the server sends the table just before giving the weapon and
/// SA-MP handles that give in this same pass, so the next HUD frame must have it.
pub(crate) fn queue(wanted: Vec<(u32, u32)>) {
    log::write(&format!("weapon_icons: server sent {:x?}", wanted));
    let Ok(mut s) = STATE.lock() else {
        return;
    };
    s.wanted = wanted;
    apply(&mut s);
}

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

/// Replacement for the RwTexDictionaryFindHashNamedTexture call in DrawWeaponIcon.
unsafe extern "C" fn find_icon(dict: usize, hash: u32) -> usize {
    let original: FindHashFn = std::mem::transmute(FIND_HASH_NAMED_TEXTURE);
    let vanilla = original(dict, hash);
    let Some(base) = local_weapon().filter(|&w| (w as usize) < MAX_WEAPON) else {
        return vanilla;
    };
    let tex = TEXTURES[base as usize].load(Ordering::Relaxed);
    if tex == 0 || vanilla == 0 {
        return vanilla;
    }
    if !LOGGED_SWAP.swap(true, Ordering::Relaxed) {
        log::write(&format!("weapon_icons: first custom icon drawn for weapon {}", base));
    }
    tex
}

unsafe fn local_weapon() -> Option<u32> {
    let ped: usize = rd(LOCAL_PED);
    if ped == 0 {
        return None;
    }
    let slot = rd::<i8>(ped + PED_ACTIVE_SLOT) as i32;
    if !(0..13).contains(&slot) {
        return None;
    }
    Some(rd::<i32>(ped + PED_WEAPONS + slot as usize * WEAPON_SIZE) as u32)
}

/// Points the call at 0x58D84B to find_icon (checks it calls 0x734E50 first).
unsafe fn patch_call() -> bool {
    let site = ICON_LOOKUP_CALL;
    let op: u8 = rd(site);
    let rel: i32 = rd(site + 1);
    let target = (site as i64 + 5 + rel as i64) as usize;
    if op != 0xE8 || target != FIND_HASH_NAMED_TEXTURE {
        log::write(&format!(
            "weapon_icons: unexpected code at {:#x} (op {:#x}, target {:#x}), HUD icons stay vanilla",
            site, op, target
        ));
        return false;
    }
    let new_rel = (find_icon as FindHashFn as usize as i64 - (site as i64 + 5)) as i32;
    let mut old = PAGE_PROTECTION_FLAGS(0);
    if VirtualProtect((site + 1) as *const c_void, 4, PAGE_EXECUTE_READWRITE, &mut old).is_err() {
        log::write("weapon_icons: VirtualProtect failed");
        return false;
    }
    std::ptr::write_unaligned((site + 1) as *mut i32, new_rel);
    let mut tmp = PAGE_PROTECTION_FLAGS(0);
    let _ = VirtualProtect((site + 1) as *const c_void, 4, old, &mut tmp);
    log::write("weapon_icons: HUD icon lookup patched");
    true
}

fn crc32(data: &[u8]) -> u32 {
    let mut table = [0u32; 256];
    for (i, t) in table.iter_mut().enumerate() {
        let mut c = i as u32;
        for _ in 0..8 {
            c = if c & 1 != 0 { 0xEDB8_8320 ^ (c >> 1) } else { c >> 1 };
        }
        *t = c;
    }
    let mut crc = !0u32;
    for &b in data {
        crc = table[((crc ^ b as u32) & 0xFF) as usize] ^ (crc >> 8);
    }
    !crc
}

/// 0x<CRC>.txd from any server folder of 0.3.DL's cache, if its CRC32 matches.
fn read_cached_txd(crc: u32) -> Option<Vec<u8>> {
    let raw = unsafe { std::slice::from_raw_parts(GTA_USER_DIR as *const u8, 256) };
    let len = raw.iter().position(|&b| b == 0).filter(|&l| l > 0)?;
    let cache = std::path::PathBuf::from(String::from_utf8_lossy(&raw[..len]).into_owned()).join("SAMP").join("cache");
    let file = format!("0x{:X}.txd", crc);
    for dir in std::fs::read_dir(cache).ok()?.flatten() {
        if let Ok(data) = std::fs::read(dir.path().join(&file)) {
            if crc32(&data) == crc {
                return Some(data);
            }
        }
    }
    None
}

/// Loads the TXD into a new, permanently referenced TXD slot and returns its
/// "wzicon" RwTexture* (0 if it has none). None = could not load (retry later).
unsafe fn load_icon(crc: u32) -> Option<usize> {
    let data = read_cached_txd(crc)?;
    let ok = data.len() >= 12
        && u32::from_le_bytes(data[0..4].try_into().unwrap()) == RW_TEXDICTIONARY
        && 12 + u32::from_le_bytes(data[4..8].try_into().unwrap()) as usize <= data.len();
    if !ok {
        log::write(&format!("weapon_icons: 0x{:X}.txd is not a texture dictionary", crc));
        return Some(0);
    }
    let add = std::slice::from_raw_parts(ADD_TXD_SLOT as *const u8, ADD_TXD_SLOT_PROLOGUE.len());
    let load = std::slice::from_raw_parts(LOAD_TXD as *const u8, LOAD_TXD_PROLOGUE.len());
    if add != ADD_TXD_SLOT_PROLOGUE || load != LOAD_TXD_PROLOGUE {
        log::write("weapon_icons: AddTxdSlot / LoadTxd look different, not loading");
        return Some(0);
    }
    let add_txd: unsafe extern "C" fn(*const c_char) -> i32 = std::mem::transmute(ADD_TXD_SLOT);
    let name = CString::new(format!("wzi_{:08x}", crc)).unwrap();
    let slot = add_txd(name.as_ptr());
    if !(0..5000).contains(&slot) {
        log::write(&format!("weapon_icons: AddTxdSlot returned {}", slot));
        return Some(0);
    }
    let open: unsafe extern "C" fn(i32, i32, *const c_void) -> usize = std::mem::transmute(RW_STREAM_OPEN);
    let close: unsafe extern "C" fn(usize, *const c_void) -> i32 = std::mem::transmute(RW_STREAM_CLOSE);
    let load_txd: unsafe extern "C" fn(i32, usize) -> bool = std::mem::transmute(LOAD_TXD);
    let mem = RwMemory { start: data.as_ptr(), length: data.len() as u32 };
    let stream = open(RW_STREAM_MEMORY, RW_STREAM_READ, &mem as *const _ as *const c_void);
    if stream == 0 {
        log::write("weapon_icons: RwStreamOpen failed");
        return Some(0);
    }
    let loaded = load_txd(slot, stream);
    close(stream, std::ptr::null());
    let pool: usize = rd(TXD_POOL);
    let dict = if loaded && pool != 0 { rd::<usize>(rd::<usize>(pool) + slot as usize * TXD_DEF_SIZE) } else { 0 };
    if dict == 0 {
        log::write(&format!("weapon_icons: 0x{:X}.txd did not load", crc));
        return Some(0);
    }
    // Never unloaded: the HUD may draw our texture at any time.
    let add_ref: unsafe extern "C" fn(i32) = std::mem::transmute(TXD_ADD_REF);
    add_ref(slot);
    let find: unsafe extern "C" fn(usize, *const c_char) -> usize = std::mem::transmute(RW_TEX_DICTIONARY_FIND_NAMED);
    let icon = CString::new(ICON_TEXTURE).unwrap();
    let tex = find(dict, icon.as_ptr());
    if tex == 0 || rd::<usize>(tex) == 0 {
        log::write(&format!("weapon_icons: 0x{:X}.txd (slot {}) has no {}", crc, slot, ICON_TEXTURE));
        return Some(0);
    }
    log::write(&format!("weapon_icons: 0x{:X}.txd loaded in slot {}, icon {:#x}", crc, slot, tex));
    Some(tex)
}

/// The icon of TXD `crc`: loaded once, retried every RETRY_EVERY while the file
/// is not in the cache. None = not available yet.
fn icon_for(s: &mut State, crc: u32) -> Option<usize> {
    if let Some(&(_, tex)) = s.loaded.iter().find(|(c, _)| *c == crc) {
        return Some(tex);
    }
    if s.failed.iter().any(|(c, at)| *c == crc && at.elapsed() < RETRY_EVERY) {
        return None;
    }
    s.failed.retain(|(c, _)| *c != crc);
    match unsafe { load_icon(crc) } {
        Some(tex) => {
            s.loaded.push((crc, tex));
            Some(tex)
        }
        None => {
            log::write(&format!("weapon_icons: 0x{:X}.txd not in the 0.3.DL cache yet", crc));
            s.failed.push((crc, Instant::now()));
            None
        }
    }
}

/// Loads what the table needs and publishes the per-weapon textures.
fn apply(s: &mut State) {
    if !PATCH_TRIED.swap(true, Ordering::Relaxed) {
        PATCHED.store(unsafe { patch_call() }, Ordering::Relaxed);
    }
    let mut next = [0usize; MAX_WEAPON];
    let mut incomplete = false;
    if PATCHED.load(Ordering::Relaxed) {
        for (base, crc) in s.wanted.clone() {
            match icon_for(s, crc) {
                Some(tex) => next[base as usize] = tex,
                None => incomplete = true,
            }
        }
    }
    for (slot, tex) in TEXTURES.iter().zip(next) {
        slot.store(tex, Ordering::Relaxed);
    }
    s.incomplete = incomplete;
}

/// Called once per frame from the Present hook (game main thread): only retries
/// entries whose TXD was not in the cache yet.
pub(crate) fn tick() {
    let Ok(mut s) = STATE.lock() else {
        return;
    };
    if s.incomplete {
        apply(&mut s);
    }
}

#[cfg(test)]
mod tests {
    use super::{crc32, parse};

    #[test]
    fn parses_server_payload() {
        assert_eq!(
            parse(&[2, 31, 0x08, 0x49, 0x34, 0x3C, 23, 0xF1, 0x5D, 0xB4, 0x4C]),
            Some(vec![(31, 0x3C34_4908), (23, 0x4CB4_5DF1)])
        );
        assert_eq!(parse(&[0]), Some(vec![]));
        assert_eq!(parse(&[1, 31, 0, 0, 0, 0]), Some(vec![]));
        assert_eq!(parse(&[2, 31, 1, 2, 3, 4]), None);
    }

    #[test]
    fn crc_matches_zlib() {
        assert_eq!(crc32(b"123456789"), 0xCBF4_3926);
    }
}
