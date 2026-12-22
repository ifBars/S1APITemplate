# Installs a packed S1API.Templates into a throwaway template store, creates both kinds of project and checks them.
param([Parameter(Mandatory)][string]$Package)

$ErrorActionPreference = "Stop"
$Package = (Resolve-Path $Package).Path
$work = Join-Path ([System.IO.Path]::GetTempPath()) ("s1api-templates-" + [guid]::NewGuid())
$hive = Join-Path $work "hive"
New-Item -ItemType Directory -Path $work | Out-Null

function Invoke-DotNet {
    dotnet @args
    if ($LASTEXITCODE -ne 0) { throw "dotnet $args failed with exit code $LASTEXITCODE." }
}

function Assert-Project {
    param([string]$Path, [string]$Compiler, [string]$Configuration)

    $expected = "MyMod.csproj", "MyMod.sln", "Core.cs", "Utils/Constants.cs", "setup.ps1", "example.build.props", ".gitignore",
        ".config/dotnet-tools.json", ".s1interop/S1Interop.Compiler.props", ".s1interop/S1Interop.Compiler.targets", ".agents/skills"
    foreach ($file in $expected) {
        if (-not (Test-Path -LiteralPath (Join-Path $Path $file))) { throw "$Path has no $file." }
    }
    foreach ($file in "LICENSE", ".github", ".template.package", ".template.config", "local.build.props", "lib") {
        if (Test-Path -LiteralPath (Join-Path $Path $file)) { throw "$Path should not contain $file." }
    }
    if ((Get-Content -Raw (Join-Path $Path "MyMod.csproj")) -notmatch "<UseS1InteropCompiler>$Compiler</UseS1InteropCompiler>") {
        throw "$Path should set UseS1InteropCompiler to $Compiler."
    }
    if ((Get-Content -Raw (Join-Path $Path "MyMod.sln")) -notmatch [regex]::Escape($Configuration)) {
        throw "The solution in $Path has no $Configuration configuration."
    }
}

try {
    Invoke-DotNet new install $Package --debug:custom-hive $hive
    Invoke-DotNet new s1api -n MyMod -o (Join-Path $work "plain/MyMod") --debug:custom-hive $hive
    Invoke-DotNet new s1api -n MyMod -o (Join-Path $work "compiler/MyMod") --compiler --debug:custom-hive $hive

    Assert-Project (Join-Path $work "plain/MyMod") "false" "CrossCompat"
    Assert-Project (Join-Path $work "compiler/MyMod") "true" "DualRuntime"

    # CrossCompat takes everything it needs from NuGet. The other configurations need the game.
    Invoke-DotNet build (Join-Path $work "plain/MyMod/MyMod.sln") -c CrossCompat
    Write-Host "The package installs, and both kinds of project are complete."
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
