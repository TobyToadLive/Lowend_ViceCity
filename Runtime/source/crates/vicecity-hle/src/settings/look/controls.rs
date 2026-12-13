//! The Controls tab of the new look (user's design pictures, 12 Dec 2026): a Keyboard & mouse view
//! (every action with its main and second key, the mouse's own settings beside it) and a Gamepad view
//! (the pad drawn, each button with the key it answers to). Clicks, the keyboard and a pad all work;
//! a key is changed by clicking its button (or Enter) and pressing the new one.

use super::*;

/// Places that are not rows of the list: the first number a `Hit::Value` carries.
pub(super) const ROW_SUB: usize = 1000;
const ROW_PROFILE: usize = 1001;
const ROW_INVERT: usize = 1002;
const ROW_DRIVE: usize = 1003;
pub(super) const ROW_SENS: usize = 1004;
const ROW_RESET: usize = 1005;
const ROW_SCROLL: usize = 1006;
/// The custom profiles' own buttons: 0 previous, 1 next, 2 new, 3 delete.
const ROW_CUSTOM: usize = 1007;
/// A key button of the keyboard view: `ROW_BIND + the action's place`, the value the key's slot.
pub(super) const ROW_BIND: usize = 2000;
/// A "Change" button of the gamepad view: `ROW_CARD + the card's place`.
pub(super) const ROW_CARD: usize = 3000;
/// How many actions the keyboard view shows at once.
const VISIBLE: usize = 12;

/// The actions the keyboard view lists, in order (keys of `mouse::CONTROLS`).
const KEY_ROWS: &[&str] = &[
    "move_up",
    "move_down",
    "move_left",
    "move_right",
    "crouch",
    "sprint",
    "jump",
    "reload",
    "enter_vehicle",
    "interact",
    "weapon_wheel",
    "cover",
    "aim_key",
    "shoot_key",
    "look_behind",
    "focus",
    "view",
    "menu",
    "handbrake",
    "dpad_up",
    "dpad_down",
    "dpad_left",
    "dpad_right",
    "right_stick_mouse",
];

/// The gamepad view's cards, the left column then the right: the action's key in `mouse::CONTROLS`
/// (empty: shown only), the pad's button and the words.
const CARDS: &[(&str, &str, &str)] = &[
    ("aim_key", "LT", "Aim"),
    ("weapon_wheel", "LB", "Weapon wheel"),
    ("", "L", "Move"),
    ("crouch", "L3", "Sprint (click)"),
    ("view", "VW", "Map / view"),
    ("dpad_up", "D+", "D-pad up"),
    ("dpad_left", "D+", "D-pad left"),
    ("dpad_down", "D+", "D-pad down"),
    ("dpad_right", "D+", "D-pad right"),
    ("shoot_key", "RT", "Shoot"),
    ("cover", "RB", "Take cover"),
    ("enter_vehicle", "Y", "Interact / enter"),
    ("reload", "B", "Crouch"),
    ("sprint", "A", "Jump"),
    ("jump", "X", "Melee"),
    ("menu", "M", "Pause menu"),
    ("", "R", "Look (stick)"),
    ("look_behind", "R3", "Look behind"),
];

#[derive(Clone)]
pub(super) struct BindLine {
    label: String,
    keys: [String; 2],
}

#[derive(Clone)]
pub(super) struct Card {
    badge: &'static str,
    name: &'static str,
    key: String,
    changes: bool,
}

/// What the Controls tab shows, read from the state.
#[derive(Clone)]
pub(super) struct Controls {
    pub(super) pad: bool,
    profile: usize,
    profiles: Vec<String>,
    rows: Vec<BindLine>,
    cards: Vec<Card>,
    cursor: usize,
    slot: usize,
    top: usize,
    /// The action (an index into `mouse::CONTROLS`) and key being waited for.
    waiting: Option<(usize, usize)>,
    /// The sensitivity's place among its steps, how many steps, and its value as text.
    sens: (usize, usize, String),
    /// The custom profiles' names and the active one's place (Custom shows them); Classic and Modern are fixed.
    custom: Vec<String>,
    custom_at: Option<usize>,
    locked: bool,
    invert_y: bool,
    drive: bool,
    note: String,
}

fn control_index(key: &str) -> Option<usize> {
    (!key.is_empty())
        .then(|| mouse::CONTROLS.iter().position(|m| m.key == key))
        .flatten()
}

/// The action of place `j` of the keyboard (`pad` false) or gamepad view.
fn control_of(pad: bool, j: usize) -> Option<usize> {
    control_index(if pad {
        CARDS.get(j)?.0
    } else {
        KEY_ROWS.get(j)?
    })
}

