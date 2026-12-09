//! SA-MP 0.3.DL-R1's anti-tamper check and our own writes to vehicles / peds.
//!
//! samp.dll wraps the Direct3D device's EndScene (+0x742C0) and Present (+0x751B0)
//! with a checksum (+0x9D6F0): the first call XORs the first 0x7D0 dwords of the
//! vehicle pool's object array (*(*0xB74494)) and the first 0x1F4 dwords of the
//! ped pool's (*(*0xB74490)) and stores them (+0x18DC24 / +0x18DC28, pending flag
//! +0x18DC30 = 1); the second call recomputes and, if a value changed, disables the
//! player's controls (+0xC5C10: NOPs GTA's input code without touching the cursor
//! mode, counter +0x2ACA60; more than 10 also sets +0x2ACA64).
//!
//! Our per-frame code runs inside the Direct3D Present hook, i.e. between those two
//! calls. Applying a custom car's handling there (or writing the local ped's
//! weapon) changed that memory and froze the player: randomly, because only the
//! first ~3 vehicles of the pool are covered. After our ticks, while a check is
//! pending, we recompute both values exactly like samp.dll and store them, so only
//! what we wrote in this frame is accepted.

use crate::{log, net};
use std::sync::atomic::{AtomicU32, Ordering};

const OFF_HASH_VEHICLES: usize = 0x18_DC24;
const OFF_HASH_PEDS: usize = 0x18_DC28;
const OFF_PENDING: usize = 0x18_DC30;
const VEHICLE_POOL: usize = 0xB7_4494;
const PED_POOL: usize = 0xB7_4490;
const VEHICLE_DWORDS: usize = 0x7D0;
const PED_DWORDS: usize = 0x1F4;

static REFRESHED: AtomicU32 = AtomicU32::new(0);

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

/// Same as samp.dll +0x9D6D0 over *(*pool): 0 when the pool or its array is missing.
unsafe fn pool_xor(pool_global: usize, dwords: usize) -> u32 {
    let pool: usize = rd(pool_global);
    if pool == 0 {
        return 0;
    }
    let objects: usize = rd(pool);
    if objects == 0 {
        return 0;
    }
    let mut x = 0u32;
    for i in 0..dwords {
        x ^= rd::<u32>(objects + i * 4);
    }
    x
}

/// Called from the Present hook after every tick that may write game memory.
pub(crate) fn resync() {
    unsafe {
        let base = net::samp_base();
        if base == 0 || !net::samp_supported(base) {
            return;
        }
        if rd::<u32>(base + OFF_PENDING) != 1 {
            return;
        }
        let mut changed = false;
        for (off, pool, dwords) in [(OFF_HASH_VEHICLES, VEHICLE_POOL, VEHICLE_DWORDS), (OFF_HASH_PEDS, PED_POOL, PED_DWORDS)] {
            let stored: u32 = rd(base + off);
            if stored == 0 {
                continue; // samp.dll skips the comparison too
            }
            let now = pool_xor(pool, dwords);
            if now != stored {
                std::ptr::write_unaligned((base + off) as *mut u32, now);
                changed = true;
            }
        }
        if changed {
            let n = REFRESHED.fetch_add(1, Ordering::Relaxed) + 1;
            if n <= 20 || n % 100 == 0 {
                log::write(&format!("samp_ac: our writes changed the checked pools, checksum refreshed ({} times)", n));
            }
        }
    }
}
