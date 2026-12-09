//! Parent model identity for special custom vehicles (helicopters, planes, the tank).
//!
//! A custom vehicle has its own model id (15065+, see vehicles.rs), so every place
//! where GTA compares a vehicle's model index with a hard-coded id sees "some other
//! car": the Rhino's turret and gun and its camera (35 compares in the exe), the
//! Hunter's rockets and minigun, the Rustler's guns, the Hydra's VTOL nozzles, the
//! helicopters' controls. There are far too many of those sites to patch one by one.
//!
//! Instead the vehicle keeps *two* identities and the game sees the right one for
//! each phase of a frame:
//!   * simulation (CGame::Process: physics, controls, weapons, cameras, peds, SA-MP):
//!     CEntity::m_nModelIndex (+0x22) is the PARENT model, so all of GTA's logic
//!     behaves exactly as for the original vehicle;
//!   * CRenderer::PreRender (still the PARENT): each vehicle's PreRender poses its own
//!     clump from the model id too: the Rhino turret and gun follow the camera, the
//!     Hydra nozzles turn. Those frames are found by name in the vehicle's (custom)
//!     clump, so the custom model moves like the original;
//!   * drawing the scene (after CRenderer::PreRender until the end of RenderScene): it
//!     is the CUSTOM model, so colours, lights and extras come from the custom model
//!     info (where the RwObject was created). Right after RenderScene (hooked) it is the
//!     parent again, so the 2D pass and SA-MP's Direct3D hooks see the parent too.
//! Order in Idle (0x53E920): CGame::Process, ConstructRenderList, PreRender (hooked:
//! custom after it), RenderScene (hooked: parent after it), Render2dStuff, Present.
//! New vehicles are adopted in the Present hook (`tick`). The first version
//! flipped before CRenderer::ConstructRenderList: the tank fired but its turret model
//! never turned and the Hydra nozzles stayed still. A vehicle is flipped only when its parent model
//! is loaded (the simulation reads the parent's model info: collision, dummies); we
//! request it with the "required" flags and wait. Until then it simply keeps the
//! custom id (the old behaviour).
//!
//! Details that keep the game consistent:
//!   * the parent's reference count gets +1 when we adopt a vehicle, because GTA will
//!     release the reference through whatever id the vehicle has when it dies;
//!   * vehicles are tracked by (pool slot, pool slot flag byte): a reused slot is a
//!     different vehicle;
//!   * every adopted vehicle gets CAutomobile::SetupSuspensionLines under the parent id
//!     once: the suspension lines live in the parent's shared collision model and are
//!     allocated there only when a vehicle of that model is created;
//!   * samp_ac.rs re-accepts the vehicle pool checksum after our Present flip; the
//!     other flip happens before EndScene, outside the window samp.dll checks.
//! Boats and plain cars keep the custom id (they drive fine and need no hard-coded
//! behaviour). Kill switch: a `no_vehicle_alias` file next to `no_hook`.

use crate::{log, vehicles};
use minhook::MinHook;
use std::ffi::c_void;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Mutex;

