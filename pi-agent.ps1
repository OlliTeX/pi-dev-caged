param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet("run", "shell")]
    [string] $Action,

    [string] $Workdir = $env:WORKDIR,
    [string] $Platform = $env:XBUILD_PLATFORM
)

$ErrorActionPreference = "Stop"

function Get-EnvValue {
    param(
        [string] $Name,
        [string] $Default
    )

    $value = [Environment]::GetEnvironmentVariable($Name)
    if ([string]::IsNullOrWhiteSpace($value)) {
        return $Default
    }
    return $value
}

function Resolve-AbsolutePath {
    param([string] $Path)

    if (-not [IO.Path]::IsPathRooted($Path)) {
        $Path = Join-Path (Get-Location).Path $Path
    }
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    return (Resolve-Path -LiteralPath $Path).Path
}

# Everything lives in sub-folders of BaseDir
$baseDir = Resolve-AbsolutePath (Get-EnvValue -Name "BASE_DIR" -Default (Join-Path $PSScriptRoot "data"))

if ([string]::IsNullOrWhiteSpace($Workdir)) {
    $Workdir = Join-Path $baseDir "workspace"
}
$Workdir = Resolve-AbsolutePath $Workdir
$agentDir = Resolve-AbsolutePath (Get-EnvValue -Name "AGENT_DIR" -Default (Join-Path $baseDir "agent"))
$cacheDir = Resolve-AbsolutePath (Get-EnvValue -Name "CACHE_DIR" -Default (Join-Path $baseDir "cache"))

$modelsJson = Get-EnvValue -Name "MODELS_JSON" -Default (Join-Path $PSScriptRoot "models.json")
$settingsJson = Get-EnvValue -Name "SETTINGS_JSON" -Default (Join-Path $PSScriptRoot "settings.json")
if (-not (Test-Path -LiteralPath $modelsJson -PathType Leaf)) {
    throw "Missing $modelsJson"
}
if (-not (Test-Path -LiteralPath $settingsJson -PathType Leaf)) {
    throw "Missing $settingsJson"
}
$modelsJson = (Resolve-Path -LiteralPath $modelsJson).Path
$settingsJson = (Resolve-Path -LiteralPath $settingsJson).Path

# Pre-create mount points for the nested file mounts
foreach ($name in @("models.json", "settings.json")) {
    $placeholder = Join-Path $agentDir $name
    if (-not (Test-Path -LiteralPath $placeholder)) {
        New-Item -ItemType File -Path $placeholder | Out-Null
    }
}

$imageName = Get-EnvValue -Name "IMAGE_NAME" -Default "ollitex/pi-agent-ubuntu26"
$imageTag = Get-EnvValue -Name "IMAGE_TAG" -Default "latest"
$image = "$($imageName):$($imageTag)"
if ([string]::IsNullOrWhiteSpace($Platform)) {
    $hostArch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString().ToLowerInvariant()
    if ($hostArch -eq "x64") {
        $hostArch = "amd64"
    }
    $Platform = "linux/$hostArch"
}

# nvm is per-platform because the Node binaries differ
$nvmDir = Resolve-AbsolutePath (Get-EnvValue -Name "NVM_HOST_DIR" -Default (Join-Path $baseDir ("nvm-" + $Platform.Replace("/", "-"))))

# Seed the host nvm folder from the image on first use
if (-not (Get-ChildItem -LiteralPath $nvmDir -Force | Select-Object -First 1)) {
    Write-Host "Seeding $nvmDir from $image ..."
    docker run --rm --platform $Platform `
        --entrypoint cp `
        -v "$($nvmDir):/seed" `
        $image -a /home/pi/.nvm/. /seed/
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to seed $nvmDir from $image"
    }
}

$dockerArgs = @("run", "--platform", $Platform)
$dockerArgs += @(
    "--rm",
    "-it",
    "--init",
    "--cap-drop=ALL",
    "--security-opt=no-new-privileges:true",
    "--pids-limit=512",
    "--memory=8g",
    "--cpus=4"
)

if ($Action -eq "shell") {
    $dockerArgs += @("--entrypoint", "/bin/bash")
}

$dockerArgs += @(
    "-v", "$($Workdir):/workspace",
    "-v", "$($agentDir):/home/pi/.pi/agent",
    "-v", "$($cacheDir):/home/pi/.cache",
    "-v", "$($nvmDir):/home/pi/.nvm",
    "-v", "$($modelsJson):/home/pi/.pi/agent/models.json:ro",
    "-v", "$($settingsJson):/home/pi/.pi/agent/settings.json",
    $image
)

& docker @dockerArgs
if ($LASTEXITCODE -ne 0) {
    throw "docker run failed with exit code $LASTEXITCODE"
}

