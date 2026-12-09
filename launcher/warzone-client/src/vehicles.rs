//! Custom vehicles with their own model ids (server-driven prototype).
//!
//! Same idea MTA uses for engineRequestModel: a custom vehicle is a full copy of a
//! base vehicle's CVehicleModelInfo registered under a free model id, so the
//! engine treats it as one more car of that type, with its own DFF/TXD.
//!
//! The server (custom_vehicles.pwn) sends the list (WZ-UI command 5). We:
//!   1. per vehicle: copy the parent's model info (0x308 bytes, vtable must be
//!      CVehicleModelInfo 0x85C5C8) into a new allocation, point
//!      CModelInfo::ms_modelInfoPtrs[id] (0xA9B0C8) at it and give it its own TXD
//!      slot (CTxdStore::AddTxdSlot, 0x731C80);
//!   2. load models/wz_vehicles/<name>.txd and .dff straight from disk with the
//!      same function the streamer uses on archive data,
//!      CStreaming::ConvertBufferToObject (0x40C6B0, cdecl(buffer, id)): it reads
//!      the buffer as cdSize * 2048 bytes (ms_aInfoForModel, 0x8E4CC0, 20 bytes each),
//!      loads the TXD (id 20000 + slot) or the clump with the vehicle setup, and
//!      marks the entry loaded. Both entries get the "game + mission required"
//!      flags (0x06) so the streamer never unloads them, and cdSize goes back to 0
//!      afterwards so nothing can try to re-read them from an archive. GTA has 8
//!      archive slots and SA-MP/0.3.DL already fill them, which is why we do not
//!      add an .img;
//!   3. move the vehicle audio settings table (0x860AF0, 212 x 0x24, indexed by
//!      model - 400 at 0x4F5C23 and 0x4F77CA) to a bigger copy where each custom id
//!      gets its parent's entry;
//!   4. widen samp.dll 0.3.DL-R1's model check in the vehicle stream-in handler
//!      (+0xE5DD: cmp eax, 611) up to the highest custom id.
//! Then we tell the server which ids are ready (RPC WZ_VEHICLES_READY_RPC_ID) and
//! it rewrites the model of those vehicles only for us. Every step checks the
//! bytes it expects first and gives up (logging why) if anything is off.

use crate::{log, net};
use std::ffi::{c_char, c_void, CString};
use std::sync::Mutex;
use windows::Win32::System::Memory::{VirtualProtect, PAGE_EXECUTE_READWRITE, PAGE_PROTECTION_FLAGS};

/// CModelInfo::ms_modelInfoPtrs is 0xA9B0C8 in the exe, but SA-MP 0.3.DL moves it
/// to a bigger heap array at runtime and repoints every reference (seen live at
/// 0x044F0444). Writing to 0xA9B0C8 after that was invisible to GTA and crashed it
/// (0x40C705). The live address is read from the reference inside
/// CFileLoader::LoadClumpFile: mov esi, [ebp*4 + array] (8B 34 AD imm32) at 0x5372D7.
const MODEL_INFO_PTRS_REF: usize = 0x53_72D7;
const STREAMING_INFO: usize = 0x8E_4CC0;
const STREAMING_INFO_SIZE: usize = 20;
const TXD_STREAMING_BASE: usize = 20_000;
const MAX_MODELS: i32 = 20_000;
const VEHICLE_MODEL_INFO_SIZE: usize = 0x308;
const VEHICLE_MODEL_INFO_VTABLE: usize = 0x85_C5C8;
// CBaseModelInfo / CVehicleModelInfo fields (see CModelInfo::IsVehicleModelType 0x4C5C80).
const MI_REF_COUNT: usize = 0x08; // u16
const MI_TXD_INDEX: usize = 0x0A; // i16
const MI_2DFX_INDEX: usize = 0x0E; // i16
const MI_OBJECT_INFO: usize = 0x10; // i16
const MI_RW_OBJECT: usize = 0x1C;
const MI_PLATE_MATERIAL: usize = 0x24;
pub(crate) const MI_VEHICLE_TYPE: usize = 0x3C;
const MI_VEHICLE_STRUCT: usize = 0x5C;

