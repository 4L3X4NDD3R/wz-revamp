//! Rasterizes a single line of text into an RGBA buffer using GDI (system monospace
//! font). Output color is fixed NV-green; per-pixel alpha comes from glyph coverage.

use std::ffi::c_void;
use windows::core::PCWSTR;
use windows::Win32::Foundation::{HWND, SIZE};
use windows::Win32::Graphics::Gdi::{
    CreateCompatibleDC, CreateDIBSection, CreateFontW, DeleteDC, DeleteObject, GetDC,
    GetTextExtentPoint32W, ReleaseDC, SelectObject, SetBkMode, SetTextColor, TextOutW,
    BITMAPINFO, BITMAPINFOHEADER, BI_RGB, CLEARTYPE_QUALITY, CLIP_DEFAULT_PRECIS, DEFAULT_CHARSET,
    DIB_RGB_COLORS, HBITMAP, HGDIOBJ, OUT_TT_PRECIS, TRANSPARENT,
};

const NV_R: u8 = 0x7C;
const NV_G: u8 = 0xE0;
const NV_B: u8 = 0xA0;
// FIXED_PITCH (1) | FF_MODERN (48): monospace, modern family.
const PITCH_AND_FAMILY: u32 = 1 | 48;

/// Returns (width, height, rgba) for the given text, or None on failure.
pub fn rasterize_nv(text: &str, px_height: i32) -> Option<(u32, u32, Vec<u8>)> {
    if text.is_empty() || px_height <= 0 {
        return None;
    }
    let wtext: Vec<u16> = text.encode_utf16().collect();
    let face: Vec<u16> = "Consolas\0".encode_utf16().collect();

    unsafe {
        let screen = GetDC(HWND(0));
        if screen.is_invalid() {
            return None;
        }
        let mdc = CreateCompatibleDC(screen);
        if mdc.is_invalid() {
            ReleaseDC(HWND(0), screen);
            return None;
        }

        let font = CreateFontW(
            px_height,
            0,
            0,
            0,
            600,
            0,
            0,
            0,
            DEFAULT_CHARSET.0 as u32,
            OUT_TT_PRECIS.0 as u32,
            CLIP_DEFAULT_PRECIS.0 as u32,
            CLEARTYPE_QUALITY.0 as u32,
            PITCH_AND_FAMILY,
            PCWSTR(face.as_ptr()),
        );
        let old_font = SelectObject(mdc, HGDIOBJ(font.0));

        let mut sz = SIZE::default();
        let _ = GetTextExtentPoint32W(mdc, &wtext, &mut sz);
        // Padding avoids clipping italic/cleartype edges.
        let w = (sz.cx + 4).max(1);
        let h = (sz.cy + 2).max(1);

        let mut bmi = BITMAPINFO::default();
        bmi.bmiHeader.biSize = std::mem::size_of::<BITMAPINFOHEADER>() as u32;
        bmi.bmiHeader.biWidth = w;
        bmi.bmiHeader.biHeight = -h; // top-down
        bmi.bmiHeader.biPlanes = 1;
        bmi.bmiHeader.biBitCount = 32;
        bmi.bmiHeader.biCompression = BI_RGB.0 as u32;

        let mut bits: *mut c_void = std::ptr::null_mut();
        let dib: HBITMAP = match CreateDIBSection(mdc, &bmi, DIB_RGB_COLORS, &mut bits, None, 0) {
            Ok(b) => b,
            Err(_) => {
                cleanup(mdc, old_font, font.0, None, screen);
                return None;
            }
        };
        let old_bmp = SelectObject(mdc, HGDIOBJ(dib.0));

        SetBkMode(mdc, TRANSPARENT);
        let _ = SetTextColor(mdc, windows::Win32::Foundation::COLORREF(0x00FF_FFFF));
        let _ = TextOutW(mdc, 2, 1, &wtext);

        let stride = (w as usize) * 4;
        let total = stride * h as usize;
        let src = std::slice::from_raw_parts(bits as *const u8, total);
        let mut rgba = vec![0u8; total];
        for i in (0..total).step_by(4) {
            // DIB is BGRA; white text means high luminance -> use as alpha.
            let b = src[i];
            let g = src[i + 1];
            let r = src[i + 2];
            let lum = r.max(g).max(b);
            rgba[i] = NV_R;
            rgba[i + 1] = NV_G;
            rgba[i + 2] = NV_B;
            rgba[i + 3] = lum;
        }

        SelectObject(mdc, old_bmp);
        cleanup(mdc, old_font, font.0, Some(dib.0), screen);
        Some((w as u32, h as u32, rgba))
    }
}

unsafe fn cleanup(
    mdc: windows::Win32::Graphics::Gdi::HDC,
    old_font: HGDIOBJ,
    font: isize,
    dib: Option<isize>,
    screen: windows::Win32::Graphics::Gdi::HDC,
) {
    SelectObject(mdc, old_font);
    let _ = DeleteObject(HGDIOBJ(font));
    if let Some(d) = dib {
        let _ = DeleteObject(HGDIOBJ(d));
    }
    let _ = DeleteDC(mdc);
    ReleaseDC(HWND(0), screen);
}
