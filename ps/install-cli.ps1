[CmdletBinding()]
param(
    [string]$Distro = "Ubuntu-24.04",
    [switch]$ReplaceLegacyProgramFiles
)

$ErrorActionPreference = "Stop"

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$utf8Bom = New-Object System.Text.UTF8Encoding($true)

Write-Host "=== Cài đặt lệnh tắt toàn cục 'llmtop' (Windows -> WSL2 $Distro) ===" -ForegroundColor Cyan

# 1. Cài đặt ~/.local/bin/llmtop bên trong WSL2 thông qua wsl-make.ps1 (target: cli)
& (Join-Path $PSScriptRoot "wsl-make.ps1") -Distro $Distro -Target "cli"
if ($LASTEXITCODE -ne 0) {
    throw "Không thể cài đặt ~/.local/bin/llmtop trong WSL ($Distro)."
}

# Lấy đường dẫn HOME thực tế của user bên trong WSL (ví dụ: /home/minipc) để gọi trực tiếp bằng 'wsl.exe -e' không cần quote
$wslHome = (& wsl.exe -d $Distro -e sh -c 'printf "%s" "$HOME"').Trim()
if (-not $wslHome) {
    throw "Không đọc được đường dẫn `$HOME bên trong WSL ($Distro)."
}
$wslLlmtopBin = "$wslHome/.local/bin/llmtop"
Write-Host "[OK] Binary đích trong WSL: $wslLlmtopBin" -ForegroundColor Green

# 2. Tạo wrapper llmtop.cmd, llmtop-wsl.cmd và llmtop (Git Bash) tại %USERPROFILE%\.local\bin & %USERPROFILE%\bin
$localBin = Join-Path $env:USERPROFILE ".local\bin"
$gitBashBin = Join-Path $env:USERPROFILE "bin"
New-Item -ItemType Directory -Path $localBin -Force | Out-Null
New-Item -ItemType Directory -Path $gitBashBin -Force | Out-Null

$cmdContent = "@echo off`r`nwsl.exe -d $Distro -e $wslLlmtopBin %*`r`n"
[System.IO.File]::WriteAllText((Join-Path $localBin "llmtop.cmd"), $cmdContent, $utf8NoBom)
[System.IO.File]::WriteAllText((Join-Path $localBin "llmtop-wsl.cmd"), $cmdContent, $utf8NoBom)

$shContent = "#!/usr/bin/env sh`nexec wsl.exe -d $Distro -e $wslLlmtopBin `"`$@`"`n"
[System.IO.File]::WriteAllText((Join-Path $localBin "llmtop"), $shContent, $utf8NoBom)
[System.IO.File]::WriteAllText((Join-Path $gitBashBin "llmtop"), $shContent, $utf8NoBom)

Write-Host "[OK] Đã tạo wrapper tại $localBin\llmtop.cmd (và llmtop-wsl.cmd) + $gitBashBin\llmtop." -ForegroundColor Green

# 3. Đảm bảo %USERPROFILE%\.local\bin có trong User PATH
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$pathParts = if ($userPath) { $userPath -split ";" | Where-Object { $_ -ne "" } } else { @() }
if (-not ($pathParts | Where-Object { $_.TrimEnd("\") -ieq $localBin.TrimEnd("\") })) {
    $newUserPath = (@($localBin) + $pathParts) -join ";"
    [Environment]::SetEnvironmentVariable("Path", $newUserPath, "User")
    Write-Host "[OK] Đã thêm $localBin vào đầu User PATH." -ForegroundColor Green
} else {
    Write-Host "[OK] $localBin đã có sẵn trong User PATH." -ForegroundColor Green
}

# 4. Đăng ký App Paths trong HKCU để bấm Win + R -> gõ 'llmtop' chạy được ngay không cần quyền Admin
$appPathKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\App Paths\llmtop.exe"
New-Item -Path $appPathKey -Force | Out-Null
Set-ItemProperty -Path $appPathKey -Name "(Default)" -Value (Join-Path $localBin "llmtop.cmd")
Set-ItemProperty -Path $appPathKey -Name "Path" -Value $localBin
Write-Host "[OK] Đã đăng ký Win+R (App Paths) -> llmtop." -ForegroundColor Green

# 5. Cài function 'llmtop' vào Profile của cả Windows PowerShell 5.1 và PowerShell 7 (pwsh)
#    (Giúp gõ 'llmtop' ưu tiên gọi thẳng WSL2 kể cả khi C:\Program Files\llmtop\llmtop.exe cũ vẫn còn trong System PATH)
$markerStart = "# >>> llmtop-wsl >>>"
$markerEnd   = "# <<< llmtop-wsl <<<"
$profileBlock = @"
$markerStart
function llmtop { & wsl.exe -d $Distro -e $wslLlmtopBin @args }
if (Test-Path "C:\Program Files\llmtop\llmtop.exe") {
    function llmtop-win { & "C:\Program Files\llmtop\llmtop.exe" @args }
}
$markerEnd
"@

$docsDirs = @()
$myDocs = [Environment]::GetFolderPath("MyDocuments")
if ($myDocs) { $docsDirs += $myDocs }
$userDocs = Join-Path $env:USERPROFILE "Documents"
if ($docsDirs -notcontains $userDocs -and (Test-Path $userDocs)) { $docsDirs += $userDocs }

foreach ($docBase in $docsDirs) {
    foreach ($psFolder in @("WindowsPowerShell", "PowerShell")) {
        $dir = Join-Path $docBase $psFolder
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $profFile = Join-Path $dir "profile.ps1"
        $existing = if (Test-Path $profFile) { [System.IO.File]::ReadAllText($profFile, [System.Text.Encoding]::UTF8) } else { "" }
        $pattern = "(?s)$([regex]::Escape($markerStart)).*?$([regex]::Escape($markerEnd))\r?\n?"
        $cleaned = [regex]::Replace($existing, $pattern, "").TrimEnd()
        $updated = if ($cleaned) { $cleaned + "`r`n`r`n" + $profileBlock + "`r`n" } else { $profileBlock + "`r`n" }
        [System.IO.File]::WriteAllText($profFile, $updated, $utf8Bom)
        Write-Host "[OK] Đã cập nhật PowerShell profile: $profFile" -ForegroundColor Green
    }
}

# 6. Tùy chọn đổi tên bản C:\Program Files\llmtop\llmtop.exe cũ (cần UAC Admin) nếu muốn gõ 'llmtop' cả trong cmd.exe thuần
if ($ReplaceLegacyProgramFiles -and (Test-Path "C:\Program Files\llmtop\llmtop.exe")) {
    Write-Host "[UAC] Đang đổi tên C:\Program Files\llmtop\llmtop.exe -> llmtop-win.exe để cmd.exe không gọi nhầm bản cũ..." -ForegroundColor Yellow
    Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"Move-Item 'C:\Program Files\llmtop\llmtop.exe' 'C:\Program Files\llmtop\llmtop-win.exe' -Force`""
    Write-Host "[OK] Đã chuyển bản cũ thành llmtop-win.exe." -ForegroundColor Green
}

Write-Host ""
Write-Host "=== HOÀN TẤT! Từ giờ bạn chỉ cần mở PowerShell (hoặc WSL / Git Bash / Win+R) và gõ: llmtop ===" -ForegroundColor Cyan
