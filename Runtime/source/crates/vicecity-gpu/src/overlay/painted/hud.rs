//! The performance panels as designed (the pictures in `Tests/AI/Recordings_Photos/ingame-ui-design`): the basic one a small black pill with a
//! status dot, the advanced one a black rounded panel with the frame-time graph, the memory bars, the pipelines, the upscaler and the slowest part.
//! Layouts are in units of a 1080 p screen and scaled to the screen's own.

use super::super::panels;
use super::canvas::{Align, Canvas, Face};
use super::paint::Snapshot;

const BLACK: [u8; 3] = [0, 0, 0];
const EDGE: [u8; 3] = [140, 100, 16];
const WHITE: [u8; 3] = [255, 255, 255];
const SOFT: [u8; 3] = [214, 214, 214];
const DIM: [u8; 3] = [150, 150, 150];
const YELLOW: [u8; 3] = [252, 175, 23];
const ORANGE: [u8; 3] = [242, 104, 36];
const GREEN: [u8; 3] = [60, 200, 110];
const TRACK: [u8; 3] = [38, 38, 38];

fn k(height: u32) -> f32 {
    (height as f32 / 1080.0).max(0.5) * panels::scale()
}

/// The status dot: green at 28 fps and up, amber below, red under 20.
fn dot(fps: f64) -> [u8; 3] {
    if fps >= 28.0 {
        GREEN
    } else if fps >= 20.0 {
        YELLOW
    } else {
        [235, 70, 60]
    }
}

/// Text with its middle at `mid` (reference units).
fn put(
    c: &mut Canvas,
    x: f32,
    mid: f32,
    size: f32,
    weight: i32,
    colour: [u8; 3],
    text: &str,
) -> f32 {
    let k = c.k;
    c.text(
        x * k,
        (mid - size * 0.62) * k,
        size * k,
        weight,
        colour,
        1.0,
        Align::Left,
        text,
    ) / k
}

fn width(c: &mut Canvas, size: f32, weight: i32, text: &str) -> f32 {
    let k = c.k;
    c.width(size * k, weight, text) / k
}

/// A canvas cut to its first `w` by `h` pixels.
fn cut(c: Canvas, w: u32, h: u32) -> Canvas {
    let w = w.min(c.w);
    let mut out = Canvas::new(w, h.min(c.h));
    out.k = c.k;
    for row in 0..out.h {
        let from = (row * c.w * 4) as usize;
        let to = (row * w * 4) as usize;
        out.px[to..to + (w * 4) as usize].copy_from_slice(&c.px[from..from + (w * 4) as usize]);
    }
    out
}

fn bytes(n: u64) -> String {
    format!("{:.1} GB", n as f64 / f64::from(1u32 << 30))
}

fn grouped(n: u64) -> String {
    let s = n.to_string();
    let mut out = String::new();
    for (i, ch) in s.chars().enumerate() {
        if i > 0 && (s.len() - i) % 3 == 0 {
            out.push(',');
        }
        out.push(ch);
    }
    out
}

/// The basic panel: a black pill, the dot, "30 fps", "33.3 ms" and "1% low 31".
pub(super) fn pill(s: &Snapshot) -> Canvas {
    let kk = k(s.height);
    let mut c = Canvas::new((900.0 * kk).ceil() as u32, (56.0 * kk).ceil() as u32 + 2);
    c.k = kk;
    c.face = Face::Segoe;
    let a = panels::opacity();
    // (first pass drawn wide, then cut to the text's end)
    let rate = format!("{:.0} fps", s.fps);
    let ms = format!("{:.1} ms", s.frame_ms);
    let low = if s.counted && panels::shows(panels::Part::SmallDetail) {
        Some(format!("1% low {:.0}", s.low1_fps))
    } else {
        None
    };
    let detail = panels::shows(panels::Part::SmallDetail);
    let shown = (s.generation.0 > 1).then(|| format!("{:.0} shown", s.screen_fps));
    let mut x = 30.0 + 16.0 + 9.0;
    let w1 = width(&mut c, 24.0, 700, &rate);
    x += w1;
    let mut end = x;
    if let Some(t) = &shown {
        end += 26.0 + width(&mut c, 20.0, 400, t);
    }
    if detail {
        end = x + 26.0 + width(&mut c, 20.0, 400, &ms);
        if let Some(l) = &low {
            end += 26.0 + width(&mut c, 20.0, 400, l);
        }
    }
    let wpx = ((end + 30.0) * kk).ceil() as u32;
    c.rrect(0.0, 0.0, wpx as f32, 56.0 * kk, 28.0 * kk, BLACK, 0.94 * a);
    c.outline(
        0.5,
        0.5,
        wpx as f32 - 0.5,
        56.0 * kk - 0.5,
        28.0 * kk,
        (1.4 * kk).max(1.0),
        EDGE,
        a,
    );
    c.rrect(
        30.0 * kk,
        20.0 * kk,
        46.0 * kk,
        36.0 * kk,
        8.0 * kk,
        dot(s.fps),
        1.0,
    );
    let mut x = 55.0;
    x += put(&mut c, x, 28.0, 24.0, 700, WHITE, &rate);
    if let Some(t) = &shown {
        x += 26.0;
        x += put(&mut c, x, 28.0, 20.0, 400, [253, 116, 175], t);
    }
    if detail {
        x += 26.0;
        x += put(&mut c, x, 28.0, 20.0, 400, SOFT, &ms);
        if let Some(l) = &low {
            x += 26.0;
            put(&mut c, x, 28.0, 20.0, 400, DIM, l);
        }
    }
    cut(c, wpx, (56.0 * kk).ceil() as u32 + 2)
}

