//! The small performance panel, painted: the frame thread only records frame times ([`frame`]); a
//! thread of its own paints the panel twice a second (GDI, Windows' own fonts) into a picture the
//! overlay blends over the output. The drawing is the author's own, ported from his panels for
//! ViceCity and Darner (`painted/*`).

mod canvas;
mod hud;
mod paint;
mod progress;

use std::collections::VecDeque;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::{Receiver, Sender};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use paint::{Full, Snapshot};

/// How often the panel is painted anew.
const EVERY: Duration = Duration::from_millis(500);
/// What the 1 % low is of.
const MINUTE_MS: f64 = 60_000.0;
/// After the panel opens, frames are not counted for this long (the first frames after a load or
/// a switch are not the game's usual ones).
const WARM_MS: f64 = 2000.0;
/// The shortest while a rate is figured over.
const MIN_RATE_MS: f64 = 100.0;

/// The output's size the panel was last asked for, as `width << 32 | height` (0: not yet).
static OUTPUT: AtomicU64 = AtomicU64::new(0);

/// The frames recorded while the panel shows.
struct Recorder {
    start: Instant,
    /// The last minute's counted frames: when each ended (ms since `start`) and its time.
    minute: VecDeque<(f64, f32)>,
    /// The presents' count and the time at the last paint, and the title's frames since.
    counts: (u64, f64, u32),
    last_paint: f64,
    /// When the last frame was noted.
    last_frame: Option<Instant>,
    to_paint: Sender<Snapshot>,
    /// Whether the advanced panel shows, and what only it needs: the last frames' times and the processor's time at the last paint.
    full: bool,
    recent: VecDeque<f32>,
    cpu: Option<(Instant, u64)>,
}

static RECORDER: Mutex<Option<Recorder>> = Mutex::new(None);

/// One of the title's frames reached the host's present, while the small panel shows.
pub(super) fn frame(presents: u64) {
    let mut held = RECORDER.lock().unwrap_or_else(|e| e.into_inner());
    // The size is read again under the lock that hiding the panel takes: a present that read it
    // before F9 turned the panel off must not make a record (and a thread) anew.
    let size = super::perf::size();
    if size == super::perf::Size::Off {
        return;
    }
    let full = size == super::perf::Size::Full;
    let r = held.get_or_insert_with(|| Recorder {
        start: Instant::now(),
        minute: VecDeque::new(),
        counts: (presents, 0.0, 0),
        last_paint: -1e9,
        last_frame: None,
        to_paint: painter(),
        full,
        recent: VecDeque::new(),
        cpu: None,
    });
    r.full = full;
    let at = Instant::now();
    let now = at.duration_since(r.start).as_secs_f64() * 1000.0;
    // (The time since the last frame: none at the first.)
    let ms = r
        .last_frame
        .replace(at)
        .map_or(0.0, |last| at.duration_since(last).as_secs_f32() * 1000.0);
    r.counts.2 += 1;
    if full && ms > 0.0 {
        r.recent.push_back(ms);
        while r.recent.len() > 100 {
            r.recent.pop_front();
        }
    }
    if ms > 0.0 && now >= WARM_MS {
        r.minute.push_back((now, ms));
        while r.minute.front().is_some_and(|f| now - f.0 > MINUTE_MS) {
            r.minute.pop_front();
        }
    }
    // (Not at the first frames: a rate over a few milliseconds is not one.)
    let every = if full {
        250.0
    } else {
        EVERY.as_secs_f64() * 1000.0
    };
    if now - r.last_paint < every || now - r.counts.1 < MIN_RATE_MS {
        return;
    }
    r.last_paint = now;
    let snapshot = r.snapshot(now, presents);
    let _ = r.to_paint.send(snapshot);
}

/// F9 or the menu changed the panel's size to `size`: the record goes with the panel.
pub(super) fn sized(size: super::perf::Size) {
    // Under the record's lock, with the painting thread's showing the picture: what it paints for
    // the size left is not shown after this.
    let mut held = RECORDER.lock().unwrap_or_else(|e| e.into_inner());
    // (Any change of size: the other panel starts from its own record.)
    let _ = size;
    *held = None;
    if size == super::perf::Size::Off {
        super::hide_corner();
    }
}