/// A profile's short name for its pill.
fn short(p: mouse::Profile) -> &'static str {
    match p {
        mouse::Profile::Classic => "Classic",
        mouse::Profile::Modern => "Modern",
        mouse::Profile::Custom => "Custom",
    }
}

fn plain_label(meta: &mouse::ControlMeta) -> String {
    meta.label
        .split(" (")
        .next()
        .unwrap_or(meta.label)
        .to_owned()
}

pub(super) fn view(s: &State) -> Controls {
    let rows: Vec<BindLine> = KEY_ROWS
        .iter()
        .filter_map(|k| {
            let i = control_index(k)?;
            let names = mouse::binding_names(k);
            Some(BindLine {
                label: plain_label(&mouse::CONTROLS[i]),
                keys: [
                    names.first().cloned().unwrap_or_default(),
                    names.get(1).cloned().unwrap_or_default(),
                ],
            })
        })
        .collect();
    let cards: Vec<Card> = CARDS
        .iter()
        .map(|&(key, badge, name)| Card {
            badge,
            name,
            changes: !key.is_empty(),
            key: if key.is_empty() && badge == "R" {
                "Mouse".to_owned()
            } else if key.is_empty() {
                ["move_up", "move_left", "move_down", "move_right"]
                    .iter()
                    .filter_map(|k| mouse::binding_names(k).first().cloned())
                    .collect::<Vec<_>>()
                    .join(" ")
            } else {
                mouse::binding_names(key)
                    .first()
                    .cloned()
                    .unwrap_or_default()
            },
        })
        .collect();
    let pad = s.menu.look.sub == 1;
    let count = if pad { cards.len() } else { rows.len() };
    Controls {
        pad,
        profile: mouse::Profile::ALL
            .iter()
            .position(|&p| p == mouse::profile())
            .unwrap_or(0),
        profiles: mouse::Profile::ALL
            .iter()
            .map(|&p| short(p).to_owned())
            .collect(),
        rows,
        cards,
        cursor: s.menu.look.bind.min(count.saturating_sub(1)),
        slot: s.menu.look.slot.min(1),
        top: s.menu.look.top.min(KEY_ROWS.len().saturating_sub(VISIBLE)),
        waiting: menu::rebinding(s),
        sens: (
            menu::sens_index(),
            menu::SENS_STEPS.len(),
            format!("{:.2}", mouse::look_sensitivity()),
        ),
        custom: mouse::custom_names(),
        custom_at: mouse::custom_active()
            .and_then(|a| mouse::custom_names().iter().position(|n| *n == a)),
        locked: mouse::profile() != mouse::Profile::Custom,
        invert_y: mouse::look_invert_y(),
        drive: mouse::keyboard_driving_wanted(),
        note: s.menu.note.clone().unwrap_or_default(),
    }
}

/// Where the screen's tab for these controls is (the Controls tab), if the tabs have it.
pub(super) fn is_tab(name: &str) -> bool {
    name == "look.tab.controls"
}

fn say(s: &mut State, done: Result<std::path::PathBuf, String>, what: &str) {
    s.menu.note = Some(match done {
        Ok(path) => format!(
            "{what} (saved to {}).",
            path.file_name().unwrap_or_default().to_string_lossy()
        ),
        Err(e) => format!("{what}, but controls.ini was not written ({e})."),
    });
}

/// Whether the layout is a fixed one (Classic, Modern): says so, and the keys are not changed.
fn locked_say(s: &mut State) -> bool {
    let p = mouse::profile();
    if p == mouse::Profile::Custom {
        return false;
    }
    s.menu.note = Some(format!(
        "{} is a fixed layout. Choose Custom to make your own.",
        short(p)
    ));
    true
}