const VEHICLE_POOL: usize = 0xB7_4494; // CPool<CVehicle>*: objects +0, flags +4, size +8
const VEHICLE_SIZE: usize = 0xA18;
const ENT_MODEL: usize = 0x22; // i16
const MI_REF_COUNT: usize = 0x08; // u16
const MI_VEHICLE_STRUCT: usize = 0x5C;
const STREAMING_INFO: usize = 0x8E_4CC0;
const STREAMING_INFO_SIZE: usize = 20;
const LOAD_STATE_OFFSET: usize = 16;
const LOAD_STATE_LOADED: u8 = 1;
/// CStreaming::RequestModel(int model, int flags), cdecl. Flags: game + mission required.
const REQUEST_MODEL: usize = 0x40_87E0;
const REQUIRED_FLAGS: u32 = 0x06;
/// CRenderer::PreRender (cdecl, no arguments): poses every visible entity, right
/// before the scene is drawn.
const RENDERER_PRE_RENDER: usize = 0x55_3910;
/// mov eax,[0xB76840] / push ebx / push esi / xor esi,esi
const PRE_RENDER_PROLOGUE: [u8; 9] = [0xA1, 0x40, 0x68, 0xB7, 0x00, 0x53, 0x56, 0x33, 0xF6];
/// RenderScene (cdecl, no arguments): draws the 3D scene.
const RENDER_SCENE: usize = 0x53_DF40;
/// fld dword [0xC8132C] / sub esp,8
const RENDER_SCENE_PROLOGUE: [u8; 9] = [0xD9, 0x05, 0x2C, 0x13, 0xC8, 0x00, 0x83, 0xEC, 0x08];
/// CEntity::GetColModel (thiscall, returns CColModel*): mov al,[ecx+36h] / and al,7.
const GET_COL_MODEL: usize = 0x53_5300;
const GET_COL_MODEL_PROLOGUE: [u8; 5] = [0x8A, 0x41, 0x36, 0x24, 0x07];
/// CBaseModelInfo::m_pColModel (GetColModel reads [mi+14h]).
const MI_COL_MODEL: usize = 0x14;
const MAX_COL_ALIASES: usize = 64;
const SETUP_SUSPENSION_LINES: usize = 0x6A_65D0;
const SETUP_SUSPENSION_PROLOGUE: [u8; 3] = [0x83, 0xEC, 0x5C];

/// Vehicle types (CVehicleModelInfo +0x3C) that get the parent identity: helicopter,
/// plane, flying helicopter, flying plane.
const AIR_TYPES: [i32; 4] = [3, 4, 8, 9];
const TANK_PARENT: i32 = 432; // Rhino: an automobile with hard-coded turret logic

struct Alias {
    veh: usize,
    /// Pool slot flag byte when adopted (changes when the slot is reused).
    tag: u8,
    custom: i16,
    parent: i16,
}

struct State {
    aliases: Vec<Alias>,
    requested: Vec<i32>,
    hook: u8, // 0 not tried, 1 installed, 2 unavailable
    adopted: u32,
    suspension_ok: Option<bool>,
}

static STATE: Mutex<State> = Mutex::new(State { aliases: Vec::new(), requested: Vec::new(), hook: 0, adopted: 0, suspension_ok: None });
static ORIGINAL: AtomicUsize = AtomicUsize::new(0);
static ORIGINAL_RENDER_SCENE: AtomicUsize = AtomicUsize::new(0);
static ORIGINAL_GET_COL_MODEL: AtomicUsize = AtomicUsize::new(0);
/// Adopted vehicles and the collision of their custom model, read by the
/// GetColModel detour (main thread; published after every change).
static COL_VEH: [AtomicUsize; MAX_COL_ALIASES] = [const { AtomicUsize::new(0) }; MAX_COL_ALIASES];
static COL_PTR: [AtomicUsize; MAX_COL_ALIASES] = [const { AtomicUsize::new(0) }; MAX_COL_ALIASES];
static COL_COUNT: AtomicUsize = AtomicUsize::new(0);

/// The simulation runs with the parent id, but the collision has to be the custom
/// model's own: with the parent's a walk-in model (the Chinook's cabin) was a solid
/// block and the landing gear of the parent decided the height (Chinook floating on
/// the Cargobob's legs). GetColModel is the single place GTA asks for an entity's
/// collision, so the adopted vehicles get their custom model's there.
unsafe fn publish_collisions(st: &State) {
    let mut n = 0;
    for a in &st.aliases {
        if n == MAX_COL_ALIASES {
            break;
        }
        let mi = vehicles::model_info(a.custom as i32);
        let col: usize = if mi != 0 { rd(mi + MI_COL_MODEL) } else { 0 };
        if col == 0 {
            continue;
        }
        COL_VEH[n].store(a.veh, Ordering::Relaxed);
        COL_PTR[n].store(col, Ordering::Relaxed);
        n += 1;
    }
    COL_COUNT.store(n, Ordering::Release);
}

unsafe extern "thiscall" fn get_col_model_detour(entity: usize) -> usize {
    let n = COL_COUNT.load(Ordering::Acquire);
    for i in 0..n {
        if COL_VEH[i].load(Ordering::Relaxed) == entity {
            return COL_PTR[i].load(Ordering::Relaxed);
        }
    }
    let orig = ORIGINAL_GET_COL_MODEL.load(Ordering::Relaxed);
    let f: unsafe extern "thiscall" fn(usize) -> usize = std::mem::transmute(orig);
    f(entity)
}

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

