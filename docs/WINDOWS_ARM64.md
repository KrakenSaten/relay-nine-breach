# Native Windows ARM64 build

Relay Nine: BREACH ships as two separate Windows packages from the same
commit and the same game data:

| Package | Folder from `tools/build_release.ps1` | For | Renderer |
| --- | --- | --- | --- |
| x64 | `dist/BREACH_<version>/` | Windows 10/11 on x64 PCs (unchanged) | Vulkan |
| ARM64 | `dist/BREACH_<version>_arm64/` (`-Arch arm64`) | Windows 11 on ARM PCs, runs natively | Direct3D 12, Vulkan as fallback |

The ARM64 package uses the official Godot 4.7.2-stable ARM64 export template
(`windows_release_arm64.exe`). The engine is not recompiled, the project has
no GDExtensions or native libraries, and the game data in both packages is
the same (1600 files, identical apart from the regenerated
`.godot/uid_cache.bin`).

## How to build

```powershell
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Arch arm64
powershell -ExecutionPolicy Bypass -File tools\build_release.ps1 -Preset Validation -Arch arm64
powershell -ExecutionPolicy Bypass -File tools\validate.ps1 -Set full -Exe dist_validation\arm64\Breach_validation.exe
```

Run the validation on a Windows on ARM machine. `.github/workflows/windows-builds.yml`
builds both packages on an x64 runner and starts the ARM64 one on a
`windows-11-arm` runner, on pull requests, on demand and on `v*` tags (tags
also create a draft release, published only by hand).

## Renderer selection

* The two ARM64 export presets carry the custom feature tag `windows_arm64`.
* `project.godot` has `rendering_device/driver.windows_arm64="d3d12"` under
  `[rendering]`. Only a build with that tag uses it. The x64 packages, the
  editor and running from source stay on Vulkan (`driver.windows`, default
  `vulkan`). No other platform is exported.
* Vulkan stays the fallback: `rendering_device/fallback_to_vulkan` keeps its
  default (`true`), so if Direct3D 12 cannot start, Godot tries Vulkan
  (`main/main.cpp`, `platform/windows/display_server_windows.cpp`). The
  fallback itself has not been triggered in a test.
* A dedicated tag rather than the built-in `arm64` one: Godot splits override
  names on every dot and treats each part as its own tag, so
  `driver.windows.arm64` would also apply to x64 Windows; `driver.arm64` would
  apply to any ARM64 platform.
* Direct3D 12 runs without the Agility SDK DLLs (`application/export_d3d12` is
  Auto and the official templates ship none); Godot uses the system's.

Checked in the exported builds: the ARM64 validation build reports
`renderer: d3d12`, the x64 one `renderer: vulkan`, without command-line
arguments. `tools/validate.ps1 -RenderingDriver vulkan|d3d12` forces one for
a validation run.

## Build with the x64 editor, also on Windows on ARM

The editor that imports and exports must be the **x64** Godot editor
(`Godot_v4.7.2-stable_win64.exe`). On Windows on ARM it runs under Prism
emulation; that only affects build time, not the package.

Do not import or export with the native ARM64 editor. The project does not set
`rendering/textures/vram_compression/import_s3tc_bptc` / `import_etc2_astc`,
so Godot falls back to the host's preferred format
(`editor/import/resource_importer_texture_settings.cpp`), which on an ARM64
host is ETC2/ASTC: all 139 VRAM textures were re-imported as ETC2/ASTC only,
18 generated mesh files changed by 1 to 2 bytes, the export still succeeded,
and the package then failed to load every one of those textures on the NVIDIA
GPU (170 errors). `tools/build_release.ps1` now fails the build when any
texture was imported as ETC2/ASTC only.

Under emulation the x64 editor crashed once (0xC0000005) part-way through a
first full import of a fresh clone; the build script retries a failed import
once.

## Door frames: corrected for both packages

Every env-kit door frame had its jamb faces (local x = +-0.750 m) in the same
plane, facing the same way, as the wall ends of its 1.50 m opening: 24 depth
ties over the 12 frames. Vulkan happened to draw the frame and Direct3D 12 the
wall (a light strip beside door D3 in `g03_corridor`). It was traced with
temporary capture flags: not shadows (shadows off, bias changed), not shadow
slots, not screen-space effects; with one lamp and no effects the strip was
unlit under Vulkan (0.007) and lit under Direct3D 12 (0.201) because it was a
different surface.

Commit `7a376c3` scales each frame node to 0.99 along its local X axis, so the
jambs stand 7.5 mm proud of the walls. Frames are visual fixtures (one mesh,
no collider, not part of the navigation source): collisions, navigation and
doors are unchanged, and the `navigation`, `doors`, `crawlway` and checkpoint
runs pass. A scan finds no coplanar frame/wall pair left. The strip now
measures 0.147 under both APIs, as Vulkan drew it before; across the 18 golden
poses the two APIs agree to at least 49.3 dB PSNR (corridor: 54.3 dB, was 48.7).

