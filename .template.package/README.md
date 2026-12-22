# S1API Templates

A `dotnet new` template for Schedule I mods that use [S1API](https://github.com/ifBars/S1API).

```powershell
dotnet new install S1API.Templates
dotnet new s1api -n MyMod
Set-Location .\MyMod
.\setup.ps1
dotnet build .\MyMod.sln -c CrossCompat
```

This builds one DLL that runs on both Mono and IL2CPP. If your mod needs the game's own types, add `--compiler` to `dotnet new s1api` and read the [S1Interop compiler guide](https://ifbars.github.io/S1API/beta/docs/s1interop-compiler.html).

Update the template with `dotnet new update`. Projects you already created don't change.

The [S1API quickstart](https://ifbars.github.io/S1API/docs/quickstart.html) explains the next steps. Report problems in the [template repository](https://github.com/ifBars/S1APITemplate/issues).
