# OVERLORD: project state

## Latest session: 2026-12-27 (IST), Milestone 2

- **Branch:** `claude/project-thread-fefrph`
- **Status:** M2 is built and passes its automated checks. M1 and M2 stay open
  until the hands-on checklist in `README.md` is reported. The owner has played
  the M1 build; no item-by-item results or feel notes yet.
- **Engine:** Godot 4.8 stable, standard build, Compatibility renderer, 60 ticks/s.

### Changed

- New: `src/core/habit_profile.gd`, `src/save/`, `tests/scripted_players.gd`,
  `tests/report.gd`, `docs/baseline-fixed.md`.
- Changed: `src/game.gd`, `src/view/hud_view.gd`, `tests/run.gd`, `project.godot`
  (version 0.2.0 and keys for slots, watching, erase and title).
- Combat rules, timings and the attack pattern are unchanged.

### Verified in the cloud (Linux machine, Godot 4.8 from nixpkgs, no GPU)

- `godot --headless --path . --script res://tests/run.gd`: `PASS 37 tests, 706 checks`.
- Scripted baseline recorded in `docs/baseline-fixed.md`.
- Title, results, erase prompt and pause screens inspected as software-rendered
  screenshots.

### Last verified on the target PC (Milestone 1 build)

- Windows, RTX 5050, official Godot 4.8: import clean, 22 tests passed, game launched.

### Not verified

- Milestone 2 on Windows, including where the save files land.
- Feel, sound, readability, difficulty, window resizing and Alt-Tab by hand.
- Identical hit ticks at different frame rates, and a standalone export.

### Decisions made

- Watching is on by default, because it changes nothing about the fight.
- There are three save slots. Each remembers whether watching is on.
- The history already keeps the halved ("faded") counts M3 needs, so M3 does not
  have to convert saves.
- Erasing also deletes the slot's backup, so erased history cannot come back.
- The developer replay with input traces from the design brief was not built.

### Blockers

None.

### Next action

Play a few fights on the target PC, check the three new items in the README
checklist, and report anything wrong or anything that feels off. Then start M3
(the adaptive rematch).
