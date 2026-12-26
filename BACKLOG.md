# OVERLORD: backlog

A box is ticked only when its acceptance check has passed.

## M1: first playable duel

- [x] Three-lane arena, player, sentry and combat rules
- [x] Fixed left, right, centre follow-up cycle with warnings
- [x] Health, damage, shield, victory, defeat, pause, restart
- [x] Automated tests for the combat rules and the main scene
- [ ] Hands-on checklist in `README.md` passes on the target PC
- [ ] Tune timings and health after observing real play (a clean win takes about
      12 seconds of combat, which may be too short)

## M2: observe before adapting

- [x] Save slots and a versioned profile in `user://`, with damaged-save recovery
- [x] Count one completed opening dodge per exchange; update once per finished fight
- [x] Exclude cancelled fights and restarts
- [x] Show raw dodge counts on the results screen
- [x] Scripted players: always left, alternating, switching; record hit rates
- [ ] Hands-on: counts match play and survive a restart of the game (Windows)

## M3: adaptive rematch

- [ ] Fixed, Observe and Adaptive modes
- [ ] Integrate the reference policy with a seeded random draw
- [ ] No third identical sweep; decay; neutral below six dodges
- [ ] Explain the boss's choices after the fight; reset learning

## M4: complete game

- [ ] Three linked sentry battles and an ending
- [ ] Two weapons (quick pulse and charged shot), delayed pulse, armour phase
- [ ] Training mode, progression, resume
- [ ] Remappable input, gamepad, saved settings, separate volume controls,
      warning-duration setting
- [ ] Playtest with people who do not know the controls

## M5: package and release

- [ ] Seeded full-fight comparisons with learning on and off
- [ ] Replay comparison at different frame rates
- [ ] Windows export, tested on a PC without Godot
- [ ] Choose a licence, write version notes and known limitations
- [ ] Publish a release (only with the owner's approval)
