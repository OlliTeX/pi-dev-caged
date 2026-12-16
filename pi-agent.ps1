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

if ([string]::IsNullOrWhiteSpace($Workdir)) {
    $Workdir = (Get-Location).Path
}
if (-not [IO.Path]::IsPathRooted($Workdir)) {
    $Workdir = Join-Path (Get-Location).Path $Workdir
}
New-Item -ItemType Directory -Force -Path $Workdir | Out-Null
$Workdir = (Resolve-Path -LiteralPath $Workdir).Path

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

$imageName = Get-EnvValue -Name "IMAGE_NAME" -Default "ollitex/pi-agent-ubuntu26"
$imageTag = Get-EnvValue -Name "IMAGE_TAG" -Default "latest"
$agentVol = Get-EnvValue -Name "AGENT_VOL" -Default "pi-agent-data"
$uvCacheVol = Get-EnvValue -Name "UV_CACHE_VOL" -Default "pi-uv-cache"
if ([string]::IsNullOrWhiteSpace($Platform)) {
    $hostArch = $env:PROCESSOR_ARCHITEW6432
    if ([string]::IsNullOrWhiteSpace($hostArch)) {
        $hostArch = $env:PROCESSOR_ARCHITECTURE
    }
    if ([string]::IsNullOrWhiteSpace($hostArch)) {
        $hostArch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    }
    switch ($hostArch.ToLowerInvariant()) {
        { $_ -in "amd64", "x64" } { $Platform = "linux/amd64" }
        "arm64" { $Platform = "linux/arm64" }
        default { throw "Unsupported host architecture '$hostArch'. Specify -Platform explicitly." }
    }
}
$nvmVol = Get-EnvValue -Name "NVM_VOL" -Default ("pi-nvm-" + $Platform.Replace("/", "-"))

foreach ($volume in @($agentVol, $uvCacheVol, $nvmVol)) {
    docker volume create $volume | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to create Docker volume $volume"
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
    "-v", "${agentVol}:/home/pi/.pi/agent",
    "-v", "${uvCacheVol}:/home/pi/.cache/uv",
    "-v", "${nvmVol}:/home/pi/.nvm",
    "-v", "$($modelsJson):/home/pi/.pi/agent/models.json:ro",
    "-v", "$($settingsJson):/home/pi/.pi/agent/settings.json",
    "$($imageName):$($imageTag)"
)

& docker @dockerArgs
if ($LASTEXITCODE -ne 0) {
    throw "docker run failed with exit code $LASTEXITCODE"
}
