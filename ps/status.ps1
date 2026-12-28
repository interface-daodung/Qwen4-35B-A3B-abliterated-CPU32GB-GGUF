[CmdletBinding()]
param(
    [string]$Distro = "Ubuntu-24.04"
)

$ErrorActionPreference = "Continue"

Write-Host "=== [1] Trạng thái Windows Host ===" -ForegroundColor Cyan
$driveC = Get-PSDrive -Name C -ErrorAction SilentlyContinue
if ($driveC) {
    $freeGb = [math]::Round($driveC.Free / 1GB, 2)
    Write-Host ("  Ổ đĩa C trống : {0} GB" -f $freeGb)
}
Write-Host ("  Power Plan    : {0}" -f ((powercfg /getactivescheme) -join " "))

$wslCfg = Join-Path $env:USERPROFILE ".wslconfig"
if (Test-Path $wslCfg) {
    $cfgLines = (Get-Content $wslCfg | Where-Object { $_.Trim() -ne "" }) -join " | "
    Write-Host ("  .wslconfig    : {0}" -f $cfgLines)
} else {
    Write-Host "  .wslconfig    : Chưa có" -ForegroundColor Yellow
}

$makeCmd = Get-Command make -ErrorAction SilentlyContinue
if ($makeCmd) {
    Write-Host ("  Windows make  : {0}" -f $makeCmd.Source)
} else {
    Write-Host "  Windows make  : Chưa cài (dùng .\ps\*.ps1 hoặc chạy .\ps\install-wsl.ps1 -InstallWindowsMake)" -ForegroundColor Yellow
}

Write-Host ""
$distros = (& wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", "").Trim() }) | Where-Object { $_ -ne "" }
if ($distros -notcontains $Distro) {
    Write-Host "[!!] Chưa cài đặt WSL2 distro '$Distro'. Hãy chạy: .\ps\install-wsl.ps1 (hoặc make wsl)" -ForegroundColor Red
    exit 0
}

& (Join-Path $PSScriptRoot "wsl-make.ps1") -Distro $Distro -Target "status"
