# OVERLORD: project state

## Latest session: 2026-12-27 (IST), adaptive rematch and overhaul

- **Branch:** `claude/project-thread-fefrph`
- **Why:** the owner found the M2 build ugly and not interesting.
- **Status:** M3 and most of M4 are built and pass their automated checks. Nothing
  has been played by a person yet, so no milestone is closed.
- **Engine:** Godot 4.8 stable, standard build, Compatibility renderer, 60 ticks/s.

### Changed

- Adaptive, Observe and Fixed modes with a post-fight explanation.
- Three battles with four follow-up types, the Lance, Nerve, baiting, a second
  shell, campaign progress and an ending.
- All new art (Blender renders), animation, effects, interface, sound and music.
- New: `src/core/stage.gd`, `strike.gd`, `src/view/art.gd`, `glow.gd`,
  `assets/`, `tools/art/`, `tests/bot.gd`, `docs/balance.md`.
- Rules, views, HUD, game loop and tests were largely rewritten. Version 0.4.0.

### Verified in the cloud (Linux, Godot 4.8 from nixpkgs, no GPU)

- `tests/run.gd`: `PASS 60 tests, 6827 checks`.
- A 0.25 s reaction player wins all three battles with either weapon without a
  hit. Times: battle 1 22 to 28 s, battle 2 31 to 43 s, battle 3 50 to 65 s.
- Title, fight moments, pause, results, ending and defeat inspected as
  software-rendered screenshots.

### Not verified

- This build on Windows, including frame rate on the RTX 5050.
- Feel, sound, music, readability and difficulty by hand.
- Identical hit ticks at different frame rates, and a standalone export.

### Decisions made

- The kind of each follow-up is scripted per battle; only its lanes are chosen by
  the fixed pattern or the learned odds.
- Baiting lengthens the vent. It favours the player and exists only in Adaptive
  mode, so it is the one way the two modes differ besides lane choice.
- A short freeze on heavy hits pauses the whole clock, so timings are unchanged.
  Reduced motion turns it off.
- Progress is stored apart from the history, so Fixed mode still keeps it.
  Erasing a slot removes both.

### Blockers

None.

### Next action

Play the three battles on the target PC and report what still feels flat,
unclear or unfair.
