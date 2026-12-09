//! Custom clan parachutes: stop drawing GTA's own backpack and canopy on the peds
//! that wear a custom one (the server draws the clan's models as attached objects,
//! custom_parachutes.pwn, so every player sees them).
//!
//! Who: the server sends the custom clan skin ids whose wearers have a custom
//! parachute (WZ-UI command 11: u8 count, count x u16 LE). A ped counts when its model
//! index (CEntity +0x22) is one of them, so no player bookkeeping is needed.
//!   * backpack: GTA creates it as the weapon model 371 (gun_para) of the parachute
//!     weapon in CPed::AddWeaponModel; weapons.rs hides that clump for listed peds;
//!   * canopy: GTA opens it as a free object of model 3131 (PARACHUTE, an "anim"
//!     clump). Every frame we look for such objects and, when a listed ped is within
//!     a few metres (the canopy floats right above its ped), clear the render flag
//!     of its atomics.
//! Until the server sends the list nothing is touched. Our own writes to objects are
//! outside the vehicle / ped pools samp.dll checksums.

use crate::{log, weapons};
use std::sync::Mutex;

const PED_POOL: usize = 0xB7_4490; // CPool<CPed>*: objects +0, flags +4, size +8
const PED_SIZE: usize = 0x7C4;
const OBJECT_POOL: usize = 0xB7_449C; // CPool<CObject>*
const OBJECT_SIZE: usize = 0x19C;
const ENT_MATRIX: usize = 0x14; // CMatrix* (null: position at +0x4)
const ENT_PLACEMENT: usize = 0x04;
const MATRIX_POS: usize = 0x30;
const ENT_MODEL: usize = 0x22; // i16
const ENT_RW_OBJECT: usize = 0x18;
const CANOPY_MODEL: i16 = 3131;
/// A canopy this close to a listed ped is that ped's.
const OWNER_RADIUS: f32 = 6.0;

// RenderWare 3.6 layout, same as weapons.rs.
const CLUMP_ATOMIC_LIST: usize = 0x08;
const ATOMIC_IN_CLUMP_LINK: usize = 0x40;
const ATOMIC_CLUMP: usize = 0x3C;
const OBJECT_FLAGS: usize = 0x02;
const RP_ATOMIC_RENDER: u8 = 0x04;

static SKINS: Mutex<Vec<i32>> = Mutex::new(Vec::new());
static LOGGED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

/// Replaces the list (WZ-UI command 11 payload after the command byte).
pub(crate) fn set_skins(data: &[u8]) {
    let count = data.first().copied().unwrap_or(0) as usize;
    let skins: Vec<i32> = data
        .get(1..)
        .unwrap_or(&[])
        .chunks_exact(2)
        .take(count)
        .map(|b| u16::from_le_bytes([b[0], b[1]]) as i32)
        .collect();
    log::write(&format!("parachute: custom parachute skins {:?}", skins));
    let nonempty = !skins.is_empty();
    if let Ok(mut s) = SKINS.lock() {
        *s = skins;
    }
    if nonempty {
        weapons::want_hook();
    }
}

fn listed(skin: i32) -> bool {
    SKINS.try_lock().map(|s| s.contains(&skin)).unwrap_or(false)
}

/// Whether this ped wears a skin with a custom parachute (used by weapons.rs for the
/// backpack).
pub(crate) fn ped_listed(ped: usize) -> bool {
    if ped == 0 {
        return false;
    }
    listed(unsafe { rd::<i16>(ped + ENT_MODEL) } as i32)
}

unsafe fn entity_pos(e: usize) -> [f32; 3] {
    let m: usize = rd(e + ENT_MATRIX);
    let base = if m != 0 { m + MATRIX_POS } else { e + ENT_PLACEMENT };
    rd::<[f32; 3]>(base)
}

unsafe fn pool(global: usize) -> Option<(usize, usize, usize)> {
    let p: usize = rd(global);
    if p == 0 {
        return None;
    }
    let (objects, flags, size): (usize, usize, i32) = (rd(p), rd(p + 4), rd(p + 8));
    if objects == 0 || flags == 0 || !(1..=2048).contains(&size) {
        return None;
    }
    Some((objects, flags, size as usize))
}

/// Clears the render flag of every atomic of the clump; false if the layout is off.
unsafe fn hide_clump(clump: usize) -> bool {
    let head = clump + CLUMP_ATOMIC_LIST;
    let mut link: usize = rd(head);
    for _ in 0..32 {
        if link == 0 || link == head {
            return true;
        }
        let atomic = link - ATOMIC_IN_CLUMP_LINK;
        if rd::<usize>(atomic + ATOMIC_CLUMP) != clump {
            return false;
        }
        let flags: u8 = rd(atomic + OBJECT_FLAGS);
        if flags & RP_ATOMIC_RENDER != 0 {
            std::ptr::write((atomic + OBJECT_FLAGS) as *mut u8, flags & !RP_ATOMIC_RENDER);
        }
        link = rd(link);
    }
    true
}

/// Called once per frame from the Present hook (game main thread).
pub(crate) fn tick() {
    let skins: Vec<i32> = match SKINS.try_lock() {
        Ok(s) if !s.is_empty() => s.clone(),
        _ => return,
    };
    unsafe {
        let Some((objects, oflags, osize)) = pool(OBJECT_POOL) else {
            return;
        };
        let mut canopies: Vec<usize> = Vec::new();
        for i in 0..osize {
            if rd::<u8>(oflags + i) & 0x80 != 0 {
                continue;
            }
            let o = objects + i * OBJECT_SIZE;
            if rd::<i16>(o + ENT_MODEL) == CANOPY_MODEL {
                canopies.push(o);
            }
        }
        if canopies.is_empty() {
            return;
        }
        let Some((peds, pflags, psize)) = pool(PED_POOL) else {
            return;
        };
        let owners: Vec<[f32; 3]> = (0..psize)
            .filter(|&i| rd::<u8>(pflags + i) & 0x80 == 0)
            .map(|i| peds + i * PED_SIZE)
            .filter(|&p| skins.contains(&(rd::<i16>(p + ENT_MODEL) as i32)))
            .map(|p| entity_pos(p))
            .collect();
        if owners.is_empty() {
            return;
        }
        for o in canopies {
            let clump: usize = rd(o + ENT_RW_OBJECT);
            if clump == 0 {
                continue;
            }
            let op = entity_pos(o);
            let near = owners.iter().any(|p| {
                let d = [p[0] - op[0], p[1] - op[1], p[2] - op[2]];
                d[0] * d[0] + d[1] * d[1] + d[2] * d[2] <= OWNER_RADIUS * OWNER_RADIUS
            });
            if near && hide_clump(clump) && !LOGGED.swap(true, std::sync::atomic::Ordering::Relaxed) {
                log::write(&format!("parachute: hid GTA's canopy object {:#x}", o));
            }
        }
    }
}
