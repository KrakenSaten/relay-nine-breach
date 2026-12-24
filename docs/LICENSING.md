# Licensing: obligations met, and decisions still open

Status as of v0.5.1 (M5.1), reviewed in M6.0 (0.5.5). This file records what
the project must do for the software and assets it uses, how the build does
it, and which decisions only the owner can make. It is an engineering record,
not legal advice. The open owner decisions and what each one blocks (internal
alpha, public demo, contributions, commercial release) are summarised in
[OWNER_DECISIONS.md](OWNER_DECISIONS.md).

## What a distributed build must carry

| Obligation | Source | How the build meets it |
| --- | --- | --- |
| Godot Engine licence notice (MIT/Expat) | Godot licence | `GODOT_LICENSE.txt` next to the exe, and in-game under Credits in the main menu |
| Notices for third-party code compiled into the engine (FreeType, mbed TLS, ENet, zlib, and others) | Each component's licence; Godot's "Complying with licenses" page | `GODOT_THIRD_PARTY_NOTICES.txt` next to the exe, and the same in-game screen |
| Credit for third-party game assets | None required: all are CC0 1.0. Credited as a courtesy | `THIRD_PARTY_ASSETS.txt` next to the exe, packaged as `res://legal/THIRD_PARTY_ASSETS.txt`, and the in-game screen |

The engine texts are not stored in the repository. They are read from the
engine at build time and at run time (`Engine.get_license_text()`,
`get_copyright_info()`, `get_license_info()`), so they always match the engine
version that produced the build. `scripts/core/legal.gd` is the single place
that assembles them; `tools/build_release.ps1` refuses to finish a build whose
folder lacks any of the three files; `--rv_legal` checks the packaged notice
and the menu screen in editor and exported builds.

Before M5.1 the export excluded every `*.txt` and `*.md`, the repository held
no notice files, and the game had no credits screen, so a build made by the
documented command shipped with no Godot notice.

## Third-party assets in the build

| Source | What | Licence | Record |
| --- | --- | --- | --- |
| Poly Haven | 18 models, 22 PBR texture sets | CC0 1.0 | `docs/SOURCES_ENV.md`, `assets/textures/SOURCES.txt` |
| OpenGameArt | 33 sound packs used as source recordings | CC0 (one dual-licensed OGA-BY 3.0 / CC0 pack, used under CC0) | `docs/SOURCES_AUDIO*.md` |
| Stability AI | 25 sounds generated with Stable Audio 3 Small SFX (voices of the infected, creaking steel, ventilation, the suppressed pistol) | Stability AI Community License; outputs belong to the user | `docs/SOURCES_AUDIO_GENERATED.md` |
| Project-made | Weapons, Teslabot, the infected (model, and the maps in `assets/textures/infected_*`), the knife, the P-12N pistol, the HK-12 shotgun, the RN-60 machine gun, the arms lockers with their sounds, and the blood and glass decals (`tools/outbreak/`), the surface station's exterior, furniture, snow, rock and track textures, shaders and sounds (`tools/surface/`), the dressing, dirt and paint textures of Substation 9-B (`tools/substation/`), the second sound pass (`tools/audio/`; what it takes from CC0 recordings is listed in `docs/SOURCES_AUDIO_PREMIUM.md`), facility kits, other decals, synthesised audio | Project-owned | `tools/`, `docs/SOURCES_ENV_M3.md`, `docs/SOURCES_ENV_M4.md` |

`legal/THIRD_PARTY_ASSETS.txt` is generated from those records by
`tools/build_credits.py`, which stops if any listed asset is not CC0.

`assets/textures/concrete_frost`, `concrete_rime`, `floor_ice`, `steel_frost` and `ceiling_frost` (frosted concrete, steel and
ice, on the surface station and in the tunnel) were generated for the project
on 2026-12-23 in ComfyUI on the owner's machine: the picture with FLUX 3 Image Klein (FLUX Kommunity License v1.0: Black
Forest Labs claims no ownership of outputs; non-commercial use is allowed, commercial use of outputs has conditions), the
maps with Comfy Tatami (Apache 2.0) on Qwen-Image-Edit-2509 and Marigold V2 (Apache 2.0). The owner's use is a hobby
project, not for sale (stated 2026-12-23): **read the FLUX licence again before any sale.**

Made the same way on 2026-12-24, under the same terms: the sets listed in `docs/SOURCES_TEXTURES_GENERATED.md`.

**Generated 3D models** (2026-12-24, `assets/models/generated/`, listed in `docs/SOURCES_MODELS_GENERATED.md`): picture
with FLUX 3 Image Klein, mesh and maps with Pixal3D and TRELLIS.2 (both MIT). Those build on DINOv3 (DINOv3 License, which
says nothing about outputs) and MoGe 2 (weights CC BY-NC-SA 4.0, non-commercial). Fine for a hobby project; **clear both
before any sale.** None of the models are part of this repository.

## Open decisions (owner)

Nothing below has been decided or assumed in M5.1, nor in M6.0.

1. **Project licence.** The repository has no `LICENSE` file, so by default all
   rights are reserved and nobody else may copy, modify or redistribute the
   code or the project-made assets. That may be exactly what is wanted. The
   choice (keep all rights reserved and say so; a permissive or copyleft code
   licence; a separate licence for project-made art and audio) affects whether
   the repository can be public, whether contributions can be accepted, and
   what a player may do with the build. The copyright line in
   `export_presets.cfg` currently reads "(c) 2026 Relay Nine: BREACH
   contributors"; it should name the actual rights holder once this is decided.
2. **Evidence for the audio licences.** The CC0 status of each OpenGameArt pack
   was checked by `tools/m2/audio_fetch.py`, which stored the result in
   `staging/audio/raw/<id>/SOURCE.json`. `staging/` is not in Git, so the
   repository holds the claim (the tables in `docs/SOURCES_AUDIO*.md`) but not
   the evidence. Decide whether to commit those small JSON files, or a
   checksum manifest of the downloads, before distributing outside the team.
3. **Lettering in decals and signs.** Stencil and sign glyphs were rasterised
   from Blender's built-in font (`docs/SOURCES_ENV_M3.md`). The docs call its
   licence "permissive" without naming it. Confirm the font's licence terms
   for rendered output, or regenerate the lettering from a font whose licence
   is on file.
4. **Icon and branding.** `icon.png`, `icon.ico` and `branding/` have no source
   or generator recorded. Record where they came from.
5. **Unused third-party files in the repository.** The Poly Haven
   `korean_fire_extinguisher_01` model and the `book_pattern` texture set are
   committed but not placed in the level. They are CC0, so this is a tidiness
   question, not a compliance one. Both are excluded from the export by the
   presets' exclude filters (corrected in M6.0: this item used to say the
   model was still exported).
6. **Authorship statement.** If any code, art or audio was produced with
   generative tools, store pages and some publishers ask for that to be
   declared. The repository does not say either way.
7. **Code signing and trademarks.** The exe is unsigned (Windows SmartScreen
   will warn). "Relay Nine" has not been checked for trademark conflicts.

## Fonts

The UI uses fonts installed with Windows through `SystemFont` (Bahnschrift,
Segoe UI, Cascadia Mono / Consolas). No font file is redistributed, so there is
no font licence to ship. The cost is that the UI looks different on a system
without those fonts; bundling an openly licensed font is a later design choice.
