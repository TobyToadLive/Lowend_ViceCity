//! The settings menu's new look, as Darner's F1 menu draws it: the whole
//! picture in a plum gradient, the tabs along the top, the rows of the tab
//! on the left and what the row picked does on the right. The rows, their
//! values and what changing them does are the menu's (`super::menu`); this
//! file says which tab and section a row is in and how it all looks.
//!
//! Painted on the processor with GDI (Bahnschrift and Verdana) into a
//! picture the size of the output only when something changes, and blended
//! over the game by each pixel's alpha (`vicecity_gpu::overlay`): the
//! background 20% see-through, the text and the controls solid. The layout
//! is that of a 1920 x 1080 reference, scaled and kept in a 16:9 area in
//! the middle. M switches to the classic panel; if the picture cannot be
//! painted the classic panel is shown instead.

use std::collections::HashMap;
use std::ffi::c_void;
use std::sync::Arc;

use vicecity_game::settings::When;

use crate::modules::gameinput::mouse;

use super::State;
use super::menu::{
    self, BACK, CONFIRM, DOWN, LEFT, NEXT_PAGE, PREV_PAGE, RESET, RESET_ALL, RIGHT, UP,
};

mod controls;

/// Where the cursor is in the new look.
#[derive(Default)]
pub(super) struct Place {
    tab: usize,
    /// Per tab: the row picked (an index into the tab's rows).
    row: Vec<usize>,
    /// Asking whether to reset the tab's options to their defaults.
    ask_reset: bool,
    /// Choosing a value of the row from its list (Enter opened it): the
    /// value the cursor is on.
    pub(super) choosing: Option<usize>,
    /// The last input came from a pad: its buttons are shown at the foot.
    pub(super) pad: bool,
    /// Where the pointer was at the last poll (0 to 1 over the picture): none since the menu opened.
    pub(super) pointer: Option<(f32, f32)>,
    /// The left button was down at the last poll.
    pub(super) was_down: bool,
    /// The row whose slider is being dragged.
    pub(super) slider_row: Option<usize>,
    /// The Controls tab: the keyboard (0) or the gamepad (1) view, the action the cursor is on, its key (0 main,
    /// 1 second) and the first action shown.
    pub(super) sub: usize,
    pub(super) bind: usize,
    pub(super) slot: usize,
    pub(super) top: usize,
}

/// A row of a tab: an option (an index into the state's) or the menu's style.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum Item {
    Opt(usize),
    Style,
    Console,
    See,
    /// The size of the new look's text.
    Text,
    /// NVIDIA's shader heap.
    Heap,
    /// One of `super::extra::STARTS`.
    Start(usize),
    /// Writes every F10 setting to a shareable `.ini` (`super::share`).
    Export,
    /// Reads such a file, chosen in a dialog, and applies it.
    Import,
    /// Saves every F10 setting to `vicecity-settings.txt` as a known-good preset.
    ViceCitySave,
    /// Loads `vicecity-settings.txt` beside `settings.ini` and applies it.
    ViceCityLoad,
    /// Saves the current engine-flag overrides to `user-overrides.txt`.
    OverridesSave,
    /// Loads `user-overrides.txt` beside `settings.ini` and applies it.
    OverridesLoad,
    /// Starts the game again (two presses).
    Restart,
    /// Keyboard driving (takes effect after a restart).
    KeyboardDriving,
}

struct Section {
    title: &'static str,
    items: Vec<Item>,
}

struct Tab {
    name: &'static str,
    sections: Vec<Section>,
}

/// The tabs and what is in them: only what is changed while playing (12 Dec 2026; the rest of the
/// game's options are in the launcher's Advanced settings). A key that is not an option is
/// passed over; `*name` is one of the menu's own rows, `+name` one of `super::extra::STARTS`.
/// The design's own label for an option of the Graphics tab.
fn design_label(key: &str) -> Option<&'static str> {
    Some(match key {
        "upscaler" => "Upscaler",
        "upscaler_mode" => "Quality mode",
        "frame_generation" => "Pictures per frame",
        "frame_generator" => "Generator",
        "reflex" => "NVIDIA Reflex",
        _ => return None,
    })
}

/// Whether the screen leaves a value (an index into the option's picks, the default first) out of its pills.
fn hidden(opt: &super::Opt, index: usize) -> bool {
    design_label(opt.def.key).is_some()
        && (index == 0
            || (opt.def.key == "upscaler_mode"
                && opt.def.choices[index - 1].text == "ultra quality"))
}

/// A value's short, capitalised words (`ultra performance` is `Ultra perf.`).
fn pretty(v: &str) -> String {
    match v.to_lowercase().as_str() {
        "dlss" => "DLSS".to_owned(),
        "fsr" => "FSR".to_owned(),
        "dittosr" => "DittoSR".to_owned(),
        "mvfg" => "MVFG".to_owned(),
        "ultra performance" => "Ultra perf.".to_owned(),
        // (the design has five modes; this one is still reached with the arrow keys)
        "ultra quality" => String::new(),
        other => {
            let mut c = other.chars();
            c.next()
                .map_or(String::new(), |f| f.to_uppercase().chain(c).collect())
        }
    }
}

const LAYOUT: &[(&str, &[(&str, &[&str])])] = &[
    (
        "look.tab.graphics",
        &[
            (
                "look.section.upscaler",
                &["upscaler", "upscaler_mode", "upscaler_sharpening"],
            ),
            (
                "look.section.generation",
                &["frame_generation", "frame_generator"],
            ),
            ("look.section.latency", &["reflex"]),
            ("look.section.overlay", &["+panel_shown"]),
        ],
    ),
    (
        "look.tab.controls",
        &[
            (
                "look.section.mouse",
                &["+sensitivity", "+invert_y", "+wheel_invert"],
            ),
            (
                "look.section.camera",
                &["first_person", "+vehicle_auto_center"],
            ),
            ("look.section.vehicle", &["*keyboard_driving"]),
            (
                "look.section.pad",
                &[
                    "+controls",
                    "+prompts",
                    "+ds_triggers",
                    "+ds_trigger_strength",
                    "+ds_lightbar",
                    "+ds_haptics",
                    "+haptics_gain",
                ],
            ),
        ],
    ),
];
/// The tabs with the options there are, every option in one of them.
fn tabs(s: &State) -> Vec<Tab> {
    let find = |key: &str| s.opts.iter().position(|o| o.def.key == key);
    let mut placed = vec![false; s.opts.len()];
    let mut tabs: Vec<Tab> = LAYOUT
        .iter()
        .map(|(name, sections)| Tab {
            name,
            sections: sections
                .iter()
                .map(|(title, keys)| Section {
                    title,
                    items: keys
                        .iter()
                        .filter_map(|&k| {
                            if k == "*style" {
                                return Some(Item::Style);
                            }
                            if k == "*see" {
                                return Some(Item::See);
                            }
                            if k == "*text" {
                                return Some(Item::Text);
                            }
                            if k == "*heap" {
                                return Some(Item::Heap);
                            }
                            if k == "*restart" {
                                return Some(Item::Restart);
                            }
                            if k == "*export" {
                                return Some(Item::Export);
                            }
                            if k == "*import" {
                                return Some(Item::Import);
                            }
                            if k == "*vicecity-save" {
                                return Some(Item::ViceCitySave);
                            }
                            if k == "*vicecity-load" {
                                return Some(Item::ViceCityLoad);
                            }
                            if k == "*overrides-save" {
                                return Some(Item::OverridesSave);
                            }
                            if k == "*overrides-load" {
                                return Some(Item::OverridesLoad);
                            }
                            if k == "*keyboard_driving" {
                                return Some(Item::KeyboardDriving);
                            }
                            if let Some(key) = k.strip_prefix('+') {
                                return super::extra::start(key).map(Item::Start);
                            }
                            if k == "*console" {
                                return Some(Item::Console);
                            }
                            let o = find(k)?;
                            placed[o] = true;
                            Some(Item::Opt(o))
                        })
                        .collect(),
                })
                .collect(),
        })
        .collect();
    for t in &mut tabs {
        t.sections.retain(|s| !s.items.is_empty());
    }
    tabs.retain(|t| !t.sections.is_empty());
    tabs
}

fn rows(tab: &Tab) -> Vec<Item> {
    tab.sections
        .iter()
        .flat_map(|s| s.items.iter().copied())
        .collect()
}

fn t(key: &str) -> &str {
    match vicecity_core::i18n::lookup(key) {
        Some(text) => text,
        None => match key {
            // The new look's own words (the language files do not have them yet).
            "look.tab.graphics" => "Graphics",
            "look.section.overlay" => "Performance overlay",
            _ => key,
        },
    }
}

/// The new look's share of a press: `act`, the actions pressed or repeating.
/// How many values a row has and the index of the one it has, in the order
/// the help lists them; none for a row whose value is not chosen here.
fn values_of(s: &State, item: &Item) -> Option<(usize, usize)> {
    match *item {
        Item::Opt(o) if s.opts[o].env.is_none() => Some((
            s.opts[o].def.choices.len() + 1,
            menu::index(s.opts[o].wanted),
        )),
        Item::Style => Some((2, usize::from(menu::classic(s)))),
        Item::Text => Some((
            TEXTS.len(),
            TEXTS
                .iter()
                .position(|t| t.0 == text_size(s).0)
                .unwrap_or(0),
        )),
        Item::Heap => {
            let now = super::extra::asked().or(super::extra::heap().flatten());
            Some((
                super::extra::HEAPS.len(),
                super::extra::HEAPS
                    .iter()
                    .position(|&mb| Some(mb) == now)
                    .unwrap_or(0),
            ))
        }
        Item::Start(i) if !super::extra::fixed(i) => Some((
            super::extra::STARTS[i].values.len(),
            super::extra::current(s, i),
        )),
        Item::See => Some((
            menu::SEES.len(),
            menu::SEES
                .iter()
                .position(|&v| v == menu::see(s))
                .unwrap_or(0),
        )),
        Item::Console if !menu::console_fixed() => Some((2, usize::from(menu::series_s(s)))),
        Item::KeyboardDriving => Some((2, usize::from(mouse::keyboard_driving_wanted()))),
        _ => None,
    }
}

/// The row given its value `to`, an index as [`values_of`] counts.
fn set_to(s: &mut State, item: Item, to: usize) {
    match item {
        Item::Opt(o) => {
            if menu::index(s.opts[o].wanted) != to {
                menu::change(s, o, menu::pick(to));
            }
        }
        Item::Style => {
            if (to == 1) != menu::classic(s) {
                menu::switch_style(s);
            }
        }
        Item::Text => menu::set_value(s, "text", (to != 0).then_some(TEXTS[to].0)),
        Item::Heap => {
            let mb = super::extra::HEAPS[to];
            let now = super::extra::asked().or(super::extra::heap().flatten());
            if Some(mb) != now && !super::extra::set_heap(mb) {
                s.menu.note = Some(t("look.heap.refused").to_owned());
            }
        }
        Item::Start(i) => {
            if super::extra::current(s, i) != to {
                super::extra::set(s, i, to);
            }
        }
        Item::See => menu::set_see(s, menu::SEES[to]),
        Item::Console => {
            if (to == 1) != menu::series_s(s) {
                menu::switch_console(s);
            }
        }
        Item::KeyboardDriving => menu::set_keyboard_driving(s, to != 0),
        Item::Restart
        | Item::Export
        | Item::Import
        | Item::ViceCitySave
        | Item::ViceCityLoad
        | Item::OverridesSave
        | Item::OverridesLoad => {}
    }
}

