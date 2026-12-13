//! The loading bar (cached or new pipelines): one small rounded bar at the bottom left of the screen, black at
//! 75 %, the words on the left and the count on the right, a thin line under them filling as it goes.

use super::canvas::{Align, Canvas};
/// Reference units to pixels for a screen `height` high (the layouts are drawn for 941 pixels).
fn scale(height: u32) -> f32 {
    (height as f32 / 941.0).max(0.5)
}

const YELLOW: [u8; 3] = [255, 176, 0];
const WHITE: [u8; 3] = [255, 255, 255];

/// The bar for `title`, `count` and a `fraction` (0 to 1) done, for a screen `height` high: its size and its
/// premultiplied pixels.
pub(super) fn paint(title: &str, count: &str, fraction: f32, height: u32) -> (u32, u32, Vec<u8>) {
    let k = scale(height) * super::super::panels::scale();
    let (pad, gap, size) = (14.0 * k, 22.0 * k, 15.0 * k);
    // The widths first, on a scratch picture.
    let mut scratch = Canvas::new((1400.0 * k) as u32, (40.0 * k) as u32);
    scratch.k = k;
    let tw = scratch.text(0.0, 0.0, size, 400, WHITE, 1.0, Align::Left, title);
    let cw = scratch.text(0.0, 0.0, size, 600, YELLOW, 1.0, Align::Left, count);
    let w = (2.0 * pad + tw + gap + cw).ceil().max(220.0 * k) as u32;
    let h = (46.0 * k).ceil() as u32;
    let mut c = Canvas::new(w, h);
    c.k = k;
    c.rrect(0.0, 0.0, w as f32, h as f32, 12.0 * k, [0, 0, 0], 0.75);
    c.text(pad, 8.0 * k, size, 400, WHITE, 1.0, Align::Left, title);
    c.text(
        w as f32 - pad - cw,
        8.0 * k,
        size,
        600,
        YELLOW,
        1.0,
        Align::Left,
        count,
    );
    let (x0, x1, y0, y1) = (
        pad,
        w as f32 - pad,
        h as f32 - 13.0 * k,
        h as f32 - 10.0 * k,
    );
    c.rrect(x0, y0, x1, y1, 1.5 * k, WHITE, 0.18);
    let done = x0 + (x1 - x0) * fraction.clamp(0.0, 1.0);
    if done - x0 > 1.0 {
        c.rrect(x0, y0, done, y1, 1.5 * k, YELLOW, 1.0);
    }
    (w, h, c.px)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_bar_is_small_and_translucent() {
        let (w, h, px) = paint("Loading cached pipelines", "57899 / 83687", 0.69, 1080);
        assert!(w < 600 && h < 80, "{w} x {h}");
        assert_eq!(px.len(), (w * h * 4) as usize);
        // A pixel in the middle of the empty part of the plate: black at 75 %.
        let i = (((h - 4) * w + w / 2) * 4) as usize;
        assert!(px[i + 3] >= 180, "alpha {}", px[i + 3]);
    }

    /// A picture of the bar over a mid-grey: `VICECITY_BAR_SHOT=<file.ppm> cargo test -p vicecity-gpu bar_picture -- --ignored`.
    #[test]
    #[ignore = "writes a picture"]
    fn bar_picture() {
        let Some(path) = std::env::var_os("VICECITY_BAR_SHOT") else {
            return;
        };
        let (w, h, px) = paint("Loading cached pipelines", "57899 / 83687", 0.69, 1080);
        let mut out = format!("P6\n{w} {h}\n255\n").into_bytes();
        for p in px.chunks_exact(4) {
            for c in &p[..3] {
                out.push(((u32::from(*c) + 70 * (255 - u32::from(p[3])) / 255).min(255)) as u8);
            }
        }
        std::fs::write(path, out).unwrap();
    }
}
