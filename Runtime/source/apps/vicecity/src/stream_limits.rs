//! Limits of the title's texture streaming that were sized for the console, changed at load on request (each off
//! without its switch):
//!
//! - `VICECITY_TITLE_STREAM_RING=<n>` (16 to 64): the batch ring's 16 batches. Every streaming read and page
//!   operation of the title goes through the ring; with all of its slots in flight the next batch waits for the
//!   oldest one (a `Sleep(1)` poll under the ring's lock), so while moving the ring, not the reads, is full.
//! - `VICECITY_TITLE_TEX_JOB_CAPS=<x>` (1 to 4): the per-frame caps of a texture level job list (1,024 pages of
//!   64 KiB, 512 level changes, 128 new textures outside loading screens), multiplied by `x`. One list is issued a
//!   frame at most, so at 20-25 frames a second the lists waiting pile up. Kept at 4 or less so a list stays inside
//!   the ring's in-flight budget of 512 MB.
//! - `VICECITY_TITLE_TEX_POOL_MB=<mb>` (1,024 to 6,236): the limit of the texture level pool, lowered (never
//!   raised: the memory behind it is the title's own heaps). A Series S's own smaller limit is never raised.
//!
//! Ported from JustCity's `darner-loader/src/stream_limits.rs` (GPL-3.0-or-later), which ported it from ReVIctory
//! (a6b5a99, 2026-12-05). The places are those of the retail build 1.0.2.1 (`vicecity_game::hooks::StreamLimits`);
//! each window's bytes (the whole function prefix) are compared before anything is written, and only the
//! immediates named by the window's fields change. Another build of the title is left alone and said so.
//!
//! NOT measured on our cards: JustCity ran ring 32 and caps 4 by default and reports fewer late textures on an
//! RTX 4050 6 GB while driving (one run, by eye). Here every switch is off by default; the user's game test decides.

use vicecity_game::hooks::StreamWindow;

/// `VICECITY_TITLE_STREAM_RING=<n>`, 16 to 64 batches (the title's own 16 is no change).
pub(crate) fn parse_ring(spec: &str) -> Option<u32> {
    spec.trim()
        .parse::<u32>()
        .ok()
        .filter(|n| (16..=64).contains(n))
}

/// `VICECITY_TITLE_TEX_JOB_CAPS=<x>`, 1 to 4 times the title's caps.
pub(crate) fn parse_caps(spec: &str) -> Option<u32> {
    spec.trim()
        .parse::<u32>()
        .ok()
        .filter(|x| (1..=4).contains(x))
}

/// `VICECITY_TITLE_TEX_POOL_MB=<mb>`, 1,024 to the title's own 6,236.
pub(crate) fn parse_pool(spec: &str) -> Option<u32> {
    spec.trim()
        .parse::<u32>()
        .ok()
        .filter(|mb| (1_024..=6_236).contains(mb))
}

/// The ring's fields for `n` batches: the pointer array's bytes (8 a batch), the count.
pub(crate) fn ring_values(n: u32) -> [u32; 2] {
    [n * 8, n]
}

/// The caps' fields times `x`: pages, changes, new textures.
pub(crate) fn caps_values(window: &StreamWindow, x: u32) -> Option<[u32; 3]> {
    let f = window.fields;
    (f.len() == 3).then(|| [f[0].original * x, f[1].original * x, f[2].original * x])
}

/// The pool's fields for `mb` MB: the limit's low and high halves, and a Series S's limit, which is never raised.
pub(crate) fn pool_values(window: &StreamWindow, mb: u32) -> Option<[u32; 3]> {
    let f = window.fields;
    if f.len() != 3 {
        return None;
    }
    let bytes = u64::from(mb) << 20;
    let small = u64::from(f[2].original).min(bytes);
    Some([bytes as u32, (bytes >> 32) as u32, small as u32])
}

/// The window's bytes with its fields set to `values`; `None` if a value does not fit its field, a field lies outside
/// the window, or the counts differ.
pub(crate) fn with_values(window: &StreamWindow, values: &[u32]) -> Option<Vec<u8>> {
    if values.len() != window.fields.len() {
        return None;
    }
    let mut out = window.bytes.to_vec();
    for (field, &value) in window.fields.iter().zip(values) {
        if (field.width == 1 && value > 0xff) || (field.width != 1 && field.width != 4) {
            return None;
        }
        out.get_mut(field.at..field.at + field.width)?
            .copy_from_slice(&value.to_le_bytes()[..field.width]);
    }
    Some(out)
}