unsafe fn wr<T: Copy>(addr: usize, v: T) {
    std::ptr::write_unaligned(addr as *mut T, v)
}

fn disabled_by_marker() -> bool {
    if let Ok(local) = std::env::var("LOCALAPPDATA") {
        let flag = std::path::PathBuf::from(local).join(crate::LAUNCHER_DATA_DIR).join("warzone").join("no_vehicle_alias");
        return flag.is_file();
    }
    false
}

/// (objects, flags, size) of the vehicle pool.
unsafe fn pool() -> Option<(usize, usize, usize)> {
    let pool: usize = rd(VEHICLE_POOL);
    if pool == 0 {
        return None;
    }
    let (objects, flags, size): (usize, usize, i32) = (rd(pool), rd(pool + 4), rd(pool + 8));
    if objects == 0 || flags == 0 || !(1..=1024).contains(&size) {
        return None;
    }
    Some((objects, flags, size as usize))
}

fn wants_parent_identity(parent: i32) -> bool {
    let mi = vehicles::model_info(parent);
    if mi == 0 {
        return false;
    }
    let ty: i32 = unsafe { rd(mi + vehicles::MI_VEHICLE_TYPE) };
    AIR_TYPES.contains(&ty) || parent == TANK_PARENT
}

unsafe fn parent_ready(parent: i32) -> bool {
    let mi = vehicles::model_info(parent);
    mi != 0
        && rd::<u8>(STREAMING_INFO + parent as usize * STREAMING_INFO_SIZE + LOAD_STATE_OFFSET) == LOAD_STATE_LOADED
        && rd::<usize>(mi + MI_VEHICLE_STRUCT) != 0
}

unsafe fn setup_suspension(st: &mut State, veh: usize) {
    if st.suspension_ok.is_none() {
        let head = std::slice::from_raw_parts(SETUP_SUSPENSION_LINES as *const u8, SETUP_SUSPENSION_PROLOGUE.len());
        st.suspension_ok = Some(head == SETUP_SUSPENSION_PROLOGUE);
    }
    if st.suspension_ok == Some(true) {
        let f: unsafe extern "thiscall" fn(usize) = std::mem::transmute(SETUP_SUSPENSION_LINES);
        f(veh);
    }
}

/// After CRenderer::PreRender: every adopted vehicle gets its custom id back for drawing.
fn to_render() {
    flip(true);
}

/// After RenderScene: back to the parent id for everything else.
fn to_parent() {
    flip(false);
}

fn flip(to_custom: bool) {
    let Ok(mut st) = STATE.try_lock() else {
        return;
    };
    if st.aliases.is_empty() {
        return;
    }
    unsafe {
        let Some((objects, flags, size)) = pool() else {
            return;
        };
        st.aliases.retain(|a| {
            if a.veh < objects {
                return false;
            }
            let i = (a.veh - objects) / VEHICLE_SIZE;
            if i >= size || rd::<u8>(flags + i) != a.tag {
                return false; // vehicle gone, slot reused
            }
            let model: i16 = rd(a.veh + ENT_MODEL);
            let (from, to) = if to_custom { (a.parent, a.custom) } else { (a.custom, a.parent) };
            if model == from {
                wr::<i16>(a.veh + ENT_MODEL, to);
                true
            } else {
                model == to // already flipped is fine; anything else is not ours
            }
        });
        publish_collisions(&st);
    }
}

unsafe extern "C" fn pre_render_detour() {
    let orig = ORIGINAL.load(Ordering::Relaxed);
    if orig != 0 {
        let f: unsafe extern "C" fn() = std::mem::transmute(orig);
        f();
    }
    to_render();
}

unsafe extern "C" fn render_scene_detour() {
    let orig = ORIGINAL_RENDER_SCENE.load(Ordering::Relaxed);
    if orig != 0 {
        let f: unsafe extern "C" fn() = std::mem::transmute(orig);
        f();
    }
    to_parent();
}