/// The new look's share of a press: `act`, the actions pressed or repeating.
pub(super) fn act_on(s: &mut State, act: u32) {
    let tabs = tabs(s);
    let n = tabs.len();
    s.menu.look.row.resize(n, 0);
    s.menu.look.tab = s.menu.look.tab.min(n - 1);
    let tab = s.menu.look.tab;
    let list = rows(&tabs[tab]);
    let at = s.menu.look.row[tab].min(list.len().saturating_sub(1));
    let armed = s.menu.note.as_deref() == Some(t("look.restart.again"));
    s.menu.note = None;
    // Reset the tab? Yes or no, nothing else.
    if s.menu.look.ask_reset {
        if act & CONFIRM != 0 {
            for item in &list {
                if let Item::Opt(o) = *item
                    && s.opts[o].env.is_none()
                {
                    menu::change(s, o, None);
                }
            }
            s.menu.look.ask_reset = false;
        } else if act & BACK != 0 {
            s.menu.look.ask_reset = false;
        }
        return;
    }
    // Choosing from the row's list: up and down move, Enter takes, back leaves.
    if let Some(k) = s.menu.look.choosing {
        let Some((n, _)) = list.get(at).and_then(|i| values_of(s, i)) else {
            s.menu.look.choosing = None;
            return;
        };
        if act & UP != 0 {
            s.menu.look.choosing = Some((k + n - 1) % n);
        } else if act & DOWN != 0 {
            s.menu.look.choosing = Some((k + 1) % n);
        } else if act & CONFIRM != 0 {
            s.menu.look.choosing = None;
            set_to(s, list[at], k);
        } else if act & BACK != 0 {
            s.menu.look.choosing = None;
        }
        return;
    }
    if controls::is_tab(tabs[tab].name) {
        controls::act(s, act, tab, n);
        return;
    }
    if act & UP != 0 {
        s.menu.look.row[tab] = (at + list.len() - 1) % list.len();
    } else if act & DOWN != 0 {
        s.menu.look.row[tab] = (at + 1) % list.len();
    } else if act & PREV_PAGE != 0 {
        s.menu.look.tab = (tab + n - 1) % n;
    } else if act & NEXT_PAGE != 0 {
        s.menu.look.tab = (tab + 1) % n;
    } else if act & RESET_ALL != 0 {
        s.menu.look.ask_reset = true;
    } else if act & CONFIRM != 0
        && let Some((n, now)) = list.get(at).and_then(|i| values_of(s, i))
        && n > 2
    {
        s.menu.look.choosing = Some(now);
    } else if act & (LEFT | RIGHT | CONFIRM | RESET) != 0 {
        let back = act & LEFT != 0;
        match list.get(at) {
            Some(Item::Export) => {
                if act & CONFIRM != 0 {
                    s.menu.note = Some(super::share::export(s));
                }
            }
            Some(Item::Import) => {
                if act & CONFIRM != 0 {
                    s.menu.note = Some(super::share::start_import(s));
                }
            }
            Some(Item::ViceCitySave) => {
                if act & CONFIRM != 0 {
                    s.menu.note = Some(super::share::save_vicecity_settings(s));
                }
            }
            Some(Item::ViceCityLoad) => {
                if act & CONFIRM != 0 {
                    s.menu.note = Some(super::share::load_vicecity_settings(s));
                }
            }
            Some(Item::OverridesSave) => {
                if act & CONFIRM != 0 {
                    s.menu.note = Some(super::share::save_user_overrides(s));
                }
            }
            Some(Item::OverridesLoad) => {
                if act & CONFIRM != 0 {
                    s.menu.note = Some(super::share::load_user_overrides(s));
                }
            }
            Some(Item::Restart) => {
                if act & CONFIRM != 0 {
                    if !armed {
                        s.menu.note = Some(t("look.restart.again").to_owned());
                    } else if !super::extra::restart() {
                        s.menu.note = Some(t("look.restart.failed").to_owned());
                    }
                }
            }
            Some(Item::Style) => {
                if act & RESET == 0 || menu::classic(s) {
                    menu::switch_style(s);
                }
            }
            Some(Item::Text) => {
                let now = TEXTS
                    .iter()
                    .position(|t| t.0 == text_size(s).0)
                    .unwrap_or(0);
                let n = TEXTS.len();
                let to = if act & RESET != 0 {
                    0
                } else if back {
                    (now + n - 1) % n
                } else {
                    (now + 1) % n
                };
                menu::set_value(s, "text", (to != 0).then_some(TEXTS[to].0));
            }
            Some(Item::Heap) => {
                if act & RESET == 0 {
                    let now = super::extra::asked().or(super::extra::heap().flatten());
                    let to = match now {
                        Some(1024) if !back => 2048,
                        Some(2048) if back => 1024,
                        Some(mb @ (1024 | 2048)) => mb,
                        _ => {
                            if back {
                                2048
                            } else {
                                1024
                            }
                        }
                    };
                    if Some(to) != now && !super::extra::set_heap(to) {
                        s.menu.note = Some(t("look.heap.refused").to_owned());
                    }
                }
            }
            Some(&Item::Start(i)) if super::extra::STARTS[i].key == "graphics_preset" => {
                if act & CONFIRM != 0 {
                    super::extra::toggle_performance_preset(s);
                } else if act & RIGHT != 0 {
                    super::extra::apply_performance_preset(s);
                } else if act & (RESET | LEFT) != 0 {
                    super::extra::restore_performance_preset(s);
                }
            }
            Some(&Item::Start(i)) if super::extra::STARTS[i].key == "graphics_quality_preset" => {
                if act & CONFIRM != 0 {
                    super::extra::apply_low_preset(s);
                } else if act & RIGHT != 0 {
                    super::extra::apply_medium_preset(s);
                } else if act & (RESET | LEFT) != 0 {
                    super::extra::restore_preset(s);
                } else {
                    let n = super::extra::STARTS[i].values.len();
                    let now = super::extra::current(s, i);
                    let to = if act & RESET != 0 {
                        0
                    } else if back {
                        (now + n - 1) % n
                    } else {
                        (now + 1) % n
                    };
                    super::extra::set(s, i, to);
                }
            }
            Some(&Item::Start(i)) if super::extra::fixed(i) => {
                s.menu.note = Some(t("look.start.fixed").to_owned());
            }
            Some(&Item::Start(i)) => {
                let n = super::extra::STARTS[i].values.len();
                let now = super::extra::current(s, i);
                let to = if act & RESET != 0 {
                    0
                } else if back {
                    (now + n - 1) % n
                } else {
                    (now + 1) % n
                };
                super::extra::set(s, i, to);
            }
            Some(Item::See) => {
                let now = menu::SEES
                    .iter()
                    .position(|&v| v == menu::see(s))
                    .unwrap_or(2);
                let count = menu::SEES.len();
                let to = if act & RESET != 0 {
                    menu::SEE_DEFAULT
                } else {
                    menu::SEES[if back {
                        (now + count - 1) % count
                    } else {
                        (now + 1) % count
                    }]
                };
                menu::set_see(s, to);
            }
            Some(Item::Console) if menu::console_fixed() => {
                s.menu.note = Some(t("look.console.cli").to_owned());
            }
            Some(Item::Console) => {
                if act & RESET == 0 || menu::series_s(s) {
                    menu::switch_console(s);
                }
            }
            Some(Item::KeyboardDriving) => {
                let now = usize::from(mouse::keyboard_driving_wanted());
                let to = if act & RESET != 0 { 0 } else { 1 - now };
                if to != now {
                    menu::set_keyboard_driving(s, to != 0);
                }
            }
            Some(&Item::Opt(o)) => match s.opts[o].def.env.filter(|_| s.opts[o].env.is_some()) {
                Some(var) => {
                    s.menu.note = Some(vicecity_core::i18n::format(
                        "menu.note.fixed_by_env",
                        &[&var],
                    ))
                }
                None if act & RESET != 0 => menu::change(s, o, None),
                None => {
                    let count = s.opts[o].def.choices.len() + 1;
                    let now = menu::index(s.opts[o].wanted);
                    // The pills not shown (the "default" one, ultra quality) are not stepped onto either.
                    let mut next = now;
                    for _ in 0..count {
                        next = if back {
                            (next + count - 1) % count
                        } else {
                            (next + 1) % count
                        };
                        if !hidden(&s.opts[o], next) {
                            break;
                        }
                    }
                    menu::change(s, o, menu::pick(next));
                }
            },
            None => {}
        }
    } else if act & BACK != 0 {
        menu::close(s);
    }
}

/// A row's control at the right of the list.
#[derive(Clone, Copy, PartialEq, Debug)]
enum Control {
    /// Off or on, as a switch.
    Switch(bool),
    /// One of a list: the value, its place ("2 / 5") and both arrows.
    Choice,
}

/// A line of the list as it is laid out.
#[derive(Clone)]
#[allow(dead_code)] // (the control kind is kept for the keys' own words; the painter draws by the values)
enum Line {
    Heading(String),
    Row {
        label: String,
        value: String,
        values: Vec<String>,
        control: Control,
        dim: bool,
        pending: bool,
    },
}

/// What the picture shows, read from the state under its lock, so that the
/// painting (at the present) needs nothing of it.
#[derive(Clone)]
#[allow(dead_code)] // (the title, the options list and the see-through of the old plum look are kept in the view)
struct View {
    chinese: bool,
    title: String,
    tabs: Vec<String>,
    tab: usize,
    lines: Vec<Line>,
    picked: usize,
    help_title: String,
    help_text: String,
    options: Vec<(String, bool)>,
    /// The option the cursor is on while a value is chosen from the list.
    pub(super) choosing: Option<usize>,
    notes: Vec<String>,
    foot_note: Option<String>,
    pad: bool,
    ask_reset: bool,
    see: u8,
    /// The text's own scale (letters and button prompts, not the layout).
    text: f32,
    words: Words,
    /// The Controls tab's own picture, when that tab is shown.
    controls: Option<controls::Controls>,
}

/// The look's own words in the language shown.
#[derive(Clone)]
#[allow(dead_code)]
struct Words {
    options: String,
    buttons: [(String, char); 5],
    reset_title: String,
    reset_text: String,
    yes: String,
    no: String,
}

fn upper(text: &str, chinese: bool) -> String {
    if chinese {
        text.to_owned()
    } else {
        text.to_uppercase()
    }
}

/// The sizes of the new look's text: kept value, message key, scale (as Darner's).
const TEXTS: [(&str, &str, f32); 4] = [
    ("small", "look.text.small", 1.0),
    ("medium", "look.text.medium", 1.12),
    ("large", "look.text.large", 1.25),
    ("xlarge", "look.text.xlarge", 1.4),
];

fn text_size(s: &State) -> (&'static str, &'static str, f32) {
    let kept = menu::value(s, "text");
    TEXTS
        .iter()
        .copied()
        .find(|t| Some(t.0) == kept.as_deref())
        .unwrap_or(TEXTS[0])
}

/// The text size kept in the menu's file, by its name (`small` when none).
pub(super) fn text_name(s: &State) -> &'static str {
    text_size(s).0
}

/// The names of the text sizes, the default first.
pub(super) fn text_names() -> Vec<&'static str> {
    TEXTS.iter().map(|t| t.0).collect()
}

fn heap_name(mb: Option<u32>) -> String {
    match mb {
        Some(mb) => format!("{mb} MiB"),
        None => format!("512 MiB ({})", t("look.heap.driver_default")),
    }
}

fn console_name(series_s: bool) -> &'static str {
    if series_s {
        "Xbox Series S"
    } else {
        "Xbox Series X"
    }
}

