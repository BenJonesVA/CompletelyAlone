# Switch to isometric perspective — decisions

| Decision | Choice | Why | Revisit when |
|---|---|---|---|
| Projection depth | True isometric projection, not a canvas skew | Skewing the whole canvas would shear the pixel art into an ugly distortion; real isometric games draw sprites already in tilted perspective and map logical (x,y) world position to screen position with the standard formula instead | never — a skew hack would be a strict downgrade |
| Grid model | Keep free/continuous positioning (no tile-snap) | Matches current movement feel; lowest risk | a tile-based building/placement system is wanted later |
| Rollout scope | Convert everything (player, fridge, bed, bushes, dog, kit, floor/grass tiles, walls) in this pass | User wants the full look now rather than validating with a slice first | — |
| Art fidelity | Placeholder quality | Consistent with how the current top-down placeholder art was made; avoids investing final-art effort before the perspective is locked in | real art pass, once perspective is confirmed to feel right |
| Input mapping | Remap WASD/arrows to screen-aligned diagonals | Pressing "right" should visually move right on the tilted floor, not look diagonal for a straight press | — |
| Verticality | Flat single level; no Z-axis or multi-story yet | Matches placeholder/this-pass scope; multi-story is a much bigger system | multi-story buildings are planned |

## Assumptions (facts, decided rather than asked)

- **Logical vs. visual coordinates are decoupled.** Movement, `move_and_slide`, collision shapes, `Area2D` click-radius checks, and distance math (`interactable.gd`, `wild_dog.gd`, `survival_stats.gd`) all keep operating in plain, unprojected logical 2D space exactly as today. Only a rendering layer maps each entity's logical position to its on-screen isometric position every frame. This means **zero changes** to collision/physics/interaction logic.
- **Iso projection formula:** `screen = ((x − y) * TILE_W / 2, (x + y) * TILE_H / 2)`, with a 2:1 width:height tile ratio (standard pixel-art isometric convention, same as Zomboid-style games). Tile size picked as an implementation detail, not a user decision.
- **Y-sorting** will be enabled on the world/visual layer so objects draw in the correct front-to-back order under the new projection.
- **Input remap** happens by rotating the input vector 45° (and compensating for the 2:1 squash) before it's used as movement velocity, so "up" on the keyboard corresponds to "up the screen" visually — this is the one place logical-space movement direction and screen direction are deliberately coupled, per the input-mapping decision above.
- **Floor rendering:** the current single stretched `TextureRect` floor gets replaced with a tiled/diamond iso-perspective floor sprite positioned via the projection, rather than keeping a plain rectangle. Walls get isometric-style art (angled, suggesting height) but remain flat 2D sprites — no real height/Z geometry yet, per the verticality decision.
- **Everything currently using a flat top-down sprite** (player, fridge, bed, bush, dog, first aid kit) gets a new placeholder sprite drawn in isometric perspective; the straight-top-down PNGs generated this session will be replaced, not reused.

## Visual pass (2026-11-29, after the realism pass)

| Decision | Choice | Why | Revisit when |
|---|---|---|---|
| HUD scale | Project-wide Theme (`resources/ui/game_theme.tres`), 8px font with outlines; compact stats panel | At 16px on a 352px viewport the stat bars covered the top half of the world, including the player | a real pixel font is chosen |
| Stat labels | Food / Water / Energy / Health | A full "Fatigue" bar meant *rested* — read backwards | — |
| Depth sorting | Walls moved into the Y-sorted VisualLayer; every sprite's node position is its projected ground point, art shifted via `Sprite2D.offset` | Walls were background, so entities always drew over them, even behind a fence | real height/Z exists |
| Wall cutaway | Walls within a box in front of the player fade to 30% | Front walls hid the interior and the player (Zomboid-style) | — |
| Inventory | One row of 12 icon slots; 16x16 generated item icons on `ItemData.icon` | 3-letter text slots took a fifth of the screen | final item art |
| Background | Dark clear colour instead of editor grey | Grey void read as unfinished | the world extends past the house |

## Open / deferred
- Real height/Z-axis and multi-story buildings — deferred until the flat isometric look is validated.
- Final (non-placeholder) art pass — deferred until the perspective itself is confirmed to feel right.
- Tile-grid-based placement/building — deferred; world stays free-positioned for now.