/// A press on one of the tab's own places.
pub(super) fn click(s: &mut State, row: usize, k: usize) {
    match row {
        ROW_SUB => {
            s.menu.look.sub = k.min(1);
            s.menu.look.bind = 0;
            s.menu.look.top = 0;
        }
        ROW_PROFILE => {
            if let Some(&p) = mouse::Profile::ALL.get(k) {
                if p == mouse::Profile::Custom {
                    let names = mouse::custom_names();
                    let pick = mouse::custom_active()
                        .filter(|a| names.contains(a))
                        .or_else(|| names.first().cloned());
                    let done = match pick {
                        Some(n) => mouse::custom_select(&n),
                        None => mouse::custom_create().map(|_| mouse::controls_path()),
                    };
                    say(s, done, "Profile Custom");
                } else {
                    let done = mouse::set_profile(p);
                    say(s, done, &format!("Profile {} (a fixed layout)", short(p)));
                }
            }
        }
        ROW_CUSTOM => {
            let names = mouse::custom_names();
            let at = mouse::custom_active()
                .and_then(|a| names.iter().position(|n| *n == a))
                .unwrap_or(0);
            match k {
                0 | 1 if !names.is_empty() => {
                    let to = if k == 0 {
                        (at + names.len() - 1) % names.len()
                    } else {
                        (at + 1) % names.len()
                    };
                    let done = mouse::custom_select(&names[to]);
                    say(s, done, &format!("Custom profile {}", names[to]));
                }
                2 => {
                    let made = mouse::custom_create();
                    let text = made
                        .as_ref()
                        .map_or_else(|e| e.clone(), |n| format!("New custom profile {n}"));
                    s.menu.note = Some(text);
                }
                3 if !names.is_empty() => {
                    let name = names[at].clone();
                    let done = mouse::custom_delete(&name);
                    say(s, done, &format!("Custom profile {name} deleted"));
                }
                _ => {}
            }
        }
        ROW_INVERT => {
            let done = mouse::set_invert_y(k == 1);
            say(s, done, "Invert Y axis");
        }
        ROW_DRIVE => menu::set_keyboard_driving(s, k == 1),
        ROW_RESET => {
            let done = mouse::reset_defaults();
            say(s, done, "All controls are back to the classic ones");
        }
        ROW_SCROLL => {
            let top = s.menu.look.top;
            s.menu.look.top = if k == 0 {
                top.saturating_sub(4)
            } else {
                (top + 4).min(KEY_ROWS.len().saturating_sub(VISIBLE))
            };
        }
        r if (ROW_BIND..ROW_CARD).contains(&r) => {
            let j = r - ROW_BIND;
            s.menu.look.bind = j;
            s.menu.look.slot = k;
            if locked_say(s) {
                return;
            }
            if let Some(c) = control_of(false, j) {
                menu::start_rebind(s, c, k);
            }
        }
        r if r >= ROW_CARD => {
            let j = r - ROW_CARD;
            s.menu.look.bind = j;
            if locked_say(s) {
                return;
            }
            if let Some(c) = control_of(true, j) {
                menu::start_rebind(s, c, 0);
            }
        }
        _ => {}
    }
}

/// The pointer at `x` on the sensitivity slider (the slider's ends in `sliders`).
pub(super) fn sens_to(s: &mut State, x: f32, sliders: &[(usize, f32, f32)]) -> bool {
    let Some(&(_, x0, x1)) = sliders.iter().find(|t| t.0 == ROW_SENS) else {
        return false;
    };
    let frac = ((x - x0) / (x1 - x0).max(1.0)).clamp(0.0, 1.0);
    let count = menu::SENS_STEPS.len();
    let to = (frac * (count - 1) as f32).round() as usize;
    if to == menu::sens_index() {
        return false;
    }
    let sens = menu::SENS_STEPS[to];
    let done = mouse::set_sensitivity(sens);
    say(s, done, &format!("Sensitivity {sens:.2}"));
    true
}

/// The next (or previous) profile in the ring Classic, Modern, Custom, as the bar's pills do.
fn step_profile(s: &mut State, forward: bool) {
    let all = mouse::Profile::ALL;
    let at = all.iter().position(|p| *p == mouse::profile()).unwrap_or(0);
    let to = if forward {
        (at + 1) % all.len()
    } else {
        (at + all.len() - 1) % all.len()
    };
    click(s, ROW_PROFILE, to);
}

/// A pad button, a key or Enter on the tab.
pub(super) fn act(s: &mut State, act: u32, tab: usize, tabs: usize) {
    let pad = s.menu.look.sub == 1;
    let count = if pad { CARDS.len() } else { KEY_ROWS.len() };
    let cur = s.menu.look.bind.min(count - 1);
    if act & UP != 0 {
        s.menu.look.bind = (cur + count - 1) % count;
    } else if act & DOWN != 0 {
        s.menu.look.bind = (cur + 1) % count;
    } else if act & (LEFT | RIGHT) != 0 && pad {
        // The gamepad view has one slot, so Left and Right walk the profiles (Classic, Modern, Custom): a pad can reach the Custom bar without a mouse.
        step_profile(s, act & RIGHT != 0);
    } else if act & LEFT != 0 {
        s.menu.look.slot = 0;
    } else if act & RIGHT != 0 {
        s.menu.look.slot = 1;
    } else if act & PREV_PAGE != 0 {
        s.menu.look.tab = (tab + tabs - 1) % tabs;
    } else if act & NEXT_PAGE != 0 {
        s.menu.look.tab = (tab + 1) % tabs;
    } else if act & RESET_ALL != 0 {
        s.menu.look.sub = 1 - usize::from(pad);
        s.menu.look.bind = 0;
        s.menu.look.top = 0;
    } else if act & CONFIRM != 0 {
        let slot = if pad { 0 } else { s.menu.look.slot };
        if locked_say(s) {
            return;
        }
        if let Some(c) = control_of(pad, cur) {
            menu::start_rebind(s, c, slot);
        }
    } else if act & RESET != 0 {
        let slot = if pad { 0 } else { s.menu.look.slot };
        if locked_say(s) {
            return;
        }
        if let Some(c) = control_of(pad, cur) {
            let done = mouse::set_slot(mouse::CONTROLS[c].key, slot, None).map(|x| x.1);
            say(
                s,
                done,
                &format!("{} cleared", plain_label(&mouse::CONTROLS[c])),
            );
        }
    } else if act & BACK != 0 {
        menu::close(s);
        return;
    }
    let bind = s.menu.look.bind;
    if !pad {
        if bind < s.menu.look.top {
            s.menu.look.top = bind;
        } else if bind >= s.menu.look.top + VISIBLE {
            s.menu.look.top = bind + 1 - VISIBLE;
        }
    }
}

