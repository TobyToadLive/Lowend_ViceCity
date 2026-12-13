// Ported from the author's own panels for ViceCity and Darner (their `hud.rs`): the palette.
//! What a painted panel is drawn from: the figures of the moment ([`Snapshot`]) and the palette.

/// The figures a painted panel is drawn from, taken every half second.
#[derive(Clone)]
pub(super) struct Snapshot {
    /// The title's frame rate, its frame time and the 1 % low's rate.
    pub(super) fps: f64,
    pub(super) frame_ms: f64,
    pub(super) low1_fps: f64,
    /// Frame generation: frames shown for each of the title's (0: off), and whether it is AMD's.
    pub(super) generation: (u32, bool),
    /// The frames a second the screen shows (generated ones included).
    pub(super) screen_fps: f64,
    /// Whether any frame counts yet (until then the figures show "--").
    pub(super) counted: bool,
    pub(super) height: u32,
    /// The advanced panel's figures (none: the small panel).
    pub(super) full: Option<Full>,
}

/// What only the advanced panel shows.
#[derive(Clone, Default)]
pub(super) struct Full {
    /// The last frames' times, oldest first.
    pub(super) graph: Vec<f32>,
    /// The last minute's 1 %, 0.1 % lows and longest frame, in ms.
    pub(super) lows: Option<[f32; 3]>,
    /// Card memory used and its budget; the streamed textures' share and the aim; commit and its limit (bytes).
    pub(super) card: Option<(u64, u64)>,
    pub(super) streaming: Option<(u64, u64)>,
    pub(super) commit: (u64, u64),
    /// Threads' worth of processor time in use, and the PC's threads.
    pub(super) cpu: Option<(f64, u32)>,
    /// Pipelines made, being made, waiting.
    pub(super) pipelines: [u64; 3],
    pub(super) upscaler: String,
    pub(super) framegen: String,
    pub(super) limit: String,
}
