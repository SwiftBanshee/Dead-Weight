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

Steel with a cyan rim (girders, bolts, the few moving platforms, rotten planks) holds the hook. Rust-red parts with a hazard rim (cogs, swinging chains, piston heads) never do: they only knock you around. Rust, hot plate and oil do not. Stone walls (amber bracket on the aim line) take the hook only as a brake: it slows a fall and can skid or tear loose, but you can't swing or reel in on it. A small aim assist snaps to a hold a few degrees off the crosshair.

## Systems
- **Rope physics**: an inextensible rope with slack, a custom integrator, reeling that conserves angular momentum (reeling in speeds up a swing), wrapping around static corners, and anchors on moving and rotating bodies.
- **Weight**: a load adds mass. You reel and pump more slowly and walk more slowly, and vents lift you less. Throwing a load kicks you the opposite way. The Scrapyard's counterweight lift compares the basket weight × gear ratio with the platform weight. Crumbling planks fail faster under a heavy load, and also give way if you hang from them too long.
- **Load cells**: a crate or drum set on a load-cell plate slides its gate open; the worker alone is too light. The gate at the Engine Room entrance needs the crate from the Scrapyard's upper ledge, so if you leave it behind you go back down for it. A crate left far from you and its rack goes back to the rack, so a gate is never impossible to open.
- **Hazards**: rotating gears, horizontal and vertical movers, slamming pistons, swinging chains, heat vents blowing up, sideways and down, oil-slick surfaces, crumbling scaffolds, falling debris (with a warning before each drop), strong gusting crosswind (streaks, grit and a lean show which way it blows), and narrow ledges.
- **Sections**: Scrapyard → Furnace → Engine Room → Shaft → Core → Governor → Crown → Rafters (almost all crumbling planks), then out through the roof hatch (about 1440 m). The Core ends at a false summit. The Governor and the Crown both vent smoke on a cycle (a hiss warns you first). The Crown also has gusting wind and falling scrap. You win by standing on the roof, which plays a short sunrise cutscene (any key skips it). There are no checkpoints. A broad ledge catches most falls, but not all of them.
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
godot --headless --path . -- --routecheck # proves a route exists start -> summit, lists softlock spots, checks each gate blocks while shut
```