const FACE_BLUE: Rgb = (84, 140, 255);
const FACE_GREEN: Rgb = (64, 200, 104);
const FACE_RED: Rgb = (232, 72, 72);
const FACE_YELLOW: Rgb = (250, 200, 44);

/// The Controls tab over the panel (the panel, the bar and the foot are the painter's).
pub(super) fn paint(
    c: &mut Canvas,
    geo: Geo,
    ctl: &Controls,
    hits: &mut Vec<((f32, f32, f32, f32), Hit)>,
    sliders: &mut Vec<(usize, f32, f32)>,
) {
    let line_t = geo.s(1.5).max(1.0);
    let body = (BODY_FACE, geo.px(19.0), 400);
    let small = (BODY_FACE, geo.px(17.0), 400);
    let strong = (BODY_FACE, geo.px(21.0), 700);
    let label_font = (BODY_FACE, geo.px(22.0), 600);
    let head = (HEAD_FACE, geo.px(26.0), 700);
    let bold = (HEAD_FACE, geo.px(19.0), 700);

    // The first line: the view, the profile, Reset.
    let mid = geo.y(180.0);
    let views = ["Keyboard & mouse".to_owned(), "Gamepad".to_owned()];
    let _ = segments(
        c,
        geo,
        hits,
        ROW_SUB,
        geo.x(232.0),
        mid,
        geo.s(440.0),
        &views,
        usize::from(ctl.pad),
        false,
        None,
    );
    c.text(geo.x(690.0), mid, "Profile", body, DIM);
    let _ = segments(
        c,
        geo,
        hits,
        ROW_PROFILE,
        geo.x(762.0),
        mid,
        geo.s(370.0),
        &ctl.profiles,
        ctl.profile,
        false,
        None,
    );
    if !ctl.locked {
        // The custom profiles: previous, the active one's name, next, New, Delete.
        let btn = |c: &mut Canvas,
                   hits: &mut Vec<((f32, f32, f32, f32), Hit)>,
                   x0: f32,
                   x1: f32,
                   text: &str,
                   k: usize| {
            let r = (geo.x(x0), mid - geo.s(20.0), geo.x(x1), mid + geo.s(20.0));
            c.rrect(r, geo.s(20.0), CARD, 1.0);
            c.rring(r, geo.s(20.0), line_t, EDGE, 1.0);
            c.text_centred(r.0, r.2, mid, text, small, TEXT);
            hits.push((r, Hit::Value(ROW_CUSTOM, k)));
        };
        btn(c, hits, 1150.0, 1182.0, "\u{25C0}", 0);
        let name = ctl
            .custom_at
            .and_then(|i| ctl.custom.get(i))
            .cloned()
            .unwrap_or_else(|| "-".to_owned());
        let shown = c.fitted(&name, small, geo.s(110.0));
        c.text_centred(geo.x(1186.0), geo.x(1316.0), mid, &shown, small, YELLOW);
        btn(c, hits, 1320.0, 1352.0, "\u{25B6}", 1);
        btn(c, hits, 1362.0, 1432.0, "New", 2);
        btn(c, hits, 1440.0, 1530.0, "Delete", 3);
    }
    let reset = (
        geo.x(1560.0),
        mid - geo.s(22.0),
        geo.x(1690.0),
        mid + geo.s(22.0),
    );
    c.rrect(reset, geo.s(22.0), CARD, 1.0);
    c.rring(reset, geo.s(22.0), line_t, EDGE, 1.0);
    c.text_centred(reset.0, reset.2, mid, "Reset", body, TEXT);
    hits.push((reset, Hit::Value(ROW_RESET, 0)));

    if ctl.pad {
        paint_pad(c, geo, ctl, hits);
    } else {
        paint_keys(
            c,
            geo,
            ctl,
            hits,
            sliders,
            (body, small, strong, label_font, head, bold),
        );
    }
}

