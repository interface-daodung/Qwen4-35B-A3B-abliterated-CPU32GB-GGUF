[CmdletBinding()]
param(
    [string]$Distro = "Ubuntu-24.04",
    [string]$Memory = "28GB",
    [string]$Swap = "8GB",
    [string]$HfRepo = "Dao-Dung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF",
    [switch]$Force,
    [switch]$SkipDownload,
    [switch]$Verify,
    [switch]$RunTui
)

$ErrorActionPreference = "Stop"

Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host "  Qwen4-35B-A3B (WSL2 + Embedded ANSI TUI) — Trình cài đặt tự động" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan

# Bước 0: Cài đặt / cấu hình WSL2 + .wslconfig (28GB RAM) + High Performance
& (Join-Path $PSScriptRoot "install-wsl.ps1") -Distro $Distro -Memory $Memory -Swap $Swap

$distros = (& wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", "").Trim() }) | Where-Object { $_ -ne "" }
if ($distros -notcontains $Distro) {
    exit 0
}

$forceVal = if ($Force) { "1" } else { "0" }
$wslMake = Join-Path $PSScriptRoot "wsl-make.ps1"

# Bước 1..4: Chạy các target trong Makefile bên trong WSL2
& $wslMake -Distro $Distro -Target "deps" -Force $forceVal -HfRepo $HfRepo
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (-not $SkipDownload) {
    & $wslMake -Distro $Distro -Target "download" -Force $forceVal -HfRepo $HfRepo
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

& $wslMake -Distro $Distro -Target "config" -Force $forceVal -HfRepo $HfRepo
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $wslMake -Distro $Distro -Target "build" -Force $forceVal -HfRepo $HfRepo
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Cài lệnh tắt toàn cục 'llmtop' cho PowerShell / Win+R / Git Bash / WSL
& (Join-Path $PSScriptRoot "install-cli.ps1") -Distro $Distro

if ($Verify) {
    & $wslMake -Distro $Distro -Target "verify" -Force $forceVal -HfRepo $HfRepo
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host ""
Write-Host "[HOÀN TẤT] Qwen4-35B-A3B + Embedded TUI đã sẵn sàng!" -ForegroundColor Green
Write-Host "  -> Mở giao diện TUI từ bất kỳ đâu : llmtop" -ForegroundColor Cyan
Write-Host "  -> Kiểm tra hệ thống              : llmtop status  (hoặc: make status)" -ForegroundColor Cyan

if ($RunTui) {
    & (Join-Path $PSScriptRoot "start-tui.ps1") -Distro $Distro
}
