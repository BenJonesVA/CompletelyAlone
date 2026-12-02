# Lessons Learned

Engineering pitfalls hit (and fixed) during development, kept here so we don't
rediscover them the hard way a second time.

## `queue_free()` is deferred — don't loop on `get_child_count()` with it alone

**Symptom:** the game would go completely unresponsive (black screen) a few
seconds after the journal filled up, with memory climbing without bound —
tens of GB in under a minute, nearly exhausting the whole system.

**Cause:** `scripts/ui/hud.gd`'s journal trim logic called `queue_free()`
inside a `while journal_box.get_child_count() > MAX_JOURNAL_LINES:` loop.
`queue_free()` only *schedules* removal at the end of the frame — it does not
update `get_child_count()` synchronously. Once the journal exceeded the line
cap, the loop never saw the count drop and spun forever on the main thread,
queuing an unbounded number of deferred deletions.

**Fix:** call `remove_child(oldest)` before `queue_free()`, so the child
count updates immediately and the loop actually terminates.

**Takeaway:** never gate a loop's exit condition on a count that only
changes after a deferred operation. If you must both detach and free a node
in a loop, detach synchronously (`remove_child`) and free afterward.

**How we verified it (worth repeating for anything this severe):** wrote a
disposable headless reproduction, confirmed the *unfixed* code hangs under a
hard `timeout` (negative control), then confirmed the fixed code completes
cleanly (positive test), before trusting the diagnosis. Deleted the scratch
files afterward.

## `ColorRect`/Control nodes can silently swallow clicks meant for `Area2D`s underneath

**Symptom:** clicking the fridge, bed, bushes, etc. frequently did nothing;
anecdotally "resizing the window" sometimes seemed to fix it. This was
originally (wrongly) suspected to be a Hyprland/Wayland window-manager quirk.

**Cause:** `Floor` and `YardFloor` were `ColorRect`s covering the entire
house interior and yard — i.e. everywhere the clickable objects live.
`ColorRect`'s default `mouse_filter` is `STOP` (confirmed by instantiating
one headless: `ColorRect.mouse_filter == 0`), which consumes mouse button
events before they ever reach `_unhandled_input` on the `Area2D`
interactables sitting visually "under" them. `TextureRect` defaults to
`PASS` (`1`), which is why swapping the floor `ColorRect`s for `TextureRect`
sprites — done for unrelated graphics reasons — fixed the symptom as a side
effect.

**Fix:** explicitly set `mouse_filter = 2` (Ignore) on every purely
decorative/background `Control` node (floor, walls, fences, HUD margins),
rather than relying on whatever a node type's default happens to be.

**Takeaway:** any full-area `Control`-derived node (`ColorRect`,
`TextureRect`, `Panel`, `NinePatchRect`, ...) placed over interactive
gameplay objects is a click-sink unless `mouse_filter` is set to Ignore.
This class of bug is invisible in the scene tree and only shows up as
"clicking sometimes doesn't work" — check `mouse_filter` on background UI
elements early when diagnosing unresponsive clicks.

## `project.godot` silently drops lines that match the engine's compiled-in default

**Symptom:** `window/stretch/aspect="keep"` kept disappearing from
`project.godot` after being re-added, with no corresponding git diff — looked
like a mysterious regression.

**Cause:** the Godot editor only writes settings that differ from the
engine's built-in default when it resaves `project.godot` (e.g. on pressing
Play, or on any asset reimport). `"keep"` *is* the actual default for that
setting, so it gets pruned every time the file is resaved.

**Takeaway:** this is cosmetic, not a bug — don't chase it. If a setting
matches the engine default, expect it to vanish from the file on the next
editor-triggered save regardless of whether it's "fixed" again.

## Godot MCP tooling: what it can and can't verify

The `mcp__godot__*` tools can launch the real game window and capture
stdout/stderr (boot errors, uncaught exceptions, `print()` output), which is
useful for fast regression checks after a change. They **cannot** inject
clicks/keys or take screenshots, so they can't verify gameplay logic, visual
layout, or input-handling bugs like the one above. Use the MCP tools for
"does it boot cleanly," and a human pass for "does it play right."

**Screenshots are possible another way:** `godot --path . --script
res://tools/capture_screenshots.gd` runs the scene in a real (non-headless)
window and saves viewport images. That is how the HUD covering half the world
and the player was finally spotted — it was invisible from code review.
Re-run it after any visual or HUD change.

## Headless verification pattern for engine-level bugs