/// The value the title has in each field, as the window's bytes say.
pub(crate) fn originals(window: &StreamWindow) -> Option<Vec<u32>> {
    window
        .fields
        .iter()
        .map(|f| {
            let bytes = window.bytes.get(f.at..f.at + f.width)?;
            let mut v = [0u8; 4];
            v[..f.width].copy_from_slice(bytes);
            Some(u32::from_le_bytes(v))
        })
        .collect()
}

/// What became of one window.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum Outcome {
    Done,
    /// The title's bytes there are not the ones expected (another build).
    Differs,
    Failed(String),
}

/// Sets the fields of `window` in the image at `base`: the whole window is compared first, then only the fields' bytes are
/// written (each is the immediate of one whole instruction compared above).
///
/// # Safety
/// The image at `base` is mapped and no title thread runs yet.
unsafe fn apply(base: usize, window: &StreamWindow, values: &[u32]) -> Outcome {
    let Some(new) = with_values(window, values) else {
        return Outcome::Failed("a value does not fit the title's field".into());
    };
    // SAFETY: inside the mapped image of the build this window was written for, by contract.
    let found =
        unsafe { std::slice::from_raw_parts((base + window.at) as *const u8, window.bytes.len()) };
    if found != window.bytes {
        return Outcome::Differs;
    }
    for field in window.fields {
        let at = field.at..field.at + field.width;
        let target = base + window.at + field.at;
        // SAFETY: the field lies in the window just compared.
        if let Err(e) =
            unsafe { vicecity_loader::patch(target, &window.bytes[at.clone()], &new[at]) }
        {
            return Outcome::Failed(e.to_string());
        }
    }
    Outcome::Done
}

fn say(what: &str, offset: usize, outcome: &Outcome) {
    match outcome {
        Outcome::Done => {
            tracing::info!("texture streaming: the title's {what} at title+{offset:#x} patched")
        }
        Outcome::Differs => {
            println!("texture streaming: {what} not patched (another build of the title?)");
            tracing::warn!(
                "texture streaming: {what} at title+{offset:#x} not patched: the title's bytes are not the ones expected"
            );
        }
        Outcome::Failed(why) => {
            println!("texture streaming: {what} not patched ({why})");
            tracing::warn!("texture streaming: {what} at title+{offset:#x} not patched: {why}");
        }
    }
}