const ADD_TXD_SLOT: usize = 0x73_1C80;
/// First bytes of CTxdStore::AddTxdSlot in 1.0 US (mov ecx,[0xC8800C]).
const ADD_TXD_SLOT_PROLOGUE: [u8; 6] = [0x8B, 0x0D, 0x0C, 0x80, 0xC8, 0x00];
const CONVERT_BUFFER_TO_OBJECT: usize = 0x40_C6B0;
/// sub esp,20h / mov ecx,[esp+24h] / push ebx / push ebp / push esi.
const CONVERT_BUFFER_PROLOGUE: [u8; 10] = [0x83, 0xEC, 0x20, 0x8B, 0x4C, 0x24, 0x24, 0x53, 0x55, 0x56];
// DFF path, done by hand: ConvertBufferToObject also calls
// CStreaming::AddToLoadedVehiclesList (0x408000) for vehicles, which juggles the
// loaded-cars list and unloads other cars when it is full; on spawn (many cars
// around) that ended in a crash at 0x40C705. Our models are pinned and must not
// be in that rotation, so we only run the loading part (as in ConvertBufferToObject
// 0x40C754..0x40C829): TXD ref + current, memory stream, CFileLoader::LoadClumpFile.
const TXD_ADD_REF: usize = 0x73_1A00;
const TXD_SET_CURRENT: usize = 0x73_19C0;
const TXD_REMOVE_REF_NO_DELETE: usize = 0x73_1A70;
const RW_STREAM_OPEN: usize = 0x7E_CEF0;
const RW_STREAM_CLOSE: usize = 0x7E_CE20;
const LOAD_CLUMP_FILE: usize = 0x53_72D0;
/// push ebx / push ebp / mov ebp,[esp+10h] / push esi / mov esi,[ebp*4+<array>]
/// (the array address itself is not checked: 0.3.DL moves it).
const LOAD_CLUMP_PROLOGUE: [u8; 10] = [0x53, 0x55, 0x8B, 0x6C, 0x24, 0x10, 0x56, 0x8B, 0x34, 0xAD];
const RW_STREAM_MEMORY: i32 = 3;
const RW_STREAM_READ: i32 = 1;

#[repr(C)]
struct RwMemory {
    start: *const u8,
    length: u32,
}

/// CStreaming::RemoveModel: cancels a pending request or unloads (failure cleanup).
const REMOVE_MODEL: usize = 0x40_89A0;
/// CStreaming::ms_bLoadingBigModel: the streamer is loading a large model in two
/// halves. ConvertBufferToObject then only half-loads (load state 4) and the
/// streamer comes back later to finish the entry from its own buffer. Loading our
/// files then crashed the game (0x40C705, model info already cleared), so we only
/// load while this is 0.
const LOADING_BIG_MODEL: usize = 0x8E_4A58;
const STREAMING_REQUIRED_FLAGS: u8 = 0x06; // game + mission required: never unloaded
const LOAD_STATE_LOADED: u8 = 1;

const AUDIO_TABLE: usize = 0x86_0AF0;
const AUDIO_ENTRY: usize = 0x24;
const AUDIO_VANILLA_COUNT: usize = 212;
/// lea esi, [esi*4 + 0x860AF0] -> 8D 34 B5 <imm32>; the address sits at +3.
const AUDIO_REFS: [usize; 2] = [0x4F_5C23, 0x4F_77CA];

/// samp.dll 0.3.DL-R1, vehicle stream-in handler: cmp eax, 0x263 (3D 63 02 00 00).
const SAMP_VEHICLE_MODEL_CHECK: usize = 0xE5DD;

const FILES_DIR: &str = "models\\wz_vehicles";
/// GTA SA 1.0 US: char gta_user_dir_path[256] ("...\\GTA San Andreas User Files").
const GTA_USER_DIR: usize = 0xC9_2368;
const SECTOR: usize = 2048;
/// RenderWare chunk ids the files must start with.
const RW_CLUMP: u32 = 0x10;
const RW_TEXDICTIONARY: u32 = 0x16;
const RW_EXTENSION: u32 = 0x03;
/// Chunk carrying the car inside the carrier .dff (unregistered plugin id: RW skips it).
const WZ_PAYLOAD_CHUNK: u32 = 0x0057_5A01;

pub(crate) const WZ_VEHICLES_READY_RPC_ID: i32 = 226;
const WZ_VEHICLES_READY_VERSION: u8 = 1;

#[derive(Clone, Debug)]
pub(crate) struct Entry {
    pub id: i32,
    pub parent: i32,
    pub name: String, // models/wz_vehicles/<name>.dff / .txd
    /// CRC32 of the files the server registered as artwork (0 = unknown): 0.3.DL
    /// downloads them on connect and caches them as cache/<server>/0x<CRC>.dff / .txd.
    pub dff_crc: u32,
    pub txd_crc: u32,
}

