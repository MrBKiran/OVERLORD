# OVERLORD: project state

## Latest session: 2026-12-27 (IST), Milestone 1

- **Branch:** `claude/project-thread-fefrph`
- **Status:** M1 is built and passes its automated checks. It stays open until
  the hands-on checklist in `README.md` passes on the target PC.
- **Engine:** Godot 4.8 stable, standard build, Compatibility renderer, 60 ticks/s.

### Verified in the cloud (Linux machine, Godot 4.8 from nixpkgs, no GPU)

- `godot --headless --path . --import`: no errors.
- `godot --headless --path . --script res://tests/run.gd`: `PASS 22 tests, 630 checks`.
- The suite was confirmed to fail when the shield rule is deliberately broken.
- The game was rendered with software OpenGL and screenshots of the title, each
  warning, vent, hit, pause, victory and defeat were inspected.

### Verified on the target PC (Windows, RTX 5050, official Godot 4.8 stable)

- Project import: no errors.
- Test suite: `PASS 22 tests, 630 checks`.
- The game launched and was still responding after 10 seconds with no errors.

### Not verified

- Playing it by hand: feel, timing, readability and difficulty.
- Sound: it is generated and triggered, but nobody has heard it.
- Frame rate, window resizing and Alt-Tab on a real desktop.
- Identical hit ticks at different frame rates (the rules count ticks only, but
  the replay comparison is planned for M5).
- A standalone export.

### Decisions made

- "Dodge" is the one-lane step from the design brief. There is no separate roll
  or invulnerability window.
- A second lane press during a step (8 ticks) is held and applied after it.
- A fire press in the last 6 ticks of recharge is held and fired when ready.
- A pulse hits instantly in the rules; the bolt is only a visual.
- R also restarts from the pause menu, and losing window focus pauses.
- Mute and reduced motion are included early, but are not saved between launches.

### Blockers

None.

### Next action

Play the build on the target PC, work through the hands-on checklist, and report
anything that feels slow, unclear or unfair. Success: every box ticked. Then start
M2 (record opening dodges and show them on the results screen).
