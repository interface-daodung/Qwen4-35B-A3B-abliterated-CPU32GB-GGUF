[CmdletBinding()]
param(
    [string]$Distro = "Ubuntu-24.04",
    [string]$BindHost = "127.0.0.1",
    [int]$Port = 8080,
    [int]$Threads = 14,
    [int]$Ctx = 133120,
    [int]$NPredict = 10240,
    [int]$MtpMax = 6,
    [switch]$NoDropCaches,
    [switch]$Headless
)

$ErrorActionPreference = "Stop"

$drop = if ($NoDropCaches) { "0" } else { "1" }
$tuiFlag = if ($Headless) { "" } else { "--tui" }

$cmd = "HOST='$BindHost' PORT='$Port' THREADS='$Threads' CTX='$Ctx' N_PREDICT='$NPredict' MTP_N_MAX='$MtpMax' DROP_CACHES='$drop' exec ~/run-qwen4.sh $tuiFlag"
& wsl.exe -d $Distro -- bash -lc $cmd
exit $LASTEXITCODE