struct State {
    registered: Vec<(i32, i32)>, // (custom id, parent)
    audio_patched_for: i32,      // highest id covered by the moved audio table (0 = not moved)
    samp_patched_for: i32,
}

static PENDING: Mutex<Option<Vec<Entry>>> = Mutex::new(None);
static STATE: Mutex<State> = Mutex::new(State {
    registered: Vec::new(),
    audio_patched_for: 0,
    samp_patched_for: 0,
});

/// WZ-UI command 5 payload after the command byte:
/// u8 count, then per vehicle: u16 id, u16 parent, u8 name length, name bytes;
/// then, optionally (older servers did not send it), per vehicle: u32 dff CRC32,
/// u32 txd CRC32 (little endian).
pub(crate) fn parse(data: &[u8]) -> Option<Vec<Entry>> {
    let count = *data.first()? as usize;
    let mut out = Vec::with_capacity(count);
    let mut i = 1;
    for _ in 0..count {
        let id = u16::from_le_bytes([*data.get(i)?, *data.get(i + 1)?]) as i32;
        let parent = u16::from_le_bytes([*data.get(i + 2)?, *data.get(i + 3)?]) as i32;
        let len = *data.get(i + 4)? as usize;
        let name = data.get(i + 5..i + 5 + len)?;
        let name = String::from_utf8_lossy(name).to_ascii_lowercase();
        i += 5 + len;
        if name.is_empty() || name.len() > 19 || !name.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_') {
            return None;
        }
        out.push(Entry { id, parent, name, dff_crc: 0, txd_crc: 0 });
    }
    if let Some(crcs) = data.get(i..i + count * 8) {
        for (e, c) in out.iter_mut().zip(crcs.chunks_exact(8)) {
            e.dff_crc = u32::from_le_bytes(c[0..4].try_into().unwrap());
            e.txd_crc = u32::from_le_bytes(c[4..8].try_into().unwrap());
        }
    }
    Some(out)
}

pub(crate) fn queue(list: Vec<Entry>) {
    log::write(&format!("vehicles: server sent {} custom vehicles", list.len()));
    if let Ok(mut p) = PENDING.lock() {
        *p = Some(list);
    }
}

unsafe fn rd<T: Copy>(addr: usize) -> T {
    std::ptr::read_unaligned(addr as *const T)
}

unsafe fn wr<T: Copy>(addr: usize, v: T) {
    std::ptr::write_unaligned(addr as *mut T, v)
}

/// Writes into code or read-only data (restores the page protection afterwards).
unsafe fn patch_bytes(addr: usize, bytes: &[u8]) -> bool {
    let mut old = PAGE_PROTECTION_FLAGS(0);
    if VirtualProtect(addr as *const c_void, bytes.len(), PAGE_EXECUTE_READWRITE, &mut old).is_err() {
        return false;
    }
    std::ptr::copy_nonoverlapping(bytes.as_ptr(), addr as *mut u8, bytes.len());
    let mut tmp = PAGE_PROTECTION_FLAGS(0);
    let _ = VirtualProtect(addr as *const c_void, bytes.len(), old, &mut tmp);
    true
}

/// Live address of CModelInfo::ms_modelInfoPtrs (0 if the reference looks wrong).
pub(crate) fn model_info_ptrs() -> usize {
    unsafe {
        if rd::<[u8; 3]>(MODEL_INFO_PTRS_REF) != [0x8B, 0x34, 0xAD] {
            return 0;
        }
        rd::<u32>(MODEL_INFO_PTRS_REF + 3) as usize
    }
}

pub(crate) fn model_info(id: i32) -> usize {
    let base = model_info_ptrs();
    if base == 0 || !(0..MAX_MODELS).contains(&id) {
        return 0;
    }
    unsafe { rd(base + id as usize * 4) }
}

unsafe fn set_model_info(id: i32, mi: usize) {
    let base = model_info_ptrs();
    if base != 0 && (0..MAX_MODELS).contains(&id) {
        wr::<usize>(base + id as usize * 4, mi);
    }
}

/// CTxdStore::ms_pTxdPool (CPool<TxdDef>*: objects +0, flags +4, size +8). TxdDef is
/// 0xC bytes: RwTexDictionary* +0, u16 refs +4, i16 parent slot +6, u32 hash +8
/// (as AddTxdSlot 0x731C80 fills it).
const TXD_POOL: usize = 0xC8_800C;
const TXD_DEF_SIZE: usize = 0xC;
const TXD_DEF_PARENT: usize = 6;

