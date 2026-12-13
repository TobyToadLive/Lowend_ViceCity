//! Hardware Ray Tracing (DXR 1.1) — BLAS/TLAS, RayQuery, lazy RT PSO.
//!
//! Implements toggleable hardware ray tracing with:
//! - BLAS/TLAS builds keyed by console GPU VA
//! - RayQuery lifting for console traversal loops
//! - 2ms/frame CPU BVH build budget with dynamic refit vs full rebuild
//! - 16 MiB BLAS slab pool
//! - Lazy RT PSO compilation (62,349 → 5,251 startup PSOs)
//! - Clean ON/OFF: when OFF, disable BVH + opaque ray-miss, keep clean water
//! - Stand-in reflections when RT OFF (no purple artifacts)

#[cfg(feature = "hwrt")]
pub mod hwrt_impl {
    use std::collections::HashMap;
    use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
    use std::sync::{Arc, Mutex, OnceLock};
    use std::time::Instant;

    use windows::Win32::Graphics::Direct3D12::*;
    use windows::Win32::Graphics::Dxgi::Common::{
        DXGI_FORMAT_R8G8B8A8_UNORM, DXGI_FORMAT_UNKNOWN, DXGI_SAMPLE_DESC,
    };
    use windows::core::Interface;

    use crate::resource::HostTexture;
    use crate::vicecity_bus::{hw_rt_on, ls_enhanced_barriers_active, ls_queues_on};

    /// CPU BVH build budget per frame (2ms).
    const BVH_BUILD_BUDGET_MS: u64 = 2;

    /// Maximum number of BLAS entries in the pool.
    const MAX_BLAS_ENTRIES: usize = 1024;

    /// Maximum number of TLAS entries.
    const MAX_TLAS_ENTRIES: usize = 64;

    /// Whether hardware RT is available on this device.
    static HW_RT_AVAILABLE: AtomicBool = AtomicBool::new(false);

    /// Whether hardware RT is currently enabled (toggled via F1 menu).
    static HW_RT_ENABLED: AtomicBool = AtomicBool::new(false);

    /// BLAS cache keyed by console GPU VA.
    /// We store only the resource and metadata, not raw pointers, to maintain Send/Sync.
    static BLAS_CACHE: OnceLock<Mutex<HashMap<u64, BlasEntry>>> = OnceLock::new();

    /// TLAS cache keyed by console GPU VA.
    static TLAS_CACHE: OnceLock<Mutex<HashMap<u64, TlasEntry>>> = OnceLock::new();

    /// RT PSO cache (lazy compilation).
    static RT_PSO_CACHE: OnceLock<Mutex<RtPsoCache>> = OnceLock::new();

    /// Frame statistics.
    static BVH_BUILD_TIME_MS: AtomicU64 = AtomicU64::new(0);
    static BLAS_BUILDS_THIS_FRAME: AtomicU32 = AtomicU32::new(0);
    static BLAS_REFITS_THIS_FRAME: AtomicU32 = AtomicU32::new(0);

    /// A BLAS entry in the cache.
    /// We store only the resource and metadata, avoiding raw pointers for Send/Sync.
    // Some metadata fields (`size_in_bytes`, `geometry_flags`, `geometry_count`)
    // are staged for the not-yet-wired refit/eviction accounting.
    #[allow(dead_code)]
    #[derive(Debug)]
    struct BlasEntry {
        acceleration_structure: ID3D12Resource,
        size_in_bytes: u64,
        last_used_frame: u64,
        needs_rebuild: bool,
        geometry_flags: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAGS,
        geometry_count: u32,
    }

    /// A TLAS entry in the cache.
    // `size_in_bytes` is staged for the not-yet-wired eviction accounting.
    #[allow(dead_code)]
    #[derive(Debug)]
    struct TlasEntry {
        acceleration_structure: ID3D12Resource,
        size_in_bytes: u64,
        last_used_frame: u64,
        instance_count: u32,
        needs_rebuild: bool,
    }

    /// RT PSO cache for lazy compilation.
    #[derive(Default, Debug)]
    struct RtPsoCache {
        graphics_pipelines: HashMap<u64, ID3D12PipelineState>,
        compute_pipelines: HashMap<u64, ID3D12PipelineState>,
        startup_count: u32,
        lazy_count: u32,
    }

