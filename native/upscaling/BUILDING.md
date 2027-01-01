# Building world upscaling and frame generation for NDIV

Windows x64 · NDIV 0.8.2-alpha · [game base 9ae0b97c](https://github.com/NeverDieInVain/never-die-in-vain/commit/9ae0b97c060ba4472f31c85d6341a040bbb6d33e)

Start from a checkout of this pull request or the merged game branch. All game-side changes are already in the checkout. Apply the patches below to the external Godot and GDExtension source trees. The stock editor and script checks work without the optional SDKs.

**Already building 0.8.2?** Reuse a clean copy of your engine through `d3d12-small-buffers.patch`. Set up the SDK paths below, apply only `world-upscaling.patch`, rebuild the template and continue at step 3. Keep your normal release configuration private. The stock Godot editor stays unchanged.

## 1. Prepare a Windows build shell

Use one **x64 Developer PowerShell for Visual Studio** with the C++ desktop workload, a Windows SDK, Python 3.11 or newer, Git and Git LFS. Start in the **game repository root**, beside `project.godot`. Use short local paths. The commands put all external dependencies in a fresh sibling directory. Change `$deps` if that directory already exists.

```powershell
$ErrorActionPreference = 'Stop'
function Confirm-NdivStep {
    if ($LASTEXITCODE -ne 0) { throw "Previous command failed with exit code $LASTEXITCODE" }
}
$game = (Get-Location).Path
$sr = Join-Path $game 'native/upscaling'
$patch = Join-Path $game 'tools/engine'
$deps = Join-Path (Split-Path $game -Parent) 'ndiv-sr-deps'
$engine = Join-Path $deps 'godot'
$plugin = Join-Path $deps 'latency'
$mesa = Join-Path $deps 'mesa-x86_64-msvc'
$env:NDIV_FFX_SDK = Join-Path $deps 'ffx/Kits/FidelityFX'
$xess = Join-Path $deps 'xess'
$slZip = Join-Path $deps 'streamline-sdk-v2.14.1.zip'
$sl = Join-Path $deps 'streamline'
$ngx = Join-Path $sl 'external/ngx-sdk'
$runtime = Join-Path $deps 'nvidia'
Get-Command cl.exe, git, python
if (!(Test-Path "$sr/vulkan.patch")) { throw 'Start from the patched game root.' }
New-Item -ItemType Directory -Path $deps | Out-Null
python -m pip install SCons==4.11.1
Confirm-NdivStep
```

Use these versions for the first build. Review the terms included with each SDK before use and distribution. Keep all SDKs and build products out of source control.

| Dependency | What to put on disk |
| --- | --- |
| [Godot NIR 25.3.1-3](https://github.com/godotengine/godot-nir-static/releases/download/25.3.1-3/godot-nir-static-x86_64-msvc-release.zip) | Unpack the x86_64 MSVC release ZIP into `$mesa`. It should contain `bin/libNIR.windows.x86_64.lib` and `godot-mesa/`. An existing copy works. |
| [AMD FidelityFX SDK 2.4.0](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/releases/tag/v2.4.0) | Put the SDK under `$deps/ffx`. Point `NDIV_FFX_SDK` at `Kits/FidelityFX` with `api`, `framegeneration`, `upscalers`, `signedbin` and `docs/license.md`. This kit supplies the FSR 3.1 path. |
| [Intel XeSS SDK 3.0.2](https://github.com/intel/xess/releases/tag/v3.0.2) | Put `inc`, `lib`, `bin` and `LICENSE.txt` directly under `$xess`. Only XeSS Frame Generation and XeLL are used. |
| [NVIDIA Streamline 2.14.1](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.14.1) | Save the release asset [streamline-sdk-v2.14.1.zip](https://github.com/NVIDIA-RTX/Streamline/releases/download/v2.14.1/streamline-sdk-v2.14.1.zip) to `$slZip`. This archive includes the NGX headers and import library. Keep it zipped until step 4. |

For AMD and Intel you can use the following commands **instead of** unpacking their SDKs. Use a Git LFS-enabled checkout so the DLLs contain real binaries. If you supplied your own paths above, skip this block.

```powershell
git lfs version
Confirm-NdivStep
git clone -c core.autocrlf=false --depth 1 --branch v2.4.0 --sparse https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK.git "$deps/ffx"
Confirm-NdivStep
git -C "$deps/ffx" sparse-checkout set Kits/FidelityFX
Confirm-NdivStep
git clone -c core.autocrlf=false --depth 1 --branch v3.0.2 https://github.com/intel/xess.git $xess
Confirm-NdivStep
```

## 2. Build the Godot release template

The engine and plugin patches target LF files. Check `git ls-files --eol tools/engine/*.patch native/upscaling/vulkan.patch` in the game checkout. Convert any patch marked `w/crlf` to LF before applying it. Keep the engine, extension and game in separate directories.

**Fresh engine.** Run this block for the [official 4.7.2-stable source](https://github.com/godotengine/godot/tree/4.7.2-stable). It applies the game's nine existing patches in order. **Existing 0.8.2 engine.** Skip this block and set `$engine` to a copy of your already patched 0.8.2 engine.

```powershell
git clone -c core.autocrlf=false --depth 1 --branch 4.7.2-stable https://github.com/godotengine/godot.git $engine
Confirm-NdivStep
if ((git -C $engine rev-parse HEAD) -ne 'ed1daf0bf001b61586d9930840f2f1394092c079') { throw 'Unexpected Godot revision.' }
$basePatches = @(
    'ndiv-4.7.2', 'null-guard', 'dx12-guard', 'patch-pack', 'sound-dictionary',
    'device-lost', 'material-free', 'multimesh-2d', 'd3d12-small-buffers'
)
foreach ($name in $basePatches) {
    git -C $engine apply --whitespace=nowarn "$patch/$name.patch"
    Confirm-NdivStep
}
```

**Both paths.** Apply the renderer patch once. Keep `NDIV_FFX_SDK` set for both SCons builds. Use your normal local release environment for official builds as described in `tools/engine/README.md`. The flags below also work for a local, unencrypted smoke test. Reduce the job counts if memory is limited.

```powershell
git -C $engine apply --whitespace=error "$patch/world-upscaling.patch"
Confirm-NdivStep
$env:NDIV_PRESENT_ABI = Join-Path $engine 'drivers/d3d12'
$template = Join-Path $engine 'bin/godot.windows.template_release.x86_64.exe'
Set-Location $engine
python -m SCons platform=windows target=template_release arch=x86_64 production=yes lto=none d3d12=yes use_pix=no accesskit=no "mesa_libs=$mesa" -j12
Confirm-NdivStep
if (!(Test-Path $template)) { throw 'Missing Windows release template.' }
```

## 3. Build and test the Vulkan extension

The [plugin revision](https://github.com/M-Rocchinotti/godot-latency-upscaling/tree/e0858fd69ea6ff79912f74548f294b04da7c8ff2) pins godot-cpp `507ed9d8` and Vulkan-Headers `e3b1eec0`. Its Streamline headers are included in the checkout. Set `NDIV_PRESENT_ABI` before compiling so the Vulkan to DX12 XeSS bridge uses the same header as the template.

```powershell
git clone -c core.autocrlf=false --no-checkout https://github.com/M-Rocchinotti/godot-latency-upscaling.git $plugin
Confirm-NdivStep
Set-Location $plugin
git checkout --detach e0858fd69ea6ff79912f74548f294b04da7c8ff2
Confirm-NdivStep
git -c core.autocrlf=false submodule update --init --recursive
Confirm-NdivStep
git apply --whitespace=error "$sr/vulkan.patch"
Confirm-NdivStep
python -m SCons platform=windows target=template_release arch=x86_64 -j4
Confirm-NdivStep
python -m SCons platform=windows target=template_release arch=x86_64 unit_tests -j4
Confirm-NdivStep
& "$plugin/build/unit_tests/unit_tests.exe"
Confirm-NdivStep
Set-Location $game
```

Expect 183 passing tests at this revision. Leave the resulting release DLL in `addons/latency_upscaling/bin` in the plugin checkout. Only the generated descriptor from step 5 belongs in the game project.

## 4. Build the four DX12 adapters

This section and the main command in step 5 build the full configuration. See **Smaller builds** below for configurations without NVIDIA or Intel.

Use the official archive from step 1. The following commands compare it with the plugin's release lock, then copy just the production files listed in its manifest into a local folder. Review the SDK terms, including `external/ngx-sdk/license.txt`, `license.txt`, `bin/x64/nvngx_dlss.license.txt` and the third-party notices, before proceeding with those components.

```powershell
$addon = Join-Path $plugin 'addons/latency_upscaling'
$lock = Get-Content -Raw "$addon/nvidia_runtime.lock.json" | ConvertFrom-Json
$manifest = Get-Content -Raw "$addon/nvidia_runtime.json" | ConvertFrom-Json
if ($lock.tag -ne 'v2.14.1' -or (Get-FileHash $slZip -Algorithm SHA256).Hash -ne $lock.sha256) {
    throw 'Expected the pinned Streamline 2.14.1 release asset.'
}
Expand-Archive -LiteralPath $slZip -DestinationPath $sl
New-Item -ItemType Directory -Path $runtime | Out-Null
foreach ($file in $manifest.files) {
    Copy-Item -LiteralPath (Join-Path $sl $file) -Destination $runtime
}
```

The game sets `application/config/name` to `NDIV`. The option `--project-name NDIV` derives the same project identifier as the Vulkan plugin. For an existing explicit identifier, replace that pair with `--project-id $projectId` and use the same value in the local project setting `latency_upscaling/dlss/project_id`. Keep local identifiers and credentials out of commits.

```powershell
Set-Location $game
python "$sr/build.py" --engine $engine --sdk $ngx --project-name NDIV --streamline "$plugin/thirdparty/streamline"
Confirm-NdivStep
python "$sr/build_fg.py" --engine $engine --xess $xess --ffx $env:NDIV_FFX_SDK
Confirm-NdivStep
```

Expected outputs in `native/upscaling/`

| Folder | Adapter | Role |
| --- | --- | --- |
| `build-ngx` | `ndiv_ngx.dll` | DLSS Super Resolution and DLAA |
| `build-ngx` | `ndiv_present.dll` | Reflex and DLSS Frame Generation |
| `build-fg` | `ndiv_fsr.dll` | FSR Frame Generation |
| `build-fg` | `ndiv_xess.dll` | XeSS Frame Generation and XeLL, also used by the experimental Vulkan bridge |

## 5. Stage one runtime set

Close the editor. Run this from the same shell. `prepare.py` works offline and checks the pinned vendor files before writing `native/upscaling/local/`. It refuses to overwrite an existing staging directory. Move a previous `local/` outside the project before staging again.

```powershell
$stageArgs = @(
    '--plugin', $plugin, '--ffx', $env:NDIV_FFX_SDK,
    '--nvidia', $runtime, '--ngx', "$sr/build-ngx/ndiv_ngx.dll",
    '--present', "$sr/build-ngx/ndiv_present.dll",
    '--xess', $xess, '--xess-fg', "$sr/build-fg/ndiv_xess.dll",
    '--fsr-fg', "$sr/build-fg/ndiv_fsr.dll"
)
python "$sr/prepare.py" @stageArgs
Confirm-NdivStep
```

The full build stages **28 files** under `local/bin`, plus a Godot ignore marker and a generated `local/latency_upscaling.gdextension`. The descriptor tells Godot to copy 21 DLLs and seven license or notice files into the exported game. The local directories `local/`, `build-ngx/` and `build-fg/` are ignored by Git.

### Smaller builds

- **No NVIDIA, both alternative generation providers**. Skip Streamline and `build.py`. Run `build_fg.py` as above and omit the `--nvidia`, `--ngx` and `--present` pairs from `$stageArgs`. Expect 15 files.
- **FSR upscaling only**. Skip the Intel and NVIDIA SDKs and step 4. Replace the full staging command with `python "$sr/prepare.py" --plugin $plugin --ffx $env:NDIV_FFX_SDK`. Expect eight files.
- **Ordinary checkout**. Move the entire `local/` directory outside the game, reimport and restore your normal export template. Existing game settings retain a fallback.

## 6. Import, export and check the result

Use the official [Godot 4.7.2 editor](https://github.com/godotengine/godot/releases/tag/4.7.2-stable) and your existing game assets. A fresh game checkout needs `python tools/assets.py get` from the game root to obtain the assets, about 10 GB on the first run. See `docs/handoff/ASSET_SYNC.md`. No asset download is needed to compile the native components.

Set `$editor` to the console executable. If Godot is on your PATH, use the following block directly. Reimport whenever you stage or remove the extension.

```powershell
Set-Location $game
$editor = (Get-Command godot).Source
& $editor --headless --audio-driver Dummy --path $game --import
Confirm-NdivStep
if (!(Select-String -Path "$game/.godot/extension_list.cfg" -SimpleMatch 'native/upscaling/local/latency_upscaling.gdextension' -Quiet)) {
    throw 'Godot did not register the staged GDExtension.'
}
$template
```

In your **local release checkout**, set **Windows Desktop → Custom Template → Release** (`custom_template/release` in `export_presets.cfg`) to the path printed above. When using `tools/export_release.sh`, also point `TEMPLATE` at that same executable. Use your existing release assets and matching private build settings for an official export. Keep machine-specific changes local. A default editor run cannot test the custom template.

For a private test with a configured export preset, use an empty output folder outside the project. This command only exports locally. For the established release workflow, use that workflow instead and set `$out` to the resulting Windows directory.

```powershell
$out = Join-Path $deps 'export'
New-Item -ItemType Directory -Path $out | Out-Null
& $editor --headless --audio-driver Dummy --path $game --export-release 'Windows Desktop' "$out/NDIV.exe"
Confirm-NdivStep
```

Check every exported dependency against the staged copy. For a smaller build, adjust the two expected counts or just use the per-file checks.

```powershell
$bin = (Resolve-Path "$sr/local/bin").Path
$files = @(Get-ChildItem -LiteralPath $bin -File -Recurse -Force | Where-Object Name -ne '.gdignore')
$dlls = @($files | Where-Object Extension -eq '.dll')
if ($files.Count -ne 28 -or $dlls.Count -ne 21) { throw 'Incomplete full runtime set.' }
foreach ($file in $files) {
    $relative = $file.FullName.Substring($bin.Length + 1)
    $target = Join-Path $out $relative
    if (!(Test-Path -LiteralPath $target -PathType Leaf)) { throw "Missing $relative" }
    if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne (Get-FileHash -LiteralPath $target).Hash) {
        throw "Export differs from staging for $relative"
    }
}
Write-Host "Verified $($files.Count) dependencies beside the executable."
```

Keep the extension DLL and its notices beside `NDIV.exe`. Preserve the `amd/`, `intel/` and `nvidia/` subdirectories. Check both the full archive and any update archive before release. A PCK alone cannot add the renderer hooks or load missing native libraries.

## 7. Validate the build

1. Run `tools/quick_check.sh` in Git Bash and `godot --headless --audio-driver Dummy --path . -s tools/autoconfig_unit.gd`. Run `python tools/regress.py --since 9ae0b97c` with the project test environment. Headless checks cover scripts and menu behavior.
2. Start the exported game on DX12 and Vulkan in separate runs. In **Settings → Graphics**, check Off, FSR 3.1 and, on a supported RTX GPU, DLSS. In training, check camera movement, radar, HUD clarity, screen size, pause and mission exit. Look for `NDIV SR active` and matching input and output sizes in `user://logs/godot.log`.
3. With generation initially off, switch between the available providers, including an in-mission change. Confirm `NDIV FG switched`, increasing `NDIV FG presented` counts, the detailed FPS display and recovery of the saved VSync setting. Check windowed and borderless modes. Repeat after relaunch. See `native/upscaling/README.md` for the compatibility matrix and diagnostic fields.
4. Exercise DLSS generation on compatible RTX 40/50 hardware. Check 2× first, then 3× and 4× where offered. Check fallback on unsupported hardware and test FSR and XeSS on their target GPUs. A menu selection or a successful library load alone cannot establish frame pacing.

For maintenance, keep the Godot and plugin patches paired. When changing an SDK, check the pinned file hashes and header compatibility, rebuild affected adapters, stage a fresh set and rerun the export and renderer checks. See `native/upscaling/LICENSE.godot-latency-upscaling` for the extension's MIT notice.
