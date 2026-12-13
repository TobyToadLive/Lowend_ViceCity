//! Feature flags and configuration bus for the runtime (S9+).
//!
//! Centralizes environment variable parsing for major architecture features
//! so they can be checked consistently across crates and cleanly disabled
//! when hardware doesn't support them.
//!
//! Several entry points (the enhanced-barriers init/probe/conflict path and
//! the `ls_queues`/`ls_subrender`/`hw_rt` gating) are staged and not yet wired
//! into their callers, so `dead_code` is allowed module-wide here.
#![allow(dead_code)]

use std::sync::OnceLock;
use std::sync::atomic::{AtomicBool, Ordering};

/// Whether S9 Enhanced Barriers (`VICECITY_LS_ENHANCED_BARRIERS=1`) are requested.
/// Default OFF for backward compatibility; enabled by user or Setup wizard.
fn parse_env_flag(raw: Option<&str>) -> bool {
    raw.is_some_and(|v| {
        let s = v.trim();
        s == "1" || s.eq_ignore_ascii_case("on") || s.eq_ignore_ascii_case("true")
    })
}

/// Whether `VICECITY_LS_ENHANCED_BARRIERS=1` was requested in the environment
/// (default OFF). Use [`enhanced_barriers_active`] for the live runtime state
/// after device capability probing.
#[inline]
pub(crate) fn ls_enhanced_barriers_requested() -> bool {
    static REQ: OnceLock<bool> = OnceLock::new();
    *REQ.get_or_init(|| {
        parse_env_flag(
            std::env::var("VICECITY_LS_ENHANCED_BARRIERS")
                .ok()
                .as_deref(),
        )
    })
}

/// Whether S9 Enhanced Barriers are active on this host device (requires
/// `VICECITY_LS_ENHANCED_BARRIERS=1` AND `Options12.EnhancedBarriersSupported` +
/// `ID3D12Device10` + `ID3D12GraphicsCommandList7`). Zero-cost atomic read when OFF.
#[inline]
pub(crate) fn ls_enhanced_barriers_active() -> bool {
    ENHANCED_BARRIERS_ACTIVE.load(Ordering::Relaxed)
}

/// Whether Enhanced Barriers are either already active or requested before
/// device initialization completed. Used by legacy mutual-exclusion guards
/// (`VICECITY_NARROW_BARRIERS`, `VICECITY_ALIAS_TARGETS`, `VICECITY_ASYNC_QUEUE`)
/// so they are cleanly disabled when S9 is active, while re-enabling normally
/// if S9 falls back on unsupported hardware.
#[inline]
pub(crate) fn ls_enhanced_barriers_active_or_pending() -> bool {
    if ENHANCED_BARRIERS_INITIALIZED.load(Ordering::Acquire) {
        ENHANCED_BARRIERS_ACTIVE.load(Ordering::Relaxed)
    } else {
        ls_enhanced_barriers_requested()
    }
}

static ENHANCED_BARRIERS_ACTIVE: AtomicBool = AtomicBool::new(false);
static ENHANCED_BARRIERS_INITIALIZED: AtomicBool = AtomicBool::new(false);

/// Initialize Enhanced Barriers state after device creation.
/// Returns true if active, false if fallen back to legacy barriers.
pub(crate) fn init_enhanced_barriers(
    device: &windows::Win32::Graphics::Direct3D12::ID3D12Device,
) -> bool {
    use std::sync::Once;
    static DONE: Once = Once::new();
    DONE.call_once(|| {
        if !ls_enhanced_barriers_requested() {
            ENHANCED_BARRIERS_ACTIVE.store(false, Ordering::Release);
            ENHANCED_BARRIERS_INITIALIZED.store(true, Ordering::Release);
            return;
        }

        match probe_enhanced_barriers_support(device) {
            Ok(dev10) => {
                ENHANCED_BARRIERS_ACTIVE.store(true, Ordering::Release);
                ENHANCED_BARRIERS_INITIALIZED.store(true, Ordering::Release);
                DEVICE10.set(dev10).ok();
                tracing::info!(
                    "VICECITY_LS_ENHANCED_BARRIERS on: D3D12 Enhanced Barriers (ID3D12Device10 + ID3D12GraphicsCommandList7, BarrierX pass-through + per-subresource layouts)"
                );
                log_legacy_conflicts();
            }
            Err(reason) => {
                ENHANCED_BARRIERS_ACTIVE.store(false, Ordering::Release);
                ENHANCED_BARRIERS_INITIALIZED.store(true, Ordering::Release);
                warn_fallback_once(&reason);
            }
        }
    });
    ls_enhanced_barriers_active()
}

