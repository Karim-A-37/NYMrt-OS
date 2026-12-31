# launch-nymrt.ps1 — Lightweight 1-click launcher for NYMrt.vmx (zero installs on Windows)
# Usage: .\windows\launch-nymrt.ps1 -VmxPath "D:\OSs\NYMrt Os\NYMrt.vmx"

param(
    [Parameter(Mandatory = $true)]
    [string]$VmxPath
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -Path $VmxPath -PathType Leaf)) {
    throw "VMX file not found: $VmxPath"
}

$candidates = @(
    "C:\Program Files (x86)\VMware\VMware Workstation\vmplayer.exe",
    "C:\Program Files (x86)\VMware\VMware Player\vmplayer.exe",
    "C:\Program Files\VMware\VMware Workstation\vmplayer.exe",
    "C:\Program Files (x86)\VMware\VMware Workstation\vmrun.exe"
)

$launcher = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $launcher) {
    throw "VMware Player/Workstation binary not found. Open '$VmxPath' directly in VMware."
}

if ($launcher.EndsWith("vmrun.exe")) {
    & $launcher -T ws start $VmxPath gui
} else {
    Start-Process -FilePath $launcher -ArgumentList "`"$VmxPath`""
}
Write-Host "[OK] Launched NYMrt OS via $launcher" -ForegroundColor Green
