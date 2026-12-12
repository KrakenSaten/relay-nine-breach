# Native Windows ARM64 build

Relay Nine: BREACH ships as two separate Windows packages from the same
commit and the same game data:

| Package | Folder from `tools/build_release.ps1` | For |
| --- | --- | --- |
| x64 | `dist/BREACH_<version>/` | Windows 10/11 on x64 PCs (unchanged) |
| ARM64 | `dist/BREACH_<version>_arm64/` (`-Arch arm64`) | Windows 11 on ARM PCs, runs natively |

The ARM64 package uses the official Godot 4.7.2-stable ARM64 export template
(`windows_release_arm64.exe`). The engine is not recompiled, the project has
no GDExtensions or native libraries, and the game itself (GDScript, scenes,
assets) is unchanged. The x64 presets and the default behaviour of every
script are unchanged.

## How to build

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Arch arm64
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Preset Validation -Arch arm64
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set full -Exe dist_validation\arm64\Breach_validation.exe
```

Run the validation on a Windows on ARM machine. `.github/workflows/windows-builds.yml`
builds both packages and starts the ARM64 one on a `windows-11-arm` runner.

## Build with the x64 editor, also on Windows on ARM

The editor that imports and exports must be the **x64** Godot editor
(`Godot_v4.7.2-stable_win64.exe`). On Windows on ARM it runs under Prism
emulation; that only affects build time, not the package. The x64 editor
exports the ARM64 package from the ARM64 template.

Do not import or export with the native ARM64 editor
(`Godot_v4.7.2-stable_windows_arm64.exe`). The project does not set
`rendering/textures/vram_compression/import_s3tc_bptc` /
`import_etc2_astc`, so Godot falls back to the host's preferred format
(`editor/import/resource_importer_texture_settings.cpp`), which on an ARM64
host is ETC2/ASTC. Found on 2026-12-12:

* all 139 VRAM-compressed textures were re-imported as ETC2/ASTC only
  (139 `.import` files changed) and 18 generated mesh files under
  `assets/models/meshes/` came out 1 to 2 bytes different;
* the export of the "Windows Release ARM64" preset still succeeded with exit
  code 0, without a warning;
* that package then failed to load every one of those textures on the NVIDIA
  GPU (170 errors, `No loader found for resource ... CompressedTexture2D`).

`tools/build_release.ps1` now fails the build when any texture was imported
as ETC2/ASTC only. If it happens, restore the `.import` and `.res` files with
`git checkout -- assets` and import again with the x64 editor.

Under emulation, the x64 editor crashed once (0xC0000005) part-way through a
first full import of a fresh clone; running the import again completed it.
The build script retries a failed import once.

## Verified on hardware (2026-12-12)

One machine: ASUS ProArt P14 (H7407BA), NVIDIA RTX Spark N1X (Blackwell GPU,
unified 64 GB memory), NVIDIA driver 621.14 (32.0.16.2114), Windows 11 Pro
build 28000, on mains power. Commit `1fc199c`, version 0.5.4.

| Check | ARM64 native | x64 under emulation |
| --- | --- | --- |
| Executable PE machine | ARM64 (0xAA64) | x64 (0x8664) |
| Renderer / device | Vulkan 1.4, RTX Spark N1X | same |
| `validate.ps1 -Set full` (9 runs: start-up, stability, mouse, licences, slow-frame combat, scripted M4 mission, harness self-tests) | all as expected | all as expected |
| M4 mission: checks / engine, script errors | 18 of 18 / 0, 0 | 18 of 18 / 0, 0 |
| Level fingerprint (`fingerprint-1`, 21 checks) | PASS | PASS |
| 18 fixed-pose captures (`golden-1`, High preset, SDFGI off) | pixel-identical to the x64 build | |
| Game data in the pack | 1600 files, identical except `.godot/uid_cache.bin` | |
| Texture / video memory reported by the engine (M4) | 1717 / 1980 MB | 1717 / 1980 MB |
| Level ready (M4) | 732 ms | 835 ms |

The stored golden references were recorded on an Intel Arc B580, so
`golden-1` reports INVALID against them on any other GPU, by design. The
comparison above is between the two builds on the same GPU.

### Performance

`--bench` fly-through (scripts/test/autopilot.gd), 1920x1080 window, V-Sync off:

| Preset | ARM64 avg FPS | x64 emulated avg FPS | ARM64 p99 | x64 p99 |
| --- | --- | --- | --- | --- |
| Low | 105.3 | 40.6 | 41.4 ms | 52.4 ms |
| Medium | 102.3 | 37.3 | 44.9 ms | 53.9 ms |
| High | 83.8 | 37.7 | 55.1 ms | 65.7 ms |
| Ultra | 85.5 | 32.7 | 41.2 ms | 69.3 ms |

Under emulation the game is CPU-bound (GPU 34 % busy at 1240 MHz, 12 W);
natively the GPU runs at about 2060 MHz and 33 W. Process memory during the
benchmark: working set up to 2.4 GB (ARM64) / 2.1 GB (x64), GPU memory charged
to the process up to 2.8 GB in both.

### Frame pacing: Vulkan against Direct3D 12 (ARM64, High preset only)

| Driver | Avg FPS | p95 | p99 | 1 % low | Frames over 20 ms |
| --- | --- | --- | --- | --- | --- |
| Vulkan (project default) | 80.3 | 18.6 ms | 54.9 ms | 16.3 FPS | 126 |
| Direct3D 12 (`--rendering-driver d3d12`) | 94.5 | 15.8 ms | 18.5 ms | 40.3 FPS | 11 |

The game's own profiling shows about 1 to 4 ms of script work in the slow
frames, so the spikes are in the engine or the driver. Their cause is not
established. Direct3D 12 started and ran without the Agility SDK DLLs (Godot
uses the system Direct3D 12).

### Direct3D 12 on ARM64: checked, not adopted

`tools/validate.ps1 -RenderingDriver d3d12` runs the checks with Direct3D 12
(commit `230f973`):

* `-Set full`: all 9 runs as expected; M4 mission 18 of 18 checks, no engine
  or script errors; every run reported `renderer: d3d12`.
* Level fingerprint and game-state dump: identical to Vulkan.
* 18 fixed-pose captures against the Vulkan ones: PSNR 48.7 to 81 dB, mean
  difference at most 0.26 of 255, at most 0.21 % of pixels differ by more
  than 8 levels. Against the stored Intel Arc references, Direct3D 12 is
  closer than NVIDIA Vulkan in 17 of the 18 captures.
* **One visible difference, explained:** in `g03_corridor`, a strip beside
  door D3 (9.0, 0, -11.71) is light concrete under Direct3D 12 and dark steel
  under Vulkan (NVIDIA and the Intel reference alike). It repeats exactly.

#### Cause: every door frame is coplanar with its wall opening

The strip is not the door. The env-kit door frame
(`assets/models/meshes/env_kit/env_kit_door_frame_body.res`) has its jamb
faces at local x = +-0.750 m, facing into the opening, and every opening in
the level is exactly 1.50 m wide. So each jamb face lies in the same plane, and
faces the same way, as the end face of the wall box beside it. Two coplanar
surfaces give the depth test a tie; Vulkan happens to draw the frame and
Direct3D 12 the wall. A scan of the room scenes finds this at all 12 frames
(24 jamb/wall pairs, offset 0.0000 m); only D3's is in a golden pose.

How it was established (temporary capture flags, not committed):

| Test | Vulkan | Direct3D 12 |
| --- | --- | --- |
| Reveal brightness, normal capture | 0.147 | 0.240 |
| Positional shadows off | 0.161 | 0.253 |
| Shadow bias x2 (Vulkan) / x0.5 (D3D12) | 0.147 | 0.240 |
| Fog, probes, SSAO, SSR, glow off; only lamp (7.5, 3.3, -9) on | 0.007 | 0.201 |
| Wall ends pulled back 1 cm at D3 only | 0.147 | 0.147 |
| All 12 frames 1 % narrower across the opening | 0.147 | 0.147 |

Not shadows, not shadow-slot allocation (uniform slots and reversed light
order change nothing), not a renderer fault: the strip is a different
surface on each API.

#### Fix (prepared, not applied)

Scale each of the 12 door-frame nodes to 0.99 along its local X, so the jambs
stand 7.5 mm proud of the walls. Frames are fixtures: no collider or
navigation change. Result: no coplanar pairs left; Direct3D 12 and Vulkan
agree on the doorway; the corridor capture goes from PSNR 48.7 to 54.3 dB
between the APIs, the other 17 are unchanged. Under Vulkan it changes pixels
only where a frame is in view (corridor capture: 0.3 % of pixels by more than
8 levels), and it looks as before: the dark steel jamb.

It is a level change, so `fingerprint-1` fails on exactly those 12 mesh
entries (as the safety net should), the scene-level references must be
re-recorded with `-RecordBaseline`, the golden references were recorded on an
Intel Arc B580, and the frozen stage 0 lineage check needs a documented
exception. That is a decision for the level's owner, so the fix is kept out of
this branch as a separate patch (12 one-line transform changes in 7 room
scenes).

#### Direct3D 12 for the ARM64 package

With the frame fix in place, nothing found so far argues against Direct3D 12
on ARM64, and its frame pacing was much better (table above). The setting can
be limited to ARM64 with one line in `project.godot`,
`rendering_device/driver.arm64="d3d12"` under `[rendering]`. (Godot splits
override names on every dot and treats each tag separately, so
`driver.windows.arm64` would also hit x64 Windows. This one-line override is
untested.) Until then the project stays on Vulkan for both packages.

Benchmarks need the machine to themselves. A four-preset Direct3D 12 run
made while another program used 75 % of the GPU's 3D engine and a full CPU
core gave 28 to 45 FPS; it was discarded. Check the GPU engine counters for
other processes before measuring.

## Not verified

* Any other Windows on ARM device or GPU (Qualcomm Snapdragon / Adreno has
  open upstream Godot issues with Vulkan and Direct3D 12).
* SDFGI correctness by pixel comparison (the golden captures turn it off;
  it was checked by eye in the mission screenshots and runs in the benchmark).
* Audio output and real keyboard/mouse/controller input by a person (the
  harness drives input and checks game state; it does not listen to audio).
* Long play sessions, sleep/resume, display changes.
* The GitHub workflow has not run yet (it needs the branch pushed).

## Maintenance

* Godot upgrades: re-check that the official templates include
  `windows_release_arm64.exe`, and re-run the validation on ARM64 hardware.
* Keep importing with the x64 editor, or add
  `rendering/textures/vram_compression/import_s3tc_bptc=true` to
  `project.godot` (that makes an ARM64 editor import S3TC/BPTC as well, but it
  still also imports ASTC and changes the `.import` files).
* Both packages are unsigned. Signing them is a separate step per executable.
