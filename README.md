# S1APITemplate

A beginner-friendly Schedule I mod template for [S1API.Forked](https://www.nuget.org/packages/S1API.Forked), MelonLoader, and Harmony. The project currently pins S1API.Forked 3.3.0.

The default path is `CrossCompat`: one mod assembly that stays on S1API/MelonLoader abstractions and avoids direct `ScheduleOne` or `Il2CppScheduleOne` game types. When your mod needs game types that S1API does not wrap, either turn on the [S1Interop compiler](#direct-game-access-with-the-s1interop-compiler) and write that code once, or build `Mono` and `Il2cpp` by hand and handle the runtime differences yourself.

## Quick Start

1. Clone this repository, or install it as a local .NET template and create a project:

```powershell
dotnet new install .
dotnet new s1api -n MyScheduleOneMod
Set-Location .\MyScheduleOneMod
```

Add `--compiler` to `dotnet new s1api` to start with the S1Interop compiler turned on.

2. Run the setup script once from the generated project:

```powershell
.\setup.ps1
```

3. Build the recommended starter configuration:

```powershell
dotnet build .\S1APITemplate.sln -c CrossCompat
```

The script writes `local.build.props` with your local Schedule I install paths. That file is ignored by git.

If detection picks the wrong installs, pass paths explicitly:

```powershell
.\setup.ps1 -MonoPath "<path-to-mono-install>" -Il2CppPath "<path-to-il2cpp-install>" -Force
```

To copy successful builds into the target `Mods` folder, generate props with deployment enabled:

```powershell
.\setup.ps1 -EnableDeployment -Force
```

## Build Configurations

These apply while the [S1Interop compiler](#direct-game-access-with-the-s1interop-compiler) is off. With it on, `CrossCompat` is the only one.

`CrossCompat` is the recommended default for S1API mods.

```powershell
dotnet build .\S1APITemplate.sln -c CrossCompat
```

`Mono` targets the Mono/alternate branch and includes direct Mono game assembly references.

```powershell
dotnet build .\S1APITemplate.sln -c Mono
```

`Il2cpp` targets the IL2CPP/default branch and includes generated Il2Cpp assembly references.

```powershell
dotnet build .\S1APITemplate.sln -c Il2cpp
```

Players still need MelonLoader and S1API installed in the game at runtime.

## Direct Game Access With the S1Interop Compiler

S1API wrappers cover most mods. When you need a game type directly, the [S1Interop](https://github.com/ifBars/S1Interop) compiler lets you write ordinary `ScheduleOne` code once, without `#if` blocks or `Il2Cpp` type names, and builds it for both runtimes. The compiler is experimental, so test your mod on each runtime.

Turn it on in `S1APITemplate.csproj` (`dotnet new s1api --compiler` does this for you, and leaves `Mono` and `Il2cpp` out of the solution):

```xml
<UseS1InteropCompiler>true</UseS1InteropCompiler>
```

Then, with the .NET 8 SDK or later:

```powershell
.\setup.ps1
dotnet tool restore
dotnet build .\S1APITemplate.sln -c CrossCompat
```

- `CrossCompat` is the only configuration in this mode. One build writes both DLLs, `S1APITemplate_Mono.dll` and `S1APITemplate_Il2cpp.dll`, under `bin/CrossCompat/`. You ship both.
- There is no IL2CPP code to maintain: write the Mono game types, without `#if IL2CPP` or `Il2Cpp` namespaces. Your editor shows the Mono API.
- The build needs both installs, on the same game version, and the IL2CPP install must have been launched once with MelonLoader. `local.build.props` has to name both.
- S1API wrappers that hold a game object give it to you with `ToS1()`, and some take one back with `FromS1`:

```csharp
using ScheduleOne.PlayerScripts;

S1API.Entities.Player? wrapper = S1API.Entities.Player.Local;
if (wrapper != null)
{
    Player player = wrapper.ToS1();
    LoggerInstance.Msg($"{player.PlayerName} is at {player.transform.position}");
}
```

- On IL2CPP the mod needs `S1Interop.Runtime.dll` in the game's `UserLibs` folder. S1API releases include it, so players who install S1API already have it.
- The pinned tool version is in `.config/dotnet-tools.json` and the build files in `.s1interop/` belong to that version. Commit both.

The [S1API direct game access guide](https://ifbars.github.io/S1API-docs/) and the [S1Interop documentation](https://ifbars.github.io/S1Interop/) describe what the compiler supports and its limits.

### Without the compiler

With `UseS1InteropCompiler` left `false`, `Mono` and `Il2cpp` are ordinary builds against each runtime's game assemblies, and you handle the differences with `#if MONO` / `#if IL2CPP`. Calling `ToS1()` in such a build reports the warning `S1IC050`. It is a reminder that the result is a different type on each runtime; if you build per runtime on purpose, add `<NoWarn>$(NoWarn);S1IC050</NoWarn>` to the project.

## Developing Against a Local S1API Checkout

The default package reference is recommended for released mods. To compile against a sibling S1API checkout, build the matching S1API target and enable the local reference in `local.build.props`:

```powershell
dotnet build ..\S1API\S1API.sln -c MonoMelon -p:AutomateLocalDeployment=false
dotnet build ..\S1API\S1API.sln -c Il2CppMelon -p:AutomateLocalDeployment=false
```

```xml
<UseLocalS1APIForked>true</UseLocalS1APIForked>
<LocalS1APIRoot>..\S1API</LocalS1APIRoot>
```

`CrossCompat` and `Mono` consume the local `MonoMelon` build; `Il2cpp` consumes the local `Il2CppMelon` build. Override `LocalS1APIForkedPath` only for a non-standard output layout.

## Included References

The project includes the common references that S1API mods usually need so new modders do not have to add Unity assemblies manually:

- `S1API.Forked`, `LavaGang.MelonLoader`, and `HarmonyX` from NuGet for compile-time access.
- `Newtonsoft.Json`, TextMeshPro, and common `UnityEngine.*` modules from the selected game install when `local.build.props` is configured.
- `Assembly-CSharp` and `Assembly-CSharp-firstpass` for `Mono` and `Il2cpp` only.
- `Il2CppInterop.Runtime` for `Il2cpp`.

A compiler build references every game assembly, MelonLoader and Harmony from the two installs instead.

If your mod needs a less common Unity, FishNet, Steamworks, or Schedule One assembly, add it near the matching reference group in `S1APITemplate.csproj`.

## Project Layout

```text
S1APITemplate/
|-- .agents/
|   `-- skills/
|       |-- schedule-one-modding/
|       `-- schedule-one-custom-npcs/
|-- .config/
|   `-- dotnet-tools.json
|-- .s1interop/
|-- Core.cs
|-- Utils/
|   `-- Constants.cs
|-- example.build.props
|-- setup.ps1
|-- S1APITemplate.csproj
`-- S1APITemplate.sln
```

## Included Agent Skills

This template includes repo-local Codex/agent skills under `.agents/skills/`:

- `schedule-one-modding`: general Schedule I modding guidance for Mono, IL2CPP, CrossCompat, Harmony, S1API, MAPI, SteamNetworkLib, local game inspection, and packaging safety.
- `schedule-one-custom-npcs`: focused S1API custom NPC guidance for prefab configuration, appearance, schedules, dialogue, customer/dealer behavior, and save/load lifecycle.

They are development guidance only. They are not compiled into the mod DLL and should not include game assemblies, generated IL2CPP wrappers, decompiled dumps, AssetRipper exports, private logs, or local machine paths.

## Where To Put Code

- Use `GameLifecycle.OnPreLoad` for stable content definitions that save deserialization must resolve.
- Use `GameLifecycle.OnLoadComplete` for systems that need the loaded world, managers, or player state.
- Put IDs, version strings, config names, and log tags in `Utils/Constants.cs`.
- Keep CrossCompat code on S1API wrappers and public abstractions. If a file needs direct game types, turn on the S1Interop compiler, or guard it with `#if MONO` / `#if IL2CPP` and keep it out of `CrossCompat`.

## Useful Links

- [S1API GitHub](https://github.com/ifBars/S1API)
- [S1API.Forked on NuGet](https://www.nuget.org/packages/S1API.Forked)
- [S1API Documentation](https://ifbars.github.io/S1API-docs/)
