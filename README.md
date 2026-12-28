# OVERLORD

An original, offline 2D boss fight made with Godot. A sentry guards the last lift
out of a failing reactor. It remembers which way you dodge, and covers that side
in the rematch. Feed it a habit, then break it.

![Title screen](docs/title.jpg)
![A delayed pulse and a quick sweep](docs/delayed.jpg)
![The Lance hitting the core](docs/lance.jpg)

## What is in it

- **Three battles**, each with its own sentry and hall. Win one to open the next.
- **Two weapons:** a quick pulse, and a charged Lance that hits harder but is
  lost if you move while charging it.
- **Risk and reward:** dodge at the last moment, or bait the sentry, to earn
  Nerve. Each point makes your next Lance stronger.
- **A sentry that learns** from your finished fights, shows what it expects, and
  explains its choices afterwards. Learning can be turned off or erased.

## What you need

- **Godot 4.8 stable**, the standard build (not .NET). Download it from
  <https://godotengine.org/download/windows/>. It is a single `.exe` inside a ZIP
  and needs no installer.
- Nothing else. No plugins and no internet connection.

The project uses the Compatibility renderer (OpenGL) and a fixed 60 ticks per
second.

## Run it

**With the editor:** open Godot, choose *Import*, select `project.godot` in this
folder, then press **F5**.

**From PowerShell:** adjust the first line to where you unzipped Godot, then run
these from this folder.

```powershell
$godot = "C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path . --import    # once, after unzipping, cloning or updating
& $godot --path .                        # play
```

Main scene: `res://scenes/main.tscn`.

## Controls

| Keyboard | Gamepad | Action |
| --- | --- | --- |
| A / D or Left / Right | D-pad or left stick | Dodge one lane (title screen: choose the battle) |
| Space | A | Fire a pulse |
| W or Up | X | Charge the Lance |
| Enter | A or Start | Start the fight, or go on to the next battle |
| P | Y (title screen) | Training |
| Tab | Back | Settings (title, pause or result screen) |
| Esc | Start | Pause and resume |
| R | Y | Restart (while paused, or after a fight ends) |
| T | X | Back to the title screen (while paused, or after a fight ends) |
| 1, 2, 3 | | Choose a save slot (title screen) |
| O | | Sentry mode: Adaptive, Observe, Fixed (title screen) |
| Backspace or Delete, twice | | Erase the chosen slot (title screen) |
| M / B | | All sound / music on or off |
| V | | Reduced motion (no shake or hit pause, fewer particles) |
| Q | | Quit (title, pause or result screen) |

The on-screen prompts follow whichever you used last, keyboard or gamepad.

## Settings and controls

Press **Tab** (gamepad **Back**). Use Up and Down to pick a row, Left and Right to
change it, and Esc (gamepad **B**) to leave.

- **Master, music and effects volume**, each in steps of 10%.
- **Warning time:** normal, 25% longer, 50% longer or twice as long. It applies
  from the next fight. It can only make warnings longer.
- **Reduced motion.**
- **Dodge left, dodge right, pulse and Lance:** select one, then press the new
  key or gamepad button. The new one replaces the old keys for that control. If
  another control was using it, the two swap. Menu keys cannot be taken, and the
  left stick always dodges.
- **Reset to defaults.**

Settings are saved in `settings.json` next to the save slots and are shared by
all three.

## Training

Press **P** on the title screen (gamepad **Y**) to practise in the chosen hall.
Press **1** to **4** (gamepad **LB** / **RB**) to pick the attack that comes next:
sweep, double sweep, delayed pulse or twin rails. You cannot lose, the sentry
cannot fall, lanes are drawn at random and nothing is recorded. Pause and press
**T** to leave.

## How a fight works

Each exchange has four steps:

1. **Ready** (0.5 s, 1.5 s for the first). You reset to the centre lane.
2. **Centre strike** (0.7 s warning). Leave the centre lane. Which way you go is
   the only thing the sentry learns from.
3. **Follow-up.** Get clear of what is marked:

   | Attack | From battle | What happens | Warning |
   | --- | --- | --- | --- |
   | Sweep / centre pulse | 1 | One lane | 0.6 s |
   | Double sweep | 2 | One lane, then another | 0.6 s each |
   | Delayed pulse | 2 | A lane is marked with a clock; a quick sweep lands first | 1.4 s and 0.6 s |
   | Twin rails | 3 | Two lanes at once, one is safe | 0.73 s |

4. **Vent** (0.9 s). The core is exposed. Strike back.

| Battle | Sentry | Sentry health | Attacks |
| --- | --- | --- | --- |
| 1 | Gatekeeper | 30 | Sweeps |
| 2 | Warden | 40 | Sweeps, delayed pulses, double sweeps |
| 3 | Overlord | 48, plus a shell of 14 at half health | All four |