type Fonts = (Font, Font, Font, Font, Font, Font);

fn paint_keys(
    c: &mut Canvas,
    geo: Geo,
    ctl: &Controls,
    hits: &mut Vec<((f32, f32, f32, f32), Hit)>,
    sliders: &mut Vec<(usize, f32, f32)>,
    (body, small, strong, label_font, head, bold): Fonts,
) {
    let line_t = geo.s(1.5).max(1.0);
    // The table.
    c.text(geo.x(246.0), geo.y(238.0), "Action", small, DIM);
    c.text_centred(
        geo.x(530.0),
        geo.x(700.0),
        geo.y(238.0),
        "Main key",
        small,
        DIM,
    );
    c.text_centred(
        geo.x(714.0),
        geo.x(884.0),
        geo.y(238.0),
        "Second key",
        small,
        DIM,
    );
    if ctl.rows.len() > VISIBLE {
        for (i, glyph) in ["\u{25B2}", "\u{25BC}"].iter().enumerate() {
            let x0 = 904.0 + 34.0 * i as f32;
            let r = (geo.x(x0), geo.y(224.0), geo.x(x0 + 30.0), geo.y(252.0));
            c.rrect(r, geo.s(14.0), CARD, 1.0);
            c.rring(r, geo.s(14.0), line_t, EDGE, 1.0);
            c.text_centred(r.0, r.2, (r.1 + r.3) / 2.0, glyph, small, TEXT);
            hits.push((r, Hit::Value(ROW_SCROLL, i)));
        }
    }
    for (j, row) in ctl.rows.iter().enumerate().skip(ctl.top).take(VISIBLE) {
        let y = 262.0 + (j - ctl.top) as f32 * 49.0;
        let (a, b) = (geo.y(y), geo.y(y + 43.0));
        let mid = (a + b) / 2.0;
        let here = ctl.cursor == j;
        let plate = (geo.x(231.0), a, geo.x(950.0), b);
        c.rrect(plate, geo.s(18.0), CARD, 1.0);
        if here {
            c.rring(plate, geo.s(18.0), line_t, YELLOW_DIM, 1.0);
        }
        let label = c.fitted(&row.label, label_font, geo.s(268.0));
        c.text(geo.x(254.0), mid, &label, label_font, TEXT);
        let control = control_of(false, j);
        for slot in 0..2 {
            let (x0, x1) = if slot == 0 {
                (530.0, 700.0)
            } else {
                (714.0, 884.0)
            };
            let r = (geo.x(x0), a + geo.s(3.0), geo.x(x1), b - geo.s(3.0));
            if control.is_some() && ctl.waiting == control.map(|c| (c, slot)) {
                c.rrect(r, geo.s(18.0), YELLOW, 1.0);
                c.text_centred(r.0, r.2, mid, "Press a key\u{2026}", bold, ON_YELLOW);
            } else {
                c.rrect(r, geo.s(18.0), PANEL, 1.0);
                let on = here && ctl.slot == slot;
                c.rring(r, geo.s(18.0), line_t, if on { YELLOW } else { EDGE }, 1.0);
                c.text_centred(
                    r.0,
                    r.2,
                    mid,
                    &row.keys[slot],
                    body,
                    if ctl.locked { DIM } else { TEXT },
                );
            }
            hits.push((r, Hit::Value(ROW_BIND + j, slot)));
        }
    }

    // The mouse.
    let card = (geo.x(990.0), geo.y(226.0), geo.x(1690.0), geo.y(540.0));
    c.rrect(card, geo.s(22.0), CARD, 1.0);
    c.rring(card, geo.s(22.0), line_t, EDGE, 1.0);
    c.text(geo.x(1020.0), geo.y(262.0), "Mouse", head, YELLOW);
    let mid = geo.y(322.0);
    c.text(geo.x(1020.0), mid, "Sensitivity", label_font, TEXT);
    let (x0, x1) = (geo.x(1250.0), geo.x(1540.0));
    let th = geo.s(8.0);
    let frac = ctl.sens.0 as f32 / (ctl.sens.1.max(2) - 1) as f32;
    c.rrect(
        (x0, mid - th / 2.0, x1, mid + th / 2.0),
        th / 2.0,
        EDGE,
        1.0,
    );
    c.rrect(
        (x0, mid - th / 2.0, x0 + (x1 - x0) * frac, mid + th / 2.0),
        th / 2.0,
        YELLOW,
        1.0,
    );
    c.disc(x0 + (x1 - x0) * frac, mid, geo.s(11.0), TEXT);
    c.text(geo.x(1566.0), mid, &ctl.sens.2, strong, TEXT);
    let r = geo.s(11.0);
    hits.push((
        (x0 - r, mid - geo.s(20.0), x1 + r, mid + geo.s(20.0)),
        Hit::Slider(ROW_SENS),
    ));
    sliders.push((ROW_SENS, x0, x1));
    let off_on = ["Off".to_owned(), "On".to_owned()];
    let mid = geo.y(386.0);
    c.text(geo.x(1020.0), mid, "Invert Y axis", label_font, TEXT);
    let _ = segments(
        c,
        geo,
        hits,
        ROW_INVERT,
        geo.x(1250.0),
        mid,
        geo.s(300.0),
        &off_on,
        usize::from(ctl.invert_y),
        false,
        None,
    );
    let mid = geo.y(450.0);
    c.text(
        geo.x(1020.0),
        mid,
        "Driving with the keyboard",
        label_font,
        TEXT,
    );
    let _ = segments(
        c,
        geo,
        hits,
        ROW_DRIVE,
        geo.x(1330.0),
        mid,
        geo.s(300.0),
        &off_on,
        usize::from(ctl.drive),
        false,
        None,
    );
    c.text(
        geo.x(1020.0),
        geo.y(510.0),
        "Up to two keys or mouse buttons per action.",
        small,
        DIM,
    );

    // How to change a key.
    let more = (geo.x(990.0), geo.y(560.0), geo.x(1690.0), geo.y(700.0));
    c.rrect(more, geo.s(22.0), (34, 27, 8), 1.0);
    c.rring(more, geo.s(22.0), line_t, YELLOW_DIM, 1.0);
    c.text(
        geo.x(1020.0),
        geo.y(592.0),
        "How to change a key",
        strong,
        TEXT,
    );
    c.text(
        geo.x(1020.0),
        geo.y(626.0),
        "Click a key button, then press the new key.",
        small,
        TEXT,
    );
    c.text(
        geo.x(1020.0),
        geo.y(650.0),
        "Esc cancels, Delete clears.",
        small,
        TEXT,
    );
    let said = if ctl.note.is_empty() {
        "A change is saved at once to controls.ini.".to_owned()
    } else {
        c.fitted(&ctl.note, small, geo.s(640.0))
    };
    c.text(geo.x(1020.0), geo.y(676.0), &said, small, YELLOW);
}

