param(
    [string]$MonoPath,
    [string]$Il2CppPath,
    [switch]$EnableDeployment,
    # Build against the newest S1API beta from GitHub instead of the NuGet package. Betas are not on NuGet.
    [switch]$Beta,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

function Get-SteamLibraryFolders {
    $folders = New-Object System.Collections.Generic.List[string]

    $defaultSteam = Join-Path ${env:ProgramFiles(x86)} "Steam"
    if (Test-Path -LiteralPath $defaultSteam) {
        $folders.Add($defaultSteam)
    }

    $libraryFiles = @(
        Join-Path $defaultSteam "steamapps\libraryfolders.vdf"
    )

    foreach ($libraryFile in $libraryFiles) {
        if (-not (Test-Path -LiteralPath $libraryFile)) {
            continue
        }

        foreach ($line in Get-Content -LiteralPath $libraryFile) {
            if ($line -match '"path"\s+"(?<path>[^"]+)"') {
                $folders.Add($matches.path.Replace("\\", "\"))
            }
        }
    }

    $folders |
        Where-Object { $_ -and (Test-Path -LiteralPath $_) } |
        Select-Object -Unique
}

function Get-ScheduleOneInstalls {
    Get-SteamLibraryFolders |
        ForEach-Object { Join-Path $_ "steamapps\common" } |
        Where-Object { Test-Path -LiteralPath $_ } |
        ForEach-Object {
            Get-ChildItem -LiteralPath $_ -Directory -Filter "Schedule I*" |
                Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "Schedule I.exe") }
        } |
        Select-Object -ExpandProperty FullName -Unique
}

function Select-InstallPath {
    param(
        [string[]]$Candidates,
        [string[]]$PreferredNamePatterns
    )

    foreach ($pattern in $PreferredNamePatterns) {
        $match = $Candidates | Where-Object { (Split-Path $_ -Leaf) -like $pattern } | Select-Object -First 1
        if ($match) {
            return $match
        }
    }

    return $Candidates | Select-Object -First 1
}

function Convert-ToXmlText {
    param([string]$Value)
    return [System.Security.SecurityElement]::Escape($Value)
}

function Install-S1APIBeta {
    param([string]$Destination)

    # Windows PowerShell 5.1 can default to a TLS version that GitHub refuses.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = "SilentlyContinue"

    $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/ifBars/S1API/releases?per_page=30" -Headers @{ "User-Agent" = "s1api-setup" }
    $release = $releases |
        Where-Object { $_.prerelease -and -not $_.draft -and $_.tag_name -like "v*-beta.*" } |
        Sort-Object { [datetime]$_.published_at } -Descending |
        Select-Object -First 1
    $asset = $release.assets | Where-Object { $_.name -like "S1API-Forked-*.zip" } | Select-Object -First 1
    if (-not $asset) {
        throw "Could not find an S1API beta at https://github.com/ifBars/S1API/releases."
    }

    $download = Join-Path ([System.IO.Path]::GetTempPath()) ("s1api-beta-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $download | Out-Null
    try {
        $zip = Join-Path $download $asset.name
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing
        Expand-Archive -LiteralPath $zip -DestinationPath $download

        # The S1Interop compiler pairs the two builds by file name, so both have to be called S1API.dll.
        $builds = @{ mono = "S1API.Mono.MelonLoader.dll"; il2cpp = "S1API.Il2Cpp.MelonLoader.dll" }
        foreach ($runtime in $builds.Keys) {
            $folder = Join-Path $Destination $runtime
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path (Join-Path $download "Mods") $builds[$runtime]) -Destination (Join-Path $folder "S1API.dll") -Force
        }
    }
    finally {
        Remove-Item -LiteralPath $download -Recurse -Force
    }

    return $release
}

# A project that uses the S1Interop compiler builds with the tool pinned in .config/dotnet-tools.json.
$usesCompiler = Get-ChildItem -LiteralPath $PSScriptRoot -Filter "*.csproj" |
    Select-String -SimpleMatch "<UseS1InteropCompiler>true</UseS1InteropCompiler>" -Quiet
if ($usesCompiler) {
    Push-Location $PSScriptRoot
    try {
        dotnet tool restore
        if ($LASTEXITCODE -ne 0) {
            throw "dotnet tool restore failed. The S1Interop compiler needs the .NET 8 SDK or later."
        }
    }
    finally {
        Pop-Location
    }
}

$propsPath = Join-Path $PSScriptRoot "local.build.props"
if ((Test-Path -LiteralPath $propsPath) -and -not $Force) {
    Write-Host "local.build.props already exists. Re-run with -Force to overwrite it."
    exit 0
}

$installs = @(Get-ScheduleOneInstalls)
$monoPatterns = @("*alternate*", "Schedule I")
$il2cppPatterns = @("*public*", "Schedule I")
if ($Beta) {
    $monoPatterns = @("*alternate*beta*", "*beta*mono*") + $monoPatterns
    $il2cppPatterns = @("Schedule I_beta", "Schedule I*beta") + $il2cppPatterns
}

if (-not $MonoPath) {
    $MonoPath = Select-InstallPath -Candidates $installs -PreferredNamePatterns $monoPatterns
}

if (-not $Il2CppPath) {
    $Il2CppPath = Select-InstallPath -Candidates $installs -PreferredNamePatterns $il2cppPatterns
}

if (-not $MonoPath -and -not $Il2CppPath) {
    throw "Could not find a Schedule I install. Pass -MonoPath and/or -Il2CppPath explicitly."
}

$s1api = @"
    <UseLocalS1APIForked>false</UseLocalS1APIForked>
    <LocalS1APIRoot>..\S1API</LocalS1APIRoot>
"@
if ($Beta) {
    $betaRelease = Install-S1APIBeta -Destination (Join-Path $PSScriptRoot "lib\s1api-beta")
    $s1api = @"
    <!-- $($betaRelease.name), written by setup.ps1 -Beta. Run setup.ps1 -Force to go back to the NuGet package. -->
    <UseLocalS1APIForked>true</UseLocalS1APIForked>
    <LocalS1APIForkedPath>`$(MSBuildThisFileDirectory)lib\s1api-beta\mono\S1API.dll</LocalS1APIForkedPath>
    <LocalS1APIForkedPath Condition="'`$(Configuration)' == 'Il2cpp'">`$(MSBuildThisFileDirectory)lib\s1api-beta\il2cpp\S1API.dll</LocalS1APIForkedPath>
    <LocalS1APIIl2CppPath>`$(MSBuildThisFileDirectory)lib\s1api-beta\il2cpp\S1API.dll</LocalS1APIIl2CppPath>
"@
}

$deployment = if ($EnableDeployment) { "true" } else { "false" }
$monoValue = if ($MonoPath) { $MonoPath } else { "" }
$il2cppValue = if ($Il2CppPath) { $Il2CppPath } else { "" }
$monoXml = Convert-ToXmlText $monoValue
$il2cppXml = Convert-ToXmlText $il2cppValue

$content = @"
<Project>
  <PropertyGroup>
    <AutomateLocalDeployment>$deployment</AutomateLocalDeployment>

    <LocalMonoDeploymentPath>$monoXml</LocalMonoDeploymentPath>
    <LocalIl2CppDeploymentPath>$il2cppXml</LocalIl2CppDeploymentPath>

    <MonoAssembliesPath>`$(LocalMonoDeploymentPath)\Schedule I_Data\Managed</MonoAssembliesPath>
    <Il2CppAssembliesPath>`$(LocalIl2CppDeploymentPath)\MelonLoader\Il2CppAssemblies</Il2CppAssembliesPath>
    <MelonLoaderMonoAssembliesPath>`$(LocalMonoDeploymentPath)\MelonLoader\net35</MelonLoaderMonoAssembliesPath>
    <MelonLoaderAssembliesPath>`$(LocalIl2CppDeploymentPath)\MelonLoader\net6</MelonLoaderAssembliesPath>

$s1api
    <UseLocalMelonLoaderReferences>false</UseLocalMelonLoaderReferences>
  </PropertyGroup>
</Project>
"@

Set-Content -LiteralPath $propsPath -Value $content -Encoding UTF8

Write-Host "Wrote $propsPath"
if ($MonoPath) {
    Write-Host "Mono install: $MonoPath"
}
if ($Il2CppPath) {
    Write-Host "Il2Cpp install: $Il2CppPath"
}
if ($Beta) {
    Write-Host "S1API: $($betaRelease.tag_name), from $($betaRelease.html_url)"
    Write-Host "The installs above have to be on the Schedule I beta this release targets, with the same S1API release installed. Pass -MonoPath and -Il2CppPath to use others."
}
if ($usesCompiler -and ($MonoPath -eq $Il2CppPath -or -not $MonoPath -or -not $Il2CppPath)) {
    Write-Warning "The S1Interop compiler needs a separate Mono install and IL2CPP install on the same game version. Re-run with -MonoPath and -Il2CppPath."
}