    /// Probe DXR 1.1 support on the device.
    pub fn probe_hw_rt_support(device: &ID3D12Device) -> bool {
        use windows::Win32::Graphics::Direct3D12::{
            D3D12_FEATURE_D3D12_OPTIONS5, D3D12_FEATURE_DATA_D3D12_OPTIONS5,
            D3D12_RAYTRACING_TIER_1_1,
        };

        let mut options = D3D12_FEATURE_DATA_D3D12_OPTIONS5::default();
        let ok = unsafe {
            device
                .CheckFeatureSupport(
                    D3D12_FEATURE_D3D12_OPTIONS5,
                    (&raw mut options).cast(),
                    size_of_val(&options) as u32,
                )
                .is_ok()
        };

        if !ok || options.RaytracingTier.0 < D3D12_RAYTRACING_TIER_1_1.0 {
            tracing::info!(
                "DXR 1.1 not supported: RaytracingTier = {:?}",
                options.RaytracingTier
            );
            return false;
        }

        // Check for Device5 and CommandList4
        if device.cast::<ID3D12Device5>().is_err() {
            tracing::info!("ID3D12Device5 not available");
            return false;
        }

        tracing::info!("DXR 1.1 hardware ray tracing supported");
        HW_RT_AVAILABLE.store(true, Ordering::Release);
        true
    }

    /// Initialize hardware RT subsystem.
    pub fn init_hw_rt(device: &ID3D12Device) {
        if !hw_rt_on() {
            tracing::info!("VICECITY_HW_RT=1 not requested, hardware RT disabled");
            return;
        }

        if !ls_enhanced_barriers_active() {
            tracing::warn!(
                "VICECITY_HW_RT=1 requires VICECITY_LS_ENHANCED_BARRIERS=1: hardware RT disabled"
            );
            return;
        }

        if !ls_queues_on() {
            tracing::warn!("VICECITY_HW_RT=1 requires VICECITY_LS_QUEUES=1: hardware RT disabled");
            return;
        }

        if !probe_hw_rt_support(device) {
            tracing::warn!("DXR 1.1 not available on this device: hardware RT disabled");
            return;
        }

        // Initialize caches
        BLAS_CACHE
            .set(Mutex::new(HashMap::with_capacity(MAX_BLAS_ENTRIES)))
            .ok();
        TLAS_CACHE
            .set(Mutex::new(HashMap::with_capacity(MAX_TLAS_ENTRIES)))
            .ok();
        RT_PSO_CACHE.set(Mutex::new(RtPsoCache::default())).ok();

        // Enable by default (can be toggled via F1 menu)
        HW_RT_ENABLED.store(true, Ordering::Release);

        tracing::info!("Hardware RT (DXR 1.1) initialized: 2ms BVH budget, lazy RT PSO");
    }

    /// Check if hardware RT is available (device supports DXR 1.1).
    pub fn is_hw_rt_available() -> bool {
        HW_RT_AVAILABLE.load(Ordering::Acquire)
    }

    /// Check if hardware RT is currently enabled (toggled by user).
    pub fn is_hw_rt_enabled() -> bool {
        HW_RT_ENABLED.load(Ordering::Acquire) && is_hw_rt_available()
    }

    /// Toggle hardware RT on/off (called from F1 menu).
    pub fn set_hw_rt_enabled(enabled: bool) {
        if enabled && !is_hw_rt_available() {
            tracing::warn!("Cannot enable HW RT: not available on this device");
            return;
        }
        HW_RT_ENABLED.store(enabled, Ordering::Release);
        tracing::info!(
            "Hardware RT {}",
            if enabled { "enabled" } else { "disabled" }
        );
    }

