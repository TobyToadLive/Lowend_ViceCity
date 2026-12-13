//! psoharness <adapter> <folder>: creates every dumped compute pipeline on the adapter.
use std::mem::ManuallyDrop;

use windows::Win32::Graphics::Direct3D::D3D_FEATURE_LEVEL_12_0;
use windows::Win32::Graphics::Direct3D12::*;
use windows::Win32::Graphics::Dxgi::{CreateDXGIFactory1, IDXGIFactory1};

fn main() -> windows::core::Result<()> {
    let mut args = std::env::args().skip(1);
    let adapter: u32 = args.next().and_then(|a| a.parse().ok()).expect("adapter index");
    let folder = args.next().expect("folder");
    // SAFETY: plain D3D12 creation with live data.
    unsafe {
        let factory: IDXGIFactory1 = CreateDXGIFactory1()?;
        let adapter = factory.EnumAdapters1(adapter)?;
        println!("{}", String::from_utf16_lossy(&adapter.GetDesc1()?.Description).trim_end_matches('\0'));
        let mut device: Option<ID3D12Device> = None;
        D3D12CreateDevice(&adapter, D3D_FEATURE_LEVEL_12_0, &mut device)?;
        let device = device.expect("device");
        let (mut ok, mut bad) = (0, Vec::new());
        let mut files: Vec<_> = std::fs::read_dir(&folder)
            .expect("folder")
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.extension().is_some_and(|x| x == "dxil"))
            .collect();
        files.sort();
        for path in files {
            let dxil = std::fs::read(&path).expect("dxil");
            let name = path.file_stem().unwrap().to_string_lossy().into_owned();
            let made = std::fs::read(path.with_extension("rs"))
                .map_err(|e| e.to_string())
                .and_then(|blob| {
                    let root: ID3D12RootSignature = device
                        .CreateRootSignature(0, &blob)
                        .map_err(|e| format!("root signature: {e}"))?;
                    let desc = D3D12_COMPUTE_PIPELINE_STATE_DESC {
                        pRootSignature: ManuallyDrop::new(Some(root)),
                        CS: D3D12_SHADER_BYTECODE {
                            pShaderBytecode: dxil.as_ptr().cast(),
                            BytecodeLength: dxil.len(),
                        },
                        ..Default::default()
                    };
                    let made = device
                        .CreateComputePipelineState::<ID3D12PipelineState>(&desc)
                        .map(drop)
                        .map_err(|e| format!("pipeline: {e}"));
                    drop(ManuallyDrop::into_inner(desc.pRootSignature));
                    made
                });
            match made {
                Ok(()) => ok += 1,
                Err(e) => bad.push(format!("{name}: {e}")),
            }
        }
        println!("built {ok}, refused {}", bad.len());
        for line in bad.iter().take(3) {
            println!("  {line}");
        }
    }
    Ok(())
}