fn paint_pad(
    c: &mut Canvas,
    geo: Geo,
    ctl: &Controls,
    hits: &mut Vec<((f32, f32, f32, f32), Hit)>,
) {
    let line_t = geo.s(1.5).max(1.0);
    let body = (BODY_FACE, geo.px(19.0), 400);
    let small = (BODY_FACE, geo.px(16.0), 400);
    let name_font = (BODY_FACE, geo.px(20.0), 700);
    let bold = (HEAD_FACE, geo.px(17.0), 700);
    let wire: Rgb = (110, 110, 110);

    // The pad, drawn in the middle: an Xbox controller's outline (body, grips), the triggers and bumpers, the sticks, the D-pad, the face buttons.
    let pale: Rgb = (190, 190, 190);
    // One half of the outline, from the top middle round the grip to the bottom middle (left side); the right side is its mirror.
    let bez = |p: [(f32, f32); 4]| -> Vec<(f32, f32)> {
        (0..=20)
            .map(|i| {
                let t = i as f32 / 20.0;
                let u = 1.0 - t;
                let x = u * u * u * p[0].0
                    + 3.0 * u * u * t * p[1].0
                    + 3.0 * u * t * t * p[2].0
                    + t * t * t * p[3].0;
                let y = u * u * u * p[0].1
                    + 3.0 * u * u * t * p[1].1
                    + 3.0 * u * t * t * p[2].1
                    + t * t * t * p[3].1;
                (x, y)
            })
            .collect()
    };
    let mut half: Vec<(f32, f32)> = vec![(960.0, 410.0), (760.0, 412.0)];
    half.extend(bez([
        (760.0, 412.0),
        (700.0, 414.0),
        (672.0, 440.0),
        (662.0, 500.0),
    ]));
    half.extend(bez([
        (662.0, 500.0),
        (648.0, 590.0),
        (630.0, 690.0),
        (656.0, 728.0),
    ]));
    half.extend(bez([
        (656.0, 728.0),
        (684.0, 764.0),
        (748.0, 752.0),
        (780.0, 708.0),
    ]));
    half.extend(bez([
        (780.0, 708.0),
        (812.0, 662.0),
        (832.0, 616.0),
        (890.0, 610.0),
    ]));
    half.push((960.0, 610.0));
    let mut outline: Vec<(f32, f32)> = half.clone();
    outline.extend(half.iter().rev().map(|&(x, y)| (1920.0 - x, y)));
    for w in outline.windows(2) {
        c.line(
            (geo.x(w[0].0), geo.y(w[0].1)),
            (geo.x(w[1].0), geo.y(w[1].1)),
            line_t * 1.4,
            pale,
        );
    }
    for r in [
        (724.0, 331.0, 840.0, 366.0),
        (701.0, 380.0, 851.0, 408.0),
        (1080.0, 331.0, 1196.0, 366.0),
        (1069.0, 380.0, 1219.0, 408.0),
    ] {
        c.rring(
            (geo.x(r.0), geo.y(r.1), geo.x(r.2), geo.y(r.3)),
            geo.s(15.0),
            line_t * 1.3,
            pale,
            0.9,
        );
    }
    for (cx, cy) in [(840.0, 505.0), (1032.0, 597.0)] {
        c.ring(geo.x(cx), geo.y(cy), geo.s(52.0), line_t * 1.3, pale);
        c.ring(geo.x(cx), geo.y(cy), geo.s(26.0), line_t, (120, 120, 120));
    }
    c.rring(
        (geo.x(858.0), geo.y(590.0), geo.x(918.0), geo.y(606.0)),
        geo.s(4.0),
        line_t,
        pale,
        1.0,
    );
    c.rring(
        (geo.x(880.0), geo.y(568.0), geo.x(896.0), geo.y(628.0)),
        geo.s(4.0),
        line_t,
        pale,
        1.0,
    );
    for (cx, cy, letter, rgb) in [
        (1109.0, 452.0, "Y", FACE_YELLOW),
        (1054.0, 503.0, "X", FACE_BLUE),
        (1165.0, 503.0, "B", FACE_RED),
        (1109.0, 556.0, "A", FACE_GREEN),
    ] {
        c.ring(geo.x(cx), geo.y(cy), geo.s(22.0), line_t * 1.3, pale);
        c.text_centred(
            geo.x(cx - 20.0),
            geo.x(cx + 20.0),
            geo.y(cy),
            letter,
            (HEAD_FACE, geo.px(22.0), 700),
            rgb,
        );
    }
    c.ring(geo.x(927.0), geo.y(497.0), geo.s(12.0), line_t, pale);
    c.ring(geo.x(999.0), geo.y(497.0), geo.s(12.0), line_t, pale);
    c.disc(geo.x(960.0), geo.y(468.0), geo.s(18.0), (110, 110, 110));

    // Where each card's line ends on the pad, in the cards' order: on the very button it is for (the sticks: the rim for the stick, the middle for its click).
    const AT: [(f32, f32); 18] = [
        (782.0, 349.0),  // Aim: left trigger
        (776.0, 394.0),  // Weapon wheel: left bumper
        (792.0, 487.0),  // Move: left stick (its rim)
        (840.0, 505.0),  // Sprint: left stick click
        (927.0, 497.0),  // Map / view
        (888.0, 568.0),  // D-pad up
        (860.0, 598.0),  // D-pad left
        (888.0, 628.0),  // D-pad down
        (916.0, 598.0),  // D-pad right
        (1138.0, 349.0), // Shoot: right trigger
        (1144.0, 394.0), // Take cover: right bumper
        (1109.0, 452.0), // Interact: Y
        (1165.0, 503.0), // Crouch: B
        (1109.0, 556.0), // Jump: A
        (1054.0, 503.0), // Melee: X
        (999.0, 497.0),  // Pause
        (1080.0, 579.0), // Look: right stick (its rim)
        (1032.0, 597.0), // Look behind: right stick click
    ];
    for (i, card) in ctl.cards.iter().enumerate() {
        let right = i >= 9;
        let x0 = if right { 1345.0 } else { 226.0 };
        let y = 242.0 + (i % 9) as f32 * 58.0;
        let (a, b) = (geo.y(y), geo.y(y + 50.0));
        let mid = (a + b) / 2.0;
        let plate = (geo.x(x0), a, geo.x(x0 + 350.0), b);
        let control = control_of(true, i);
        let waiting = control.is_some() && ctl.waiting == control.map(|c| (c, 0));
        let here = ctl.cursor == i;
        c.rrect(
            plate,
            geo.s(16.0),
            if waiting { (34, 27, 8) } else { CARD },
            1.0,
        );
        c.rring(
            plate,
            geo.s(16.0),
            line_t,
            if waiting || here { YELLOW_DIM } else { EDGE },
            1.0,
        );
        let edge_x = if right { geo.x(x0) } else { geo.x(x0 + 350.0) };
        let elbow = if right {
            geo.x(x0 - 60.0)
        } else {
            geo.x(x0 + 410.0)
        };
        c.line((edge_x, mid), (elbow, mid), line_t, wire);
        c.line((elbow, mid), (geo.x(AT[i].0), geo.y(AT[i].1)), line_t, wire);
        c.disc(geo.x(AT[i].0), geo.y(AT[i].1), geo.s(3.5), (200, 200, 200));
        // (The badge: at the left end, and at the right end in the right column, as in the design.)
        let bx = if right {
            geo.x(x0 + 350.0 - 29.0)
        } else {
            geo.x(x0 + 29.0)
        };
        c.ring(bx, mid, geo.s(18.0), line_t, (150, 150, 150));
        c.text_centred(
            bx - geo.s(18.0),
            bx + geo.s(18.0),
            mid,
            card.badge,
            bold,
            TEXT,
        );
        let tx = if right {
            geo.x(x0 + 18.0)
        } else {
            geo.x(x0 + 62.0)
        };
        let name = c.fitted(card.name, name_font, geo.s(165.0));
        c.text(tx, mid - geo.s(11.0), &name, name_font, TEXT);
        let key = if waiting {
            "Press a key\u{2026}"
        } else {
            card.key.as_str()
        };
        c.text(
            tx,
            mid + geo.s(13.0),
            key,
            small,
            if waiting { YELLOW } else { DIM },
        );
        if card.changes {
            let (bx0, bw) = if right {
                (x0 + 200.0, 92.0)
            } else {
                (x0 + 236.0, 100.0)
            };
            let r = (
                geo.x(bx0),
                mid - geo.s(18.0),
                geo.x(bx0 + bw),
                mid + geo.s(18.0),
            );
            if waiting {
                c.rrect(r, geo.s(18.0), YELLOW, 1.0);
                c.text_centred(r.0, r.2, mid, "\u{2026}", bold, ON_YELLOW);
            } else {
                c.rrect(r, geo.s(18.0), PANEL, 1.0);
                c.rring(r, geo.s(18.0), line_t, EDGE, 1.0);
                c.text_centred(
                    r.0,
                    r.2,
                    mid,
                    "Change",
                    small,
                    if ctl.locked { DIM } else { TEXT },
                );
            }
            hits.push((r, Hit::Value(ROW_CARD + i, 0)));
        }
    }
    c.text(
        geo.x(233.0),
        geo.y(808.0),
        "Click Change, then press the key or mouse button you want. Esc cancels, Delete clears.",
        body,
        DIM,
    );
    if !ctl.note.is_empty() {
        let said = c.fitted(&ctl.note, body, geo.s(1200.0));
        c.text(geo.x(233.0), geo.y(836.0), &said, body, YELLOW);
    }
}