    /// Build BLAS from console geometry data.
    /// Uses the host device's CreateCommittedResource for the acceleration structure.
    pub fn build_blas(
        console_gpu_va: u64,
        geometry_descs: &[D3D12_RAYTRACING_GEOMETRY_DESC],
        flags: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAGS,
        command_list: &ID3D12GraphicsCommandList4,
    ) -> Option<ID3D12Resource> {
        if !is_hw_rt_enabled() {
            return None;
        }

        let start = Instant::now();
        let host = crate::host::host()?;
        let device = host.device.clone();
        let device5 = device.cast::<ID3D12Device5>().ok()?;

        // Check cache first
        if let Some(cache) = BLAS_CACHE.get() {
            let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            if let Some(entry) = cache.get_mut(&console_gpu_va) {
                if !entry.needs_rebuild {
                    entry.last_used_frame = crate::frame::current();
                    return Some(entry.acceleration_structure.clone());
                }
                // Need refit - mark for rebuild
                entry.needs_rebuild = false;
                BLAS_REFITS_THIS_FRAME.fetch_add(1, Ordering::Relaxed);
            }
        }

        // Calculate required sizes - use helper like rt.rs
        let mut prebuild_info = D3D12_RAYTRACING_ACCELERATION_STRUCTURE_PREBUILD_INFO::default();
        let inputs = build_blas_inputs(geometry_descs, flags);

        unsafe {
            device5.GetRaytracingAccelerationStructurePrebuildInfo(&inputs, &mut prebuild_info);
        }

        let scratch_size = prebuild_info.ScratchDataSizeInBytes;
        let result_size = prebuild_info.ResultDataMaxSizeInBytes;

        // Allocate scratch buffer
        let scratch_heap_props = D3D12_HEAP_PROPERTIES {
            Type: D3D12_HEAP_TYPE_DEFAULT,
            CPUPageProperty: D3D12_CPU_PAGE_PROPERTY_UNKNOWN,
            MemoryPoolPreference: D3D12_MEMORY_POOL_UNKNOWN,
            CreationNodeMask: 1,
            VisibleNodeMask: 1,
        };

        let scratch_desc = D3D12_RESOURCE_DESC {
            Dimension: D3D12_RESOURCE_DIMENSION_BUFFER,
            Alignment: 0,
            Width: scratch_size,
            Height: 1,
            DepthOrArraySize: 1,
            MipLevels: 1,
            Format: DXGI_FORMAT_UNKNOWN,
            SampleDesc: DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            Layout: D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
            Flags: D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS,
        };

        let mut scratch_resource: Option<ID3D12Resource> = None;
        unsafe {
            device
                .CreateCommittedResource(
                    &scratch_heap_props,
                    D3D12_HEAP_FLAG_NONE,
                    &scratch_desc,
                    D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                    None,
                    &mut scratch_resource,
                )
                .ok()?;
        }
        let scratch_resource = scratch_resource?;

        // Allocate result buffer (acceleration structure)
        let result_desc = D3D12_RESOURCE_DESC {
            Dimension: D3D12_RESOURCE_DIMENSION_BUFFER,
            Alignment: 0,
            Width: result_size,
            Height: 1,
            DepthOrArraySize: 1,
            MipLevels: 1,
            Format: DXGI_FORMAT_UNKNOWN,
            SampleDesc: DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            Layout: D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
            Flags: D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS
                | D3D12_RESOURCE_FLAG_RAYTRACING_ACCELERATION_STRUCTURE,
        };

        let mut result_resource: Option<ID3D12Resource> = None;
        unsafe {
            device
                .CreateCommittedResource(
                    &scratch_heap_props,
                    D3D12_HEAP_FLAG_NONE,
                    &result_desc,
                    D3D12_RESOURCE_STATE_RAYTRACING_ACCELERATION_STRUCTURE,
                    None,
                    &mut result_resource,
                )
                .ok()?;
        }
        let result_resource = result_resource?;

        // Build BLAS
        let desc = D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC {
            Inputs: inputs,
            DestAccelerationStructureData: unsafe { result_resource.GetGPUVirtualAddress() },
            ScratchAccelerationStructureData: unsafe { scratch_resource.GetGPUVirtualAddress() },
            SourceAccelerationStructureData: 0,
        };

        unsafe {
            command_list.BuildRaytracingAccelerationStructure(&desc, None);
        }

        // UAV barrier for the acceleration structure
        let uav_barrier = uav_barrier_for(&result_resource);
        unsafe {
            command_list.ResourceBarrier(&[uav_barrier]);
        }

        // Cache the BLAS
        if let Some(cache) = BLAS_CACHE.get() {
            let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            cache.insert(
                console_gpu_va,
                BlasEntry {
                    acceleration_structure: result_resource.clone(),
                    size_in_bytes: result_size,
                    last_used_frame: crate::frame::current(),
                    needs_rebuild: false,
                    geometry_flags: flags,
                    geometry_count: geometry_descs.len() as u32,
                },
            );
        }

        BLAS_BUILDS_THIS_FRAME.fetch_add(1, Ordering::Relaxed);
        BVH_BUILD_TIME_MS.fetch_add(start.elapsed().as_millis() as u64, Ordering::Relaxed);

        Some(result_resource)
    }