fn view(s: &State) -> View {
    let chinese = vicecity_core::i18n::language().starts_with("zh");
    let tabs = tabs(s);
    let tab = s.menu.look.tab.min(tabs.len() - 1);
    let list = rows(&tabs[tab]);
    let at = s
        .menu
        .look
        .row
        .get(tab)
        .copied()
        .unwrap_or(0)
        .min(list.len().saturating_sub(1));
    let style_words = [
        t("look.menu_style.new").to_owned(),
        t("look.menu_style.classic").to_owned(),
    ];
    let console_words = [
        console_name(false).to_owned(),
        console_name(true).to_owned(),
    ];
    let mut lines = Vec::new();
    let mut picked = 0;
    let mut n = 0;
    let mut pending_any = false;
    for section in &tabs[tab].sections {
        lines.push(Line::Heading(upper(t(section.title), chinese)));
        for item in &section.items {
            if n == at {
                picked = lines.len();
            }
            n += 1;
            lines.push(match *item {
                Item::Style => Line::Row {
                    label: t("look.menu_style.label").to_owned(),
                    value: style_words[usize::from(menu::classic(s))].clone(),
                    values: style_words.to_vec(),
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::Export => Line::Row {
                    label: t("look.share.export.label").to_owned(),
                    value: t("look.share.export.value").to_owned(),
                    values: vec![t("look.share.export.value").to_owned()],
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::Import => Line::Row {
                    label: t("look.share.import.label").to_owned(),
                    value: t("look.share.import.value").to_owned(),
                    values: vec![t("look.share.import.value").to_owned()],
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::ViceCitySave => Line::Row {
                    label: t("look.share.vicecity.save.label").to_owned(),
                    value: t("look.share.vicecity.save.value").to_owned(),
                    values: vec![t("look.share.vicecity.save.value").to_owned()],
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::ViceCityLoad => Line::Row {
                    label: t("look.share.vicecity.load.label").to_owned(),
                    value: t("look.share.vicecity.load.value").to_owned(),
                    values: vec![t("look.share.vicecity.load.value").to_owned()],
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::OverridesSave => Line::Row {
                    label: t("look.share.overrides.save.label").to_owned(),
                    value: t("look.share.overrides.save.value").to_owned(),
                    values: vec![t("look.share.overrides.save.value").to_owned()],
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::OverridesLoad => Line::Row {
                    label: t("look.share.overrides.load.label").to_owned(),
                    value: t("look.share.overrides.load.value").to_owned(),
                    values: vec![t("look.share.overrides.load.value").to_owned()],
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::Restart => Line::Row {
                    label: t("look.restart.label").to_owned(),
                    value: t("look.restart.value").to_owned(),
                    values: vec![t("look.restart.value").to_owned()],
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::KeyboardDriving => {
                    let on = mouse::keyboard_driving_wanted();
                    let pending = on != crate::vehicle::keyboard_driving();
                    pending_any |= pending;
                    Line::Row {
                        label: t("controls.keyboard_driving.label").to_owned(),
                        value: t(if on {
                            "menu.choice.on"
                        } else {
                            "menu.choice.off"
                        })
                        .to_owned(),
                        values: vec![
                            t("menu.choice.off").to_owned(),
                            t("menu.choice.on").to_owned(),
                        ],
                        control: Control::Switch(on),
                        dim: false,
                        pending,
                    }
                }
                Item::Text => Line::Row {
                    label: t("look.text.label").to_owned(),
                    value: t(text_size(s).1).to_owned(),
                    values: TEXTS.iter().map(|x| t(x.1).to_owned()).collect(),
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::Heap => {
                    let read = super::extra::heap();
                    let pending = super::extra::asked().is_some_and(|a| Some(Some(a)) != read);
                    pending_any |= pending;
                    let shown = super::extra::asked().map(Some).or(read);
                    Line::Row {
                        label: t("look.heap.label").to_owned(),
                        value: shown.map_or_else(|| t("look.heap.unknown").to_owned(), heap_name),
                        values: super::extra::HEAPS
                            .iter()
                            .map(|&mb| heap_name(Some(mb)))
                            .collect(),
                        control: Control::Choice,
                        dim: read.is_none(),
                        pending,
                    }
                }
                Item::Start(i) => {
                    let o = &super::extra::STARTS[i];
                    let at = super::extra::current(s, i);
                    let fixed = super::extra::fixed(i);
                    let values: Vec<String> = o
                        .values
                        .iter()
                        .map(|v| super::extra::name(v.1).to_owned())
                        .collect();
                    let off_on = o.values.len() == 2
                        && o.values.iter().all(|v| v.1.starts_with("menu.choice.o"));
                    Line::Row {
                        label: t(&format!("look.start.{}.label", o.key)).to_owned(),
                        value: values[at].clone(),
                        control: if off_on {
                            Control::Switch(o.values[at].0 == "1")
                        } else {
                            Control::Choice
                        },
                        values,
                        dim: fixed,
                        pending: false,
                    }
                }
                Item::See => Line::Row {
                    label: t("look.see.label").to_owned(),
                    value: format!("{} %", menu::see(s)),
                    values: menu::SEES.iter().map(|v| format!("{v} %")).collect(),
                    control: Control::Choice,
                    dim: false,
                    pending: false,
                },
                Item::Console => {
                    let chosen = menu::series_s(s);
                    let running = crate::console::current() == crate::console::Console::SeriesS;
                    let pending = !menu::console_fixed() && chosen != running;
                    pending_any |= pending;
                    Line::Row {
                        label: t("look.console.label").to_owned(),
                        value: console_words[usize::from(chosen)].clone(),
                        values: console_words.to_vec(),
                        control: Control::Choice,
                        dim: menu::console_fixed(),
                        pending,
                    }
                }
                Item::Opt(o) => {
                    let opt = &s.opts[o];
                    let label = menu::setting_label(opt.def).to_owned();
                    match &opt.env {
                        Some((text, _)) => Line::Row {
                            label,
                            value: text.clone(),
                            values: vec![text.clone()],
                            control: Control::Choice,
                            dim: true,
                            pending: false,
                        },
                        None => {
                            let values: Vec<String> = std::iter::once(opt.display_text(None))
                                .chain(
                                    (0..opt.def.choices.len()).map(|i| opt.display_text(Some(i))),
                                )
                                .collect();
                            let texts: Vec<&str> = opt.def.choices.iter().map(|c| c.text).collect();
                            let control = match opt.wanted {
                                Some(i) if texts == ["off", "on"] => Control::Switch(i == 1),
                                _ => Control::Choice,
                            };
                            let pending = opt.wanted != opt.running
                                && matches!(opt.when(s.live), When::Start(_));
                            pending_any |= pending;
                            let values: Vec<String> = values
                                .into_iter()
                                .enumerate()
                                .map(|(j, v)| with_size(s, opt, j.checked_sub(1), v))
                                .collect();
                            let value = with_size(s, opt, opt.wanted, opt.display_text(opt.wanted));
                            // The rows of the design: its words, the pills without the "default" one (the pill lit is what the option is now).
                            let (label, value, values) = match design_label(opt.def.key) {
                                Some(own) => {
                                    let raw: Vec<String> = (0..opt.def.choices.len())
                                        .map(|i| opt.display_text(Some(i)))
                                        .collect();
                                    let at = opt.wanted.or_else(|| {
                                        let d = opt.display_text(None).to_lowercase();
                                        let d = d
                                            .split_once('(')
                                            .map_or(d.as_str(), |x| x.1)
                                            .trim_end_matches(')')
                                            .trim()
                                            .to_owned();
                                        raw.iter().position(|r| r.to_lowercase() == d)
                                    });
                                    let shown: Vec<String> = std::iter::once(String::new())
                                        .chain(raw.iter().map(|r| pretty(r)))
                                        .collect();
                                    let value = shown[at.map_or(1, |i| i + 1)].clone();
                                    (own.to_owned(), value, shown)
                                }
                                None => (label, value, values),
                            };
                            Line::Row {
                                label,
                                value,
                                values,
                                control,
                                dim: unused(s, opt),
                                pending,
                            }
                        }
                    }
                }
            });
        }
    }
    let (help_title, help_text, options, mut notes) = match list.get(at) {
        Some(Item::Style) => (
            t("look.menu_style.label").to_owned(),
            t("look.menu_style.about").to_owned(),
            vec![
                (style_words[0].clone(), !menu::classic(s)),
                (style_words[1].clone(), menu::classic(s)),
            ],
            Vec::new(),
        ),
        Some(Item::Export) => (
            t("look.share.export.label").to_owned(),
            vicecity_core::i18n::format("look.share.export.about", &[&super::share::FILE_NAME]),
            Vec::new(),
            vec![t("look.share.effect").to_owned()],
        ),
        Some(Item::Import) => (
            t("look.share.import.label").to_owned(),
            t("look.share.import.about").to_owned(),
            Vec::new(),
            vec![t("look.share.effect").to_owned()],
        ),
        Some(Item::ViceCitySave) => (
            t("look.share.vicecity.save.label").to_owned(),
            t("look.share.vicecity.save.about").to_owned(),
            Vec::new(),
            Vec::new(),
        ),
        Some(Item::ViceCityLoad) => (
            t("look.share.vicecity.load.label").to_owned(),
            t("look.share.vicecity.load.about").to_owned(),
            Vec::new(),
            vec![t("look.share.effect").to_owned()],
        ),
        Some(Item::OverridesSave) => (
            t("look.share.overrides.save.label").to_owned(),
            t("look.share.overrides.save.about").to_owned(),
            Vec::new(),
            Vec::new(),
        ),
        Some(Item::OverridesLoad) => (
            t("look.share.overrides.load.label").to_owned(),
            t("look.share.overrides.load.about").to_owned(),
            Vec::new(),
            Vec::new(),
        ),
        Some(Item::Restart) => (
            t("look.restart.label").to_owned(),
            t("look.restart.about").to_owned(),
            Vec::new(),
            Vec::new(),
        ),
        Some(Item::KeyboardDriving) => (
            t("controls.keyboard_driving.label").to_owned(),
            t("controls.about.keyboard_driving").to_owned(),
            vec![
                (
                    t("menu.choice.off").to_owned(),
                    !mouse::keyboard_driving_wanted(),
                ),
                (
                    t("menu.choice.on").to_owned(),
                    mouse::keyboard_driving_wanted(),
                ),
            ],
            Vec::new(),
        ),
        Some(Item::Text) => (
            t("look.text.label").to_owned(),
            t("look.text.about").to_owned(),
            TEXTS
                .iter()
                .map(|x| (t(x.1).to_owned(), x.0 == text_size(s).0))
                .collect(),
            Vec::new(),
        ),
        Some(Item::Heap) => {
            let read = super::extra::heap();
            let mut notes = vec![t("look.heap.admin").to_owned()];
            if read.is_none() {
                notes.push(t("look.heap.unknown").to_owned());
            }
            if let Some(a) = super::extra::asked() {
                notes.push(format!(
                    "\t{}",
                    vicecity_core::i18n::format("look.heap.asked", &[&heap_name(Some(a))])
                ));
            }
            (
                t("look.heap.label").to_owned(),
                t("look.heap.about").to_owned(),
                super::extra::HEAPS
                    .iter()
                    .map(|&mb| (heap_name(Some(mb)), read == Some(Some(mb))))
                    .collect(),
                notes,
            )
        }
        Some(&Item::Start(i)) => {
            let o = &super::extra::STARTS[i];
            let at = super::extra::current(s, i);
            let mut notes = if matches!(
                o.key,
                "display_mode"
                    | "graphics_preset"
                    | "ds_trigger_strength"
                    | "ds_lightbar"
                    | "haptics_gain"
            ) || o.key.starts_with("panel_")
                || (o.key == "ds_haptics" && crate::modules::gameinput::dualsense_haptics_live())
            {
                Vec::new()
            } else {
                vec![t("look.console.next").to_owned()]
            };
            if super::extra::fixed(i) {
                notes.push(vicecity_core::i18n::format(
                    "look.start.fixed_by",
                    &[&o.first.unwrap_or("")],
                ));
            }
            (
                t(&format!("look.start.{}.label", o.key)).to_owned(),
                t(&format!("look.start.{}.about", o.key)).to_owned(),
                o.values
                    .iter()
                    .enumerate()
                    .map(|(j, v)| (super::extra::name(v.1).to_owned(), j == at))
                    .collect(),
                notes,
            )
        }
        Some(Item::See) => (
            t("look.see.label").to_owned(),
            t("look.see.about").to_owned(),
            menu::SEES
                .iter()
                .map(|&v| (format!("{v} %"), v == menu::see(s)))
                .collect(),
            Vec::new(),
        ),
        Some(Item::Console) => {
            let chosen = menu::series_s(s);
            let running = crate::console::current() == crate::console::Console::SeriesS;
            let mut notes = vec![t("look.console.next").to_owned()];
            if menu::console_fixed() {
                notes.push(t("look.console.cli").to_owned());
            }
            notes.push(format!(
                "\t{}",
                vicecity_core::i18n::format("menu.status.this_run", &[&console_name(running)])
            ));
            (
                t("look.console.label").to_owned(),
                t("look.console.about").to_owned(),
                vec![
                    (console_words[0].clone(), !chosen),
                    (console_words[1].clone(), chosen),
                ],
                notes,
            )
        }
        Some(&Item::Opt(o)) => {
            let opt = &s.opts[o];
            // The default named for whose it is: the game's or the layer's.
            let layer = opt.def.target.layer_default().is_some();
            let short = vicecity_core::i18n::text(if layer {
                "menu.value.default"
            } else {
                "menu.value.title"
            });
            let shown = opt.display_text(None);
            let whose = t(if layer {
                "look.default.layer_name"
            } else {
                "look.default.title_name"
            });
            // "Default (ViceCity): DLSS ...", the value known after a colon.
            let detail = shown
                .strip_prefix(short)
                .map(str::trim)
                .and_then(|d| d.strip_prefix('('))
                .and_then(|d| d.strip_suffix(')'));
            let default_text = match detail {
                Some(d) if !d.is_empty() => format!("{whose}: {d}"),
                _ => whose.to_owned(),
            };
            let mut options = vec![(with_size(s, opt, None, default_text), opt.wanted.is_none())];
            options.extend((0..opt.def.choices.len()).map(|i| {
                (
                    with_size(s, opt, Some(i), opt.display_text(Some(i))),
                    opt.wanted == Some(i),
                )
            }));
            let mut notes = Vec::new();
            if matches!(opt.def.key, "scaling_mode" | "upscaler_mode") {
                let (w, h) = output_size(s);
                notes.push(vicecity_core::i18n::format(
                    "look.res.output",
                    &[&format!("{w} × {h}")],
                ));
                if unused(s, opt) {
                    notes.push(
                        t(if opt.def.key == "scaling_mode" {
                            "look.res.unused_upscaler"
                        } else {
                            "look.res.needs_upscaler"
                        })
                        .to_owned(),
                    );
                }
            }
            match (&opt.env, opt.def.env) {
                (Some((text, _)), Some(var)) => notes.push(vicecity_core::i18n::format(
                    "menu.effect.env",
                    &[&var, text],
                )),
                _ => {
                    let when = opt.when(s.live);
                    let soon = matches!(when, When::Now | When::Reset);
                    let running = if opt.wanted != opt.running && !soon {
                        vicecity_core::i18n::format(
                            "menu.status.this_run",
                            &[&opt.display_text(opt.running)],
                        )
                    } else {
                        super::ours_status(opt.def.target)
                    };
                    // A line after a tab: plain help under the pink note, in white.
                    notes.push(format!("{}\t{running}", super::file::when_localized(when)));
                }
            }
            if opt.env.is_none() {
                // What the first value, the default, is.
                let key = if opt.def.target.layer_default().is_some() {
                    "look.default.layer"
                } else {
                    "look.default.title"
                };
                notes.push(format!("	{}", t(key)));
            }
            if s.manager.is_none() && opt.def.target.in_block() {
                notes.push(t("menu.status.no_hooks").to_owned());
            }
            (
                menu::setting_label(opt.def).to_owned(),
                menu::setting_about(opt.def).to_owned(),
                options,
                notes,
            )
        }
        None => (String::new(), String::new(), Vec::new(), Vec::new()),
    };
    if tabs[tab]
        .sections
        .iter()
        .any(|s| s.title == "look.section.untested")
    {
        notes.push(format!("\t{}", t("menu.page_about.untested")));
    }
    let foot_note = match &s.menu.note {
        // (The Controls tab shows its notes in its own card.)
        Some(_) if controls::is_tab(tabs[tab].name) => None,
        Some(note) => Some(note.clone()),
        None if pending_any => Some(t("look.pending_restart").to_owned()),
        None => None,
    };
    View {
        chinese,
        title: t("look.title").to_owned(),
        tabs: tabs.iter().map(|t_| upper(t(t_.name), chinese)).collect(),
        tab,
        lines,
        picked,
        help_title: upper(&help_title, chinese),
        help_text,
        options,
        choosing: s.menu.look.choosing,
        notes,
        foot_note,
        pad: s.menu.look.pad,
        ask_reset: s.menu.look.ask_reset,
        see: menu::see(s),
        text: text_size(s).2,
        controls: controls::is_tab(tabs[tab].name).then(|| controls::view(s)),
        words: Words {
            options: t("look.options").to_owned(),
            buttons: [
                (upper(t("look.foot.reset_all"), chinese), 'Y'),
                (upper(t("look.foot.reset_default"), chinese), 'X'),
                (upper(t("look.foot.switch_tab"), chinese), 'T'),
                (upper(t("look.foot.select"), chinese), 'A'),
                (upper(t("look.foot.back"), chinese), 'B'),
            ],
            reset_title: upper(t("look.reset.title"), chinese),
            reset_text: t("look.reset.text").to_owned(),
            yes: upper(t("look.reset.yes"), chinese),
            no: upper(t("look.reset.no"), chinese),
        },
    }
}

fn opt_of<'a>(s: &'a State, key: &str) -> Option<&'a super::Opt> {
    s.opts.iter().find(|o| o.def.key == key)
}

/// The value an option has in the file (the environment's first), if any.
fn value_of(opt: &super::Opt) -> Option<f64> {
    match &opt.env {
        Some((_, v)) => Some(*v),
        None => opt.wanted.map(|i| opt.def.choices[i].value),
    }
}

/// The output size chosen (at the next start), else the console's default.
fn output_size(s: &State) -> (u32, u32) {
    match opt_of(s, "resolution").and_then(value_of) {
        Some(v) => vicecity_game::settings::size_of(v),
        None if crate::console::current() == crate::console::Console::SeriesS => (1920, 1080),
        None => (3840, 2160),
    }
}

/// Whether DLSS or FSR upscales (the default is the layer's DLSS or FSR).
fn upscaler_on(s: &State) -> bool {
    opt_of(s, "upscaler")
        .and_then(value_of)
        .is_none_or(|v| v != 0.0)
}

/// Whether the option does nothing as the others stand.
fn unused(s: &State, opt: &super::Opt) -> bool {
    match opt.def.key {
        "scaling_mode" => upscaler_on(s),
        "upscaler_mode" => !upscaler_on(s),
        _ => false,
    }
}

/// The render size of a value of the render scale or of the upscaler's mode,
/// after its name: "2/3 · 1280 × 720".
fn with_size(s: &State, opt: &super::Opt, pick: Option<usize>, text: String) -> String {
    let (w, h) = output_size(s);
    let size = match opt.def.key {
        "scaling_mode" => {
            let i = match pick {
                Some(i) => Some(i),
                None => opt.title.map(|v| v as usize),
            };
            i.and_then(|i| opt.def.choices.get(i)).and_then(|c| {
                let (a, b) = c.text.split_once('/')?;
                let (a, b): (f64, f64) = (a.parse().ok()?, b.parse().ok()?);
                Some((
                    (w as f64 * a / b).round() as u32,
                    (h as f64 * a / b).round() as u32,
                ))
            })
        }
        "upscaler_mode" => {
            let r = match &opt.env {
                Some((_, v)) => *v,
                None => pick.map_or(0.5, |i| opt.def.choices[i].value),
            };
            let side = |x: u32| (((x as f64 * r) / 16.0).round() as u32 * 16).max(16);
            Some((side(w), side(h)))
        }
        _ => None,
    };
    match size {
        Some((a, b)) => format!("{text} · {a} × {b}"),
        None => text,
    }
}

/// The output's size as the last present gave it (0: not yet known).
static OUTPUT_SIZE: std::sync::Mutex<(u32, u32)> = std::sync::Mutex::new((0, 0));
/// The newest view waiting to be painted, and the worker that paints it.
static WORK: std::sync::Mutex<Option<View>> = std::sync::Mutex::new(None);
static WORK_WAKE: std::sync::Condvar = std::sync::Condvar::new();
static WORKER: std::sync::Once = std::sync::Once::new();
/// Bumped when the screen closes: a picture painted for an earlier opening is not shown.
static OPENING: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

/// The screen was closed: nothing waiting is painted or shown any more.
pub(super) fn cancel() {
    OPENING.fetch_add(1, std::sync::atomic::Ordering::AcqRel);
    *WORK.lock().unwrap_or_else(|e| e.into_inner()) = None;
}

/// Paints the views handed to it, one at a time, newest first, OFF the game's frame thread (a repaint takes 50 to 90 ms: done at the present
/// it was a visible hitch at every click or hover), and gives each finished picture to the overlay, which then only copies it.
fn worker() {
    use std::sync::atomic::Ordering;
    loop {
        let (v, opening) = {
            let mut held = WORK.lock().unwrap_or_else(|e| e.into_inner());
            loop {
                if let Some(v) = held.take() {
                    break (v, OPENING.load(Ordering::Acquire));
                }
                held = WORK_WAKE.wait(held).unwrap_or_else(|e| e.into_inner());
            }
        };
        let (w, h) = *OUTPUT_SIZE.lock().unwrap_or_else(|e| e.into_inner());
        let Some((pw, ph, px)) = paint(&v, w, h) else {
            continue;
        };
        if OPENING.load(Ordering::Acquire) != opening {
            continue;
        }
        let done = Arc::new(px);
        vicecity_gpu::overlay::show_painted(Arc::new(move |w, h| {
            *OUTPUT_SIZE.lock().unwrap_or_else(|e| e.into_inner()) = (w, h);
            if (w, h) == (pw, ph) {
                Some((pw, ph, done.as_ref().clone()))
            } else {
                // (the output changed size since: paint for it here, once)
                paint(&v, w, h)
            }
        }));
    }
}

/// Shows the menu as it stands in the new look, from the next present on.
/// False if it cannot be (the caller shows the classic panel).
pub(super) fn show(s: &State) -> bool {
    if s.opts.is_empty() {
        return false;
    }
    let v = view(s);
    let known = *OUTPUT_SIZE.lock().unwrap_or_else(|e| e.into_inner());
    if known.0 == 0 {
        // The first picture of an opening, before the output's size is known: painted at the present (as before), which also tells the size.
        // A first painting here, small, tells whether GDI paints at all.
        if paint(&v, 320, 180).is_none() {
            return false;
        }
        vicecity_gpu::overlay::show_painted(Arc::new(move |w, h| {
            *OUTPUT_SIZE.lock().unwrap_or_else(|e| e.into_inner()) = (w, h);
            paint(&v, w, h)
        }));
        return true;
    }
    WORKER.call_once(|| {
        let _ = std::thread::Builder::new()
            .name("menu-painter".to_owned())
            .spawn(worker);
    });
    *WORK.lock().unwrap_or_else(|e| e.into_inner()) = Some(v);
    WORK_WAKE.notify_one();
    true
}
// ---------------------------------------------------------------- painting

type Rgb = (u8, u8, u8);

const PANEL: Rgb = (12, 12, 12);
const CARD: Rgb = (30, 30, 30);
const EDGE: Rgb = (66, 66, 66);
const YELLOW: Rgb = (252, 175, 23);
const YELLOW_DIM: Rgb = (150, 105, 14);
const ON_YELLOW: Rgb = (12, 12, 12);
const TEXT: Rgb = (240, 240, 240);
const DIM: Rgb = (150, 150, 150);
const WARN: Rgb = (236, 104, 52);

const HEAD_FACE: &str = "Segoe UI Semibold";
const BODY_FACE: &str = "Segoe UI";
const CHINESE_FACE: &str = "Microsoft YaHei UI";

#[repr(C)]
struct BitmapInfoHeader {
    size: u32,
    width: i32,
    height: i32,
    planes: u16,
    bit_count: u16,
    compression: u32,
    size_image: u32,
    x_pels_per_meter: i32,
    y_pels_per_meter: i32,
    clr_used: u32,
    clr_important: u32,
}

#[repr(C)]
struct BitmapInfo {
    header: BitmapInfoHeader,
    colors: [u32; 1],
}

#[repr(C)]
struct GdiSize {
    cx: i32,
    cy: i32,
}

#[link(name = "gdi32")]
unsafe extern "system" {
    fn CreateCompatibleDC(hdc: *mut c_void) -> *mut c_void;
    fn DeleteDC(hdc: *mut c_void) -> i32;
    fn CreateDIBSection(
        hdc: *mut c_void,
        info: *const BitmapInfo,
        usage: u32,
        bits: *mut *mut c_void,
        section: *mut c_void,
        offset: u32,
    ) -> *mut c_void;
    fn SelectObject(hdc: *mut c_void, object: *mut c_void) -> *mut c_void;
    fn DeleteObject(object: *mut c_void) -> i32;
    #[allow(clippy::too_many_arguments)]
    fn CreateFontW(
        height: i32,
        width: i32,
        escapement: i32,
        orientation: i32,
        weight: i32,
        italic: u32,
        underline: u32,
        strikeout: u32,
        charset: u32,
        out_precision: u32,
        clip_precision: u32,
        quality: u32,
        pitch_and_family: u32,
        face: *const u16,
    ) -> *mut c_void;
    fn SetBkMode(hdc: *mut c_void, mode: i32) -> i32;
    fn SetTextColor(hdc: *mut c_void, color: u32) -> u32;
    fn TextOutW(hdc: *mut c_void, x: i32, y: i32, text: *const u16, count: i32) -> i32;
    fn GetTextExtentPoint32W(
        hdc: *mut c_void,
        text: *const u16,
        count: i32,
        size: *mut GdiSize,
    ) -> i32;
    fn GdiFlush() -> i32;
}

const TRANSPARENT: i32 = 1;
const ANTIALIASED_QUALITY: u32 = 4;
const DEFAULT_CHARSET: u32 = 1;

type Font = (&'static str, u32, i32);

/// A DIB section to paint on: shapes into its pixels, text with GDI as it
/// comes (GDI leaves the alpha byte of the pixels it touched at 0, which
/// [`Canvas::finish`] makes solid).
struct Canvas {
    dc: *mut c_void,
    bitmap: *mut c_void,
    old: *mut c_void,
    bits: *mut u8,
    w: i32,
    h: i32,
    fonts: HashMap<Font, *mut c_void>,
    chinese: bool,
}

impl Canvas {
    fn new(w: u32, h: u32, chinese: bool) -> Option<Canvas> {
        let info = BitmapInfo {
            header: BitmapInfoHeader {
                size: size_of::<BitmapInfoHeader>() as u32,
                width: w as i32,
                height: -(h as i32),
                planes: 1,
                bit_count: 32,
                compression: 0,
                size_image: 0,
                x_pels_per_meter: 0,
                y_pels_per_meter: 0,
                clr_used: 0,
                clr_important: 0,
            },
            colors: [0],
        };
        // SAFETY: a DC and a DIB section of our own, released in `drop`.
        unsafe {
            let dc = CreateCompatibleDC(std::ptr::null_mut());
            if dc.is_null() {
                return None;
            }
            let mut bits: *mut c_void = std::ptr::null_mut();
            let bitmap = CreateDIBSection(dc, &info, 0, &mut bits, std::ptr::null_mut(), 0);
            if bitmap.is_null() || bits.is_null() {
                DeleteDC(dc);
                return None;
            }
            let old = SelectObject(dc, bitmap);
            SetBkMode(dc, TRANSPARENT);
            Some(Canvas {
                dc,
                bitmap,
                old,
                bits: bits.cast(),
                w: w as i32,
                h: h as i32,
                fonts: HashMap::new(),
                chinese,
            })
        }
    }

    fn px(&mut self) -> &mut [u8] {
        // SAFETY: the DIB section's pixels, 4 bytes each, ours while the canvas lives; GDI's
        // drawing so far is finished first.
        unsafe {
            GdiFlush();
            std::slice::from_raw_parts_mut(self.bits, (self.w * self.h * 4) as usize)
        }
    }

    fn font(&mut self, (face, px, weight): Font) -> *mut c_void {
        let face = if self.chinese { CHINESE_FACE } else { face };
        *self.fonts.entry((face, px, weight)).or_insert_with(|| {
            let name: Vec<u16> = face.encode_utf16().chain([0]).collect();
            // SAFETY: a font of our own, deleted in `drop`.
            unsafe {
                CreateFontW(
                    -(px as i32),
                    0,
                    0,
                    0,
                    weight,
                    0,
                    0,
                    0,
                    DEFAULT_CHARSET,
                    0,
                    0,
                    ANTIALIASED_QUALITY,
                    0,
                    name.as_ptr(),
                )
            }
        })
    }

    fn width(&mut self, text: &str, font: Font) -> f32 {
        let f = self.font(font);
        let wide: Vec<u16> = text.encode_utf16().collect();
        let mut size = GdiSize { cx: 0, cy: 0 };
        // SAFETY: our DC and font; the text and size are ours.
        unsafe {
            SelectObject(self.dc, f);
            GetTextExtentPoint32W(self.dc, wide.as_ptr(), wide.len() as i32, &mut size);
        }
        size.cx as f32
    }

    /// Text at `x` with its middle at `mid`.
    fn text(&mut self, x: f32, mid: f32, text: &str, font: Font, (r, g, b): Rgb) {
        let f = self.font(font);
        let wide: Vec<u16> = text.encode_utf16().collect();
        let top = mid - font.1 as f32 * if font.0 == BODY_FACE { 0.70 } else { 0.62 };
        // SAFETY: our DC and font; the text is ours.
        unsafe {
            SelectObject(self.dc, f);
            SetTextColor(
                self.dc,
                u32::from(r) | u32::from(g) << 8 | u32::from(b) << 16,
            );
            TextOutW(
                self.dc,
                x.round() as i32,
                top.round() as i32,
                wide.as_ptr(),
                wide.len() as i32,
            );
        }
    }

    /// `text` cut with "…" to fit `room`.
    fn fitted(&mut self, text: &str, font: Font, room: f32) -> String {
        if self.width(text, font) <= room {
            return text.to_owned();
        }
        let chars: Vec<char> = text.chars().collect();
        for n in (0..chars.len()).rev() {
            let cut = chars[..n].iter().collect::<String>().trim_end().to_owned() + "…";
            if self.width(&cut, font) <= room {
                return cut;
            }
        }
        String::new()
    }

    /// `text` broken into lines no wider than `room`.
    fn wrap(&mut self, text: &str, font: Font, room: f32) -> Vec<String> {
        let mut lines = Vec::new();
        let mut line = String::new();
        let cjk = text.chars().any(|c| vicecity_core::i18n::char_width(c) > 1);
        let pieces: Vec<String> = if cjk {
            text.chars().map(String::from).collect()
        } else {
            text.split_whitespace().map(|w| format!("{w} ")).collect()
        };
        for p in pieces {
            let next = format!("{line}{p}");
            if !line.is_empty() && self.width(next.trim_end(), font) > room {
                lines.push(line.trim_end().to_owned());
                line = p;
            } else {
                line = next;
            }
        }
        if !line.trim().is_empty() {
            lines.push(line.trim_end().to_owned());
        }
        lines
    }

    /// `rgb` over pixel `(x, y)` by `a`; `solid`: the pixel becomes as solid as that much of it.
    fn put(px: &mut [u8], w: i32, h: i32, x: i32, y: i32, (r, g, b): Rgb, a: f32, solid: bool) {
        if x < 0 || y < 0 || x >= w || y >= h || a <= 0.0 {
            return;
        }
        let a = a.min(1.0);
        let i = (y * w + x) as usize * 4;
        let p = &mut px[i..i + 4];
        p[0] = mix(p[0], b, a);
        p[1] = mix(p[1], g, a);
        p[2] = mix(p[2], r, a);
        if solid {
            let old = if p[3] == 0 { 255.0 } else { f32::from(p[3]) };
            p[3] = (old + (255.0 - old) * a).round().clamp(1.0, 255.0) as u8;
        }
    }

    fn rect(&mut self, x0: f32, y0: f32, x1: f32, y1: f32, rgb: Rgb, a: f32, solid: bool) {
        let (w, h) = (self.w, self.h);
        let px = self.px();
        for y in (y0.floor() as i32).max(0)..(y1.ceil() as i32).min(h) {
            let cy = (y1.min(y as f32 + 1.0) - y0.max(y as f32)).clamp(0.0, 1.0);
            for x in (x0.floor() as i32).max(0)..(x1.ceil() as i32).min(w) {
                let cx = (x1.min(x as f32 + 1.0) - x0.max(x as f32)).clamp(0.0, 1.0);
                Self::put(px, w, h, x, y, rgb, a * cx * cy, solid);
            }
        }
    }

    /// A shape by its signed distance (negative inside) over its box, smoothed at the edge.
    fn shape(
        &mut self,
        (x0, y0, x1, y1): (f32, f32, f32, f32),
        rgb: Rgb,
        a: f32,
        solid: bool,
        d: impl Fn(f32, f32) -> f32,
    ) {
        let (w, h) = (self.w, self.h);
        let px = self.px();
        for y in (y0.floor() as i32 - 1).max(0)..(y1.ceil() as i32 + 1).min(h) {
            for x in (x0.floor() as i32 - 1).max(0)..(x1.ceil() as i32 + 1).min(w) {
                let cover = (0.5 - d(x as f32 + 0.5, y as f32 + 0.5)).clamp(0.0, 1.0);
                if cover > 0.0 {
                    Self::put(px, w, h, x, y, rgb, a * cover, solid);
                }
            }
        }
    }

    fn disc(&mut self, cx: f32, cy: f32, r: f32, rgb: Rgb) {
        self.shape(
            (cx - r, cy - r, cx + r, cy + r),
            rgb,
            1.0,
            true,
            |px, py| ((px - cx).powi(2) + (py - cy).powi(2)).sqrt() - r,
        );
    }

    fn ring(&mut self, cx: f32, cy: f32, r: f32, t: f32, rgb: Rgb) {
        self.shape(
            (cx - r - t, cy - r - t, cx + r + t, cy + r + t),
            rgb,
            1.0,
            true,
            |px, py| (((px - cx).powi(2) + (py - cy).powi(2)).sqrt() - r).abs() - t / 2.0,
        );
    }

    fn line(&mut self, (ax, ay): (f32, f32), (bx, by): (f32, f32), t: f32, rgb: Rgb) {
        let (dx, dy) = (bx - ax, by - ay);
        let len2 = (dx * dx + dy * dy).max(1e-6);
        let r = t / 2.0;
        let b = (
            ax.min(bx) - r,
            ay.min(by) - r,
            ax.max(bx) + r,
            ay.max(by) + r,
        );
        self.shape(b, rgb, 1.0, true, |px, py| {
            let s = (((px - ax) * dx + (py - ay) * dy) / len2).clamp(0.0, 1.0);
            ((px - ax - s * dx).powi(2) + (py - ay - s * dy).powi(2)).sqrt() - r
        });
    }

    /// A chevron pointing left or right, its middle at `(x, y)`, `h` high.
    fn chevron(&mut self, x: f32, y: f32, h: f32, right: bool, rgb: Rgb) {
        let w = h * 0.45 * if right { 1.0 } else { -1.0 };
        let t = (h * 0.13).max(1.4);
        self.line((x - w / 2.0, y - h / 2.0), (x + w / 2.0, y), t, rgb);
        self.line((x + w / 2.0, y), (x - w / 2.0, y + h / 2.0), t, rgb);
    }

    /// The picture as RGBA: GDI's letters (alpha left at 0) made solid.
    fn finish(mut self) -> Vec<[u8; 4]> {
        self.px()
            .chunks_exact(4)
            .map(|p| [p[2], p[1], p[0], if p[3] == 0 { 255 } else { p[3] }])
            .collect()
    }
}

impl Drop for Canvas {
    fn drop(&mut self) {
        // SAFETY: objects created by `new` and `font`, deselected before deletion.
        unsafe {
            SelectObject(self.dc, self.old);
            for &f in self.fonts.values() {
                DeleteObject(f);
            }
            DeleteObject(self.bitmap);
            DeleteDC(self.dc);
        }
    }
}

fn mix(a: u8, b: u8, t: f32) -> u8 {
    (f32::from(a) + (f32::from(b) - f32::from(a)) * t)
        .round()
        .clamp(0.0, 255.0) as u8
}

/// The reference's measures scaled into the picture: `k` reference pixels to one, and the
/// 16:9 area's corner.
#[derive(Clone, Copy)]
struct Geo {
    k: f32,
    ox: f32,
    oy: f32,
    /// The text's own scale ([`TEXTS`]).
    text: f32,
}

impl Geo {
    fn x(&self, v: f32) -> f32 {
        self.ox + v * self.k
    }
    fn y(&self, v: f32) -> f32 {
        self.oy + v * self.k
    }
    fn s(&self, v: f32) -> f32 {
        v * self.k
    }
    fn px(&self, v: f32) -> u32 {
        (v * self.k * self.text).round().max(8.0) as u32
    }
}

/// The pointer over the picture: `u` and `v` from 0 to 1 across its width and height, `down` the
/// left button. The cursor follows the pointer to the row under it, a press does what the place
/// pressed means, a slider can be dragged. True if the picture is to be painted again.
pub(super) fn pointer(s: &mut State, u: f32, v: f32, down: bool) -> bool {
    let (areas, pw, ph, sliders) = {
        let held = HITS.lock().unwrap_or_else(|e| e.into_inner());
        match held.as_ref() {
            Some(h) => (h.areas.clone(), h.w as f32, h.h as f32, h.sliders.clone()),
            None => return false,
        }
    };
    let (x, y) = (u * pw, v * ph);
    let inside = |r: &(f32, f32, f32, f32)| x >= r.0 && x < r.2 && y >= r.1 && y < r.3;
    // The later areas are the more exact ones (a value over its row).
    let hit = areas.iter().rev().find(|(r, _)| inside(r)).map(|(_, h)| *h);
    let tabs = tabs(s);
    let n = tabs.len();
    s.menu.look.row.resize(n, 0);
    s.menu.look.tab = s.menu.look.tab.min(n - 1);
    let tab = s.menu.look.tab;
    let list = rows(&tabs[tab]);
    let first = s.menu.look.pointer.is_none();
    let moved = s
        .menu
        .look
        .pointer
        .is_none_or(|p| (p.0 - u).abs() > 0.0004 || (p.1 - v).abs() > 0.0004);
    s.menu.look.pointer = Some((u, v));
    // (A button already down as the menu opened is not a click.)
    let pressed = down && !s.menu.look.was_down && !first;
    s.menu.look.was_down = down;
    if !down {
        s.menu.look.slider_row = None;
    }
    if moved || pressed {
        s.menu.look.pad = false;
    }
    let asking = s.menu.look.ask_reset;
    let mut changed = false;
    // The index a slider's row gets for a pointer at `x`.
    let slider_to = |s: &mut State, row: usize, x: f32| -> bool {
        let Some(&(_, x0, x1)) = sliders.iter().find(|t| t.0 == row) else {
            return false;
        };
        let Some((count, now)) = list.get(row).and_then(|i| values_of(s, i)) else {
            return false;
        };
        let frac = ((x - x0) / (x1 - x0).max(1.0)).clamp(0.0, 1.0);
        let to = (frac * (count.max(1) - 1) as f32).round() as usize;
        if to == now {
            return false;
        }
        set_to(s, list[row], to);
        true
    };
    // The cursor follows the pointer over a row.
    // The cursor follows the pointer over an action of the Controls tab.
    if moved
        && !asking
        && let Some(Hit::Value(r, _)) = hit
        && r >= controls::ROW_BIND
    {
        let to = if r >= controls::ROW_CARD {
            r - controls::ROW_CARD
        } else {
            r - controls::ROW_BIND
        };
        if s.menu.look.bind != to {
            s.menu.look.bind = to;
            changed = true;
        }
    }
    if moved
        && !asking
        && s.menu.look.choosing.is_none()
        && let Some(Hit::Row(r) | Hit::Value(r, _) | Hit::Step(r, _) | Hit::Slider(r)) = hit
        && r < list.len()
        && s.menu.look.row[tab] != r
    {
        s.menu.look.row[tab] = r;
        changed = true;
    }
    if pressed {
        match hit {
            Some(Hit::Yes) if asking => {
                act_on(s, CONFIRM);
                changed = true;
            }
            Some(Hit::No) if asking => {
                act_on(s, BACK);
                changed = true;
            }
            _ if asking => {}
            Some(Hit::Tab(i)) if i < n => {
                s.menu.look.tab = i;
                s.menu.look.choosing = None;
                changed = true;
            }
            Some(Hit::Done) => {
                menu::close(s);
                return false;
            }
            Some(Hit::Value(r, k)) if r >= controls::ROW_SUB => {
                controls::click(s, r, k);
                changed = true;
            }
            Some(Hit::Slider(controls::ROW_SENS)) => {
                s.menu.look.slider_row = Some(controls::ROW_SENS);
                controls::sens_to(s, x, &sliders);
                changed = true;
            }
            Some(Hit::Value(r, k)) if r < list.len() => {
                s.menu.look.row[tab] = r;
                s.menu.look.choosing = None;
                if values_of(s, &list[r]).is_some() {
                    set_to(s, list[r], k);
                } else {
                    act_on(s, CONFIRM);
                }
                changed = true;
            }
            Some(Hit::Step(r, forward)) if r < list.len() => {
                s.menu.look.row[tab] = r;
                s.menu.look.choosing = None;
                act_on(s, if forward { RIGHT } else { LEFT });
                changed = true;
            }
            Some(Hit::Slider(r)) if r < list.len() => {
                s.menu.look.row[tab] = r;
                s.menu.look.slider_row = Some(r);
                slider_to(s, r, x);
                changed = true;
            }
            Some(Hit::Row(r)) if r < list.len() => {
                s.menu.look.row[tab] = r;
                changed = true;
            }
            _ => {}
        }
    } else if down
        && moved
        && let Some(r) = s.menu.look.slider_row
        && (if r == controls::ROW_SENS {
            controls::sens_to(s, x, &sliders)
        } else {
            slider_to(s, r, x)
        })
    {
        changed = true;
    }
    changed
}
/// Where a click can land, in the picture's own pixels, and what it means. Made by [`paint`] with
/// the picture; the pointer ([`pointer`]) reads the last ones.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) enum Hit {
    Tab(usize),
    /// A row (its number among the rows, headings not counted).
    Row(usize),
    /// A value of a row: the row, the value.
    Value(usize, usize),
    /// A step of a row's value: false back, true on.
    Step(usize, bool),
    /// A point on a row's slider.
    Slider(usize),
    Done,
    Yes,
    No,
}

pub(super) struct Hits {
    pub(super) w: u32,
    pub(super) h: u32,
    pub(super) areas: Vec<((f32, f32, f32, f32), Hit)>,
    /// A slider's track: row and its left and right ends.
    pub(super) sliders: Vec<(usize, f32, f32)>,
}

static HITS: std::sync::Mutex<Option<Hits>> = std::sync::Mutex::new(None);

/// The painted picture's width over its height (16:9 until one is painted).
pub(super) fn picture_aspect() -> f32 {
    HITS.lock()
        .unwrap_or_else(|e| e.into_inner())
        .as_ref()
        .map_or(16.0 / 9.0, |h| h.w as f32 / h.h.max(1) as f32)
}

/// How dark the paused game is made behind the screen (of 255).
const DIM_ALPHA: u8 = 112;

impl Canvas {
    /// A rounded rectangle.
    fn rrect(&mut self, (x0, y0, x1, y1): (f32, f32, f32, f32), r: f32, rgb: Rgb, a: f32) {
        let (cx, cy) = ((x0 + x1) / 2.0, (y0 + y1) / 2.0);
        let (hw, hh) = ((x1 - x0) / 2.0, (y1 - y0) / 2.0);
        let r = r.min(hw).min(hh);
        self.shape((x0, y0, x1, y1), rgb, a, true, move |px, py| {
            let qx = (px - cx).abs() - (hw - r);
            let qy = (py - cy).abs() - (hh - r);
            qx.max(0.0).hypot(qy.max(0.0)) + qx.max(qy).min(0.0) - r
        });
    }

    /// The edge of a rounded rectangle, `t` thick.
    fn rring(&mut self, (x0, y0, x1, y1): (f32, f32, f32, f32), r: f32, t: f32, rgb: Rgb, a: f32) {
        let (cx, cy) = ((x0 + x1) / 2.0, (y0 + y1) / 2.0);
        let (hw, hh) = ((x1 - x0) / 2.0, (y1 - y0) / 2.0);
        let r = r.min(hw).min(hh);
        self.shape(
            (x0 - t, y0 - t, x1 + t, y1 + t),
            rgb,
            a,
            true,
            move |px, py| {
                let qx = (px - cx).abs() - (hw - r);
                let qy = (py - cy).abs() - (hh - r);
                (qx.max(0.0).hypot(qy.max(0.0)) + qx.max(qy).min(0.0) - r).abs() - t / 2.0
            },
        );
    }

    /// Text with its middle at `mid`, centred between `x0` and `x1`.
    fn text_centred(&mut self, x0: f32, x1: f32, mid: f32, text: &str, font: Font, rgb: Rgb) {
        let w = self.width(text, font);
        self.text((x0 + x1) / 2.0 - w / 2.0, mid, text, font, rgb);
    }
}

fn title_case(text: &str) -> String {
    let lower = text.to_lowercase();
    let mut chars = lower.chars();
    chars
        .next()
        .map(|f| f.to_uppercase().collect::<String>() + chars.as_str())
        .unwrap_or_default()
}

/// A button's word and its key at the foot, ending at `right`. Where it begins.
#[allow(clippy::too_many_arguments)]
fn foot_button(
    c: &mut Canvas,
    geo: Geo,
    right: f32,
    mid: f32,
    word: &str,
    key: char,
    pad: bool,
    px: u32,
) -> f32 {
    let r = geo.s(15.0) * geo.text;
    let gap = geo.s(10.0) * geo.text;
    let key_font = (HEAD_FACE, geo.px(15.0), 600);
    let boxed = |c: &mut Canvas, k: &str| {
        let kw = c.width(k, key_font);
        let key_w = kw + geo.s(20.0);
        c.rring(
            (right - key_w, mid - r, right, mid + r),
            r,
            geo.s(1.6).max(1.0),
            DIM,
            1.0,
        );
        c.text(right - key_w + geo.s(10.0), mid, k, key_font, TEXT);
        key_w
    };
    let key_w = if key == 'T' {
        boxed(c, if pad { "LB / RB" } else { "Q / E" })
    } else if pad {
        let cx = right - r;
        c.ring(cx, mid, r - geo.s(1.0), geo.s(1.8), DIM);
        let k = key.to_string();
        let kf = (HEAD_FACE, geo.px(17.0), 600);
        let kw = c.width(&k, kf);
        c.text(cx - kw / 2.0, mid, &k, kf, TEXT);
        2.0 * r
    } else {
        boxed(
            c,
            match key {
                'A' => "ENTER",
                'X' => "SPACE",
                'Y' => "F",
                _ => "BKSP",
            },
        )
    };
    let font = (BODY_FACE, px, 400);
    let ww = c.width(word, font);
    let x = right - key_w - gap - ww;
    c.text(x, mid, word, font, DIM);
    x
}

/// A row's value as pills: one per value, the one it has in yellow. Where the pills end, or none
/// if they do not fit `room`.
#[allow(clippy::too_many_arguments)]
fn segments(
    c: &mut Canvas,
    geo: Geo,
    hits: &mut Vec<((f32, f32, f32, f32), Hit)>,
    row: usize,
    x: f32,
    mid: f32,
    room: f32,
    values: &[String],
    now: usize,
    dim: bool,
    choosing: Option<usize>,
) -> Option<f32> {
    let font = (BODY_FACE, geo.px(19.0), 400);
    let bold = (BODY_FACE, geo.px(19.0), 700);
    let pad = geo.s(24.0);
    let widths: Vec<f32> = values
        .iter()
        .enumerate()
        .map(|(i, v)| {
            if v.is_empty() {
                return 0.0;
            }
            (c.width(v, if i == now { bold } else { font }) + 2.0 * pad).max(geo.s(84.0))
        })
        .collect();
    let total: f32 = widths.iter().sum::<f32>() + geo.s(6.0);
    if total > room {
        return None;
    }
    let (h, inset) = (geo.s(44.0), geo.s(3.0));
    let (y0, y1) = (mid - h / 2.0, mid + h / 2.0);
    c.rrect((x, y0, x + total, y1), h / 2.0, CARD, 1.0);
    c.rring(
        (x, y0, x + total, y1),
        h / 2.0,
        geo.s(1.4).max(1.0),
        EDGE,
        1.0,
    );
    let mut at = x + inset;
    for (i, v) in values.iter().enumerate() {
        if v.is_empty() {
            continue;
        }
        let (a, b) = (at, at + widths[i]);
        let on = i == now;
        if on {
            c.rrect(
                (a, y0 + inset, b, y1 - inset),
                (h - 2.0 * inset) / 2.0,
                if dim { YELLOW_DIM } else { YELLOW },
                1.0,
            );
        }
        if choosing == Some(i) {
            c.rring(
                (a, y0 + inset, b, y1 - inset),
                (h - 2.0 * inset) / 2.0,
                geo.s(2.0),
                TEXT,
                1.0,
            );
        }
        c.text_centred(
            a,
            b,
            mid,
            v,
            if on { bold } else { font },
            if on {
                ON_YELLOW
            } else if dim {
                DIM
            } else {
                TEXT
            },
        );
        hits.push(((a, y0, b, y1), Hit::Value(row, i)));
        at = b;
    }
    Some(x + total)
}

/// A row's value as one pill with an arrow at each end: the value between, a click on an arrow
/// steps back or on.
#[allow(clippy::too_many_arguments)]
fn stepper(
    c: &mut Canvas,
    geo: Geo,
    hits: &mut Vec<((f32, f32, f32, f32), Hit)>,
    row: usize,
    x: f32,
    mid: f32,
    value: &str,
    dim: bool,
    steps: bool,
) -> f32 {
    let font = (BODY_FACE, geo.px(19.0), 600);
    let (w, h) = (geo.s(400.0), geo.s(44.0));
    let (y0, y1) = (mid - h / 2.0, mid + h / 2.0);
    c.rrect((x, y0, x + w, y1), h / 2.0, CARD, 1.0);
    c.rring(
        (x, y0, x + w, y1),
        h / 2.0,
        geo.s(1.4).max(1.0),
        if steps { EDGE } else { YELLOW_DIM },
        1.0,
    );
    let ink = if dim { DIM } else { TEXT };
    let shown = c.fitted(value, font, w - geo.s(110.0));
    c.text_centred(
        x,
        x + w,
        mid,
        &shown,
        font,
        if steps { ink } else { YELLOW },
    );
    if steps {
        let ch = geo.s(17.0);
        c.chevron(x + geo.s(30.0), mid, ch, false, YELLOW);
        c.chevron(x + w - geo.s(30.0), mid, ch, true, YELLOW);
        hits.push(((x, y0, x + w / 3.0, y1), Hit::Step(row, false)));
        hits.push(((x + w / 3.0, y0, x + w, y1), Hit::Step(row, true)));
    } else {
        hits.push(((x, y0, x + w, y1), Hit::Value(row, 0)));
    }
    x + w
}

/// A row's value as a slider: the track, the knob where the value is, the value at its end.
#[allow(clippy::too_many_arguments)]
fn slider(
    c: &mut Canvas,
    geo: Geo,
    hits: &mut Vec<((f32, f32, f32, f32), Hit)>,
    sliders: &mut Vec<(usize, f32, f32)>,
    row: usize,
    x: f32,
    mid: f32,
    value: &str,
    at: usize,
    count: usize,
    dim: bool,
) -> f32 {
    let font = (BODY_FACE, geo.px(19.0), 700);
    let (w, th) = (geo.s(420.0), geo.s(8.0));
    let frac = if count > 1 {
        at as f32 / (count - 1) as f32
    } else {
        0.0
    };
    c.rrect(
        (x, mid - th / 2.0, x + w, mid + th / 2.0),
        th / 2.0,
        CARD,
        1.0,
    );
    c.rrect(
        (x, mid - th / 2.0, x + w * frac, mid + th / 2.0),
        th / 2.0,
        if dim { YELLOW_DIM } else { YELLOW },
        1.0,
    );
    let r = geo.s(11.0);
    c.disc(x + w * frac, mid, r, TEXT);
    let end = x + w + geo.s(24.0);
    c.text(end, mid, value, font, if dim { DIM } else { TEXT });
    hits.push((
        (x - r, mid - geo.s(20.0), x + w + r, mid + geo.s(20.0)),
        Hit::Slider(row),
    ));
    sliders.push((row, x, x + w));
    end + geo.s(60.0)
}

/// The picture of `v` for an output `w` x `h`: the game dimmed, a black bar with the tabs at the
/// top, the panel hanging from it, the help beside the list.
fn paint(v: &View, w: u32, h: u32) -> Option<(u32, u32, Vec<[u8; 4]>)> {
    if w < 64 || h < 36 {
        return None;
    }
    let mut c = Canvas::new(w, h, v.chinese)?;
    let k = (w as f32 / 1920.0).min(h as f32 / 1080.0);
    let geo = Geo {
        k,
        ox: (w as f32 - 1920.0 * k) / 2.0,
        oy: (h as f32 - 1080.0 * k) / 2.0,
        text: v.text,
    };
    let mut hits: Vec<((f32, f32, f32, f32), Hit)> = Vec::new();
    let mut sliders: Vec<(usize, f32, f32)> = Vec::new();
    let right = |v: f32| w as f32 - geo.s(1920.0 - v);
    // The game, dimmed: it is paused behind the screen.
    for p in c.px().chunks_exact_mut(4) {
        p.copy_from_slice(&[0, 0, 0, DIM_ALPHA]);
    }
    let line_t = geo.s(1.5).max(1.0);
    let (bar_h, tab_font) = (geo.y(52.0).max(geo.s(52.0)), (HEAD_FACE, geo.px(19.0), 600));
    let title_font = (HEAD_FACE, geo.px(32.0), 700);
    let head_font = (HEAD_FACE, geo.px(26.0), 700);
    let label_font = (BODY_FACE, geo.px(22.0), 600);
    let help_font = (BODY_FACE, geo.px(17.0), 400);
    let help_strong = (BODY_FACE, geo.px(21.0), 700);
    let (px0, px1) = (geo.x(190.0), geo.x(1730.0));
    let (py0, py1) = (geo.y(16.0), geo.y(936.0));

    // The panel, hanging from the bar (the bar is drawn over its top edge).
    c.rrect((px0, py0, px1, py1), geo.s(28.0), PANEL, 1.0);
    c.rring((px0, py0, px1, py1), geo.s(28.0), line_t, EDGE, 1.0);
    c.text(
        geo.x(226.0),
        geo.y(100.0),
        &title_case(v.tabs.get(v.tab).map_or("", |s| s.as_str())),
        title_font,
        TEXT,
    );

    // The bar: the name at the left, the tabs in the middle, the pause mark at the right.
    c.rect(0.0, 0.0, w as f32, bar_h, (0, 0, 0), 1.0, true);
    c.rect(0.0, bar_h - line_t, w as f32, bar_h, EDGE, 1.0, true);
    c.text(
        geo.x(28.0).min(geo.s(40.0)),
        bar_h / 2.0,
        "VICECITY",
        (HEAD_FACE, geo.px(22.0), 700),
        YELLOW,
    );
    let names: Vec<String> = v.tabs.iter().map(|t| t.to_uppercase()).collect();
    let widths: Vec<f32> = names
        .iter()
        .map(|n| c.width(n, tab_font) + geo.s(44.0))
        .collect();
    let mut x = (w as f32 - widths.iter().sum::<f32>()) / 2.0;
    for (i, n) in names.iter().enumerate() {
        let (x0, x1) = (x, x + widths[i]);
        let on = i == v.tab;
        c.text_centred(
            x0,
            x1,
            bar_h / 2.0 - geo.s(1.0),
            n,
            tab_font,
            if on { YELLOW } else { TEXT },
        );
        if on {
            c.rect(
                x0 + geo.s(18.0),
                bar_h - geo.s(5.0),
                x1 - geo.s(18.0),
                bar_h - geo.s(1.0),
                YELLOW,
                1.0,
                true,
            );
        }
        hits.push(((x0, 0.0, x1, bar_h), Hit::Tab(i)));
        x = x1;
    }
    {
        let (by0, by1) = (geo.s(11.0), geo.s(41.0));
        let small = (HEAD_FACE, geo.px(15.0), 700);
        c.rrect(
            (right(1560.0), by0, right(1760.0), by1),
            geo.s(15.0),
            (34, 27, 8),
            1.0,
        );
        c.rring(
            (right(1560.0), by0, right(1760.0), by1),
            geo.s(15.0),
            line_t,
            YELLOW_DIM,
            1.0,
        );
        c.text_centred(
            right(1560.0),
            right(1760.0),
            (by0 + by1) / 2.0,
            "GAME PAUSED",
            small,
            YELLOW,
        );
        c.rrect(
            (right(1776.0), by0, right(1832.0), by1),
            geo.s(15.0),
            CARD,
            1.0,
        );
        c.rring(
            (right(1776.0), by0, right(1832.0), by1),
            geo.s(15.0),
            line_t,
            EDGE,
            1.0,
        );
        c.text_centred(
            right(1776.0),
            right(1832.0),
            (by0 + by1) / 2.0,
            "~",
            (HEAD_FACE, geo.px(18.0), 700),
            TEXT,
        );
    }

    // The list: headings 44 high (14 more before all but the first), rows 58; it scrolls.
    if let Some(ctl) = &v.controls {
        controls::paint(&mut c, geo, ctl, &mut hits, &mut sliders);
    } else {
        let (top, bottom): (f32, f32) = (170.0, 862.0);
        let mut ys: Vec<(f32, f32)> = Vec::with_capacity(v.lines.len());
        let mut y = top;
        for (i, l) in v.lines.iter().enumerate() {
            let hh = if matches!(l, Line::Heading(_)) {
                if i > 0 {
                    y += 14.0;
                }
                44.0
            } else {
                58.0
            };
            ys.push((y, y + hh));
            y += hh;
        }
        let content_end = y;
        let mut scroll: f32 = 0.0;
        if let Some(&(_, end)) = ys.get(v.picked) {
            let at = v.picked;
            let first = if at > 0 && matches!(v.lines[at - 1], Line::Heading(_)) {
                at - 1
            } else {
                at
            };
            if end > bottom {
                scroll = end - bottom;
            }
            if ys[first].0 - scroll < top {
                scroll = ys[first].0 - top;
            }
        }
        scroll = scroll.clamp(0.0, (content_end - bottom).max(0.0));
        let mut row_n = 0usize;
        for (i, (l, &(y0, y1))) in v.lines.iter().zip(&ys).enumerate() {
            let this = row_n;
            if matches!(l, Line::Row { .. }) {
                row_n += 1;
            }
            let (y0, y1) = (y0 - scroll, y1 - scroll);
            if y0 < top - 0.5 || y1 > bottom + 0.5 {
                continue;
            }
            let mid = geo.y((y0 + y1) / 2.0);
            match l {
                Line::Heading(title) => {
                    c.text(
                        geo.x(234.0),
                        geo.y(y0 + 30.0),
                        &title_case(title),
                        head_font,
                        YELLOW,
                    );
                }
                Line::Row {
                    label,
                    value,
                    values,
                    control: _,
                    dim,
                    pending,
                } => {
                    let picked = i == v.picked;
                    let (rx0, rx1) = (geo.x(226.0), geo.x(1290.0));
                    if picked {
                        c.rrect(
                            (rx0, geo.y(y0 + 3.0), rx1, geo.y(y1 - 3.0)),
                            geo.s(20.0),
                            (40, 33, 14),
                            1.0,
                        );
                        c.rring(
                            (rx0, geo.y(y0 + 3.0), rx1, geo.y(y1 - 3.0)),
                            geo.s(20.0),
                            line_t,
                            YELLOW_DIM,
                            1.0,
                        );
                    }
                    hits.push(((rx0, geo.y(y0), rx1, geo.y(y1)), Hit::Row(this)));
                    if *pending {
                        c.disc(geo.x(214.0), mid, geo.s(4.0), YELLOW);
                    }
                    let label = c.fitted(label, label_font, geo.s(290.0));
                    c.text(
                        geo.x(246.0),
                        mid,
                        &label,
                        label_font,
                        if *dim { DIM } else { TEXT },
                    );
                    let cx = geo.x(560.0);
                    let room = geo.x(1272.0) - cx;
                    let now = values.iter().position(|x| x == value).unwrap_or(0);
                    let shown = values.iter().filter(|x| !x.is_empty()).count();
                    if shown <= 1 {
                        stepper(&mut c, geo, &mut hits, this, cx, mid, value, *dim, false);
                    } else if shown > 6 {
                        slider(
                            &mut c,
                            geo,
                            &mut hits,
                            &mut sliders,
                            this,
                            cx,
                            mid,
                            value,
                            now,
                            values.len(),
                            *dim,
                        );
                    } else {
                        let choosing = if picked { v.choosing } else { None };
                        if segments(
                            &mut c, geo, &mut hits, this, cx, mid, room, values, now, *dim,
                            choosing,
                        )
                        .is_none()
                        {
                            stepper(&mut c, geo, &mut hits, this, cx, mid, value, *dim, true);
                        }
                    }
                }
            }
        }
        // More above or below: a thin bar at the list's right, as long as the part shown.
        let total = content_end - top;
        if total > bottom - top + 0.5 {
            let shown = (bottom - top) / total;
            let t0 = top + (bottom - top) * (scroll / total);
            let t1 = (t0 + (bottom - top) * shown).min(bottom);
            c.rrect(
                (geo.x(1296.0), geo.y(top), geo.x(1302.0), geo.y(bottom)),
                geo.s(3.0),
                CARD,
                1.0,
            );
            c.rrect(
                (geo.x(1296.0), geo.y(t0), geo.x(1302.0), geo.y(t1)),
                geo.s(3.0),
                (96, 96, 96),
                1.0,
            );
        }

        // The help of the row picked, on the right.
        let (hx0, hx1): (f32, f32) = (1330.0, 1690.0);
        let mut lines: Vec<(String, Font, Rgb)> = Vec::new();
        lines.push((v.help_title.clone(), help_strong, TEXT));
        for l in c.wrap(&v.help_text, help_font, geo.s(hx1 - hx0 - 40.0)) {
            lines.push((l, help_font, DIM));
        }
        for note in &v.notes {
            let (warn, plain) = note.split_once('\t').unwrap_or((note.as_str(), ""));
            for (part, rgb) in [(warn, WARN), (plain, TEXT)] {
                for l in c.wrap(part, help_font, geo.s(hx1 - hx0 - 40.0)) {
                    lines.push((l, help_font, rgb));
                }
            }
        }
        let line_h = 26.0;
        let card_h = (28.0 + 36.0 + lines.len() as f32 * line_h + 20.0).clamp(120.0, 600.0);
        let card = (
            geo.x(hx0 - 20.0),
            geo.y(top),
            geo.x(hx1 + 20.0),
            geo.y(top + card_h),
        );
        c.rrect(card, geo.s(22.0), CARD, 1.0);
        c.rring(card, geo.s(22.0), line_t, EDGE, 1.0);
        let mut hy = top + 38.0;
        for (n, (l, f, rgb)) in lines.iter().enumerate() {
            if hy + 14.0 > top + card_h {
                break;
            }
            c.text(geo.x(hx0), geo.y(hy), l, *f, *rgb);
            hy += if n == 0 { 40.0 } else { line_h };
        }
        {
            let by = top + card_h + 20.0;
            let more = (
                geo.x(hx0 - 20.0),
                geo.y(by),
                geo.x(hx1 + 20.0),
                geo.y(by + 134.0),
            );
            c.rrect(more, geo.s(22.0), (34, 27, 8), 1.0);
            c.rring(more, geo.s(22.0), line_t, YELLOW_DIM, 1.0);
            c.text(
                geo.x(hx0),
                geo.y(by + 30.0),
                "More options",
                help_strong,
                TEXT,
            );
            let mut ty = by + 64.0;
            for l in [
                "Resolution, shadows, textures, ray tracing",
                "and the rest are in the launcher:",
            ] {
                c.text(geo.x(hx0), geo.y(ty), l, help_font, TEXT);
                ty += 22.0;
            }
            c.text(
                geo.x(hx0),
                geo.y(ty + 4.0),
                "Settings > Advanced settings.",
                (BODY_FACE, geo.px(17.0), 700),
                YELLOW,
            );
        }
    }

    // The foot: the keys, the note, the Done button, and the closing key under the panel.
    let foot_mid = geo.y(892.0);
    let foot_px = geo.px(17.0);
    let mut rt = geo.x(1500.0);
    for (word, key) in v.words.buttons.iter().rev() {
        rt = foot_button(&mut c, geo, rt, foot_mid, word, *key, v.pad, foot_px);
        rt -= geo.s(26.0);
    }
    if let Some(note) = &v.foot_note {
        let f = (BODY_FACE, geo.px(17.0), 400);
        let room = (rt - geo.x(234.0)).max(geo.s(200.0));
        let note = c.fitted(note, f, room);
        c.text(geo.x(234.0), foot_mid, &note, f, WARN);
    }
    {
        let done = (geo.x(1540.0), geo.y(870.0), geo.x(1690.0), geo.y(914.0));
        c.rrect(done, geo.s(22.0), YELLOW, 1.0);
        c.text_centred(
            done.0,
            done.2,
            foot_mid,
            "Done",
            (HEAD_FACE, geo.px(20.0), 700),
            ON_YELLOW,
        );
        hits.push((done, Hit::Done));
        c.text_centred(
            px0,
            px1,
            geo.y(962.0),
            "[ ~ ]  to close",
            (BODY_FACE, geo.px(19.0), 400),
            (232, 232, 232),
        );
    }

    // Reset the tab? Over all of it.
    if v.ask_reset {
        for p in c.px().chunks_exact_mut(4) {
            let a = u32::from(p[3]);
            p[3] = (a + (255 - a) * 3 / 5).min(255) as u8;
        }
        let card = (geo.x(610.0), geo.y(380.0), geo.x(1310.0), geo.y(700.0));
        c.rrect(card, geo.s(26.0), PANEL, 1.0);
        c.rring(card, geo.s(26.0), line_t, YELLOW_DIM, 1.0);
        let mut yy = 440.0;
        for l in c.wrap(&v.words.reset_title, title_font, geo.s(620.0)) {
            c.text(geo.x(650.0), geo.y(yy), &l, title_font, YELLOW);
            yy += 44.0;
        }
        for l in c.wrap(&v.words.reset_text, help_font, geo.s(620.0)) {
            c.text(geo.x(650.0), geo.y(yy + 10.0), &l, help_font, TEXT);
            yy += 26.0;
        }
        let ys = geo.y(640.0);
        let yes = (
            geo.x(1080.0),
            ys - geo.s(22.0),
            geo.x(1270.0),
            ys + geo.s(22.0),
        );
        let no = (
            geo.x(870.0),
            ys - geo.s(22.0),
            geo.x(1060.0),
            ys + geo.s(22.0),
        );
        c.rrect(yes, geo.s(22.0), YELLOW, 1.0);
        c.text_centred(
            yes.0,
            yes.2,
            ys,
            &v.words.yes,
            (HEAD_FACE, geo.px(20.0), 700),
            ON_YELLOW,
        );
        c.rrect(no, geo.s(22.0), CARD, 1.0);
        c.rring(no, geo.s(22.0), line_t, EDGE, 1.0);
        c.text_centred(
            no.0,
            no.2,
            ys,
            &v.words.no,
            (HEAD_FACE, geo.px(20.0), 700),
            TEXT,
        );
        hits.clear();
        hits.push((yes, Hit::Yes));
        hits.push((no, Hit::No));
    }
    *HITS.lock().unwrap_or_else(|e| e.into_inner()) = Some(Hits {
        w,
        h,
        areas: hits,
        sliders,
    });
    Some((w, h, c.finish()))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The tests that paint share the record of where to click.
    static PAINTING: std::sync::Mutex<()> = std::sync::Mutex::new(());

    #[test]
    fn two_tabs_only() {
        let names: Vec<&str> = LAYOUT.iter().map(|(n, _)| *n).collect();
        assert_eq!(names, ["look.tab.graphics", "look.tab.controls"]);
    }

    #[test]
    fn graphics_tab_has_the_live_options() {
        let graphics = LAYOUT[0].1;
        let keys: Vec<&str> = graphics
            .iter()
            .flat_map(|(_, k)| k.iter().copied())
            .collect();
        for want in [
            "upscaler",
            "upscaler_mode",
            "upscaler_sharpening",
            "frame_generation",
            "frame_generator",
            "reflex",
            "+panel_shown",
        ] {
            assert!(keys.contains(&want), "{want} is not in the Graphics tab");
        }
    }

    #[test]
    fn controls_tab_includes_keyboard_driving_toggle() {
        let controls = LAYOUT
            .iter()
            .find(|(tab, _)| *tab == "look.tab.controls")
            .expect("controls tab");
        assert!(
            controls
                .1
                .iter()
                .any(|(_, items)| items.contains(&"*keyboard_driving"))
        );
    }

    fn row(label: &str, values: &[&str], now: usize) -> Line {
        Line::Row {
            label: label.into(),
            value: values[now].into(),
            values: values.iter().map(|s| (*s).into()).collect(),
            control: Control::Choice,
            dim: false,
            pending: false,
        }
    }

    fn sample(ask_reset: bool) -> View {
        let sharp: Vec<String> = (0..=10)
            .map(|i| format!("{:.1}", f64::from(i) / 10.0))
            .collect();
        let sharp: Vec<&str> = sharp.iter().map(String::as_str).collect();
        View {
            controls: None,
            chinese: false,
            title: "VICECITY SETTINGS".into(),
            tabs: vec!["GRAPHICS".into(), "CONTROLS".into()],
            tab: 0,
            lines: vec![
                Line::Heading("UPSCALING".into()),
                row("Upscaler", &["Off", "DLSS", "FSR", "DittoSR"], 1),
                row(
                    "Quality mode",
                    &["Native", "Quality", "Balanced", "Performance", "Ultra perf."],
                    4,
                ),
                row("Sharpening", &sharp, 4),
                Line::Heading("FRAME GENERATION".into()),
                row("Pictures per frame", &["Off", "2x", "3x", "4x", "5x", "6x"], 0),
                row("Generator", &["DLSS", "FSR", "MVFG", "Layer", "Ditto"], 1),
                Line::Heading("LATENCY".into()),
                row("NVIDIA Reflex", &["Off", "On", "Boost"], 0),
                Line::Heading("PERFORMANCE OVERLAY".into()),
                row("Show on screen", &["Off", "Basic", "Advanced"], 1),
            ],
            picked: 2,
            help_title: "Quality mode".into(),
            help_text: "How much of the picture the upscaler draws: native draws all of it, ultra performance a ninth of it and upscales it. Every change here works at once.".into(),
            options: Vec::new(),
            choosing: None,
            notes: vec!["DLSS needs an RTX card; FSR works on every card.".into()],
            foot_note: None,
            pad: false,
            ask_reset,
            see: 20,
            text: 1.0,
            words: Words {
                options: "Options".into(),
                buttons: [
                    ('Y', "RESET ALL"),
                    ('X', "RESET"),
                    ('T', "TAB"),
                    ('A', "SELECT"),
                    ('B', "BACK"),
                ]
                .map(|(k, w)| (w.to_owned(), k)),
                reset_title: "Reset this tab?".into(),
                reset_text: "Every option of the tab goes back to the game's own value.".into(),
                yes: "Yes".into(),
                no: "No".into(),
            },
        }
    }

    #[test]
    fn paints_and_records_where_to_click() {
        let _only = PAINTING.lock().unwrap_or_else(|e| e.into_inner());
        for ask in [false, true] {
            let (w, h, px) = paint(&sample(ask), 1280, 720).expect("painted");
            assert_eq!(px.len(), (w * h) as usize);
            assert!(px.iter().any(|p| p[3] == 255));
        }
        // The game behind is dimmed, not hidden: the background is partly see-through.
        let (_, _, px) = paint(&sample(false), 1280, 720).unwrap();
        assert!(px.iter().any(|p| p[3] == DIM_ALPHA));
        // The places to click of the screen painted (not the reset question's).
        let _ = paint(&sample(false), 1920, 1080).unwrap();
        let held = HITS.lock().unwrap_or_else(|e| e.into_inner());
        let hits = held.as_ref().expect("hits recorded");
        let has = |h: Hit| hits.areas.iter().any(|(_, a)| *a == h);
        assert!(has(Hit::Tab(0)) && has(Hit::Tab(1)) && has(Hit::Done));
        // Upscaler: one pill per value; Sharpening (11 values): a slider; the overlay: three pills.
        assert!(has(Hit::Value(0, 3)) && !has(Hit::Value(0, 4)));
        assert!(has(Hit::Slider(2)) && hits.sliders.iter().any(|s| s.0 == 2));
        assert!(has(Hit::Value(4, 4)) && has(Hit::Value(6, 2)));
        // Every area is inside the picture.
        for ((x0, y0, x1, y1), _) in &hits.areas {
            assert!(*x0 >= -1.0 && *y0 >= -1.0 && *x1 <= 1921.0 && *y1 <= 1081.0);
        }
    }

    /// A state with every option of the game, at its default, not installed anywhere.
    fn local_state() -> State {
        State {
            path: std::path::PathBuf::new(),
            file: super::super::file::File::parse(""),
            opts: vicecity_game::settings::SETTINGS
                .iter()
                .map(|def| super::super::Opt {
                    def,
                    wanted: None,
                    running: None,
                    queued: None,
                    title: None,
                    env: None,
                })
                .collect(),
            menu: menu::Menu::default(),
            manager: None,
            live: false,
            applied: false,
        }
    }

    fn centre(hit: Hit) -> (f32, f32) {
        let held = HITS.lock().unwrap_or_else(|e| e.into_inner());
        let h = held.as_ref().expect("painted");
        let ((x0, y0, x1, y1), _) = h.areas.iter().find(|a| a.1 == hit).expect("area");
        (
            ((x0 + x1) / 2.0) / h.w as f32,
            ((y0 + y1) / 2.0) / h.h as f32,
        )
    }

    #[test]
    fn the_pointer_follows_rows_switches_tabs_and_ignores_a_button_held_at_the_start() {
        let _only = PAINTING.lock().unwrap_or_else(|e| e.into_inner());
        let mut s = local_state();
        let v = view(&s);
        assert!(v.tabs.len() == 2, "two tabs: {:?}", v.tabs);
        let _ = paint(&v, 1920, 1080).expect("painted");
        // The tab's place: a button already down as the pointer is first seen is not a click.
        let (u, w) = centre(Hit::Tab(1));
        assert!(!pointer(&mut s, u, w, true));
        assert_eq!(s.menu.look.tab, 0);
        // Let go and press: the tab turns.
        pointer(&mut s, u, w, false);
        assert!(pointer(&mut s, u, w, true));
        assert_eq!(s.menu.look.tab, 1);
        // Back on the first tab, the cursor follows the pointer to the second row.
        s.menu.look.tab = 0;
        let v = view(&s);
        let _ = paint(&v, 1920, 1080).expect("painted");
        let (u, w) = centre(Hit::Row(1));
        pointer(&mut s, u, w, false);
        assert_eq!(s.menu.look.row[0], 1);
        // A press on Done closes the menu (it was not open: the call must simply be harmless).
        let (u, w) = centre(Hit::Done);
        pointer(&mut s, u, w, false);
        assert!(!pointer(&mut s, u, w, true));
    }
    #[test]
    fn the_question_has_only_yes_and_no() {
        let _only = PAINTING.lock().unwrap_or_else(|e| e.into_inner());
        let _ = paint(&sample(true), 1920, 1080).unwrap();
        let held = HITS.lock().unwrap_or_else(|e| e.into_inner());
        let hits = held.as_ref().unwrap();
        assert_eq!(hits.areas.len(), 2);
        assert!(hits.areas.iter().any(|a| a.1 == Hit::Yes));
        assert!(hits.areas.iter().any(|a| a.1 == Hit::No));
    }

    #[test]
    fn title_case_words() {
        assert_eq!(title_case("FRAME GENERATION"), "Frame generation");
        assert_eq!(title_case(""), "");
    }

    /// A picture of the look in `VICECITY_MENU_SHOT` (a .ppm file).
    /// How long one repaint of the screen takes: `cargo test -p vicecity-hle --release paint_cost -- --ignored --nocapture`.
    #[test]
    #[ignore = "timing"]
    fn paint_cost() {
        let _only = PAINTING.lock().unwrap_or_else(|e| e.into_inner());
        for (name, size) in [("1920x1080", (1920, 1080)), ("2560x1440", (2560, 1440))] {
            let v = sample(false);
            let _ = paint(&v, size.0, size.1);
            let t0 = std::time::Instant::now();
            for _ in 0..5 {
                let _ = paint(&v, size.0, size.1).unwrap();
            }
            println!(
                "paint {name}: {:.1} ms each",
                t0.elapsed().as_secs_f64() * 1000.0 / 5.0
            );
        }
    }

    /// Pictures of the Controls tab: `VICECITY_MENU_SHOT=<base> cargo test -p vicecity-hle controls_picture -- --ignored` writes <base>_kbd.ppm and <base>_pad.ppm.
    #[test]
    #[ignore = "writes pictures"]
    fn controls_picture() {
        let Some(base) = std::env::var_os("VICECITY_MENU_SHOT") else {
            return;
        };
        for (name, pad) in [("kbd", false), ("pad", true)] {
            let mut v = sample(false);
            v.tab = 1;
            v.controls = Some(controls::sample(pad));
            let (w, h, px) = paint(&v, 1920, 1080).unwrap();
            let mut ppm = format!("P6\n{w} {h}\n255\n").into_bytes();
            for p in px {
                let a = u32::from(p[3]);
                for c in &p[..3] {
                    ppm.push(((u32::from(*c) * a + 96 * (255 - a)) / 255) as u8);
                }
            }
            let mut path = base.clone();
            path.push(format!("_{name}.ppm"));
            std::fs::write(path, ppm).unwrap();
        }
    }

    #[test]
    #[ignore = "writes a picture; run with VICECITY_MENU_SHOT"]
    fn look_picture() {
        let Some(path) = std::env::var_os("VICECITY_MENU_SHOT") else {
            return;
        };
        let (w, h, px) = paint(&sample(false), 1920, 1080).unwrap();
        let mut ppm = format!("P6\n{w} {h}\n255\n").into_bytes();
        // Over a mid-grey "game" so the dimming shows.
        for p in px {
            let a = u32::from(p[3]);
            for c in &p[..3] {
                ppm.push(((u32::from(*c) * a + 96 * (255 - a)) / 255) as u8);
            }
        }
        std::fs::write(path, ppm).unwrap();
    }
}
