//! The icon of the game window and its taskbar button, from `Icons/ViceCity.ico` (embedded when the
//! program is built; with no such file the windows keep the default icon).
use windows_sys::Win32::UI::WindowsAndMessaging::CreateIconFromResourceEx;

static ICO: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/window_icon.ico"));

/// The image data of the entry of the `.ico` that is closest to `want` pixels wide.
fn entry(ico: &[u8], want: u32) -> Option<&[u8]> {
    let count = u16::from_le_bytes(ico.get(4..6)?.try_into().ok()?) as usize;
    let mut best: Option<(u32, &[u8])> = None;
    for i in 0..count {
        let e = ico.get(6 + i * 16..6 + i * 16 + 16)?;
        let width = if e[0] == 0 { 256 } else { u32::from(e[0]) };
        let size = u32::from_le_bytes(e[8..12].try_into().ok()?) as usize;
        let offset = u32::from_le_bytes(e[12..16].try_into().ok()?) as usize;
        let data = ico.get(offset..offset.checked_add(size)?)?;
        if best.is_none_or(|(w, _)| width.abs_diff(want) < w.abs_diff(want)) {
            best = Some((width, data));
        }
    }
    best.map(|(_, data)| data)
}

fn make(want: u32) -> Option<isize> {
    let data = entry(ICO, want)?;
    // SAFETY: the bytes of one `.ico` image; the handle lives for the whole run.
    let icon = unsafe {
        CreateIconFromResourceEx(
            data.as_ptr(),
            data.len() as u32,
            1,
            0x0003_0000,
            want as i32,
            want as i32,
            0,
        )
    };
    (!icon.is_null()).then_some(icon as isize)
}

/// Makes the icons and registers them for every game window.
pub fn install() {
    if let (Some(big), Some(small)) = (make(256), make(32)) {
        vicecity_gpu::set_window_icons(big, small);
    }
}