impl Recorder {
    fn snapshot(&mut self, now: f64, presents: u64) -> Snapshot {
        // Rates over the last paint's while.
        let (presents0, at0, frames) = self.counts;
        let secs = ((now - at0) / 1000.0).max(0.001);
        let title = f64::from(frames) / secs;
        let screen = (presents - presents0) as f64 / secs;
        self.counts = (presents, now, 0);
        let lows = super::perf::frame_lows(self.minute.iter().map(|f| f.1));
        let (times, _, amd, streamline) = super::perf::generation();
        let (_, height) = output();
        Snapshot {
            fps: title,
            frame_ms: if title > 0.0 { 1000.0 / title } else { 0.0 },
            low1_fps: lows.map_or(0.0, |[ms, _, _]| 1000.0 / f64::from(ms)),
            generation: (times, amd),
            // (Through Streamline our presents are the title's: the generated ones are its own.)
            screen_fps: if times > 1 && streamline {
                title * f64::from(times)
            } else if times > 1 {
                screen
            } else {
                title
            },
            counted: lows.is_some(),
            height,
            full: self.full.then(|| self.full_figures(lows, height)),
        }
    }
}

impl Recorder {
    /// What the advanced panel shows beyond the small one's figures.
    fn full_figures(&mut self, lows: Option<[f32; 3]>, height: u32) -> Full {
        use crate::hostmem::{Place, Pool};
        let groups = crate::host::host().and_then(|h| h.video_memory_groups());
        let card = groups.map(|g| (g[0][1], g[0][0]));
        let streaming = crate::cardmem::figures().map(|f| {
            let a = crate::hostmem::now();
            let streamed = a
                .largest(Place::Card)
                .into_iter()
                .filter(|(p, _)| matches!(p, Pool::Streamed))
                .map(|(_, b)| b)
                .sum();
            (streamed, f.target())
        });
        let commit = (crate::host::private_bytes(), commit_limit());
        let cpu = self.cpu_threads();
        let [made, loaded, making, waiting] = crate::pipeline::host_counts();
        let (w, h) = output();
        let _ = height;
        let upscaler = if crate::dlss::on() {
            let (rw, rh) = crate::dlss::render_size(w as i32, h as i32);
            format!(
                "{}  {} x {} to {} x {}",
                crate::dlss::name(crate::dlss::upscaler()),
                rw,
                rh,
                w,
                h
            )
        } else {
            "off".to_owned()
        };
        let (times, name, _, _) = super::perf::generation();
        let framegen = if times > 1 {
            format!("{name} x{times}")
        } else if crate::dlssfg::asked() > 0 {
            // Asked for but not running: say why (the settings screen's own words), cut to the panel's width.
            let why = crate::dlssfg::status();
            let why: String = why.chars().take(46).collect();
            format!("asked, not running: {why}")
        } else {
            "off".to_owned()
        };
        let busy = f64::from(super::perf::gpu_busy().unwrap_or(0.0));
        let known = super::perf::gpu_busy().is_some();
        let limit = if waiting > 0 {
            "SHADERS"
        } else if known && busy > 90.0 {
            "GPU"
        } else if card.is_some_and(|(u, b)| b > 0 && u as f64 / b as f64 > 0.95) {
            "VRAM"
        } else if streaming.is_some_and(|(u, b)| b > 0 && u as f64 / b as f64 > 0.95) {
            "STRM"
        } else if known {
            "CPU"
        } else {
            "?"
        };
        Full {
            graph: self.recent.iter().copied().collect(),
            lows,
            card,
            streaming,
            commit,
            cpu,
            pipelines: [made + loaded, making, waiting.saturating_sub(making)],
            upscaler,
            framegen,
            limit: format!(
                "{limit} {}",
                if known {
                    format!("{busy:.0}")
                } else {
                    "-".to_owned()
                }
            ),
        }
    }

