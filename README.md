# THE LONG ROAD

An endless desert driving survival game inspired by *The Long Drive*, built
in Godot 4.6. Drive north. Keep the car alive. Keep yourself alive. See
weird things.

100% procedural — no art or audio assets, everything is generated in code.

## Run

```sh
godot --path .          # or open the project in the Godot 4.6 editor
```

Useful flags (after `--`): `--seed=12345` reproducible world,
`--smoke` headless core self-test, `--boottest` headless 4-second boot check.

## How to play

You start next to a tired old sedan and a small pile of supplies. The road
goes north forever. Distance is your score.

**The car is real parts**: engine, carburetor, air filter, spark plugs,
battery, alternator, fuel pump, fuel tank, radiator (+coolant), oil in the
engine, muffler, 4 wheels, doors, hood, headlights, bumpers. Every part has
a condition; parts wear as you drive, dust clogs the filter, oil burns,
crashes damage whatever's nearest the hit — and panels can tear clean off
and fly down the road. A bad radiator leaks coolant, the engine overheats,
overheating eats the engine, a seized engine is forever. Loot derelict cars
and roadside buildings for replacements — or get a derelict running and
drive *that*.

**Survival**: eat, drink, sleep at night (in the car or in beds). Health
regenerates when you're fed and watered.

## Controls

| key | on foot | in car |
|---|---|---|
| WASD | walk | throttle / brake / steer |
| Shift / Space | sprint / jump | — / brake+handbrake |
| Mouse | look | look |
| E | interact (tap) / unbolt part (hold) | get out |
| G | drop what you're holding | drop |
| C | — | hold: crank engine · tap: engine off |
| F | — | headlights |
| H | — | horn |
| R | — | radio |
| V | — | first / third person view |
| Z | sleep (night) | sleep (stopped) |
| 1–6 | use/equip pocket item | use pocket item |
| LMB | use held item (pour, drink, fill) | — |
| RMB (hold) | inspect part condition / siphon fuel | — |
| Esc | pause | pause |

**Fuel**: take the jerry can in hand, hold LMB at a gas pump to fill it,
then LMB at a car's fuel cap to pour. Hold RMB at a fuel cap to siphon a
tank into the can. Oil and coolant pour the same way — aim at the engine /
radiator with the can in hand (open the hood first: tap E on it).

**Parts**: hold E on an installed part to unbolt it, walk it over (heavy
parts are slow), look near the empty slot of the target car and press E to
install. RMB to check condition before you bother.

## Tips

- Watch the temperature gauge. Steam means you're already losing coolant.
- The air filter clogs with desert dust: cheap part, big power loss.
- Headlights with the engine off drain the battery; a dead battery means
  no crank. The horn is free. Use it on the gnome.
- Derelicts with a decent fuel tank are gas cans on wheels — siphon them.
- If the dashboard says the carb flooded, breathe, wait, crank again.
