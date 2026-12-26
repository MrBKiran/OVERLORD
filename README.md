# OVERLORD

An original, offline 2D boss fight made with Godot. A sentry guards the last lift
out of a failing reactor. Read its wind-up, change lanes, and fire while its
armour vents.

The finished game will have a boss that learns your dodge habits between fights.
**This build (Milestone 2) watches but does not adapt yet.** It records which way
you dodge the opening strike and shows you the counts. The sentry still follows
a fixed, readable pattern.

![Left sweep warning](docs/sweep.png)
![Core exposed](docs/vent.png)

## What you need

- **Godot 4.8 stable**, the standard build (not .NET). Download it from
  <https://godotengine.org/download/windows/>. It is a single `.exe` inside a ZIP
  and needs no installer.
- Nothing else. No plugins, no downloaded art or audio, no internet connection.

The project uses the Compatibility renderer (OpenGL) and a fixed 60 ticks per
second.

## Run it

**With the editor:** open Godot, choose *Import*, select `project.godot` in this
folder, then press **F5**.

**From PowerShell:** adjust the first line to where you unzipped Godot, then run
these from this folder.

```powershell
$godot = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path . --import    # once, after unzipping or cloning
& $godot --path .                        # play
```

Main scene: `res://scenes/main.tscn`.

## Controls

| Key | Action |
| --- | --- |
| A or Left Arrow | Dodge one lane left |
| D or Right Arrow | Dodge one lane right |
| Space | Start the fight, or fire a pulse |
| Enter | Start the fight |
| Esc | Pause and resume |
| R | Restart (while paused, or after a fight ends) |
| T | Back to the title screen (while paused, or after a fight ends) |
| 1, 2, 3 | Choose a save slot (title screen) |
| O | Sentry watching on or off (title screen) |
| Backspace or Delete, twice | Erase the chosen slot's history (title screen) |
| M | Sound on or off |
| V | Reduced motion (no shake, fewer particles, steadier visuals) |
| Q | Quit (title, pause or result screen) |

The M and V settings are not saved yet.

## What the sentry remembers

With watching on, each **finished** fight (won or lost) adds one line of counts
to the save slot: how many times you opened left, right, or did not move.

- Only the first move out of the centre during the *Centre strike* warning
  counts, at most once per exchange. Later moves are ignored.
- A fight you restart, leave or quit is not recorded at all.
- The history is used for nothing but the numbers on screen. It does not change
  any attack, timing or damage.

Saves are in `%APPDATA%\Godot\app_userdata\OVERLORD\profiles\` on Windows,
one `slot_N.json` per slot plus a backup of the previous one. A damaged save is
renamed to `*.damaged-N` and kept, and the backup is used if it is good. A save
written by a newer version of the game is left untouched.

## How a fight works

Each exchange has four steps:

1. **Ready** (0.75 s, 1.5 s for the first). You reset to the centre lane.
2. **Centre strike** (0.7 s warning). Leave the centre lane.
3. **Follow-up** (0.6 s warning): *left sweep*, then *right sweep*, then
   *centre pulse*, repeating. Get out of the marked lane.
4. **Vent** (0.9 s). The core is exposed. Fire.

You have 5 health. The sentry has 12. A pulse does 1 damage and recharges in
0.3 s, so one vent fits up to three hits. A pulse fired at closed armour does
nothing and still has to recharge.

Warnings use an outline, moving stripes, a front that reaches you at the moment
of impact, a symbol, a written call-out and a sound, so colour is never the only
cue.

## Test it

```powershell
& $godot --headless --path . --import
& $godot --headless --path . --script res://tests/run.gd
```

Expected last line: `PASS  37 tests, 706 checks`. The exit code is 1 if anything
fails. The tests cover the combat rules, the history and save files, and drive
the real main scene with key events. They save only under
`user://test_profiles`, never over your history.

To see how the fixed pattern treats three scripted habits
([results](docs/baseline-fixed.md)):

```powershell
& $godot --headless --path . --script res://tests/report.gd
```

### Hands-on checklist

Automated tests cannot judge feel. Please check these on your PC:

- [ ] Dodging feels immediate with both A/D and the arrow keys.
- [ ] Holding a key down moves you only one lane.
- [ ] You can tell which lane is threatened before it strikes, every time.
- [ ] Each sound is audible and the warnings are distinct (headphones help).
- [ ] Esc freezes the fight mid-warning, and resuming continues from there.
- [ ] Alt-Tab pauses the game.
- [ ] You can lose, press R, and win without reopening the game.
- [ ] Reduced motion (V) stops the shake and stays readable.
- [ ] The window resizes with black bars and nothing gets cut off.
- [ ] After a fight, the dodge counts match what you actually did.
- [ ] The counts are still there after closing and reopening the game.
- [ ] Slots are separate, and pressing Backspace twice empties only one.

## Layout

```
scenes/main.tscn          the one scene
src/game.gd               connects input, rules, views and sound
src/core/                 deterministic combat rules (no nodes, no rendering)
  combat_config.gd        every timing and health value
  combat_state.gd         phases, movement, weapon, damage, win and loss
  fixed_policy.gd         chooses the follow-up lane
  exchange_record.gd      what happened in each exchange (memory only)
  combat_event.gd         what the views react to
  habit_profile.gd        dodge counts across fights
src/save/                 save slots, recovery, the current history
src/input/                key presses to commands
src/view/                 arena, sentry, player, effects, HUD
src/audio/sfx.gd          sounds synthesised at start-up
tests/run.gd              headless tests
tests/scripted_players.gd repeatable habits
tests/report.gd           prints the fixed-pattern baseline
```

## Fairness rules built into the code

- The follow-up lane is chosen and logged during *Ready*, before the game accepts
  your opening dodge.
- The policy is given only the exchange number. It cannot see keys, your position
  or your saved history, and it cannot change damage or timing.

## Credits and licence

All code, art and sound here were made for this project. Text uses the font built
into Godot. A licence for this repository has not been chosen yet.
