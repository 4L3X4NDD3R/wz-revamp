#[cfg(windows)]
use tauri::Window;

/// OMP IPC needs a titled HWND; keep it hidden and off-screen (in-game splash is warzone-client.dll).
#[cfg(windows)]
pub fn hide_omp_stub(window: &Window) {
    use winapi::shared::windef::HWND;
    use winapi::um::winuser::{SetWindowPos, ShowWindow, SWP_NOACTIVATE, SWP_NOZORDER, SW_HIDE};

    if let Ok(hwnd) = window.hwnd() {
        let hwnd: HWND = hwnd.0 as HWND;
        if !hwnd.is_null() {
            unsafe {
                ShowWindow(hwnd, SW_HIDE);
                SetWindowPos(
                    hwnd,
                    std::ptr::null_mut(),
                    -32000,
                    -32000,
                    1,
                    1,
                    SWP_NOACTIVATE | SWP_NOZORDER,
                );
            }
        }
    }

    let _ = window.hide();
    let _ = window.set_size(tauri::PhysicalSize::new(1u32, 1u32));
    let _ = window.set_position(tauri::PhysicalPosition::new(-32000i32, -32000i32));
}