/// Reads the switches and applies what they ask for, saying what was done. Call before the title runs.
pub fn apply_asked(blake3_hex: &str, base: usize) {
    let ring = std::env::var("VICECITY_TITLE_STREAM_RING").ok();
    let caps = std::env::var("VICECITY_TITLE_TEX_JOB_CAPS").ok();
    let pool = std::env::var("VICECITY_TITLE_TEX_POOL_MB").ok();
    if ring.is_none() && caps.is_none() && pool.is_none() {
        return;
    }
    let Some(limits) =
        vicecity_game::hooks::hooks(blake3_hex).and_then(|h| h.stream_limits.as_ref())
    else {
        println!("texture streaming: not changed (no places known for this build of the title)");
        tracing::warn!("hook: none for this build (texture streaming limits)");
        return;
    };
    if let Some(spec) = ring {
        match parse_ring(&spec) {
            None => eprintln!("VICECITY_TITLE_STREAM_RING={spec}: expected 16 to 64 batches"),
            Some(16) => {}
            Some(n) => {
                // SAFETY: the mapped title image; no title thread runs yet.
                let done = unsafe { apply(base, &limits.ring, &ring_values(n)) };
                say("streaming batch ring size", limits.ring.at, &done);
                if done == Outcome::Done {
                    println!(
                        "texture streaming: the title's batch ring holds {n} batches (its own 16)"
                    );
                }
            }
        }
    }
    if let Some(spec) = pool {
        match parse_pool(&spec) {
            None => eprintln!("VICECITY_TITLE_TEX_POOL_MB={spec}: expected 1024 to 6236 (MB)"),
            Some(6_236) => {}
            Some(mb) => {
                let values = pool_values(&limits.pool, mb);
                // SAFETY: as above.
                let done = match values {
                    Some(v) => unsafe { apply(base, &limits.pool, &v) },
                    None => Outcome::Failed("the pool window has no three fields".into()),
                };
                say("texture level pool limit", limits.pool.at, &done);
                if done == Outcome::Done {
                    println!(
                        "texture streaming: the title holds at most {mb} MB of texture levels (its own 6236)"
                    );
                }
            }
        }
    }
    if let Some(spec) = caps {
        match parse_caps(&spec) {
            None => eprintln!(
                "VICECITY_TITLE_TEX_JOB_CAPS={spec}: expected 1 to 4 (times the title's caps)"
            ),
            Some(1) => {}
            Some(x) => {
                let values = caps_values(&limits.caps, x);
                // SAFETY: as above.
                let done = match values {
                    Some(v) => unsafe { apply(base, &limits.caps, &v) },
                    None => Outcome::Failed("the caps window has no three fields".into()),
                };
                say("texture job list caps", limits.caps.at, &done);
                if done == Outcome::Done {
                    println!(
                        "texture streaming: the title's texture job list caps are {x} times its own"
                    );
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use vicecity_game::hooks::hooks;

    const RETAIL: &str = "b99f876b74d4a77f03af5f878223b27bd647b5c35a79d5decd9f716504239e93";

    fn limits() -> &'static vicecity_game::hooks::StreamLimits {
        hooks(RETAIL)
            .and_then(|h| h.stream_limits.as_ref())
            .expect("the retail build has stream limits")
    }

    #[test]
    fn switches_are_parsed_inside_their_ranges() {
        assert_eq!(parse_ring("32"), Some(32));
        assert_eq!(parse_ring(" 64 "), Some(64));
        assert_eq!(parse_ring("15"), None);
        assert_eq!(parse_ring("65"), None);
        assert_eq!(parse_ring("many"), None);
        assert_eq!(parse_caps("4"), Some(4));
        assert_eq!(parse_caps("0"), None);
        assert_eq!(parse_caps("5"), None);
        assert_eq!(parse_pool("1024"), Some(1024));
        assert_eq!(parse_pool("6236"), Some(6236));
        assert_eq!(parse_pool("1023"), None);
        assert_eq!(parse_pool("6237"), None);
    }

    #[test]
    fn each_window_holds_the_values_its_fields_say_the_title_has() {
        let l = limits();
        assert_eq!(
            originals(&l.ring),
            Some(vec![0x80, 0x10]),
            "ring: 16 pointers of 8 bytes, 16 batches"
        );
        assert_eq!(
            originals(&l.caps),
            Some(vec![0x400, 0x200, 0x80]),
            "caps: 1,024 pages, 512 changes, 128 new"
        );
        assert_eq!(
            originals(&l.pool),
            Some(vec![0x85c0_0000, 0x1, 0xf890_0000]),
            "pool: 6,236 MB and a Series S's 3,977 MB"
        );
    }

    #[test]
    fn the_title_own_values_leave_the_bytes_as_they_are() {
        let l = limits();
        assert_eq!(
            with_values(&l.ring, &ring_values(16)).as_deref(),
            Some(l.ring.bytes)
        );
        assert_eq!(
            with_values(&l.caps, &caps_values(&l.caps, 1).unwrap()).as_deref(),
            Some(l.caps.bytes)
        );
        assert_eq!(
            with_values(&l.pool, &pool_values(&l.pool, 6_236).unwrap()).as_deref(),
            Some(l.pool.bytes)
        );
    }

    #[test]
    fn a_changed_window_differs_only_in_its_fields() {
        let l = limits();
        for (window, values) in [
            (&l.ring, ring_values(32).to_vec()),
            (&l.caps, caps_values(&l.caps, 4).unwrap().to_vec()),
            (&l.pool, pool_values(&l.pool, 3_000).unwrap().to_vec()),
        ] {
            let new = with_values(window, &values).expect("values fit");
            assert_eq!(new.len(), window.bytes.len());
            let in_field = |i: usize| {
                window
                    .fields
                    .iter()
                    .any(|f| (f.at..f.at + f.width).contains(&i))
            };
            for (i, (a, b)) in window.bytes.iter().zip(&new).enumerate() {
                if !in_field(i) {
                    assert_eq!(a, b, "byte {i} is outside every field and must not change");
                }
            }
            assert_ne!(new, window.bytes, "the asked values change the window");
        }
    }

    #[test]
    fn values_are_what_was_asked() {
        let l = limits();
        let ring = with_values(&l.ring, &ring_values(32)).unwrap();
        assert_eq!(
            &ring[0x18..0x1c],
            &256u32.to_le_bytes(),
            "32 pointers of 8 bytes"
        );
        assert_eq!(ring[0x97], 32, "32 batches");
        let caps = with_values(&l.caps, &caps_values(&l.caps, 4).unwrap()).unwrap();
        assert_eq!(&caps[10..14], &4096u32.to_le_bytes());
        assert_eq!(&caps[15..19], &2048u32.to_le_bytes());
        assert_eq!(&caps[21..25], &512u32.to_le_bytes());
        let pool = with_values(&l.pool, &pool_values(&l.pool, 3_000).unwrap()).unwrap();
        let limit = u64::from(u32::from_le_bytes(pool[0x2e..0x32].try_into().unwrap()))
            | u64::from(u32::from_le_bytes(pool[0x32..0x36].try_into().unwrap())) << 32;
        assert_eq!(
            limit,
            3_000u64 << 20,
            "the limit's two halves make 3,000 MB"
        );
        let series_s = u32::from_le_bytes(pool[0x45..0x49].try_into().unwrap());
        assert_eq!(
            u64::from(series_s),
            (3_000u64 << 20).min(0xf890_0000),
            "a Series S's limit is never raised"
        );
    }

    #[test]
    fn a_value_that_does_not_fit_is_refused() {
        let l = limits();
        assert!(
            with_values(&l.ring, &[0x80, 0x100]).is_none(),
            "the batch count is one byte"
        );
        assert!(
            with_values(&l.ring, &[0x80]).is_none(),
            "the count of values must match"
        );
    }

    #[test]
    fn applying_to_a_copy_of_the_windows_patches_it_and_a_different_one_is_left() {
        // The same compare-then-write `apply` makes, on memory of ours holding the window as the title has it.
        let l = limits();
        let mut image = vec![0u8; 0x400];
        image[0x40..0x40 + l.caps.bytes.len()].copy_from_slice(l.caps.bytes);
        let base = image.as_mut_ptr() as usize;
        let window = StreamWindow {
            at: 0x40,
            bytes: l.caps.bytes,
            fields: l.caps.fields,
        };
        // SAFETY: `image` is ours and nothing else runs; `vicecity_loader::patch` makes the page writable for the write.
        let done = unsafe { apply(base, &window, &caps_values(&window, 2).unwrap()) };
        // (a heap page is writable already; the loader's patch restores the protection it saw)
        assert_eq!(done, Outcome::Done);
        assert_eq!(&image[0x40 + 10..0x40 + 14], &2048u32.to_le_bytes());
        // Another build: the compare fails, nothing is written.
        let mut other = vec![0u8; 0x400];
        other[0x40..0x40 + l.caps.bytes.len()].copy_from_slice(l.caps.bytes);
        other[0x40] ^= 0xff;
        let before = other.clone();
        // SAFETY: as above.
        let done = unsafe {
            apply(
                other.as_mut_ptr() as usize,
                &window,
                &caps_values(&window, 2).unwrap(),
            )
        };
        assert_eq!(done, Outcome::Differs);
        assert_eq!(other, before, "a window that differs is not written to");
    }

    /// The real check: each window's bytes are in this machine's copy of the retail executable, at the offsets named.
    /// Skipped (said) where the game is not at `<root>\Game` or `VICECITY_TEST_GAME_EXE`.
    #[test]
    fn the_windows_are_in_the_retail_executable() {
        let path = std::env::var_os("VICECITY_TEST_GAME_EXE")
            .map(std::path::PathBuf::from)
            .unwrap_or_else(|| {
                std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
                    .join("../../../../Game/game_scarlett_master.exe")
            });
        let Ok(data) = std::fs::read(&path) else {
            println!("skipped: no game at {}", path.display());
            return;
        };
        let info = vicecity_pe::ImageInfo::parse(&data).expect("a PE image");
        let l = limits();
        for (name, window) in [("ring", &l.ring), ("caps", &l.caps), ("pool", &l.pool)] {
            let offset = info
                .rva_to_file_offset(window.at as u32)
                .expect("the window lies in a section") as usize;
            let found = data
                .get(offset..offset + window.bytes.len())
                .expect("the window lies in the file");
            assert_eq!(
                found, window.bytes,
                "{name}: the executable's bytes at title+{:#x}",
                window.at
            );
            println!(
                "{name}: {} bytes at title+{:#x} (file {offset:#x}) match the retail executable",
                window.bytes.len(),
                window.at
            );
        }
    }
}