fn probe_enhanced_barriers_support(
    device: &windows::Win32::Graphics::Direct3D12::ID3D12Device,
) -> Result<Option<windows::Win32::Graphics::Direct3D12::ID3D12Device10>, String> {
    use windows::Win32::Graphics::Direct3D12::{
        D3D12_COMMAND_LIST_TYPE_DIRECT, D3D12_FEATURE_D3D12_OPTIONS12,
        D3D12_FEATURE_DATA_D3D12_OPTIONS12, ID3D12CommandAllocator,
    };
    use windows::core::Interface;

    let mut options = D3D12_FEATURE_DATA_D3D12_OPTIONS12::default();
    let ok = unsafe {
        device
            .CheckFeatureSupport(
                D3D12_FEATURE_D3D12_OPTIONS12,
                (&raw mut options).cast(),
                size_of_val(&options) as u32,
            )
            .is_ok()
    };
    if !ok || !options.EnhancedBarriersSupported.as_bool() {
        return Err("D3D12_OPTIONS12.EnhancedBarriersSupported is false".to_owned());
    }

    let dev10 = device
        .cast::<windows::Win32::Graphics::Direct3D12::ID3D12Device10>()
        .ok();
    if dev10.is_none() {
        return Err("host device does not implement ID3D12Device10".to_owned());
    }

    // Verify command lists expose ID3D12GraphicsCommandList7.
    let list_ok: windows::core::Result<()> = (|| unsafe {
        let alloc: ID3D12CommandAllocator =
            device.CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT)?;
        let list: windows::Win32::Graphics::Direct3D12::ID3D12GraphicsCommandList =
            device.CreateCommandList(0, D3D12_COMMAND_LIST_TYPE_DIRECT, &alloc, None)?;
        let _ = list.Close();
        let _list7: windows::Win32::Graphics::Direct3D12::ID3D12GraphicsCommandList7 =
            list.cast()?;
        Ok(())
    })();
    list_ok.map_err(|e| {
        format!("host device's command lists are no ID3D12GraphicsCommandList7: {e}")
    })?;

    Ok(dev10)
}

/// Cached ID3D12Device10 probed during init (or cast from live host device if available).
/// Exposed for resource.rs, poolheap.rs, copyback.rs, formatviews.rs.
pub(crate) fn device10() -> Option<&'static windows::Win32::Graphics::Direct3D12::ID3D12Device10> {
    if let Some(dev) = DEVICE10.get() {
        return dev.as_ref();
    }
    crate::host::host().and_then(crate::host::Host::device10)
}

static DEVICE10: OnceLock<Option<windows::Win32::Graphics::Direct3D12::ID3D12Device10>> =
    OnceLock::new();

fn warn_fallback_once(reason: &str) {
    use std::sync::atomic::AtomicU64;
    static FALLBACK_COUNT: AtomicU64 = AtomicU64::new(0);
    static WARNED: std::sync::Once = std::sync::Once::new();
    let seen = FALLBACK_COUNT.fetch_add(1, Ordering::Relaxed) + 1;
    WARNED.call_once(|| {
        tracing::warn!(
            reason = %reason,
            repeats = seen,
            "VICECITY_LS_ENHANCED_BARRIERS=1 requested, but D3D12 enhanced barriers unavailable: falling back to legacy barriers"
        );
    });
}

/// Pure conflict classifier between S9 Enhanced Barriers and legacy barrier / aliasing flags.
/// Returns `(disable_narrow, disable_alias_rt)`.
#[inline]
pub(crate) const fn conflicts_legacy(enhanced: bool, narrow: bool, alias_rt: bool) -> (bool, bool) {
    (enhanced && narrow, enhanced && alias_rt)
}

