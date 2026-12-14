# DEAD WEIGHT

A Foddian grappling-hook climb through THE HOLLOW, a huge abandoned machine. You can't jump. You climb with the rope, swinging, momentum, and weight.

Engine: Godot 4.7 (GDScript). All art is drawn by code and all audio is synthesized when the game starts, so there are no asset files.

## Controls
| Input | Action |
|---|---|
| Mouse | Aim (virtual crosshair, sensitivity in Settings) |
| Hold Left Mouse | Fire the hook and hang on. Release to let go. |
| W / Space | Reel in |
| S / Shift | Reel out |
| Mouse wheel | Fine reel |
| A / D | Pump the swing (shuffle when standing) |
| E / Right Mouse | Lift a load / throw it toward the crosshair |
| Esc | Pause |

Steel with a cyan rim holds the hook: shelf beams, gantries, pipe clamps, crane trolleys, foundry ladles, bucket-belt trays, the lock on the end of a swinging chain, and a few bolts. The chain itself, and anything rust-red with a hazard rim (cogs, presses, pistons), never holds. Rust, hot plate and oil do not hold. Stone walls (amber bracket on the aim line) take the hook only as a brake: it slows a fall and can skid or tear loose, but you can't swing or reel in on it. A small aim assist snaps to a hold a few degrees off the crosshair.

## Systems
- **Rope physics**: an inextensible rope with slack, a custom integrator, reeling that conserves angular momentum (reeling in speeds up a swing), wrapping around static corners, and anchors on moving and rotating bodies.
- **Weight and freight hoists**: a load adds mass. You reel, pump and walk more slowly, and vents move you less. Throwing a load kicks you the opposite way. A freight hoist is a steel deck flush with the floor, with a load hopper hanging beside it over the drop. Stand on the deck and throw a crate toward the hopper: a throw aimed roughly at a nearby hopper lobs the crate into it. When the hopper (× gearing) outweighs the deck and you, the deck rises. Step off at the top and the hopper tips its crate out; the crate comes back to that hoist's loading dock and the deck comes back down, so a hoist is never stuck at the top. The Assembly Line's first hoist needs two crates. The cargo hoist at the foot of the Shaft needs a crate: the one on the Assembly Line's top shelf. If you leave it behind, you go back down for it. A crate left lying anywhere goes back to its shelf after a while.
- **No softlocks**: you can't jump, so the building is laid out so you can never be stranded. From every floor and every place you can come to rest, either a hold is within hook range above you or you can walk off an edge. There are no seams to wedge a foot in, and you step over lips under about 6 px.
- **More than one way**: every stage has at least two routes up that share no holds.
- **Bucket elevators**: in the Belt Room, hook a tray and it carries you.
- **Hazards**: rotating cogs, stamping presses, pistons, swinging chains, heat vents and boiler steam (up, sideways and down; boiler gauges climb into the red before each blast), molten drips, oil-slick surfaces, crumbling planks, falling scrap (with a warning before each drop), strong gusting wind, and smoke that blacks out the view.
- **Sections**: Warehouse → Assembly Line → Furnace → Shaft → Boiler Room → Belt Room → Foundry → Smokestack → Chimney, then out through the roof hatch (about 1700 m). Each section adds one new idea and they get harder going up. No floor spans the building, so a bad fall can take you a long way down. You win by getting onto the roof, which plays a short sunrise cutscene (any key skips it). There are no checkpoints.
- **Saving**: your climb (position, time, falls) is saved every 5 s, when you pause and when you quit. Continue resumes it. Personal best is stored separately.

## Code map
- `scripts/main.gd`: states, height and falls tracking, audio mix, saving
- `scripts/player/`: the worker (physics, hook, carrying), the rope/aim renderer, and the inner monologue (`inner_voice.gd`, toggle in Settings)
- `scripts/world/level.gd`: the full level layout. The `world/*.gd` files beside it are its building blocks.
- `scripts/fx/`: parallax background, fog/vignette overlay, particles and glows
- `scripts/autoload/`: `Settings` (input map, config, buses) and `Sfx` (sound synthesis and playback)
- `scripts/ui/`: HUD, menus, theme

## Dev checks
```
godot --headless --path . -- --selftest   # physics + reachability checks
godot --path . -- --flowtest              # menu/pause/continue/ending flow
godot --path . -- --shots                 # screenshots of each section to user://
godot --path . -- --perftest              # frame time at every 75 m of the climb, uncapped, and what costs the most
godot --headless --path . -- --routecheck # proves a route to the roof; checks every resting place has a hold in reach or an edge to drop off, no seams, the cargo hoists are required, and every stage has two separate routes
```