#[cfg(test)]
pub(super) fn sample(pad: bool) -> Controls {
    let key = |a: &str, b: &str| [a.to_owned(), b.to_owned()];
    let names = [
        "W", "S", "A", "D", "Ctrl", "Shift", "Space", "R", "F", "E", "Tab", "Q", "Z", "X", "C",
        "CapsLock", "V", "Esc", "Space", "Up", "Down", "Left", "Right", "Alt",
    ];
    Controls {
        pad,
        profile: 2,
        profiles: vec!["Classic".into(), "Modern".into(), "Custom".into()],
        rows: KEY_ROWS
            .iter()
            .enumerate()
            .map(|(i, k)| BindLine {
                label: plain_label(&mouse::CONTROLS[control_index(k).unwrap()]),
                keys: if i % 3 == 0 {
                    key(names[i], "Mouse3")
                } else {
                    key(names[i], "")
                },
            })
            .collect(),
        cards: CARDS
            .iter()
            .enumerate()
            .map(|(i, c)| Card {
                badge: c.1,
                name: c.2,
                key: names[i].to_owned(),
                changes: !c.0.is_empty(),
            })
            .collect(),
        cursor: 3,
        slot: 0,
        top: 0,
        waiting: control_index("jump").map(|c| (c, 0)),
        sens: (4, 12, "1.00".into()),
        custom: vec!["Custom 1".into(), "Custom 2".into()],
        custom_at: Some(0),
        locked: false,
        invert_y: false,
        drive: true,
        note: String::new(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The pad has a card for every direction of the D-pad, and both sticks have a stick card and a click card.
    #[test]
    fn pad_cards_are_complete() {
        assert_eq!(CARDS.len(), 18);
        for key in [
            "dpad_up",
            "dpad_down",
            "dpad_left",
            "dpad_right",
            "crouch",
            "look_behind",
        ] {
            assert!(CARDS.iter().any(|c| c.0 == key), "{key}");
        }
        assert!(CARDS.iter().any(|c| c.1 == "L") && CARDS.iter().any(|c| c.1 == "L3"));
        assert!(CARDS.iter().any(|c| c.1 == "R") && CARDS.iter().any(|c| c.1 == "R3"));
        // every card with a key is a real control
        for c in CARDS.iter().filter(|c| !c.0.is_empty()) {
            assert!(control_index(c.0).is_some(), "{}", c.0);
        }
    }
}