    /// Threads' worth of processor time this process used since the last asking, and the PC's threads.
    fn cpu_threads(&mut self) -> Option<(f64, u32)> {
        use windows_sys::Win32::Foundation::FILETIME;
        use windows_sys::Win32::System::SystemInformation::{GetSystemInfo, SYSTEM_INFO};
        use windows_sys::Win32::System::Threading::{GetCurrentProcess, GetProcessTimes};
        let zero = FILETIME {
            dwLowDateTime: 0,
            dwHighDateTime: 0,
        };
        let (mut c, mut e, mut kern, mut user) = (zero, zero, zero, zero);
        // SAFETY: our own process; plain out structures.
        let ok =
            unsafe { GetProcessTimes(GetCurrentProcess(), &mut c, &mut e, &mut kern, &mut user) };
        if ok == 0 {
            return None;
        }
        let join = |t: FILETIME| (u64::from(t.dwHighDateTime) << 32) | u64::from(t.dwLowDateTime);
        let used = join(kern) + join(user);
        let now = Instant::now();
        let before = self.cpu.replace((now, used));
        // SAFETY: a plain out structure.
        let threads = unsafe {
            let mut info: SYSTEM_INFO = std::mem::zeroed();
            GetSystemInfo(&mut info);
            info.dwNumberOfProcessors
        };
        let (t0, u0) = before?;
        let wall = now.duration_since(t0).as_secs_f64();
        (wall > 0.05).then(|| (((used - u0) as f64 / 1e7) / wall, threads))
    }
}

/// The PC's limit of committed memory (RAM and the page file), in bytes.
fn commit_limit() -> u64 {
    use windows_sys::Win32::System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX};
    // SAFETY: a sized structure.
    unsafe {
        let mut m: MEMORYSTATUSEX = std::mem::zeroed();
        m.dwLength = size_of::<MEMORYSTATUSEX>() as u32;
        GlobalMemoryStatusEx(&mut m);
        m.ullTotalPageFile
    }
}
fn output() -> (u32, u32) {
    match OUTPUT.load(Ordering::Relaxed) {
        0 => (1920, 1080),
        v => ((v >> 32) as u32, v as u32),
    }
}

/// A painted picture: its size and straight-alpha pixels.
type Strip = Arc<(u32, u32, Vec<[u8; 4]>)>;

/// Starts the painting thread; it ends when the recorder (the sender) goes.
fn painter() -> Sender<Snapshot> {
    let (to, from) = std::sync::mpsc::channel::<Snapshot>();
    let _ = std::thread::Builder::new()
        .name("vicecity-perf-panel".into())
        .spawn(move || paint_loop(from));
    to
}

fn paint_loop(from: Receiver<Snapshot>) {
    while let Ok(mut s) = from.recv() {
        // Only the newest.
        while let Ok(newer) = from.try_recv() {
            s = newer;
        }
        if RECORDER.lock().unwrap_or_else(|e| e.into_inner()).is_none() {
            continue;
        }
        // (The designs' own pictures: a black pill and a black panel; the menu's background gradient is not under them.)
        let canvas = if s.full.is_some() {
            hud::panel(&s)
        } else {
            hud::pill(&s)
        };
        let strip = Arc::new((canvas.w, canvas.h, straight(&canvas.px)));
        // Under the record's lock, which a change of size takes: a picture made as the panel is
        // hidden is not shown after.
        let held = RECORDER.lock().unwrap_or_else(|e| e.into_inner());
        let want_full = super::perf::size() == super::perf::Size::Full;
        if held.is_some()
            && super::perf::size() != super::perf::Size::Off
            && want_full == s.full.is_some()
        {
            super::show_painted_in_corner(shows(strip));
        }
    }
}

/// A painter for the loading bar: `title` and `count` with `fraction` done.
pub(super) fn progress(title: String, count: String, fraction: f32) -> super::Painter {
    Arc::new(move |_w, h| {
        let (pw, ph, px) = progress::paint(&title, &count, fraction, h);
        Some((pw, ph, straight(&px)))
    })
}

/// Premultiplied RGBA bytes as straight-alpha pixels.
fn straight(px: &[u8]) -> Vec<[u8; 4]> {
    px.chunks_exact(4)
        .map(|p| {
            let a = p[3];
            if a == 0 {
                [0, 0, 0, 0]
            } else {
                let un =
                    |c: u8| ((u32::from(c) * 255 + u32::from(a) / 2) / u32::from(a)).min(255) as u8;
                [un(p[0]), un(p[1]), un(p[2]), a]
            }
        })
        .collect()
}

