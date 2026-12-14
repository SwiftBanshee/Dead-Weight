# DEAD WEIGHT

A Foddian grappling-hook climb through THE HOLLOW, a huge abandoned machine. You can't jump. You climb with the rope, swinging and momentum.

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
| Esc | Pause |

Steel with a cyan rim holds the hook: shelf beams, gantries, pipe clamps, crane trolleys, foundry ladles, bucket-belt trays, the lock on the end of a swinging chain, and a few bolts. The chain itself, and anything rust-red with a hazard rim (cogs, presses, pistons), never holds. Rust, hot plate and oil do not hold. Stone walls (amber bracket on the aim line) take the hook only as a brake: it slows a fall and can skid or tear loose, but you can't swing or reel in on it. A small aim assist snaps to a hold a few degrees off the crosshair.

## Systems
- **Rope physics**: an inextensible rope with slack, a custom integrator, reeling that conserves angular momentum (reeling in speeds up a swing), wrapping around static corners, and anchors on moving and rotating bodies.
- **No softlocks**: you can't jump, so the building is laid out so you can never be stranded. From every floor and every place you can come to rest, either a hold is within hook range above you or you can walk off an edge. There are no seams to wedge a foot in, and you step over lips under about 6 px.
- **One way up**: each stage has a single route. The route check fails if a second way around it ever appears.
- **The Chimney gives way**: every bolt is sheared and every beam rotten. Each holds for about a second (a beam about 1.5 s), shaking and glowing along its cracks, then tears out. The strain stays when you let go, and it is rebuilt 6 s after it falls.
- **Bucket elevators**: in the Belt Room, hook a tray and it carries you.
- **Hazards**: rotating cogs, stamping presses, pistons, swinging chains, heat vents and boiler steam (up, sideways and down; boiler gauges climb into the red before each blast), molten drips, oil-slick surfaces, crumbling planks, falling scrap (with a warning before each drop), strong gusting wind, and smoke that blacks out the view.
- **Sections**: Warehouse → Assembly Line → Furnace → Shaft → Boiler Room → Belt Room → Foundry → Smokestack → Chimney, then out through the roof hatch (about 1700 m). Each section adds one new idea and they get harder going up. No floor spans the building, so a bad fall can take you a long way down. A New Climb opens with a short film: night over the Hollow, the camera falling down the whole tower to the worker sat by the wrecked lift at the bottom. You win by getting onto the roof, which plays the ending: out of the hatch in slow motion, a walk to the edge, sunrise, then the title. Hold any key for about a second to skip either one. There are no checkpoints.
- **Crew tags**: five lost crew ID tags hang in awkward spots off the route (Lift 3's shaft, a furnace vent mouth, the oiled shaft wall, under the foundry drips, beside a sheared chimney bolt). Touch one to take it. Found tags are saved with the climb.
- **Achievements** (kept forever): Out of the Hollow (reach the roof), Clean Shift (no falls), Clocked Out Early (under 10 min), Roll Call (all five tags in one climb), Long Way Down (survive a 300 m fall). See them from the main menu; new ones pop up in play and are listed on the ending card.
- **Saving**: your climb (position, time, falls, tags) is saved every 5 s, when you pause and when you quit. Continue resumes it. New Climb and Restart wipe the saved climb and the personal best (after a confirm) and replay the opening; achievements are kept.

## Code map
- `scripts/main.gd`: states, height and falls tracking, audio mix, saving
- `scripts/player/`: the worker (physics, hook), the rope/aim renderer, and the inner monologue (`inner_voice.gd`, toggle in Settings)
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
godot --headless --path . -- --routecheck # proves a route to the roof; checks every resting place has a hold in reach or an edge to drop off, no seams, that each stage has only one way up, and that every crew tag can be reached off the route
```