`godot --headless --check-only --quit` catches parse/reference errors fast
without launching anything. `timeout N godot --headless --path . res://scenes/<scene>.tscn`
runs a specific scene with a hard safety cutoff — useful both as routine
verification and as a *safe* way to reproduce a suspected hang/runaway-memory
bug without risking the host machine again.

## Destructive process control is off-limits to the agent

When the memory-exhaustion bug above was live and the game process was
consuming 60GB+ RSS and climbing, a direct `kill -9 <pid>` from the agent was
blocked by the permission system. In a repeat of that situation: hand the
exact command to the user immediately and clearly rather than looking for a
workaround.

## A signal handler can wipe state mid-function — re-check after emitting

**Symptom:** after bleeding out, the player woke at home with a brand-new
infection, even though the collapse clears every injury. Separately, a bite
that knocked the player out left them bleeding at home.

**Cause:** `drain_health()` emits `knocked_out` synchronously, and the
handler clears all injuries *inside* that call. The bleed code then carried
on with its stale assumption ("still bleeding, timer ran out → roll
infection"). The dog applied the bleed *after* the damage call, i.e. after
the collapse had already cleared injuries.

**Takeaway:** any call that can emit a game-state-resetting signal
(collapse, death, scene change) is a boundary — re-check state after it, or
order side effects before it. Heavy reactions to such signals (the collapse
recovery, which itself skips time) are now deferred so they can't re-enter
the code that triggered them.

## `--script` test entry points can't name classes that use autoloads

A `godot --headless --script res://tests/run_tests.gd` entry point is
compiled before autoloads are registered. Type-annotating anything with
`SurvivalStats`, `TreatmentItem`, etc. forces those scripts to compile early
and fail on their `TimeManager`/`Notifier` references ("Identifier not
found"). Keep the test runner untyped against game classes.

## Art built from logical positions must use global positions

`IsoFloor`/`IsoWalls` originally projected *local* coordinates, which only
worked because everything lived at the world origin. Once buildings became
their own scenes instanced at an offset (Slice 4a), their art would have
drawn in the wrong place. Both now project the node's **global logical**
position and assign `sprite.global_position`, and `IsoWalls` derives its
rectangles from the building's own `Walls` collision shapes, so art and
collision can't drift apart.

## Move items "ask first, then remove"

Storing an inventory stack in a container originally emptied the slot and
re-added any leftover. Re-adding goes through stack limits, so an oversized
or awkward stack could come back split or partly lost. Transfers now ask the
destination how much it accepts, then remove exactly that from the source.

## The game theme outlines every Label

`game_theme.tres` gives labels a dark outline so HUD text reads over the
world. On a light panel (the paper-coloured NotePanel, Slice 4b) dark text
with a dark outline smears into an unreadable blob. Labels on light
backgrounds need `add_theme_constant_override("outline_size", 0)`.

## Freshness lives on the stack, not the item

Item `.tres` files are shared resources -- every can of milk in the world is
the same object -- so per-copy state (how old this food is) can't go on the
ItemData. It lives on the stack dictionary as `{age, since}`: age when it
last moved, plus in-game hours since then times the place's spoil rate.
Moving a stack freezes the age first. Nothing ticks, and saves just store the
two numbers (absolute in-game hours, so load order doesn't matter).

## Runtime-freed iso objects must free their own sprite
`IsoSprite2D` reparents itself into VisualLayer, so `queue_free()` on its logical owner leaves the
sprite behind. Anything that can disappear at runtime (placed keepsakes) keeps a reference and frees
the sprite in `_exit_tree` when queued for deletion -- and when removing it yourself, call
`queue_free()` before `remove_child()` so `is_queued_for_deletion()` is already true on exit.

## Unset shader parameters read back as null
`ShaderMaterial.get_shader_parameter()` returns null until the parameter is set, not the uniform's
default -- `float(null)` is a script error. Read through a helper that treats null as the default.

## Saves are outside data -- read them tolerantly
A save can be old, hand-edited or half-written. `apply_save_data()` reads through `SaveUtil`
(typed getters with defaults, `load_resource()` that only accepts `res://` paths of the expected
class), so one bad value costs that value, not the whole load: GDScript has no try/catch, and a
script error mid-apply leaves a node half-loaded. `SaveManager` writes atomically (`.tmp` ->
rename, previous file kept as `.bak`), refuses saves from a newer version, and moves an unusable
file aside as `.corrupt-<time>` before falling back to the `.bak`. Anything that clears a save
(tests, tools) must clear the `.bak` too: a lone `.bak` is loaded as an interrupted save.
