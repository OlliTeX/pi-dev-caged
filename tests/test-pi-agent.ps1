$ErrorActionPreference = "Stop"
$launcher = Join-Path (Split-Path $PSScriptRoot -Parent) "pi-agent.ps1"

function docker {
    $global:dockerCalls += ,@($args)
    $global:LASTEXITCODE = 0
}

function Test-Launcher {
    param([string] $ExpectedPlatform, [string] $ExpectedVolume, [hashtable] $LauncherArgs)
    $global:dockerCalls = @()
    & $launcher @LauncherArgs
    $run = $global:dockerCalls[-1]
    if ($run[0] -ne "run" -or $run[1] -ne "--platform" -or $run[2] -ne $ExpectedPlatform) {
        throw "Unexpected Docker platform: $run"
    }
    if ("${ExpectedVolume}:/home/pi/.nvm" -notin $run) {
        throw "Missing NVM volume $ExpectedVolume in: $run"
    }
}

$names = @("PROCESSOR_ARCHITEW6432", "PROCESSOR_ARCHITECTURE", "XBUILD_PLATFORM", "NVM_VOL")
$saved = @{}
foreach ($name in $names) {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name)
    [Environment]::SetEnvironmentVariable($name, $null)
}

try {
    $env:PROCESSOR_ARCHITECTURE = "AMD64"
    Test-Launcher "linux/amd64" "pi-nvm-linux-amd64" @{ Action = "run" }
    $env:PROCESSOR_ARCHITECTURE = "ARM64"
    Test-Launcher "linux/arm64" "pi-nvm-linux-arm64" @{ Action = "shell" }
    $env:PROCESSOR_ARCHITECTURE = "x86"
    $env:PROCESSOR_ARCHITEW6432 = "AMD64"
    Test-Launcher "linux/amd64" "pi-nvm-linux-amd64" @{ Action = "run" }
    Test-Launcher "linux/arm64" "pi-nvm-linux-arm64" @{ Action = "run"; Platform = "linux/arm64" }
    $env:PROCESSOR_ARCHITEW6432 = ""
    try {
        & $launcher run
        throw "Unsupported architecture was accepted"
    } catch {
        if ($_.Exception.Message -notlike "Unsupported host architecture*") {
            throw
        }
    }
    $env:XBUILD_PLATFORM = "linux/arm64"
    $env:NVM_VOL = "custom-nvm"
    Test-Launcher "linux/arm64" "custom-nvm" @{ Action = "run" }
} finally {
    foreach ($name in $names) {
        [Environment]::SetEnvironmentVariable($name, $saved[$name])
    }
}