## Validation references after the correction

* `scene_level/fingerprint.txt` and the three checkpoint fingerprints were
  re-recorded with `-RecordBaseline`: exactly the 12 frame lines changed (and
  the version in the header). Component state and checkpoint states did not
  change.
* Against references recorded before the correction (stage 0, the 0.5.1
  checkpoints, the level built in code), the change is excused exactly:
  `validation/lineage_exceptions/2026-12-12_door_frames.txt` lists the 12 old
  and new lines, and a run fails unless every pair is found as listed (checked
  with a list altered by 1 mm: 11 of 12, FAIL). For the stage 0 captures the
  five poses the correction moves past the limits are reported, not judged;
  13 of 18 stay judged. See `validation/lineage_exceptions/README.md`.
* The Intel Arc B580 capture sets are kept unchanged. Two new, separately
  named NVIDIA RTX Spark N1X sets were added under
  `scene_level/golden_drivers/` (`..._12_0` for Direct3D 12, `..._1.4.357` for
  Vulkan). See `validation/README.md`.

**Gates that still need the Intel Arc B580:** `golden-1`, `golden-2` and
`golden-late-start` against the Intel sets (recorded before the correction;
re-record there with `-RecordBaseline`), and `golden-lineage`. The latter
already ended FAIL on every other GPU before this work, because the stage 0
uniform-shadow set exists only for that adapter.

## Verified on hardware (2026-12-12)

One machine: ASUS ProArt P14 (H7407BA), NVIDIA RTX Spark N1X (Blackwell,
unified 64 GB memory), NVIDIA driver 621.14 (32.0.16.2114), Windows 11 Pro
build 28000, mains power. Final validation from commit `3f41e93`.

| Check | ARM64, Direct3D 12 | x64 under emulation, Vulkan |
| --- | --- | --- |
| Executable PE machine | ARM64 (0xAA64) | x64 (0x8664) |
| `validate.ps1 -Set regression` (39 runs) | 37 as expected; see below | not run in full |
| Fingerprint, fingerprint-lineage | PASS | PASS |
| Golden (18 poses) against the NVIDIA set of its API, x3 | PASS | PASS |
| Checkpoint states (3), navigation, doors, crawlway, briefing flow, game root | PASS | |
| Deliberate-change detectors (7) | FAIL as required | |
| Engine, script and non-finite errors in any run | 0 | 0 |

Not as expected, and why:

* `golden-lineage` (both): Intel-only reference set, see above.
* `m4mission` on ARM64 failed one check, "lift arrived". The test forces the
  lift countdown to 1 s and waits 1.6 s of real time; a 1030 ms stall (saving
  a screenshot while another program used 95 % of the GPU and 2.5 CPU cores)
  fell into that window, and physics time is capped per frame. The same run
  passed on Direct3D 12 and Vulkan before. To be repeated on an idle machine.
* `slowframes` and `m4mission` on x64 ended INVALID (5.5 and 10.9 FPS under
  the same load; both passed earlier at 33 FPS). To be repeated.

### Performance

`--bench` fly-through (scripts/test/autopilot.gd), 1920x1080 window, V-Sync
off, on an idle machine:

| Preset | ARM64 Direct3D 12 (final) | ARM64 Vulkan | x64 Vulkan, emulated |
| --- | --- | --- | --- |
| Low | pending | 105.3 FPS, p99 41.4 ms | 40.6 FPS, p99 52.4 ms |
| Medium | pending | 102.3 FPS, p99 44.9 ms | 37.3 FPS, p99 53.9 ms |
| High | pending (earlier High-only run: 94.5 FPS, p99 18.5 ms) | 83.8 FPS, p99 55.1 ms | 37.7 FPS, p99 65.7 ms |
| Ultra | pending | 85.5 FPS, p99 41.2 ms | 32.7 FPS, p99 69.3 ms |

The Vulkan and x64 rows are from 2026-12-12 before the door-frame correction,
which only narrows 12 frames by 1 %; they are not repeated. Under emulation
the game is CPU-bound (GPU 34 % busy at 1240 MHz). Benchmarks need the machine
to themselves: check the GPU engine counters of other processes first.

## Not verified

* Any other Windows on ARM device or GPU (Qualcomm Snapdragon / Adreno has
  open upstream Godot issues with Vulkan and Direct3D 12).
* The Direct3D 12 to Vulkan fallback actually being taken.
* SDFGI correctness by pixel comparison (the golden captures turn it off).
* Audio output and real keyboard, mouse or controller input by a person.
* Long play sessions, sleep/resume, display changes.

## Maintenance

* Godot upgrades: re-check that the official templates include
  `windows_release_arm64.exe`, and re-run the validation on ARM64 hardware.
* Keep importing with the x64 editor.
* A new level edit: record references with `-RecordBaseline` on each machine
  whose capture set should follow it; add a lineage exception only for an
  approved edit, measured as in `validation/lineage_exceptions/README.md`.
* Both packages are unsigned. Signing them is a separate step per executable.