/// Log ERROR for conflicting legacy flags when Enhanced Barriers are active.
fn log_legacy_conflicts() {
    let enhanced = ls_enhanced_barriers_active();
    if !enhanced {
        return;
    }
    static CHECKED: std::sync::Once = std::sync::Once::new();
    CHECKED.call_once(|| {
        let narrow = std::env::var("VICECITY_NARROW_BARRIERS").ok().is_some_and(|v| v.trim() == "1");
        let alias_rt = std::env::var("VICECITY_ALIAS_TARGETS").ok().is_some_and(|v| v.trim() == "1");
        let w6_postfx = std::env::var("VICECITY_W6_POSTFX_FAST").ok().is_some_and(|v| v.trim() == "1");
        let (disable_narrow, disable_alias_rt) = conflicts_legacy(enhanced, narrow, alias_rt);
        if disable_narrow {
            tracing::error!("VICECITY_LS_ENHANCED_BARRIERS=1 conflicts with VICECITY_NARROW_BARRIERS=1: disabling narrow barriers in favor of enhanced barriers");
        }
        if disable_alias_rt {
            tracing::error!("VICECITY_LS_ENHANCED_BARRIERS=1 conflicts with VICECITY_ALIAS_TARGETS=1: disabling alias targets in favor of enhanced barriers");
        }
        if w6_postfx {
            tracing::error!("VICECITY_LS_ENHANCED_BARRIERS=1 conflicts with VICECITY_W6_POSTFX_FAST=1: disabling postfx fast path in favor of enhanced barriers");
        }
    });
}

/// Whether the vicecity second DIRECT queue (`VICECITY_LS_QUEUES=1`) is enabled.
#[inline]
pub(crate) fn ls_queues_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| parse_env_flag(std::env::var("VICECITY_LS_QUEUES").ok().as_deref()))
}

/// Checks for conflicting legacy queue flags (`VICECITY_ASYNC_QUEUE`, `VICECITY_UPLOAD_QUEUE`)
/// when `VICECITY_LS_QUEUES=1` is active, logging an ERROR once per process.
pub(crate) fn ls_queues_check_legacy_conflicts() {
    if !ls_queues_on() {
        return;
    }
    static CHECKED: std::sync::Once = std::sync::Once::new();
    CHECKED.call_once(|| {
        let legacy_async = std::env::var("VICECITY_ASYNC_QUEUE").ok();
        // Parse async queue mode (simplified - just check if set to non-zero)
        let async_active = legacy_async.as_deref().is_some_and(|v| v.trim() != "0" && !v.trim().is_empty());
        let legacy_upload = std::env::var("VICECITY_UPLOAD_QUEUE")
            .ok()
            .and_then(|v| v.trim().parse::<u64>().ok())
            .is_some_and(|v| v != 0);
        if ls_queues_conflicts_legacy(true, async_active, legacy_upload) {
            tracing::error!(
                vicecity_async_queue = ?legacy_async,
                vicecity_upload_queue = legacy_upload,
                "VICECITY_LS_QUEUES=1 conflicts with legacy VICECITY_ASYNC_QUEUE / VICECITY_UPLOAD_QUEUE: disabling legacy queue flags in favor of vicecity second DIRECT queue"
            );
        }
    })
}

/// Pure conflict classifier for legacy queue flags.
#[inline]
pub(crate) const fn ls_queues_conflicts_legacy(
    ls_queues: bool,
    legacy_async: bool,
    legacy_upload: bool,
) -> bool {
    ls_queues && (legacy_async || legacy_upload)
}

/// Whether 8 subrender threads (`VICECITY_LS_SUBRENDER=1`) are enabled.
/// Requires enhanced barriers and 2nd DIRECT queue.
#[inline]
pub(crate) fn ls_subrender_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        if !ls_enhanced_barriers_active() || !ls_queues_on() {
            return false;
        }
        parse_env_flag(std::env::var("VICECITY_LS_SUBRENDER").ok().as_deref())
    })
}

/// Whether pipeline blob cache (`VICECITY_LS_PIPELINES=1`) is enabled.
/// Requires enhanced barriers.
#[inline]
pub(crate) fn ls_pipelines_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        if !ls_enhanced_barriers_active() {
            return false;
        }
        parse_env_flag(std::env::var("VICECITY_LS_PIPELINES").ok().as_deref())
    })
}

/// Whether Hardware RT (`VICECITY_HW_RT=1`) is enabled.
/// Requires: Enhanced Barriers + Multi-Queue + DXR 1.1 support.
#[inline]
pub(crate) fn hw_rt_on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        if !ls_enhanced_barriers_active() || !ls_queues_on() {
            return false;
        }
        parse_env_flag(std::env::var("VICECITY_HW_RT").ok().as_deref())
    })
}