unsafe fn hook_one(addr: usize, prologue: &[u8], detour: *mut c_void, original: &AtomicUsize, name: &str) -> bool {
    let target = addr as *mut c_void;
    let head = std::slice::from_raw_parts(target as *const u8, prologue.len());
    // Either the original bytes or a jmp another module already placed there.
    if head != prologue && head[0] != 0xE9 {
        log::write(&format!("vehicle_alias: unexpected bytes at {:#x} ({:02x?}), not hooking {}", addr, head, name));
        return false;
    }
    let trampoline = match MinHook::create_hook(target, detour) {
        Ok(t) => t,
        Err(e) => {
            log::write(&format!("vehicle_alias: create_hook {} failed {:?}", name, e));
            return false;
        }
    };
    original.store(trampoline as usize, Ordering::Relaxed);
    if let Err(e) = MinHook::enable_hook(target) {
        log::write(&format!("vehicle_alias: enable_hook {} failed {:?}", name, e));
        original.store(0, Ordering::Relaxed);
        return false;
    }
    log::write(&format!("vehicle_alias: {} hook installed", name));
    true
}

unsafe fn install_hook() -> bool {
    // RenderScene first: without it the vehicles simply stay custom after drawing
    // until the Present hook (the previous behaviour).
    hook_one(RENDER_SCENE, &RENDER_SCENE_PROLOGUE, render_scene_detour as *mut c_void, &ORIGINAL_RENDER_SCENE, "RenderScene");
    // Optional: without it the vehicles use the parent's collision (and get its
    // suspension lines set up when adopted).
    hook_one(GET_COL_MODEL, &GET_COL_MODEL_PROLOGUE, get_col_model_detour as *mut c_void, &ORIGINAL_GET_COL_MODEL, "GetColModel");
    install_pre_render_hook()
}

unsafe fn install_pre_render_hook() -> bool {
    let target = RENDERER_PRE_RENDER as *mut c_void;
    let head = std::slice::from_raw_parts(target as *const u8, PRE_RENDER_PROLOGUE.len());
    // Either the original bytes or a jmp another module already placed there.
    if head != PRE_RENDER_PROLOGUE && head[0] != 0xE9 {
        log::write(&format!("vehicle_alias: unexpected bytes at {:#x} ({:02x?}), not hooking", RENDERER_PRE_RENDER, head));
        return false;
    }
    let trampoline = match MinHook::create_hook(target, pre_render_detour as *mut c_void) {
        Ok(t) => t,
        Err(e) => {
            log::write(&format!("vehicle_alias: create_hook failed {:?}", e));
            return false;
        }
    };
    ORIGINAL.store(trampoline as usize, Ordering::Relaxed);
    if let Err(e) = MinHook::enable_hook(target) {
        log::write(&format!("vehicle_alias: enable_hook failed {:?}", e));
        ORIGINAL.store(0, Ordering::Relaxed);
        return false;
    }
    log::write("vehicle_alias: CRenderer::PreRender hook installed");
    true
}

/// CWorld::Players[0].m_pPed; CPed::m_nPedState (+0x46C) and m_pVehicle (+0x58C).
const LOCAL_PED: usize = 0xB7_CD98;
const PED_STATE: usize = 0x46C;
const PED_VEHICLE: usize = 0x58C;
static LAST_SEEN: Mutex<(usize, i32, i16)> = Mutex::new((0, -1, 0));

/// Diagnostic for "cannot get out of a custom vehicle": logs the local player's
/// vehicle and ped state whenever they change, and when F / Enter is pressed in one.
unsafe fn log_local_vehicle() {
    let ped: usize = rd(LOCAL_PED);
    if ped == 0 {
        return;
    }
    let veh: usize = rd(ped + PED_VEHICLE);
    let state: i32 = rd(ped + PED_STATE);
    let model: i16 = if veh != 0 { rd(veh + ENT_MODEL) } else { 0 };
    let Ok(mut last) = LAST_SEEN.lock() else {
        return;
    };
    let in_custom = veh != 0 && vehicles::registered_models().iter().any(|&(c, p)| c as i16 == model || p as i16 == model);
    if (veh, state, model) != *last && (in_custom || last.0 != 0) {
        log::write(&format!("vehicle_alias: local ped state {} vehicle {:#x} model {}", state, veh, model));
    }
    *last = (veh, state, model);
    if veh != 0 && in_custom {
        use windows::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState;
        static KEY_DOWN: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
        let down = (GetAsyncKeyState(0x46) as u16 & 0x8000) != 0 || (GetAsyncKeyState(0x0D) as u16 & 0x8000) != 0;
        if down && !KEY_DOWN.swap(true, Ordering::Relaxed) {
            log::write(&format!("vehicle_alias: exit key pressed: ped state {} vehicle {:#x} model {}", state, veh, model));
        } else if !down {
            KEY_DOWN.store(false, Ordering::Relaxed);
        }
    }
}

