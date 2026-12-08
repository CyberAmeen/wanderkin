# Wanderkin

iPhone step-collecting game (Swift + SpriteKit). Design doc: see the Wanderkin project.

## What's here (prototype step 3: the creature rig)

| Path | What it is |
|---|---|
| `Wanderkin/Core/` | Pure Swift logic, no SpriteKit: rig and animal file formats (`RigModels.swift`) and the animation player (`RigAnimation.swift`). Unit tested. |
| `Wanderkin/Scene/` | SpriteKit: `CreatureNode` builds an animal from its 8 part images and pivots; `CreatureScene` is the test den. |
| `Wanderkin/App/` | SwiftUI app shell: animal picker, animation buttons, pivot/stroll toggles. |
| `Wanderkin/Resources/Rigs/small_quad.json` | The shared small four-legged rig: draw order, which part hangs off which, and the idle / walk / happy / sleep animations **as data**. |
| `Wanderkin/Resources/Creatures/<animal>/` | One folder per animal: `creature.json` (pivots, leg length) + 8 part PNGs on the 1024×1024 canvas. |
| `Tools/preview.py` | Renders the same rig + animal files to GIFs on any computer (no Mac needed) to check animations. |
| `project.yml` | XcodeGen spec; the Xcode project is generated from it. |

## Adding an animal
1. Split the art into the 8 parts (`body, head, ears, tail, near/far front/back leg`), each a full 1024×1024 transparent PNG.
2. Make `Creatures/<name>/creature.json` like the fox's: `rig`, `legLength` (leg pivot to paw bottom, px) and a pivot per part (`body` = point between the leg tops; the body breathes and bobs from there).
3. It shows up in the app's animal picker automatically.

## Tuning an animation
Edit the channels in `Rigs/small_quad.json`. Each channel moves one part: `value = base + amp * wave(t / period + phase)`.
Waves: `sin`, `abssin` (two bumps per period, for walk bobbing), `hop` (0→1→0 each period), `twitch` (a quick flick at the start of each period), `const`.
Preview without a Mac: `python3 Tools/preview.py Wanderkin/Resources/Creatures/fox Wanderkin/Resources/Rigs/small_quad.json out/`

## Building
There's no Mac in this project, so GitHub's cloud Macs build it:
- **Build** workflow (every push): runs the unit tests and compiles the app.
- **TestFlight** workflow (run by hand from the Actions tab): signs and uploads to TestFlight. Needs the secrets listed at the top of `.github/workflows/testflight.yml`.

On a Mac: `brew install xcodegen && xcodegen && open Wanderkin.xcodeproj`.
