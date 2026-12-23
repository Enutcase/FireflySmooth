# Firefly Smooth

A fix for the re-entry glow of [Firefly](https://github.com/M1rageDev/Firefly) in Kerbal Space Program (**KSP Retooled 1.13**). It removes the streaks, triangles and bright bands from the plasma and keeps Firefly's brightness and colours.

![Capsule re-entry: Firefly 1.0.6 on the left, with Firefly Smooth on the right](images/reentry.jpg)

![Launch pad test: Firefly 1.0.6 on the left, with Firefly Smooth on the right](images/before-after.jpg)

*Left: Firefly 1.0.6. Right: with this mod. Top: a capsule at 45 km and 2,500 m/s, with Billow's trail behind it. Bottom: glow switched on by hand on the launch pad.*

**[Download FireflySmooth-1.1.0.zip](https://github.com/Enutcase/FireflySmooth/releases/download/v1.1.0/FireflySmooth-1.1.0.zip)**

This is an unofficial add-on, not made by Firefly's author. Please report problems with it here, not to Firefly.

## Before you install

| You need | Notes |
|---|---|
| **KSP 1.13.0 "Retooled"** | Built for and tested on this version only. Not tested on stock KSP 1.12.5. |
| **[Firefly 1.0.6](https://github.com/M1rageDev/Firefly/releases/tag/1.0.6)** | Exactly this version, with what it needs itself (ModuleManager, FireflyAPI). With any other version this mod stays off and Firefly looks as usual. |
| **[Harmony 2](https://github.com/KSPModdingLibs/HarmonyKSP/releases)** | You may already have it: look for `GameData/000_Harmony`. |
| **Windows, Direct3D 11** | The normal way KSP starts on Windows. |

## Install

1. Close KSP.
2. Open the zip and copy its `GameData` folder into your KSP folder, the one with `KSP_x64.exe`. Say yes to merging.
3. Check that this file exists: `GameData/FireflySmooth/Plugins/FireflySmooth.dll`.
4. Start KSP.

**Remove:** delete `GameData/FireflySmooth`. None of Firefly's files are changed.

## Settings

The Firefly Smooth button in the game's mod list (right side in flight, bottom row at the Space Center) has one switch, so you can compare both versions in flight. Strength, length and colours are still set in Firefly's own menu.

## What it changes

- **Shadow lookup:** weighted samples around the exact point instead of a count that snapped to whole pixels. Removes the steps.
- **Walls along the airflow:** sampled slightly off the surface. Removes the hatching and random gaps.
- **Trails and shock:** every value now belongs to a corner that neighbouring triangles share. Removes visible triangles.
- **Brightness:** the smooth sheets are matched to the light Firefly gives off. In a capsule re-entry the wake is within about 10 % of it.
- **Hull glow:** sits on the real surface instead of floating above it.

## If something is wrong

Open the Firefly Smooth menu: if the mod is not in use, it says why. You can also search `KSP.log` for `[FireflySmooth]`; "smooth shader in use" means it works.

When you [open an issue](https://github.com/Enutcase/FireflySmooth/issues), add those lines, your KSP version and your mod list. `KSP.log` can hold your Windows user name; remove it first.

## Building

The source is in [Source](Source).

- **Shader:** `python Source/build_bundle.py Source/Shaders <KSP>/GameData/Firefly/Assets/fireflybundle.ksp fireflysmooth.shader.ksp`. Needs `pip install UnityPy lz4` and `fxc.exe` from the Windows SDK.
- **Plugin:** compile the three `.cs` files in `Source` as a library against `KSP_x64_Data/Managed/*.dll`, `0Harmony.dll`, `Firefly.dll` and `FireflyAPI.dll`.

See [what changed in each version](CHANGELOG.md).

## Licence and credits

[GPL 3.0](LICENSE), the same as Firefly's code.

The glow shader is a modified version of the one in Firefly 1.0.6 by [M1rageDev](https://github.com/M1rageDev). Firefly's textures and models are All Rights Reserved; none of them are included here.
