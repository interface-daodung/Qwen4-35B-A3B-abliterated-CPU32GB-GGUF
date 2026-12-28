[CmdletBinding()]
param(
    [string]$Distro = "Ubuntu-24.04",
    [Parameter(Mandatory = $true)]
    [string]$Target,
    [string]$Force = "0",
    [string]$HfRepo = "Dao-Dung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF",
    [string]$CfgRepo = "https://github.com/interface-daodung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF.git",
    [string]$CfgBranch = "feat/wsl-embedded-tui",
    [string]$EngineRepo = "https://github.com/interface-daodung/ik_llama.cpp.git",
    [string]$EngineCommit = "bc40f75d"
)

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path -Parent $PSScriptRoot

# Đảm bảo WSL & distro đã tồn tại trước khi ủy quyền
$distros = (& wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", "").Trim() }) | Where-Object { $_ -ne "" }
if ($distros -notcontains $Distro) {
    Write-Host "[WSL] Chưa cài '$Distro', tự động chạy install-wsl.ps1 trước..." -ForegroundColor Yellow
    & (Join-Path $PSScriptRoot "install-wsl.ps1") -Distro $Distro
    $distros = (& wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", "").Trim() }) | Where-Object { $_ -ne "" }
    if ($distros -notcontains $Distro) {
        exit 0
    }
}

# Chuyển đường dẫn thư mục chứa Makefile sang đường dẫn Linux (/mnt/c/...)
$winPathFwd = $repoRoot -replace "\\", "/"
$wslRepoDir = (& wsl.exe -d $Distro -- wslpath -a -u "$winPathFwd").Trim()

# Nếu người dùng có đặt biến môi trường HF_TOKEN trên Windows, truyền sang WSL qua WSLENV
if ($env:HF_TOKEN) {
    if (-not $env:WSLENV) {
        $env:WSLENV = "HF_TOKEN/u"
    } elseif ($env:WSLENV -notmatch "\bHF_TOKEN\b") {
        $env:WSLENV = "$($env:WSLENV):HF_TOKEN/u"
    }
}

$makeCmd = "command -v make >/dev/null 2>&1 || (sudo apt-get update && sudo apt-get install -y make); " +
           "make -C '$wslRepoDir' $Target " +
           "FORCE='$Force' " +
           "HF_REPO='$HfRepo' " +
           "CFG_REPO='$CfgRepo' " +
           "CFG_BRANCH='$CfgBranch' " +
           "ENGINE_REPO='$EngineRepo' " +
           "ENGINE_COMMIT='$EngineCommit'"

& wsl.exe -d $Distro -- bash -lc $makeCmd
exit $LASTEXITCODE
