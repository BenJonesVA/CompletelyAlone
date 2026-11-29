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

## Open / deferred
- Real height/Z-axis and multi-story buildings — deferred until the flat isometric look is validated.
- Final (non-placeholder) art pass — deferred until the perspective itself is confirmed to feel right.
- Tile-grid-based placement/building — deferred; world stays free-positioned for now.
