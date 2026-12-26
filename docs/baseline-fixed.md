# Fixed-pattern baseline

Six fights per script against the non-learning left, right, centre cycle, with a
15-tick (0.25 s) reaction. Produced by `tests/report.gd`; the scripts have no
randomness, so a rerun gives the same numbers. These are scripted players, not
people, so they say nothing about how hard the fight feels.

"Hit/used" is how many of the sentry's follow-ups of that kind connected, out of
how many it used. "Faded L/R" is the history with old fights halved, which the
adaptive policy will read in Milestone 3.

Every hit in the first table is avoidable: all scripts in the second table react
to the follow-up and take none. Compare Milestone 3 against these numbers.

## Dodges by habit, then holds still

| Script | Wins | Exchanges | Hits taken | Opening hits | Left sweep hit/used | Centre pulse hit/used | Right sweep hit/used | Openings seen (L/R/none) | Faded L/R |
|---|---|---|---|---|---|---|---|---|---|
| Always left | 6/6 | 24 | 12 | 0 | 12/12 | 0/6 | 0/6 | 24/0/0 | 7.88/0.00 |
| Alternating | 6/6 | 24 | 12 | 0 | 6/12 | 0/6 | 6/6 | 12/12/0 | 3.94/3.94 |
| Switches after 3 fights | 6/6 | 24 | 9 | 0 | 6/12 | 0/6 | 3/6 | 12/12/0 | 0.88/7.00 |

## Reacts to the follow-up

| Script | Wins | Exchanges | Hits taken | Opening hits | Left sweep hit/used | Centre pulse hit/used | Right sweep hit/used | Openings seen (L/R/none) | Faded L/R |
|---|---|---|---|---|---|---|---|---|---|
| Always left | 6/6 | 24 | 0 | 0 | 0/12 | 0/6 | 0/6 | 24/0/0 | 7.88/0.00 |
| Alternating | 6/6 | 24 | 0 | 0 | 0/12 | 0/6 | 0/6 | 12/12/0 | 3.94/3.94 |
| Switches after 3 fights | 6/6 | 24 | 0 | 0 | 0/12 | 0/6 | 0/6 | 12/12/0 | 0.88/7.00 |