You have 5 health. The order of attack types is fixed for each battle and does
not depend on you.

**Weapons.** A pulse does 1 damage and recharges in 0.3 s. The Lance takes 0.5 s
to charge and does 4 damage. A shot that lands on closed armour does nothing. You
can start a charge just before the vent opens. Every battle can be won with
either weapon.

**Nerve** (up to 3). Leave a marked lane in the last quarter second before it
lands, or bait the sentry. Each point adds 2 damage to the next Lance that lands.

**Baiting.** If the sentry expects you to open one way, sweeps that side, and you
opened the other way, the vent lasts half a second longer and you gain Nerve.
This only happens in Adaptive mode.

Warnings use an outline, a pattern, a front that reaches you at the moment of
impact, a symbol, a written call-out and a sound, so colour is never the only
cue. Delayed pulses also show a countdown.

## What the sentry learns

In Adaptive mode (the default) each **finished** fight adds how many times you
opened left, right, or did not move. Older fights count for half each time. At
the start of a fight a copy of those two faded numbers sets the odds of its
sweeps:

- With fewer than six recent dodges the odds are even: 30% left, 30% right,
  40% centre.
- Otherwise it leans toward your habit, at most to 50% and never below 10%.
- It never sweeps the same side three times in a row.

**Observe** records but plays a fixed left, right, centre pattern. **Fixed**
records nothing. Campaign progress is saved in every mode.

Saves are in `%APPDATA%\Godot\app_userdata\OVERLORD\profiles\` on Windows. Each
slot has a history file, a backup of the previous one, and a progress file. A
damaged history is renamed to `*.damaged-N` and kept. A save written by a newer
version of the game is left untouched.

## Fairness rules built into the code

- Every follow-up lane is chosen and logged during *Ready*, before the game
  accepts your opening dodge.
- The policy gets the two faded counts when the fight starts and nothing after.
  It cannot see keys, your position or this fight's dodges.
- Learning changes which lane is swept. It never changes damage or shortens a
  warning. Baiting can only lengthen your opening.

## Test it

```powershell
& $godot --headless --path . --import
& $godot --headless --path . --script res://tests/run.gd
```

Expected last line: `PASS  69 tests`, followed by the number of checks. The exit
code is 1 if anything fails. The tests cover the combat rules, both weapons on
all three battles, the learning, the save and settings files, rebinding,
training, and the real main scene driven by key and gamepad events. They save only under `user://test_profiles`.

[The balance report](docs/balance.md) shows how the sentry treats scripted
habits:

```powershell
& $godot --headless --path . --script res://tests/report.gd
```

### Hands-on checklist

Automated tests cannot judge feel. Please check these on your PC:

- [ ] Dodging feels immediate, and holding a key moves you only one lane.
- [ ] You can tell what is threatened before it strikes, every time.
- [ ] The delayed pulse and the twin rails read clearly the first time you meet them.
- [ ] The Lance feels worth the risk next to the pulse.
- [ ] Sounds are distinct, and the music is not tiring.
- [ ] Battle length and difficulty feel right for each of the three.
- [ ] Esc and Alt-Tab pause, and resuming continues from there.
- [ ] Reduced motion (V) stays readable.
- [ ] Volume sliders and a rebound key behave as expected.
- [ ] A real gamepad dodges one lane per push and every button does what the
      table says.
- [ ] Training lets you learn each attack.
- [ ] After a fight, the dodge counts match what you did and survive a restart.

## Layout

```
scenes/main.tscn          the one scene
src/game.gd               connects input, rules, views and sound
src/core/                 deterministic combat rules (no nodes, no rendering)
  combat_config.gd        timing, weapon and health values
  stage.gd                the three battles
  combat_state.gd         phases, movement, weapons, damage, win and loss
  fixed_policy.gd         the non-learning lane pattern
  adaptive_policy.gd      learned odds and the seeded draw
  pattern_policy.gd       the reference decision code
  habit_profile.gd        dodge counts across fights
src/save/                 save slots, recovery, progress, settings
src/input/                presses to commands, rebinding, gamepad
src/view/                 hall, sentry, player, effects, interface, settings menu
src/audio/sfx.gd          effects and layered music
assets/                   rendered art, sound and fonts
tools/art/                the scripts that make the art and sound
tests/                    headless tests, scripted players, report
```

## Remaking the art and sound

The pictures are renders of models built in code, and the sounds are synthesised.
You only need these tools to change them.

```powershell
blender -b --python tools/art/render.py -- sentry1   # bg1-3, sentry1-3, player
python tools/art/make_audio.py                        # needs numpy
```

## Credits and licence

The art, sound, music and code were made for this project. The fonts are
[Orbitron](https://github.com/theleagueof/orbitron) and Rajdhani (Indian Type
Foundry), both under the SIL Open Font License; see `assets/fonts/OFL.txt`. A
licence for this repository has not been chosen yet.
