# reassemble.ps1 — Reassemble split NYMSec OS release archives on Windows (PowerShell 5.1+)
# Usage: .\windows\reassemble.ps1 -Directory ".\downloads"

param(
    [Parameter(Mandatory = $true)]
    [string]$Directory
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -Path $Directory -PathType Container)) {
    throw "Directory not found: $Directory"
}

$partGroups = Get-ChildItem -Path $Directory -File -Filter "*.part*" |
    Group-Object { $_.Name -replace '\.part\d+$', '' }

if (-not $partGroups) {
    Write-Host "No .part* files found in $Directory." -ForegroundColor Yellow
    exit 0
}

foreach ($group in $partGroups) {
    $outPath = Join-Path -Path $Directory -ChildPath $group.Name
    $parts = $group.Group | Sort-Object Name
    Write-Host "Reassembling $($group.Name) from $($parts.Count) part(s)..." -ForegroundColor Cyan

    $outStream = [System.IO.File]::Create($outPath)
    try {
        foreach ($part in $parts) {
            Write-Host "  + $($part.Name)"
            $inStream = [System.IO.File]::OpenRead($part.FullName)
            try {
                $inStream.CopyTo($outStream)
            }
            finally {
                $inStream.Dispose()
            }
        }
    }
    finally {
        $outStream.Dispose()
    }
    Write-Host "[OK] Wrote $outPath" -ForegroundColor Green
}

$sumFile = Join-Path -Path $Directory -ChildPath "SHA256SUMS"
if (Test-Path -Path $sumFile -PathType Leaf) {
    Write-Host "`nVerifying SHA256SUMS..." -ForegroundColor Cyan
    foreach ($line in Get-Content -Path $sumFile) {
        if ($line -match '^([0-9a-fA-F]{64})\s+\*?(.+)$') {
            $expected = $matches[1].ToLower()
            $fileName = $matches[2].Trim()
            $target = Join-Path -Path $Directory -ChildPath $fileName
            if (Test-Path -Path $target -PathType Leaf) {
                $actual = (Get-FileHash -Path $target -Algorithm SHA256).Hash.ToLower()
                if ($actual -eq $expected) {
                    Write-Host "[OK] $fileName" -ForegroundColor Green
                }
                else {
                    Write-Host "[FAIL] $fileName (expected $expected, got $actual)" -ForegroundColor Red
                    exit 1
                }
            }
        }
    }
}
