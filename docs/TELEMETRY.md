# Local gameplay telemetry

Added in M6.0 (audit finding BR-07). An optional record of how mission
attempts go, kept on the player's own computer, so that balance and pacing
decisions can rest on measured play instead of estimates.

It is a foundation, not an analysis: no data has been collected yet, and no
tuning in M6.0 used it. Only synthetic records written by the automated tests
exist (`--rv_telemetry`, `--rv_cpfidelity`); they live in a test folder that
the tests delete again, and they are not gameplay data.

## Privacy rules

| Rule | How it is met |
|---|---|
| Off by default; explicit opt-in | `Settings.telemetry_enabled` starts `false`. Nothing is recorded and no file is written until the player switches **Settings → DATA → Record mission attempts** on. Validation runs never record (they are sandboxed and use defaults). |
| Local storage only | One file, `user://telemetry/attempts.json` (on Windows `%APPDATA%\Godot\app_userdata\Relay Nine- BREACH\telemetry\`). `scripts/core/telemetry.gd` contains no network code, and the game has none. |
| No analytics service, no upload | None exists. Sharing a file is something the player does by hand, after exporting it. |
| No personal information, no identifiers | Records hold no names, account or device identifiers, machine names, paths, dates or clock times. Play-throughs are numbered 1, 2, 3 … on this computer. The automated test checks that the file never contains the user or computer name. |
| No precise timestamps | Only durations, in whole seconds of mission time (paused time excluded). |
| Bounded storage | At most 200 attempts and 256 KiB; the oldest attempts are dropped first. |
| Versioned format | `"format": "relay-nine-breach.telemetry"`, `"schema": 1`. |
| Damaged data | A file that cannot be read, or has another format or schema, is set aside as `attempts.unreadable.json` (replacing an older one) and a new file is started. |
| Export | **Settings → DATA → Export a readable copy** writes `telemetry_export.json` beside the data and shows where. |
| Deletion | **Settings → DATA → Delete stored data** (press twice) removes the data, the export and any set-aside copy. Switching recording off keeps what is stored until it is deleted. |
| Never blocks play | Every file error is swallowed and reported once as an engine warning; recording simply stops working. The calls cost nothing measurable: a few per minute, nothing per frame. |

## What one record holds (schema 1)

One record per **attempt**. An attempt starts when the mission starts or the
player restarts from a checkpoint; it ends when the mission is completed, the
operator dies, the player restarts from a checkpoint, or leaves the mission
(main menu, restart, quit).

| Field | Meaning |
|---|---|
| `run` | Play-through number on this computer; the attempts of one play-through share it |
| `attempt` | 1 for the start of the mission, then 2, 3 … for each restart from a checkpoint |
| `mission`, `difficulty`, `game_version` | `substation_9b_deadband`, `RECRUIT` / `OPERATOR` / `VETERAN`, `0.5.5` |
| `start` | `mission` or `checkpoint:<name>` (a checkpoint restoration) |
| `outcome` | `completed`, `died`, `restarted`, `abandoned` |
| `duration_s` | Mission time of the attempt, whole seconds |
| `stage_reached`, `stages` | The last stage, and each stage entered as `[stage, seconds into the attempt]` (at most 32) |
| `checkpoints` | Checkpoints saved during the attempt (at most 16) |
| `shots`, `hits`, `kills` | Counted during the attempt (shots fired is also the ammunition spent) |
| `damage_taken` | Health lost during the attempt, rounded |

Deaths per play-through, checkpoint restorations, time per stage, accuracy and
damage per difficulty follow from these fields. Deliberately not recorded in
schema 1: positions, cause of death, per-enemy encounters, input, hardware,
settings. Each would need new instrumentation in the player, weapon or
enemy code and a reason; add them with a schema bump, not silently.

## Where the code is

| Piece | File |
|---|---|
| Records, storage, limits, export, deletion, corruption handling | `scripts/core/telemetry.gd` (`Telemetry`, a plain object held by the `Game` autoload) |
| The opt-in setting | `scripts/core/settings.gd` (`telemetry_enabled`, `[privacy] local_telemetry` in `settings.cfg`) |
| The settings page | `scripts/ui/settings_screen.gd`, tab DATA |
| Attempt start, stages, checkpoints, outcome | `scripts/mission/mission_runner.gd` (begin, resume, stage changes, save_checkpoint, operator death, completion, leaving the scene) |
| Tests (synthetic events only) | `scripts/test/m60_tests.gd`: `--rv_telemetry` (store) and the telemetry part of `--rv_cpfidelity` (hooks) |

## Using the data

Nothing reads the file in the game. To look at it, export it and open the
JSON in any tool. Before tuning from it, set the targets first (an owner
decision; see `docs/milestones/M6.0_ENGINEERING_FOUNDATION.md`, owner
decisions), and treat a handful of sessions as indicative only.