/// Called once per frame from the Present hook (after the render phase), after
/// vehicle_handling (which finds custom vehicles by their custom id).
pub(crate) fn tick() {
    let models = vehicles::registered_models();
    if models.is_empty() {
        return;
    }
    let eligible: Vec<(i32, i32)> = models.into_iter().filter(|&(_, parent)| wants_parent_identity(parent)).collect();
    if eligible.is_empty() {
        return;
    }
    unsafe { log_local_vehicle() };
    let Ok(mut st) = STATE.lock() else {
        return;
    };
    unsafe {
        if st.hook == 0 {
            st.hook = if disabled_by_marker() {
                log::write("vehicle_alias: no_vehicle_alias marker present, disabled");
                2
            } else if install_hook() {
                1
            } else {
                2
            };
        }
        if st.hook != 1 {
            return;
        }
        let Some((objects, flags, size)) = pool() else {
            return;
        };
        for i in 0..size {
            let tag = rd::<u8>(flags + i);
            if tag & 0x80 != 0 {
                continue; // free slot
            }
            let veh = objects + i * VEHICLE_SIZE;
            let model: i16 = rd(veh + ENT_MODEL);

            if let Some(pos) = st.aliases.iter().position(|a| a.veh == veh) {
                if st.aliases[pos].tag == tag {
                    // Known vehicle: back to the parent identity for the simulation.
                    let (custom, parent) = (st.aliases[pos].custom, st.aliases[pos].parent);
                    if model == custom {
                        wr::<i16>(veh + ENT_MODEL, parent);
                    }
                    continue;
                }
                st.aliases.remove(pos); // the slot now holds another vehicle
            }

            let Some(&(custom, parent)) = eligible.iter().find(|&&(c, _)| c as i16 == model) else {
                continue;
            };
            if !parent_ready(parent) {
                if !st.requested.contains(&parent) {
                    st.requested.push(parent);
                    log::write(&format!("vehicle_alias: parent model {} is not loaded, requesting it", parent));
                    let request: unsafe extern "C" fn(i32, u32) = std::mem::transmute(REQUEST_MODEL);
                    request(parent, REQUIRED_FLAGS);
                }
                continue; // keeps the custom id until the parent is in memory
            }
            let pmi = vehicles::model_info(parent);
            wr::<u16>(pmi + MI_REF_COUNT, rd::<u16>(pmi + MI_REF_COUNT).wrapping_add(1));
            wr::<i16>(veh + ENT_MODEL, parent as i16);
            // Every aliased type is a CAutomobile underneath (CHeli and CPlane derive from
            // it). Its wheel / landing-gear lines live in the parent's shared collision
            // model and are only allocated by SetupSuspensionLines, which GTA runs when a
            // vehicle of that model is created. With no vanilla one ever spawned they were
            // null and CAutomobile::ProcessControl crashed at 0x59C79E (Hydra, nov 2026).
            // With the GetColModel hook the vehicle keeps its custom collision, whose
            // lines were set up when it was created: nothing to do then.
            if ORIGINAL_GET_COL_MODEL.load(Ordering::Relaxed) == 0 {
                setup_suspension(&mut st, veh);
            }
            st.aliases.push(Alias { veh, tag, custom: custom as i16, parent: parent as i16 });
            st.adopted += 1;
            if st.adopted <= 30 {
                log::write(&format!(
                    "vehicle_alias: vehicle {:#x} (slot {}) now simulated as model {} and drawn as {} ({} tracked)",
                    veh,
                    i,
                    parent,
                    custom,
                    st.aliases.len()
                ));
            }
        }
        publish_collisions(&st);
    }
}