/// The slowest part, as the sentence the panel ends on (`limit`: the word, then the card's busy percent or "-").
fn slowest(limit: &str) -> String {
    let (word, busy) = limit.split_once(' ').unwrap_or((limit, "-"));
    let card = if busy == "-" {
        String::new()
    } else {
        format!(" (card {busy}% busy)")
    };
    match word {
        "SHADERS" => "Slowest part now: shaders being made (a stutter that goes away).".to_owned(),
        "VRAM" => "Slowest part now: the card's memory (it is full).".to_owned(),
        "STRM" => "Slowest part now: the streaming budget (textures wait for room).".to_owned(),
        "GPU" => format!("Slowest part now: the card{card}."),
        "CPU" => format!("Slowest part now: the game's own thread, the card has room{card}."),
        _ => "Slowest part now: not measured yet.".to_owned(),
    }
}

/// The advanced panel.
pub(super) fn panel(s: &Snapshot) -> Canvas {
    let kk = k(s.height);
    let f = s.full.clone().unwrap_or_default();
    let (pw, ph) = (459.0, 518.0);
    let mut c = Canvas::new((pw * kk).ceil() as u32 + 2, (ph * kk).ceil() as u32 + 2);
    c.k = kk;
    c.face = Face::Segoe;
    let a = panels::opacity();
    c.rrect(0.0, 0.0, pw * kk, ph * kk, 22.0 * kk, BLACK, 0.95 * a);
    c.outline(
        0.5,
        0.5,
        pw * kk - 0.5,
        ph * kk - 0.5,
        22.0 * kk,
        (1.4 * kk).max(1.0),
        EDGE,
        a,
    );
    // the head
    c.rrect(
        21.0 * kk,
        55.0 * kk,
        33.0 * kk,
        67.0 * kk,
        6.0 * kk,
        dot(s.fps),
        1.0,
    );
    let rate = if s.counted || s.fps > 0.0 {
        format!("{:.0} fps", s.fps)
    } else {
        "- fps".into()
    };
    let w = put(&mut c, 46.0, 71.0, 31.0, 700, WHITE, &rate);
    put(
        &mut c,
        46.0 + w + 20.0,
        69.0,
        16.0,
        400,
        SOFT,
        &format!("{:.1} ms per frame", s.frame_ms),
    );
    let lows = match f.lows {
        Some([one, tenth, worst]) => format!(
            "1% low {:.0}    0.1% low {:.0}    worst {:.0} ms",
            1000.0 / one.max(0.001),
            1000.0 / tenth.max(0.001),
            worst
        ),
        None => "1% low -    0.1% low -    worst -".to_owned(),
    };
    put(&mut c, 44.0, 99.0, 12.0, 400, DIM, &lows);
    // the frame-time graph
    let (gx0, gy0, gx1, gy1) = (18.0, 116.0, 441.0, 204.0);
    c.rrect(
        gx0 * kk,
        gy0 * kk,
        gx1 * kk,
        gy1 * kk,
        14.0 * kk,
        [10, 10, 10],
        1.0,
    );
    c.outline(
        gx0 * kk,
        gy0 * kk,
        gx1 * kk,
        gy1 * kk,
        14.0 * kk,
        kk.max(1.0),
        [52, 52, 52],
        1.0,
    );
    let top = f.graph.iter().copied().fold(1000.0 / 30.0, f32::max);
    put(
        &mut c,
        395.0,
        127.0,
        10.0,
        400,
        DIM,
        &format!("{:.0} ms", top),
    );
    let mut sorted = f.graph.clone();
    sorted.sort_by(f32::total_cmp);
    let median = sorted.get(sorted.len() / 2).copied().unwrap_or(0.0);
    let n = f.graph.len();
    let (bx0, bx1, base, high) = (28.0, 432.0, 198.0, 62.0);
    let step = (bx1 - bx0) / 100.0;
    let shown = &f.graph[n.saturating_sub(100)..];
    for (i, ms) in shown.iter().enumerate() {
        let x = bx0 + (100 - shown.len() + i) as f32 * step;
        let h = (ms / top).clamp(0.04, 1.0) * high;
        let col = if *ms > 1.5 * median { ORANGE } else { YELLOW };
        c.rrect(
            x * kk,
            (base - h) * kk,
            (x + step * 0.62) * kk,
            base * kk,
            0.6 * kk,
            col,
            1.0,
        );
    }
    // the meters
    let used = |u: u64, b: u64| {
        if b == 0 {
            0.0
        } else {
            (u as f64 / b as f64).clamp(0.0, 1.0) as f32
        }
    };
    let rows: [(&str, String, f32, bool); 4] = [
        (
            "Card",
            f.card.map_or("-".into(), |(u, b)| {
                format!("{} of {}", bytes(u).replace(" GB", ""), bytes(b))
            }),
            f.card.map_or(0.0, |(u, b)| used(u, b)),
            false,
        ),
        (
            "Streaming budget",
            f.streaming.map_or("-".into(), |(u, b)| {
                format!("{} of {}", bytes(u).replace(" GB", ""), bytes(b))
            }),
            f.streaming.map_or(0.0, |(u, b)| used(u, b)),
            true,
        ),
        (
            "System memory",
            String::new(),
            used(f.commit.0, f.commit.1),
            false,
        ),
        (
            "CPU",
            f.cpu
                .map_or("-".into(), |(t, n)| format!("{t:.1} of {n} threads busy")),
            f.cpu.map_or(0.0, |(t, n)| {
                (t / f64::from(n.max(1))).clamp(0.0, 1.0) as f32
            }),
            false,
        ),
    ];
    for (i, (label, value, fill, warn)) in rows.iter().enumerate() {
        let y = 230.0 + i as f32 * 43.0;
        put(&mut c, 22.0, y, 14.0, 700, WHITE, label);
        put(&mut c, 251.0, y, 14.0, 400, SOFT, value);
        if *label == "System memory" {
            let t = format!(
                "commit {} of {:.0} GB",
                bytes(f.commit.0).replace(" GB", ""),
                f.commit.1 as f64 / f64::from(1u32 << 30)
            );
            let tw = width(&mut c, 14.0, 400, &t);
            put(&mut c, 438.0 - tw, y, 14.0, 400, SOFT, &t);
        }
        let by = y + 14.0;
        c.rrect(
            21.0 * kk,
            by * kk,
            438.0 * kk,
            (by + 9.0) * kk,
            4.5 * kk,
            TRACK,
            1.0,
        );
        let col = if *warn && *fill > 0.9 { ORANGE } else { YELLOW };
        if *fill > 0.0 {
            c.rrect(
                21.0 * kk,
                by * kk,
                (21.0 + 417.0 * fill) * kk,
                (by + 9.0) * kk,
                4.5 * kk,
                col,
                1.0,
            );
        }
    }
    // the plain lines
    let line = |c: &mut Canvas, y: f32, label: &str, value: &str| {
        put(c, 22.0, y, 14.0, 700, WHITE, label);
        let at = 22.0 + width(c, 14.0, 700, label).max(106.0) + 18.0;
        put(c, at, y, 13.0, 400, SOFT, value);
    };
    line(
        &mut c,
        406.0,
        "Pipelines",
        &format!(
            "{} made    {} being made    {} waiting",
            grouped(f.pipelines[0]),
            f.pipelines[1],
            f.pipelines[2]
        ),
    );
    line(&mut c, 436.0, "Upscaler", &f.upscaler);
    line(&mut c, 466.0, "Frame generation", &f.framegen);
    put(&mut c, 22.0, 497.0, 13.0, 400, ORANGE, &slowest(&f.limit));
    c
}