/// Initialize the pipeline blob cache (S12) if enabled.
/// Creates the cache directory and initializes the blob store.
pub(crate) fn init_pipeline_cache(device: &windows::Win32::Graphics::Direct3D12::ID3D12Device) {
    if !ls_pipelines_on() {
        return;
    }
    // Create cache directory in %LOCALAPPDATA%\AGT6\pipeline_cache
    if let Some(local_app_data) = std::env::var_os("LOCALAPPDATA") {
        let cache_dir = std::path::Path::new(&local_app_data)
            .join("AGT6")
            .join("pipeline_cache");
        if let Err(e) = std::fs::create_dir_all(&cache_dir) {
            tracing::warn!(error = %e, "pipeline cache: failed to create cache directory");
        } else {
            crate::pipeline::use_pipeline_cache(cache_dir.clone());
            tracing::info!("pipeline cache: initialized at {:?}", cache_dir);
        }
    }

    // Set Windows identity for blob cache (used to detect stale blobs across driver updates)
    if let Ok(factory) = unsafe {
        windows::Win32::Graphics::Dxgi::CreateDXGIFactory2::<
            windows::Win32::Graphics::Dxgi::IDXGIFactory4,
        >(windows::Win32::Graphics::Dxgi::DXGI_CREATE_FACTORY_FLAGS(0))
    } {
        if let Ok(adapter) = unsafe {
            factory.EnumAdapterByLuid::<windows::Win32::Graphics::Dxgi::IDXGIAdapter1>(
                device.GetAdapterLuid(),
            )
        } {
            if let Ok(desc) = unsafe { adapter.GetDesc1() } {
                use windows::Win32::Graphics::Dxgi::IDXGIDevice;
                use windows::core::Interface;
                if let Ok(driver) = unsafe { adapter.CheckInterfaceSupport(&IDXGIDevice::IID) } {
                    // Convert wide string Description to bytes for hashing
                    let desc_bytes: Vec<u8> = desc
                        .Description
                        .iter()
                        .take_while(|&&c| c != 0)
                        .flat_map(|&c| c.to_le_bytes())
                        .collect();
                    let hash = blake3::hash(&desc_bytes);
                    let mut adapter_bytes = [0u8; 32];
                    adapter_bytes.copy_from_slice(&hash.as_bytes()[..32]);
                    let identity = crate::pipeline::WindowsIdentity {
                        adapter: adapter_bytes,
                        driver: driver as u64,
                        pix: false,
                    };
                    crate::pipeline::set_windows_identity(Some(identity));
                }
            }
        }
    }

    tracing::info!("pipeline cache: S12 binary PSO cache enabled");
}

#[cfg(test)]
mod tests {
    use super::{conflicts_legacy, ls_queues_conflicts_legacy, parse_env_flag};

    #[test]
    fn env_flag_reads_the_affirmative_spellings_and_trims() {
        assert!(parse_env_flag(Some("1")));
        assert!(parse_env_flag(Some("on")));
        assert!(parse_env_flag(Some("ON")));
        assert!(parse_env_flag(Some("true")));
        assert!(parse_env_flag(Some("TRUE")));
        assert!(parse_env_flag(Some("  on  ")));
        // Anything else, including absence, is off.
        assert!(!parse_env_flag(None));
        assert!(!parse_env_flag(Some("")));
        assert!(!parse_env_flag(Some("0")));
        assert!(!parse_env_flag(Some("off")));
        assert!(!parse_env_flag(Some("yes")));
        assert!(!parse_env_flag(Some("2")));
    }

    #[test]
    fn enhanced_barriers_disable_each_legacy_flag_only_when_active() {
        // Not active: nothing is disabled, whatever the legacy flags say.
        assert_eq!(conflicts_legacy(false, true, true), (false, false));
        // Active: each legacy flag is disabled iff it was set.
        assert_eq!(conflicts_legacy(true, false, false), (false, false));
        assert_eq!(conflicts_legacy(true, true, false), (true, false));
        assert_eq!(conflicts_legacy(true, false, true), (false, true));
        assert_eq!(conflicts_legacy(true, true, true), (true, true));
    }

    #[test]
    fn ls_queues_conflicts_only_when_on_and_a_legacy_queue_flag_is_set() {
        // Off: never conflicts.
        assert!(!ls_queues_conflicts_legacy(false, true, true));
        // On: conflicts if either legacy queue flag is set.
        assert!(!ls_queues_conflicts_legacy(true, false, false));
        assert!(ls_queues_conflicts_legacy(true, true, false));
        assert!(ls_queues_conflicts_legacy(true, false, true));
        assert!(ls_queues_conflicts_legacy(true, true, true));
    }
}
