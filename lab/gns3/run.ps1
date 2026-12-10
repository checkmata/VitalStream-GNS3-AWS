param([string]$Distro = "Ubuntu-24.04")
$ErrorActionPreference = "Stop"
$repo = (Resolve-Path (Join-Path $PSScriptRoot "../..")).Path
Push-Location $repo
try {
    $run = "evidence/gns3-" + [guid]::NewGuid().ToString("N")
    New-Item -ItemType Directory $run | Out-Null
    $lab = Start-Process wsl.exe -ArgumentList @("-d", $Distro, "-u", "root", "--", "env", "VITALSTREAM_IKE=1", "VITALSTREAM_GNS3=1", "VITALSTREAM_MQTT=1", "bash", "lab/bgp-failover.sh", $run) -WorkingDirectory $repo -WindowStyle Hidden -PassThru -RedirectStandardOutput "$run/run.log" -RedirectStandardError "$run/errors.log"
    $ready = Join-Path $run "namespaces"
    for ($i=0; $i -lt 90 -and !(Test-Path $ready) -and !$lab.HasExited; $i++) { Start-Sleep 1 }
    if (!(Test-Path $ready)) { throw "TAP setup failed. See $run/errors.log." }
    $names = (Get-Content $ready -Raw).Trim() -split " "
    $relay = Start-Process python -ArgumentList @("lab/gns3/wire.py", "host", "wsl.exe", "-d", $Distro, "-u", "root", "--", "python3", "lab/gns3/wire.py", "guest", $names[0], $names[1]) -WorkingDirectory $repo -WindowStyle Hidden -PassThru -RedirectStandardError "$run/relay.log"
    try {
        New-Item -ItemType File "$run/ready" | Out-Null
        $lab.WaitForExit()
        if ($lab.ExitCode -ne 0) { throw "Lab failed. Inspect $run/errors.log and $run/relay.log." }
        Get-Content "$run/run.log"
    } finally {
        if (!$relay.HasExited) { Stop-Process -Id $relay.Id }
    }
} finally { Pop-Location }