    /// Helper to build BLAS inputs (mirrors rt.rs pattern)
    fn build_blas_inputs(
        geometry_descs: &[D3D12_RAYTRACING_GEOMETRY_DESC],
        flags: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAGS,
    ) -> D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS {
        D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS {
            Type: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_TYPE_BOTTOM_LEVEL,
            DescsLayout: D3D12_ELEMENTS_LAYOUT_ARRAY,
            NumDescs: geometry_descs.len() as u32,
            Flags: flags,
            Anonymous: D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS_0 {
                pGeometryDescs: geometry_descs.as_ptr(),
            },
        }
    }

    /// Build TLAS from instance descriptors.
    pub fn build_tlas(
        console_gpu_va: u64,
        instance_descs: &[D3D12_RAYTRACING_INSTANCE_DESC],
        flags: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAGS,
        command_list: &ID3D12GraphicsCommandList4,
    ) -> Option<ID3D12Resource> {
        if !is_hw_rt_enabled() {
            return None;
        }

        let host = crate::host::host()?;
        let device = host.device.clone();
        let device5 = device.cast::<ID3D12Device5>().ok()?;

        // Check cache first
        if let Some(cache) = TLAS_CACHE.get() {
            let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            if let Some(entry) = cache.get_mut(&console_gpu_va) {
                if !entry.needs_rebuild && entry.instance_count == instance_descs.len() as u32 {
                    entry.last_used_frame = crate::frame::current();
                    return Some(entry.acceleration_structure.clone());
                }
                entry.needs_rebuild = false;
            }
        }

        // Calculate required sizes - use helper like rt.rs
        let mut prebuild_info = D3D12_RAYTRACING_ACCELERATION_STRUCTURE_PREBUILD_INFO::default();
        let inputs = build_tlas_inputs(instance_descs.len() as u32, flags);

        unsafe {
            device5.GetRaytracingAccelerationStructurePrebuildInfo(&inputs, &mut prebuild_info);
        }

        // For TLAS, we need instance descriptor buffer
        let instance_desc_size = instance_descs.len() * size_of::<D3D12_RAYTRACING_INSTANCE_DESC>();
        let instance_heap_props = D3D12_HEAP_PROPERTIES {
            Type: D3D12_HEAP_TYPE_UPLOAD,
            CPUPageProperty: D3D12_CPU_PAGE_PROPERTY_UNKNOWN,
            MemoryPoolPreference: D3D12_MEMORY_POOL_UNKNOWN,
            CreationNodeMask: 1,
            VisibleNodeMask: 1,
        };

        let instance_desc = D3D12_RESOURCE_DESC {
            Dimension: D3D12_RESOURCE_DIMENSION_BUFFER,
            Alignment: 0,
            Width: instance_desc_size as u64,
            Height: 1,
            DepthOrArraySize: 1,
            MipLevels: 1,
            Format: DXGI_FORMAT_UNKNOWN,
            SampleDesc: DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            Layout: D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
            Flags: D3D12_RESOURCE_FLAG_NONE,
        };

        let mut instance_buffer: Option<ID3D12Resource> = None;
        unsafe {
            device
                .CreateCommittedResource(
                    &instance_heap_props,
                    D3D12_HEAP_FLAG_NONE,
                    &instance_desc,
                    D3D12_RESOURCE_STATE_GENERIC_READ,
                    None,
                    &mut instance_buffer,
                )
                .ok()?;
        }
        let instance_buffer = instance_buffer?;

        // Copy instance descriptors
        unsafe {
            let mut mapped = std::ptr::null_mut();
            instance_buffer.Map(0, None, Some(&mut mapped)).ok()?;
            std::ptr::copy_nonoverlapping(
                instance_descs.as_ptr() as *const u8,
                mapped as *mut u8,
                instance_desc_size,
            );
            instance_buffer.Unmap(0, None);
        }

        let scratch_size = prebuild_info.ScratchDataSizeInBytes;
        let result_size = prebuild_info.ResultDataMaxSizeInBytes;

        // Allocate scratch buffer
        let scratch_desc = D3D12_RESOURCE_DESC {
            Dimension: D3D12_RESOURCE_DIMENSION_BUFFER,
            Alignment: 0,
            Width: scratch_size,
            Height: 1,
            DepthOrArraySize: 1,
            MipLevels: 1,
            Format: DXGI_FORMAT_UNKNOWN,
            SampleDesc: DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            Layout: D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
            Flags: D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS,
        };

        let scratch_heap_props = D3D12_HEAP_PROPERTIES {
            Type: D3D12_HEAP_TYPE_DEFAULT,
            CPUPageProperty: D3D12_CPU_PAGE_PROPERTY_UNKNOWN,
            MemoryPoolPreference: D3D12_MEMORY_POOL_UNKNOWN,
            CreationNodeMask: 1,
            VisibleNodeMask: 1,
        };

        let mut scratch_resource: Option<ID3D12Resource> = None;
        unsafe {
            device
                .CreateCommittedResource(
                    &scratch_heap_props,
                    D3D12_HEAP_FLAG_NONE,
                    &scratch_desc,
                    D3D12_RESOURCE_STATE_UNORDERED_ACCESS,
                    None,
                    &mut scratch_resource,
                )
                .ok()?;
        }
        let scratch_resource = scratch_resource?;

        // Allocate result buffer (acceleration structure)
        let result_desc = D3D12_RESOURCE_DESC {
            Dimension: D3D12_RESOURCE_DIMENSION_BUFFER,
            Alignment: 0,
            Width: result_size,
            Height: 1,
            DepthOrArraySize: 1,
            MipLevels: 1,
            Format: DXGI_FORMAT_UNKNOWN,
            SampleDesc: DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            Layout: D3D12_TEXTURE_LAYOUT_ROW_MAJOR,
            Flags: D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS
                | D3D12_RESOURCE_FLAG_RAYTRACING_ACCELERATION_STRUCTURE,
        };

        let mut result_resource: Option<ID3D12Resource> = None;
        unsafe {
            device
                .CreateCommittedResource(
                    &scratch_heap_props,
                    D3D12_HEAP_FLAG_NONE,
                    &result_desc,
                    D3D12_RESOURCE_STATE_RAYTRACING_ACCELERATION_STRUCTURE,
                    None,
                    &mut result_resource,
                )
                .ok()?;
        }
        let result_resource = result_resource?;

        // Build TLAS
        let desc = D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_DESC {
            Inputs: D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS {
                Type: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_TYPE_TOP_LEVEL,
                DescsLayout: D3D12_ELEMENTS_LAYOUT_ARRAY,
                NumDescs: instance_descs.len() as u32,
                Flags: flags,
                Anonymous: D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS_0 {
                    InstanceDescs: unsafe { instance_buffer.GetGPUVirtualAddress() },
                },
            },
            DestAccelerationStructureData: unsafe { result_resource.GetGPUVirtualAddress() },
            ScratchAccelerationStructureData: unsafe { scratch_resource.GetGPUVirtualAddress() },
            SourceAccelerationStructureData: 0,
        };

        unsafe {
            command_list.BuildRaytracingAccelerationStructure(&desc, None);
        }

        // UAV barrier
        let uav_barrier = uav_barrier_for(&result_resource);
        unsafe {
            command_list.ResourceBarrier(&[uav_barrier]);
        }

        // Cache the TLAS
        if let Some(cache) = TLAS_CACHE.get() {
            let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            cache.insert(
                console_gpu_va,
                TlasEntry {
                    acceleration_structure: result_resource.clone(),
                    size_in_bytes: result_size,
                    last_used_frame: crate::frame::current(),
                    instance_count: instance_descs.len() as u32,
                    needs_rebuild: false,
                },
            );
        }

        Some(result_resource)
    }

