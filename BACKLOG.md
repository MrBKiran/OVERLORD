# OVERLORD: backlog

A box is ticked only when its acceptance check has passed.

## M1 and M2: first duel, observing

- [x] Arena, rules, pause, restart, save slots, dodge counting (automated tests)
- [ ] Hands-on checklist in `README.md` passes on the target PC

## M3: adaptive rematch

- [x] Fixed, Observe and Adaptive modes
- [x] Reference policy with a seeded draw; frozen at fight start
- [x] No third identical sweep; decay; neutral below six dodges
- [x] Post-fight explanation; erase learning
- [ ] Hands-on: a player can feed it a habit and then bait it

## M4: complete game

- [x] Three linked sentry battles and an ending
- [x] Two weapons, delayed pulse, armour phase, progression and resume
- [x] Training mode (automated tests)
- [x] Remappable input, gamepad, saved settings, volume sliders,
      warning-duration setting (automated tests)
- [ ] Hands-on: a physical gamepad, the sliders and a rebound key
- [ ] Playtest with people who do not know the controls
- [ ] Tune battle length, health and Lance strength from real play

## M5: package and release

- [x] Seeded comparisons with learning on and off (`docs/balance.md`)
- [ ] Replay comparison at different frame rates
- [ ] Windows export, tested on a PC without Godot
- [ ] Choose a licence, write version notes and known limitations
- [ ] Publish a release (only with the owner's approval)
