[CmdletBinding()]
param(
    [string]$Distro = "Ubuntu-24.04",
    [string]$Memory = "28GB",
    [string]$Swap = "8GB",
    [switch]$InstallWindowsMake,
    [switch]$ForceRestartWsl
)

$ErrorActionPreference = "Stop"

Write-Host "=== [Windows Setup] Kiểm tra Power Plan, .wslconfig và WSL2 ($Distro) ===" -ForegroundColor Cyan

# 1. Bật Windows Power Plan: High Performance (8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c)
$highPerfGuid = "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"
try {
    $activeScheme = (powercfg /getactivescheme) -join " "
    if ($activeScheme -notmatch $highPerfGuid) {
        Write-Host "[Power] Đang chuyển Windows Power Plan sang High performance..." -ForegroundColor Yellow
        powercfg /duplicatescheme $highPerfGuid 2>$null | Out-Null
        powercfg /setactive $highPerfGuid
    }
    Write-Host "[OK] Power Plan: $((powercfg /getactivescheme) -join ' ')" -ForegroundColor Green
} catch {
    Write-Warning "Không thể tự đổi Power Plan: $($_.Exception.Message)"
}

# 2. Cấu hình %USERPROFILE%\.wslconfig (mở 28GB RAM cho Qwen4 35B)
$wslConfigPath = Join-Path $env:USERPROFILE ".wslconfig"
$wslConfigChanged = $false
$desiredWslConfig = @"
[wsl2]
memory=$Memory
swap=$Swap
"@

if (-not (Test-Path $wslConfigPath)) {
    Write-Host "[WSLConfig] Tạo mới $wslConfigPath (memory=$Memory, swap=$Swap)..." -ForegroundColor Yellow
    Set-Content -Path $wslConfigPath -Value $desiredWslConfig -Encoding ASCII
    $wslConfigChanged = $true
} else {
    $currentContent = Get-Content -Path $wslConfigPath -Raw
    if ($currentContent -notmatch "(?im)^\s*memory\s*=\s*$([regex]::Escape($Memory))\s*$") {
        Copy-Item $wslConfigPath "$wslConfigPath.bak" -Force
        Write-Host "[WSLConfig] Cập nhật memory=$Memory trong $wslConfigPath (đã backup .wslconfig.bak)..." -ForegroundColor Yellow
        if ($currentContent -match "(?im)^\s*memory\s*=") {
            $updated = [regex]::Replace($currentContent, "(?im)^\s*memory\s*=.*$", "memory=$Memory")
        } elseif ($currentContent -match "(?im)^\s*\[wsl2\]") {
            $updated = [regex]::Replace($currentContent, "(?im)(^\s*\[wsl2\]\s*$)", "`$1`r`nmemory=$Memory")
        } else {
            $updated = $desiredWslConfig + "`r`n" + $currentContent
        }
        Set-Content -Path $wslConfigPath -Value $updated -Encoding ASCII
        $wslConfigChanged = $true
    }
}
Write-Host "[OK] Cấu hình .wslconfig sẵn sàng ($wslConfigPath -> memory=$Memory)." -ForegroundColor Green

# 3. Tùy chọn cài GNU Make cho Windows nếu chưa có
if ($InstallWindowsMake -and -not (Get-Command make -ErrorAction SilentlyContinue)) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Host "[Make] Đang cài GnuWin32.Make trên Windows qua winget..." -ForegroundColor Yellow
        winget install --id GnuWin32.Make -e --accept-source-agreements --accept-package-agreements
    } else {
        Write-Warning "Không tìm thấy winget để cài make trên Windows (vẫn dùng được các script trong thư mục ps\)."
    }
}

# 4. Kiểm tra WSL & Distro Ubuntu-24.04 (lọc bỏ ký tự null UTF-16 của wsl.exe)
function Get-InstalledWslDistros {
    if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
        return @()
    }
    $raw = & wsl.exe -l -q 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $raw) {
        return @()
    }
    $cleaned = ($raw | ForEach-Object { ($_ -replace "`0", "").Trim() }) | Where-Object { $_ -ne "" }
    return @($cleaned)
}

$distros = Get-InstalledWslDistros
if ($distros -notcontains $Distro) {
    Write-Host "[WSL] Chưa thấy distro '$Distro'. Tiến hành cài đặt WSL2 + $Distro..." -ForegroundColor Yellow
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Write-Host "[UAC] Đang mở cửa sổ PowerShell quyền Administrator để chạy: wsl --install -d $Distro" -ForegroundColor Yellow
        $proc = Start-Process powershell.exe -Verb RunAs -PassThru -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"wsl --install -d $Distro; Write-Host 'Nhấn phím bất kỳ để đóng...' -ForegroundColor Cyan; `$null = `$Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')`""
        if ($proc.ExitCode -ne 0) {
            throw "Cài đặt WSL trả về mã lỗi $($proc.ExitCode)."
        }
    } else {
        & wsl.exe --install -d $Distro
    }

    $distrosAfter = Get-InstalledWslDistros
    if ($distrosAfter -notcontains $Distro) {
        Write-Host ""
        Write-Host "[LƯU Ý QUAN TRỌNG] Windows vừa bật tính năng ảo hóa WSL2 lần đầu." -ForegroundColor Yellow
        Write-Host "  1. Hãy KHỞI ĐỘNG LẠI MÁY (Restart Windows) để hoàn tất nạp nhân WSL2." -ForegroundColor Yellow
        Write-Host "  2. Sau khi máy bật lại, cửa sổ Ubuntu sẽ tự mở để bạn đặt tên user & mật khẩu Linux." -ForegroundColor Yellow
        Write-Host "  3. Sau đó chạy lại lệnh vừa rồi để tiếp tục tải model & build tự động." -ForegroundColor Yellow
        exit 0
    }
}

if ($wslConfigChanged -or $ForceRestartWsl) {
    Write-Host "[WSL] Áp dụng cấu hình RAM mới (.wslconfig) bằng 'wsl --shutdown'..." -ForegroundColor Yellow
    & wsl.exe --shutdown
}

# 5. Đảm bảo bên trong WSL đã có gói 'make' cơ bản để chạy Makefile
& wsl.exe -d $Distro -- bash -lc "command -v make >/dev/null 2>&1 || (echo '[WSL] Cài đặt gói make...' && sudo apt-get update && sudo apt-get install -y make)"
if ($LASTEXITCODE -ne 0) {
    throw "Không thể kiểm tra/cài đặt 'make' bên trong WSL ($Distro)."
}

Write-Host "[OK] WSL2 ($Distro) đã sẵn sàng hoạt động!" -ForegroundColor Green