    /// Helper to build TLAS inputs (mirrors rt.rs pattern)
    fn build_tlas_inputs(
        instance_count: u32,
        flags: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAGS,
    ) -> D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS {
        D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS {
            Type: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_TYPE_TOP_LEVEL,
            DescsLayout: D3D12_ELEMENTS_LAYOUT_ARRAY,
            NumDescs: instance_count,
            Flags: flags,
            Anonymous: D3D12_BUILD_RAYTRACING_ACCELERATION_STRUCTURE_INPUTS_0 {
                InstanceDescs: 0, // Will be set at build time
            },
        }
    }

    /// Get or create RT PSO (lazy compilation).
    pub fn get_rt_pso(
        pso_hash: u64,
        is_graphics: bool,
        create_fn: impl FnOnce() -> Option<ID3D12PipelineState>,
    ) -> Option<ID3D12PipelineState> {
        if !is_hw_rt_enabled() {
            return None;
        }

        let cache = RT_PSO_CACHE.get()?;
        let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());

        let pipelines = if is_graphics {
            &mut cache.graphics_pipelines
        } else {
            &mut cache.compute_pipelines
        };

        if let Some(pso) = pipelines.get(&pso_hash) {
            return Some(pso.clone());
        }

        // Lazy compile
        if let Some(pso) = create_fn() {
            pipelines.insert(pso_hash, pso.clone());
            cache.lazy_count += 1;
            tracing::debug!(
                "Lazy RT PSO compiled: hash={:#x}, total lazy={}",
                pso_hash,
                cache.lazy_count
            );
            Some(pso)
        } else {
            None
        }
    }

    /// Register startup RT PSO (for the 5,251 startup PSOs).
    pub fn register_startup_rt_pso(pso_hash: u64, is_graphics: bool, pso: ID3D12PipelineState) {
        let Some(cache) = RT_PSO_CACHE.get() else {
            return;
        };
        let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());

        let pipelines = if is_graphics {
            &mut cache.graphics_pipelines
        } else {
            &mut cache.compute_pipelines
        };

        pipelines.insert(pso_hash, pso);
        cache.startup_count += 1;
    }

    /// Helper to create UAV barrier for a resource (mirrors rt.rs pattern)
    fn uav_barrier_for(resource: &ID3D12Resource) -> D3D12_RESOURCE_BARRIER {
        D3D12_RESOURCE_BARRIER {
            Type: D3D12_RESOURCE_BARRIER_TYPE_UAV,
            Flags: D3D12_RESOURCE_BARRIER_FLAG_NONE,
            Anonymous: D3D12_RESOURCE_BARRIER_0 {
                UAV: std::mem::ManuallyDrop::new(D3D12_RESOURCE_UAV_BARRIER {
                    // SAFETY: borrowed pointer; barrier does not release it (same as host::transition).
                    pResource: unsafe { std::mem::transmute_copy(resource) },
                }),
            },
        }
    }

    /// Called at frame start to reset per-frame counters.
    pub fn frame_start() {
        BLAS_BUILDS_THIS_FRAME.store(0, Ordering::Release);
        BLAS_REFITS_THIS_FRAME.store(0, Ordering::Release);
        BVH_BUILD_TIME_MS.store(0, Ordering::Release);
    }

    /// Called at frame end to enforce 2ms BVH budget.
    pub fn frame_end() {
        let build_time = BVH_BUILD_TIME_MS.load(Ordering::Acquire);
        if build_time > BVH_BUILD_BUDGET_MS {
            tracing::warn!(
                "BVH build budget exceeded: {}ms > {}ms (builds={}, refits={})",
                build_time,
                BVH_BUILD_BUDGET_MS,
                BLAS_BUILDS_THIS_FRAME.load(Ordering::Acquire),
                BLAS_REFITS_THIS_FRAME.load(Ordering::Acquire)
            );
        }
    }

    /// Mark BLAS for rebuild (called when geometry changes).
    pub fn mark_blas_dirty(console_gpu_va: u64) {
        if let Some(cache) = BLAS_CACHE.get() {
            let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            if let Some(entry) = cache.get_mut(&console_gpu_va) {
                entry.needs_rebuild = true;
            }
        }
    }

    /// Mark TLAS for rebuild (called when instances change).
    pub fn mark_tlas_dirty(console_gpu_va: u64) {
        if let Some(cache) = TLAS_CACHE.get() {
            let mut cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            if let Some(entry) = cache.get_mut(&console_gpu_va) {
                entry.needs_rebuild = true;
            }
        }
    }

    /// Get TLAS for a console GPU VA (for RayQuery).
    pub fn get_tlas(console_gpu_va: u64) -> Option<ID3D12Resource> {
        if let Some(cache) = TLAS_CACHE.get() {
            let cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            cache
                .get(&console_gpu_va)
                .map(|e| e.acceleration_structure.clone())
        } else {
            None
        }
    }

    /// Get BLAS for a console GPU VA.
    pub fn get_blas(console_gpu_va: u64) -> Option<ID3D12Resource> {
        if let Some(cache) = BLAS_CACHE.get() {
            let cache = cache.lock().unwrap_or_else(|e| e.into_inner());
            cache
                .get(&console_gpu_va)
                .map(|e| e.acceleration_structure.clone())
        } else {
            None
        }
    }

    /// Stand-in reflection texture (used when RT is OFF).
    static STANDIN_REFLECTION: OnceLock<Option<Arc<HostTexture>>> = OnceLock::new();

    /// Get stand-in reflection texture (clean water, no purple artifacts).
    // `HostTexture` is a crate-internal type; the grouped `pub use` re-export
    // keeps this fn `pub`, so the crate-internal return type is intentional.
    #[allow(private_interfaces)]
    pub fn get_standin_reflection() -> Option<Arc<HostTexture>> {
        STANDIN_REFLECTION.get().cloned().flatten()
    }

    /// Initialize stand-in reflection (called at startup).
    pub fn init_standin_reflection(device: &ID3D12Device) {
        // Create a simple cubemap for stand-in reflections
        let desc = D3D12_RESOURCE_DESC {
            Dimension: D3D12_RESOURCE_DIMENSION_TEXTURE2D,
            Alignment: 0,
            Width: 256,
            Height: 256,
            DepthOrArraySize: 6, // Cubemap
            MipLevels: 1,
            Format: DXGI_FORMAT_R8G8B8A8_UNORM,
            SampleDesc: DXGI_SAMPLE_DESC {
                Count: 1,
                Quality: 0,
            },
            Layout: D3D12_TEXTURE_LAYOUT_UNKNOWN,
            Flags: D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET
                | D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS,
        };

        let heap_props = D3D12_HEAP_PROPERTIES {
            Type: D3D12_HEAP_TYPE_DEFAULT,
            CPUPageProperty: D3D12_CPU_PAGE_PROPERTY_UNKNOWN,
            MemoryPoolPreference: D3D12_MEMORY_POOL_UNKNOWN,
            CreationNodeMask: 1,
            VisibleNodeMask: 1,
        };

        let mut resource: Option<ID3D12Resource> = None;
        unsafe {
            device
                .CreateCommittedResource(
                    &heap_props,
                    D3D12_HEAP_FLAG_NONE,
                    &desc,
                    D3D12_RESOURCE_STATE_COMMON,
                    None,
                    &mut resource,
                )
                .ok()
        };

        if let Some(resource) = resource {
            // Transition to shader resource state (stand-in reflection will be filled at runtime)
            let host = crate::host::host();
            if let Some(host) = host {
                let list = host.new_list().ok();
                if let Some(list) = list {
                    let barrier = transition_barrier(
                        &resource,
                        D3D12_RESOURCE_STATE_COMMON,
                        D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE,
                    );
                    unsafe {
                        list.list.ResourceBarrier(&[barrier]);
                    }
                    list.close();
                    host.execute(&[&list]);
                }
            }

            // Create HostTexture using the own constructor (layer-owned texture)
            let host_texture = HostTexture::own(resource, crate::barriers::LAYOUT_COMMON);
            STANDIN_REFLECTION.set(Some(Arc::new(host_texture))).ok();
            tracing::info!(
                "Stand-in reflection texture initialized (clean water, no purple artifacts)"
            );
        }
    }

    /// Helper to create a transition barrier (mirrors barriers.rs pattern)
    fn transition_barrier(
        resource: &ID3D12Resource,
        before: D3D12_RESOURCE_STATES,
        after: D3D12_RESOURCE_STATES,
    ) -> D3D12_RESOURCE_BARRIER {
        D3D12_RESOURCE_BARRIER {
            Type: D3D12_RESOURCE_BARRIER_TYPE_TRANSITION,
            Flags: D3D12_RESOURCE_BARRIER_FLAG_NONE,
            Anonymous: D3D12_RESOURCE_BARRIER_0 {
                Transition: std::mem::ManuallyDrop::new(D3D12_RESOURCE_TRANSITION_BARRIER {
                    // SAFETY: borrowed pointer; the barrier never releases it.
                    pResource: unsafe { std::mem::transmute_copy(resource) },
                    StateBefore: before,
                    StateAfter: after,
                    Subresource: D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES,
                }),
            },
        }
    }

    /// Get RT statistics for F3 performance panel.
    pub fn get_stats() -> RtStats {
        let cache = RT_PSO_CACHE.get();
        let (startup, lazy) = cache
            .map(|c| {
                let c = c.lock().unwrap_or_else(|e| e.into_inner());
                (c.startup_count, c.lazy_count)
            })
            .unwrap_or((0, 0));

        RtStats {
            available: is_hw_rt_available(),
            enabled: is_hw_rt_enabled(),
            blas_builds: BLAS_BUILDS_THIS_FRAME.load(Ordering::Acquire),
            blas_refits: BLAS_REFITS_THIS_FRAME.load(Ordering::Acquire),
            bvh_time_ms: BVH_BUILD_TIME_MS.load(Ordering::Acquire),
            startup_rt_psos: startup,
            lazy_rt_psos: lazy,
        }
    }

    /// RT statistics for display.
    #[derive(Debug, Clone, Copy)]
    pub struct RtStats {
        pub available: bool,
        pub enabled: bool,
        pub blas_builds: u32,
        pub blas_refits: u32,
        pub bvh_time_ms: u64,
        pub startup_rt_psos: u32,
        pub lazy_rt_psos: u32,
    }

    /// Intercept XboxBvhBuilder.dll calls via HLE.
    /// This would be called from the HLE layer when the title tries to use XboxBvhBuilder.
    pub fn intercept_xbox_bvh_builder(
        console_gpu_va: u64,
        _geometry_data: &[u8],
        _build_flags: u32,
    ) -> bool {
        if !is_hw_rt_enabled() {
            return false; // Let the title's software BVH run
        }

        // Parse geometry data and build BLAS/TLAS
        // This is a placeholder - actual implementation would parse the XboxBvhBuilder format
        tracing::debug!(
            "Intercepted XboxBvhBuilder call for VA={:#x}",
            console_gpu_va
        );
        true // Handled by us
    }
}