/// A painter for the overlay giving `strip`, if it was painted for that output.
fn shows(strip: Strip) -> super::Painter {
    let painted_for = output();
    Arc::new(move |w, h| {
        OUTPUT.store((u64::from(w) << 32) | u64::from(h), Ordering::Relaxed);
        // (Whether it fits is the overlay's to say, once squeezed as the picture is.)
        ((w, h) == painted_for && strip.1 > 0).then(|| (strip.0, strip.1, strip.2.clone()))
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A recorder with `frames` counted frames in its last minute, as 10 ms ones.
    fn recorder_with(frames: usize) -> Recorder {
        let (to_paint, _) = std::sync::mpsc::channel();
        Recorder {
            start: Instant::now(),
            minute: (0..frames).map(|i| (i as f64, 10.0)).collect(),
            counts: (0, 0.0, 0),
            last_paint: -1e9,
            last_frame: None,
            to_paint,
            full: false,
            recent: VecDeque::new(),
            cpu: None,
        }
    }

    /// The 1 % low is shown from 100 frames and includes the whole slow tail.
    #[test]
    fn low_needs_enough_frames() {
        assert!(!recorder_with(0).snapshot(1000.0, 0).counted);
        assert!(!recorder_with(1).snapshot(1000.0, 0).counted);
        assert!(!recorder_with(99).snapshot(1000.0, 0).counted);
        assert!(recorder_with(100).snapshot(1000.0, 0).counted);
        let mut r = recorder_with(200);
        r.minute[0].1 = 90.0;
        assert_eq!(r.snapshot(2000.0, 0).low1_fps, 20.0);
    }

    /// The panels over a grey picture, at several screens' sizes, written where `VICECITY_PANEL_PICTURES` says (nothing is written without it).
    #[test]
    fn pictures() {
        let Some(dir) = std::env::var_os("VICECITY_PANEL_PICTURES") else {
            return;
        };
        for (w, h) in [(1280u32, 720u32), (1920, 1080), (2560, 1440), (3840, 2160)] {
            let s = Snapshot {
                fps: 30.0,
                frame_ms: 33.3,
                low1_fps: 31.0,
                generation: (0, false),
                screen_fps: 30.0,
                counted: true,
                height: h,
                full: None,
            };
            let graph: Vec<f32> = (0..100)
                .map(|i| {
                    if i == 43 {
                        41.0
                    } else {
                        31.0 + (i % 7) as f32 * 0.6
                    }
                })
                .collect();
            let f = Full {
                graph,
                lows: Some([32.3, 37.0, 41.0]),
                card: Some((5_476_000_000, 6_335_000_000)),
                streaming: Some((4_187_000_000, 4_295_000_000)),
                commit: (16_100_000_000, 51_500_000_000),
                cpu: Some((8.1, 12)),
                pipelines: [83_515, 0, 0],
                upscaler: "DLSS ultra performance  960 x 540 to 1920 x 1080".into(),
                framegen: "off".into(),
                limit: "GPU".into(),
            };
            let s2 = Snapshot {
                full: Some(f),
                ..s.clone()
            };
            for (name, canvas) in [("pill", hud::pill(&s)), ("panel", hud::panel(&s2))] {
                let shown = straight(&canvas.px);
                let mut px = vec![[70u8, 80, 90]; (w * h) as usize];
                let (x0, y0) = super::super::panels::place(
                    (canvas.w, canvas.h),
                    (w, h),
                    (14 * h).div_ceil(941),
                );
                for y in 0..canvas.h.min(h.saturating_sub(y0)) {
                    for x in 0..canvas.w.min(w.saturating_sub(x0)) {
                        let [r, g, b, a] = shown[(y * canvas.w + x) as usize];
                        let d = &mut px[((y0 + y) * w + x0 + x) as usize];
                        let mix = |o: u8, c: u8| {
                            ((u32::from(c) * u32::from(a) + u32::from(o) * (255 - u32::from(a)))
                                / 255) as u8
                        };
                        *d = [mix(d[0], r), mix(d[1], g), mix(d[2], b)];
                    }
                }
                let mut out = format!("P6 {w} {h} 255\n").into_bytes();
                out.extend(px.iter().flatten());
                std::fs::write(
                    std::path::Path::new(&dir).join(format!("{name}-{w}x{h}.ppm")),
                    out,
                )
                .expect("written");
            }
        }
    }
}
