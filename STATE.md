# OVERLORD: project state

## Latest session: 2026-12-28 (IST), settings and training

- **Branch:** `claude/project-thread-fefrph`
- **Status:** every M4 feature is built and passes its automated checks. M4 stays
  open for playtests and tuning, and M1 to M3 for the hands-on checks.
- **Engine:** Godot 4.8 stable, standard build, Compatibility renderer, 60 ticks/s.

### Changed

- Settings menu: three volume sliders, warning time, reduced motion, rebinding
  for dodge, pulse and Lance, reset to defaults. Saved in `settings.json`.
- Gamepad support, with prompts that follow the device in use.
- Training mode with a choice of attack.
- New: `src/save/settings.gd`, `src/input/bindings.gd`, `navigation.gd`,
  `src/view/settings_view.gd`. Edited: `game.gd`, `hud_view.gd`, `sfx.gd`,
  `combat_state.gd`, `combat_config.gd`, `project.godot`, `tests/run.gd`.
  Version 0.5.0.

### Verified in the cloud (Linux, Godot 4.8 from nixpkgs, no GPU)

- `tests/run.gd`: `PASS 69 tests, 6959 checks`, including all battles won
  untouched at every warning time, and the menu, rebinding, gamepad and training
  driven through the real main scene with simulated events.
- Settings, training, pause and title inspected as software-rendered screenshots.

### Not verified

- Windows, frame rate on the RTX 5050, and a physical gamepad.
- Feel, sound, music, readability and difficulty by hand.
- Identical hit ticks at different frame rates, and a standalone export.

### Decisions made

- Warning time scales every warning and nothing else.
- Rebinding replaces all keys of that control with the one pressed. Menu keys
  are fixed so that no binding can lock you out.
- Training draws lanes at even odds and records nothing.

### Blockers

None.

### Next action

Play it on the target PC and report what feels flat, unclear or unfair.