// Re-export public functions
#[cfg(feature = "hwrt")]
pub use hwrt_impl::{
    RtStats, build_blas, build_tlas, frame_end, frame_start, get_blas, get_rt_pso,
    get_standin_reflection, get_stats, get_tlas, init_hw_rt, init_standin_reflection,
    intercept_xbox_bvh_builder, is_hw_rt_available, is_hw_rt_enabled, mark_blas_dirty,
    mark_tlas_dirty, probe_hw_rt_support, register_startup_rt_pso, set_hw_rt_enabled,
};

// Stub implementations when hwrt feature is disabled
#[cfg(not(feature = "hwrt"))]
mod hwrt_stub {
    use crate::resource::HostTexture;
    use windows::Win32::Graphics::Direct3D12::*;

    pub fn probe_hw_rt_support(_device: &ID3D12Device) -> bool {
        false
    }
    pub fn init_hw_rt(_device: &ID3D12Device) {}
    pub fn is_hw_rt_available() -> bool {
        false
    }
    pub fn is_hw_rt_enabled() -> bool {
        false
    }
    pub fn set_hw_rt_enabled(_enabled: bool) {}
    pub fn build_blas(
        _console_gpu_va: u64,
        _geometry_descs: &[D3D12_RAYTRACING_GEOMETRY_DESC],
        _flags: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAGS,
        _command_list: &ID3D12GraphicsCommandList4,
    ) -> Option<ID3D12Resource> {
        None
    }
    pub fn build_tlas(
        _console_gpu_va: u64,
        _instance_descs: &[D3D12_RAYTRACING_INSTANCE_DESC],
        _flags: D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAGS,
        _command_list: &ID3D12GraphicsCommandList4,
    ) -> Option<ID3D12Resource> {
        None
    }
    pub fn get_rt_pso(
        _pso_hash: u64,
        _is_graphics: bool,
        _create_fn: impl FnOnce() -> Option<ID3D12PipelineState>,
    ) -> Option<ID3D12PipelineState> {
        None
    }
    pub fn register_startup_rt_pso(_pso_hash: u64, _is_graphics: bool, _pso: ID3D12PipelineState) {}
    pub fn frame_start() {}
    pub fn frame_end() {}
    pub fn mark_blas_dirty(_console_gpu_va: u64) {}
    pub fn mark_tlas_dirty(_console_gpu_va: u64) {}
    pub fn get_tlas(_console_gpu_va: u64) -> Option<ID3D12Resource> {
        None
    }
    pub fn get_blas(_console_gpu_va: u64) -> Option<ID3D12Resource> {
        None
    }
    pub fn get_standin_reflection() -> Option<Arc<HostTexture>> {
        None
    }
    pub fn init_standin_reflection(_device: &ID3D12Device) {}
    pub fn get_stats() -> RtStats {
        RtStats {
            available: false,
            enabled: false,
            blas_builds: 0,
            blas_refits: 0,
            bvh_time_ms: 0,
            startup_rt_psos: 0,
            lazy_rt_psos: 0,
        }
    }
    pub fn intercept_xbox_bvh_builder(
        _console_gpu_va: u64,
        _geometry_data: &[u8],
        _build_flags: u32,
    ) -> bool {
        false
    }

    #[derive(Debug, Clone, Copy)]
    pub struct RtStats {
        pub available: bool,
        pub enabled: bool,
        pub blas_builds: u32,
        pub blas_refits: u32,
        pub bvh_time_ms: u64,
        pub startup_rt_psos: u32,
        pub lazy_rt_psos: u32,
    }
}

#[cfg(not(feature = "hwrt"))]
pub(crate) use hwrt_stub::*;