/// Address of an existing TXD slot's TxdDef.
unsafe fn txd_def(slot: i32) -> Option<usize> {
    let pool: usize = rd(TXD_POOL);
    if pool == 0 || slot < 0 {
        return None;
    }
    let (objects, flags, size): (usize, usize, i32) = (rd(pool), rd(pool + 4), rd(pool + 8));
    if objects == 0 || slot >= size || rd::<u8>(flags + slot as usize) & 0x80 != 0 {
        return None;
    }
    Some(objects + slot as usize * TXD_DEF_SIZE)
}

fn streaming_info(index: usize) -> usize {
    STREAMING_INFO + index * STREAMING_INFO_SIZE
}

unsafe fn is_vehicle_info(mi: usize) -> bool {
    mi != 0 && rd::<usize>(mi) == VEHICLE_MODEL_INFO_VTABLE
}

fn rw_header(data: &[u8], at: usize) -> Option<(u32, usize)> {
    let h = data.get(at..at + 12)?;
    Some((u32::from_le_bytes(h[0..4].try_into().unwrap()), u32::from_le_bytes(h[4..8].try_into().unwrap()) as usize))
}

/// The served .dff is a tiny valid object (0.3.DL rejects a car as artwork) whose
/// clump Extension holds the car's .dff in a WZ_PAYLOAD_CHUNK (see
/// server/scripts/vehicles/vehicle_files.py --pack). Returns the car, or None for a
/// plain .dff.
fn unwrap_carrier(data: &[u8]) -> Option<Vec<u8>> {
    let (id, size) = rw_header(data, 0)?;
    let end = 12 + size;
    if id != RW_CLUMP || end > data.len() {
        return None;
    }
    // Last top-level child of the clump: its Extension.
    let mut at = 12;
    let mut last = None;
    while at + 12 <= end {
        let (cid, csize) = rw_header(data, at)?;
        if at + 12 + csize > end {
            return None;
        }
        last = Some((cid, at, csize));
        at += 12 + csize;
    }
    let (cid, ext, esize) = last?;
    if cid != RW_EXTENSION {
        return None;
    }
    let mut at = ext + 12;
    while at + 12 <= ext + 12 + esize {
        let (pid, psize) = rw_header(data, at)?;
        if pid == WZ_PAYLOAD_CHUNK {
            return data.get(at + 12..at + 12 + psize).map(|p| p.to_vec());
        }
        at += 12 + psize;
    }
    None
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

/// "<Documents>\GTA San Andreas User Files\SAMP\cache": GTA's own user-files path
/// (char[256] at 0xC92368, set at startup; 0.3.DL keeps its cache under it).
fn samp_cache_dir() -> Option<std::path::PathBuf> {
    let raw = unsafe { std::slice::from_raw_parts(GTA_USER_DIR as *const u8, 256) };
    let len = raw.iter().position(|&b| b == 0)?;
    if len == 0 {
        return None;
    }
    let dir = std::path::PathBuf::from(String::from_utf8_lossy(&raw[..len]).into_owned()).join("SAMP").join("cache");
    dir.is_dir().then_some(dir)
}

/// Looks for 0x<CRC>.<ext> in every server folder of 0.3.DL's cache and returns its
/// bytes if their CRC32 really is `crc` (the file name alone is not trusted).
fn read_from_samp_cache(crc: u32, ext: &str) -> Option<Vec<u8>> {
    if crc == 0 {
        return None;
    }
    let file = format!("0x{:X}.{}", crc, ext);
    for dir in std::fs::read_dir(samp_cache_dir()?).ok()?.flatten() {
        let path = dir.path().join(&file);
        if let Ok(data) = std::fs::read(&path) {
            if crc32(&data) == crc {
                return Some(data);
            }
            log::write(&format!("vehicles: {} does not match its CRC, ignored", path.display()));
        }
    }
    None
}

/// Reads a custom vehicle file, from 0.3.DL's download cache (the server registers
/// the files as artwork, so every player gets them on connect) or else from
/// models/wz_vehicles/<name>.<ext>. Checks it is a RenderWare file whose first chunk
/// is `chunk` and whose chunk sizes add up (a broken file must never reach GTA's
/// loader: on failure the streamer re-requests the model from an archive).
/// Returns the bytes padded to whole 2048-byte sectors.
fn read_rw_file(name: &str, ext: &str, chunk: u32, crc: u32) -> Option<Vec<u8>> {
    let local = format!("{}\\{}.{}", FILES_DIR, name, ext);
    let (path, mut data) = match read_from_samp_cache(crc, ext) {
        Some(data) => (format!("cache 0x{:X}.{} ({}.{})", crc, ext, name, ext), data),
        None => match std::fs::read(&local) {
            Ok(data) => (local, data),
            Err(_) => {
                log::write(&format!("vehicles: {}.{} not in the 0.3.DL cache (crc 0x{:X}) nor in {}", name, ext, crc, FILES_DIR));
                return None;
            }
        },
    };
    if chunk == RW_CLUMP {
        if let Some(car) = unwrap_carrier(&data) {
            data = car;
        }
    }
    let ok = data.len() >= 12 && {
        let id = u32::from_le_bytes(data[0..4].try_into().unwrap());
        let size = u32::from_le_bytes(data[4..8].try_into().unwrap()) as usize;
        id == chunk && 12 + size <= data.len()
    };
    if !ok || data.len() > 0xFFFF * SECTOR {
        log::write(&format!("vehicles: {} is not a valid RenderWare {} file", path, ext));
        return None;
    }
    let padded = (data.len() + SECTOR - 1) / SECTOR * SECTOR;
    data.resize(padded, 0);
    Some(data)
}

/// Loads one TXD (20000 + slot) or model from memory through
/// CStreaming::ConvertBufferToObject. On failure GTA removes and re-requests the
/// entry; we cancel that request and clear the entry so it never reads an archive.
unsafe fn load_buffer(index: usize, data: &[u8]) -> bool {
    let si = streaming_info(index);
    wr::<i16>(si, -1); // next
    wr::<i16>(si + 2, -1); // prev
    wr::<i16>(si + 4, -1); // next on cd
    wr::<u8>(si + 6, STREAMING_REQUIRED_FLAGS);
    wr::<u8>(si + 7, 0); // archive
    wr::<u32>(si + 8, 0); // position
    wr::<u32>(si + 12, (data.len() / SECTOR) as u32);
    wr::<u8>(si + 16, 0); // not loaded
    let convert: unsafe extern "C" fn(*const u8, i32) -> bool = std::mem::transmute(CONVERT_BUFFER_TO_OBJECT);
    let ok = convert(data.as_ptr(), index as i32);
    if !ok || rd::<u8>(si + 16) != LOAD_STATE_LOADED {
        let remove: unsafe extern "C" fn(i32) = std::mem::transmute(REMOVE_MODEL);
        remove(index as i32);
        wr::<u32>(si + 12, 0);
        wr::<u8>(si + 6, 0);
        return false;
    }
    // Loaded and pinned: nothing left to read from an archive.
    wr::<u32>(si + 12, 0);
    true
}

/// Loads a vehicle DFF for `id` (its model info and TXD already in place) and marks
/// the streaming entry loaded and pinned, without touching the loaded-cars list.
unsafe fn load_clump(id: i32, data: &[u8]) -> bool {
    let head = std::slice::from_raw_parts(LOAD_CLUMP_FILE as *const u8, LOAD_CLUMP_PROLOGUE.len());
    if head != LOAD_CLUMP_PROLOGUE {
        log::write("vehicles: LoadClumpFile looks different, not loading");
        return false;
    }
    let mi = model_info(id);
    let txd = rd::<i16>(mi + MI_TXD_INDEX) as i32;
    let add_ref: unsafe extern "C" fn(i32) = std::mem::transmute(TXD_ADD_REF);
    let set_current: unsafe extern "C" fn(i32) = std::mem::transmute(TXD_SET_CURRENT);
    let remove_ref: unsafe extern "C" fn(i32) = std::mem::transmute(TXD_REMOVE_REF_NO_DELETE);
    let open: unsafe extern "C" fn(i32, i32, *mut RwMemory) -> usize = std::mem::transmute(RW_STREAM_OPEN);
    let close: unsafe extern "C" fn(usize, *mut RwMemory) -> i32 = std::mem::transmute(RW_STREAM_CLOSE);
    let load: unsafe extern "C" fn(usize, i32) -> bool = std::mem::transmute(LOAD_CLUMP_FILE);

    add_ref(txd);
    set_current(txd);
    let mut mem = RwMemory { start: data.as_ptr(), length: data.len() as u32 };
    let stream = open(RW_STREAM_MEMORY, RW_STREAM_READ, &mut mem);
    let ok = stream != 0 && load(stream, id);
    if stream != 0 {
        close(stream, &mut mem);
    }
    remove_ref(txd);
    if !ok {
        return false;
    }
    let si = streaming_info(id as usize);
    wr::<i16>(si, -1);
    wr::<i16>(si + 2, -1);
    wr::<i16>(si + 4, -1);
    wr::<u8>(si + 6, STREAMING_REQUIRED_FLAGS);
    wr::<u32>(si + 12, 0);
    wr::<u8>(si + 16, LOAD_STATE_LOADED);
    true
}

unsafe fn register_one(state: &mut State, e: &Entry) -> bool {
    if state.registered.iter().any(|(id, _)| *id == e.id) {
        return true;
    }
    if !(612..MAX_MODELS).contains(&e.id) || model_info(e.id) != 0 || rd::<u32>(streaming_info(e.id as usize) + 12) != 0 {
        log::write(&format!("vehicles: id {} is not free, skipping {}", e.id, e.name));
        return false;
    }
    if model_info_ptrs() == 0 {
        log::write("vehicles: cannot find the model info array, not loading");
        return false;
    }
    let parent = model_info(e.parent);
    if !(400..=611).contains(&e.parent) || !is_vehicle_info(parent) {
        log::write(&format!("vehicles: parent {} is not a vehicle model, skipping {}", e.parent, e.name));
        return false;
    }
    let (Some(dff), Some(txd)) = (read_rw_file(&e.name, "dff", RW_CLUMP, e.dff_crc), read_rw_file(&e.name, "txd", RW_TEXDICTIONARY, e.txd_crc)) else {
        return false;
    };

    let head = std::slice::from_raw_parts(ADD_TXD_SLOT as *const u8, ADD_TXD_SLOT_PROLOGUE.len());
    let convert = std::slice::from_raw_parts(CONVERT_BUFFER_TO_OBJECT as *const u8, CONVERT_BUFFER_PROLOGUE.len());
    if head != ADD_TXD_SLOT_PROLOGUE || convert != CONVERT_BUFFER_PROLOGUE {
        log::write("vehicles: AddTxdSlot / ConvertBufferToObject look different, not loading");
        return false;
    }
    let add_txd: unsafe extern "C" fn(*const c_char) -> i32 = std::mem::transmute(ADD_TXD_SLOT);
    let txd_name = CString::new(format!("wzv_{}", e.name)).unwrap();
    let slot = add_txd(txd_name.as_ptr());
    if !(0..5000).contains(&slot) {
        log::write(&format!("vehicles: AddTxdSlot returned {}", slot));
        return false;
    }
    // AddTxdSlot leaves the parent at -1. A vehicle's TXD finds the textures it does
    // not carry (rotor blur, lights, generic parts shared through vehicle.txd) in its
    // parent TXD, linked by ConvertBufferToObject (0x40C8CE) when the TXD loads. With
    // no parent those materials drew as flat grey quads (helicopter rotors, nov 2026).
    // Give ours the same parent as the base model's TXD.
    let parent_txd = rd::<i16>(parent + MI_TXD_INDEX);
    if let (Some(def), Some(parent_def)) = (txd_def(slot), txd_def(parent_txd as i32)) {
        let grand: i16 = rd(parent_def + TXD_DEF_PARENT);
        wr::<i16>(def + TXD_DEF_PARENT, grand);
        log::write(&format!("vehicles: {} txd slot {} parent set to {} (base txd {})", e.name, slot, grand, parent_txd));
    }

    // Copy of the parent, as MTA does; per-instance fields start empty.
    let mi = Box::leak(vec![0u8; VEHICLE_MODEL_INFO_SIZE].into_boxed_slice()).as_mut_ptr() as usize;
    std::ptr::copy_nonoverlapping(parent as *const u8, mi as *mut u8, VEHICLE_MODEL_INFO_SIZE);
    wr::<u16>(mi + MI_REF_COUNT, 0);
    wr::<i16>(mi + MI_TXD_INDEX, slot as i16);
    wr::<i16>(mi + MI_2DFX_INDEX, -1);
    wr::<i16>(mi + MI_OBJECT_INFO, -1);
    wr::<usize>(mi + MI_RW_OBJECT, 0);
    wr::<usize>(mi + MI_PLATE_MATERIAL, 0);
    wr::<usize>(mi + MI_VEHICLE_STRUCT, 0);

    set_model_info(e.id, mi);

    // Texture dictionary first: the clump needs it loaded and current.
    let txd_index = TXD_STREAMING_BASE + slot as usize;
    let si = streaming_info(e.id as usize);
    log::write(&format!(
        "vehicles: {} -> id {}: before load mi={:#x} array={:#x} cd={} state={} flags={:#x} big={}",
        e.name, e.id, model_info(e.id), model_info_ptrs(), rd::<u32>(si + 12), rd::<u8>(si + 16), rd::<u8>(si + 6), rd::<u8>(LOADING_BIG_MODEL)
    ));
    if !load_buffer(txd_index, &txd) {
        log::write(&format!("vehicles: {}.txd did not load", e.name));
        set_model_info(e.id, 0);
        return false;
    }
    // Diagnostic + guard: GTA crashed (0x40C705) reading this id's model info as
    // empty during the DFF load. If anything cleared it while the TXD loaded, stop.
    if model_info(e.id) != mi {
        log::write(&format!(
            "vehicles: model info of {} changed during the TXD load ({:#x} -> {:#x}), not loading the DFF",
            e.id, mi, model_info(e.id)
        ));
        return false;
    }
    log::write(&format!("vehicles: {}.txd loaded, loading the DFF", e.name));
    if !load_clump(e.id, &dff) {
        log::write(&format!("vehicles: {}.dff did not load", e.name));
        set_model_info(e.id, 0);
        return false;
    }

    log::write(&format!(
        "vehicles: {} loaded as id {} (parent {}, type {}, txd slot {}, {} + {} bytes)",
        e.name, e.id, e.parent, rd::<i32>(mi + MI_VEHICLE_TYPE), slot, dff.len(), txd.len()
    ));
    state.registered.push((e.id, e.parent));
    true
}

/// Moves the audio settings table so ids up to `max_id` index valid memory.
unsafe fn patch_audio(state: &mut State, max_id: i32) -> bool {
    if state.audio_patched_for >= max_id {
        return true;
    }
    let current: [u32; 2] = [rd(AUDIO_REFS[0] + 3), rd(AUDIO_REFS[1] + 3)];
    let expect_lea = |a: usize| rd::<[u8; 3]>(a) == [0x8D, 0x34, 0xB5];
    if !expect_lea(AUDIO_REFS[0]) || !expect_lea(AUDIO_REFS[1]) || current[0] != current[1] {
        log::write("vehicles: audio table references look different, not moving it");
        return false;
    }
    let old = current[0] as usize;
    let entries = (max_id - 400 + 1) as usize;
    let table = Box::leak(vec![0u8; entries * AUDIO_ENTRY].into_boxed_slice()).as_mut_ptr() as usize;
    std::ptr::copy_nonoverlapping(old as *const u8, table as *mut u8, AUDIO_VANILLA_COUNT * AUDIO_ENTRY);
    for (id, parent) in &state.registered {
        let src = AUDIO_TABLE + (*parent as usize - 400) * AUDIO_ENTRY;
        let dst = table + (*id as usize - 400) * AUDIO_ENTRY;
        std::ptr::copy_nonoverlapping(src as *const u8, dst as *mut u8, AUDIO_ENTRY);
    }
    let addr = (table as u32).to_le_bytes();
    let ok = patch_bytes(AUDIO_REFS[0] + 3, &addr) && patch_bytes(AUDIO_REFS[1] + 3, &addr);
    log::write(&format!("vehicles: audio table moved to {:#x} ({} entries) ok={}", table, entries, ok));
    if ok {
        state.audio_patched_for = max_id;
    }
    ok
}

unsafe fn patch_samp(state: &mut State, max_id: i32) -> bool {
    if state.samp_patched_for >= max_id {
        return true;
    }
    let base = net::samp_base();
    if base == 0 || !net::samp_supported(base) {
        log::write("vehicles: samp.dll is not 0.3.DL-R1, not patching the model check");
        return false;
    }
    let at = base + SAMP_VEHICLE_MODEL_CHECK;
    let opcode: u8 = rd(at);
    let imm: u32 = rd(at + 1);
    if opcode != 0x3D || !(imm == 0x263 || imm as i32 == state.samp_patched_for) {
        log::write(&format!("vehicles: samp model check reads {:02x} {:#x}, not patching", opcode, imm));
        return false;
    }
    let ok = patch_bytes(at + 1, &(max_id as u32).to_le_bytes());
    log::write(&format!("vehicles: samp vehicle model check widened to {} ok={}", max_id, ok));
    if ok {
        state.samp_patched_for = max_id;
    }
    ok
}

/// (custom id, parent model) of every registered custom vehicle.
pub(crate) fn registered_models() -> Vec<(i32, i32)> {
    STATE.lock().map(|s| s.registered.clone()).unwrap_or_default()
}

/// Parent model of a registered custom model id.
pub(crate) fn parent_of(model: i32) -> Option<i32> {
    STATE.lock().ok()?.registered.iter().find(|(id, _)| *id == model).map(|(_, p)| *p)
}

unsafe fn send_ready(ids: &[i32]) {
    let mut payload = vec![WZ_VEHICLES_READY_VERSION, ids.len().min(255) as u8];
    for id in ids.iter().take(255) {
        payload.extend_from_slice(&(*id as u16).to_le_bytes());
    }
    let ok = net::send_game_rpc(WZ_VEHICLES_READY_RPC_ID, &payload);
    log::write(&format!("vehicles: told the server {} ids are ready (sent={})", ids.len(), ok));
}

/// Custom-model vehicles found in the last scan (to notice new ones).
static KNOWN_CUSTOM: Mutex<Vec<usize>> = Mutex::new(Vec::new());

/// Reports to input_fix each time a new vehicle with a registered custom model appears.
fn scan_for_custom_vehicles() {
    let Ok(state) = STATE.try_lock() else {
        return;
    };
    if state.registered.is_empty() {
        return;
    }
    unsafe {
        let pool: usize = rd(0xB7_4494);
        if pool == 0 {
            return;
        }
        let (objects, flags, size): (usize, usize, i32) = (rd(pool), rd(pool + 4), rd(pool + 8));
        if objects == 0 || flags == 0 || !(1..=1024).contains(&size) {
            return;
        }
        let mut found = Vec::new();
        for i in 0..size as usize {
            if rd::<u8>(flags + i) & 0x80 != 0 {
                continue;
            }
            let v = objects + i * 0xA18;
            let model = rd::<i16>(v + 0x22) as i32;
            if state.registered.iter().any(|(id, _)| *id == model) {
                found.push(v);
            }
        }
        if let Ok(mut known) = KNOWN_CUSTOM.lock() {
            if found.iter().any(|v| !known.contains(v)) {
                crate::input_fix::custom_vehicle_seen();
            }
            *known = found;
        }
    }
}

/// Called once per frame from the Present hook (game main thread).
pub(crate) fn tick() {
    scan_for_custom_vehicles();
    let pending = PENDING.lock().ok().and_then(|mut p| p.take());
    let Some(list) = pending else {
        return;
    };
    // Wait for the streamer to finish a large model before loading ours.
    if unsafe { rd::<u8>(LOADING_BIG_MODEL) } != 0 {
        static LOGGED_WAIT: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
        if !LOGGED_WAIT.swap(true, std::sync::atomic::Ordering::Relaxed) {
            log::write("vehicles: streamer is loading a large model, waiting");
        }
        if let Ok(mut p) = PENDING.lock() {
            if p.is_none() {
                *p = Some(list);
            }
        }
        return;
    }
    let Ok(mut state) = STATE.lock() else {
        return;
    };
    unsafe {
        if list.is_empty() {
            send_ready(&[]);
            return;
        }
        let started = std::time::Instant::now();
        for e in &list {
            register_one(&mut state, e);
        }
        log::write(&format!("vehicles: loading took {} ms", started.elapsed().as_millis()));
        let max_id = state.registered.iter().map(|(id, _)| *id).max().unwrap_or(0);
        let ready: Vec<i32> = if max_id > 0 && patch_audio(&mut state, max_id) && patch_samp(&mut state, max_id) {
            state.registered.iter().map(|(id, _)| *id).collect()
        } else {
            Vec::new()
        };
        send_ready(&ready);
    }
}

#[cfg(test)]
mod tests {
    use super::parse;

    #[test]
    fn parses_vehicle_list() {
        let mut p = vec![2u8];
        for (id, parent, name) in [(15065u16, 560u16, "wz_sultan"), (15066, 470, "humvee")] {
            p.extend_from_slice(&id.to_le_bytes());
            p.extend_from_slice(&parent.to_le_bytes());
            p.push(name.len() as u8);
            p.extend_from_slice(name.as_bytes());
        }
        let list = parse(&p).unwrap();
        assert_eq!(list.len(), 2);
        assert_eq!((list[0].id, list[0].parent, list[0].name.as_str()), (15065, 560, "wz_sultan"));
        assert_eq!((list[1].id, list[1].parent, list[1].name.as_str()), (15066, 470, "humvee"));
    }

    #[test]
    fn rejects_bad_names_and_short_payloads() {
        assert!(parse(&[1, 0x99, 0x3a, 0x30, 0x02, 3, b'a', b'/', b'b']).is_none());
        assert!(parse(&[1, 0x99, 0x3a]).is_none());
    }
}
