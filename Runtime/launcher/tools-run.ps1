# tools-run.ps1: the long jobs of the Tools page, run in their own console window (so the launcher stays usable and a UAC prompt or a download has somewhere to talk).
#   tools-run.ps1 -Action Upscalers [-Dlss -Fsr -FrameGen]     download the missing upscaler / frame generation files (SHA-256 checked)
#   tools-run.ps1 -Action ShaderHeap -Mb 1024|2048             the NVIDIA driver shader heap for the game (one UAC prompt)
param([Parameter(Mandatory)][ValidateSet('Upscalers', 'ShaderHeap')][string]$Action, [int]$Mb = 2048, [switch]$Dlss, [switch]$Fsr, [switch]$FrameGen)
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'vc-config.ps1'); . (Join-Path $PSScriptRoot 'vc-tools.ps1')
try {
    switch ($Action) {
        'Upscalers' {
            if (-not ($Dlss -or $Fsr -or $FrameGen)) { $Dlss = $true; $Fsr = $true; $FrameGen = $true }
            $n = Install-VcUpscalerFiles -Dlss:$Dlss -Fsr:$Fsr -FrameGen:$FrameGen -Bin (Join-Path $script:VcProgram 'bin') -Progress { param($m) Write-Host $m }
            Write-Host ("Done: $n file(s) written, every one checked against its pinned SHA-256.") -ForegroundColor Green
        }
        'ShaderHeap' {
            Write-Host "Setting the NVIDIA shader heap of the game to $Mb MiB (Windows asks for administrator rights once) ..."
            if (Set-VcShaderHeap -Mb $Mb) { Write-Host 'Done. The new size is used the next time the game starts.' -ForegroundColor Green } else { Write-Host 'The driver refused or the prompt was cancelled: nothing changed.' -ForegroundColor Yellow }
        }
    }
} catch { Write-Host ('FAILED: ' + $_.Exception.Message) -ForegroundColor Red }
Read-Host 'Press Enter to close this window'