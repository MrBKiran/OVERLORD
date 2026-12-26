# Balance report

Printed by `tests/report.gd` from scripted players with a 15-tick (0.25 s)
reaction. They are scripts, not people, so these numbers say nothing about how
the fight feels. All of it is battle 1. The fixed pattern has no randomness; the
two drawing bosses use fixed seeds, so a rerun gives the same numbers.

In short: a player who reacts to every warning is never hit. A player who only
repeats a habit and then stands still does much worse against the learning
sentry (48% wins) than against random draws (88%). An alternating player gets no
such penalty. A player who switches sides is punished until the history catches
up, after two to three fights.


## Dodges by habit, then holds still

| Script | Wins | Exchanges | Hits taken | Opening hits | Left sweep hit/used | Centre pulse hit/used | Right sweep hit/used | Openings seen (L/R/none) | Faded L/R |
|---|---|---|---|---|---|---|---|---|---|
| Always left | 6/6 | 60 | 24 | 0 | 24/24 | 0/18 | 0/18 | 60/0/0 | 19.69/0.00 |
| Alternating | 6/6 | 60 | 24 | 0 | 12/24 | 0/18 | 12/18 | 30/30/0 | 9.84/9.84 |
| Switches after 3 fights | 6/6 | 60 | 21 | 0 | 12/24 | 0/18 | 9/18 | 30/30/0 | 2.19/17.50 |

## Reacts to the follow-up

| Script | Wins | Exchanges | Hits taken | Opening hits | Left sweep hit/used | Centre pulse hit/used | Right sweep hit/used | Openings seen (L/R/none) | Faded L/R |
|---|---|---|---|---|---|---|---|---|---|
| Always left | 6/6 | 60 | 0 | 0 | 0/24 | 0/18 | 0/18 | 60/0/0 | 19.69/0.00 |
| Alternating | 6/6 | 60 | 0 | 0 | 0/24 | 0/18 | 0/18 | 30/30/0 | 9.84/9.84 |
| Switches after 3 fights | 6/6 | 60 | 0 | 0 | 0/24 | 0/18 | 0/18 | 30/30/0 | 2.19/17.50 |

## Learning on and off (200 fights each, holds still after the opening)

| Script | Boss | Player wins | Hits per fight | Follow-ups L / centre / R | Follow-ups that hit |
|---|---|---|---|---|---|
| Always left | Fixed | 100% | 4.00 | 40% / 30% / 30% | 40% |
| Always left | Random, no learning | 88% | 2.89 | 29% / 42% / 28% | 29% |
| Always left | Adaptive | 48% | 4.27 | 45% / 45% / 10% | 45% |
| Alternating | Fixed | 100% | 4.00 | 40% / 30% / 30% | 40% |
| Alternating | Random, no learning | 90% | 2.83 | 29% / 42% / 29% | 29% |
| Alternating | Adaptive | 90% | 2.82 | 30% / 42% / 28% | 29% |
| Switches after 3 fights | Fixed | 100% | 3.02 | 40% / 30% / 30% | 30% |
| Switches after 3 fights | Random, no learning | 90% | 2.85 | 29% / 42% / 29% | 29% |
| Switches after 3 fights | Adaptive | 54% | 4.16 | 11% / 45% / 44% | 44% |

## Bait, then break (left for 3 fights, then right)

| Going into fight | Player will open | Faded L/R | Left sweep odds | Right sweep odds |
|---|---|---|---|---|
| 1 | left | 0.00 / 0.00 | 30% | 30% |
| 2 | left | 10.00 / 0.00 | 50% | 10% |
| 3 | left | 15.00 / 0.00 | 50% | 10% |
| 4 | right | 17.50 / 0.00 | 50% | 10% |
| 5 | right | 8.75 / 9.00 | 29% | 31% |
| 6 | right | 4.38 / 14.50 | 11% | 49% |
| 7 | right | 2.19 / 17.25 | 10% | 50% |
| 8 | right | 1.09 / 18.62 | 10% | 50% |
