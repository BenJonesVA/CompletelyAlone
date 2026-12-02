# Release checklist

Target: 23 December 2026 (America/New_York). What is still left before
shipping, and the issues already known. Work stays on
`wip/slice5b-dog-radio` until Benjamin okays the merge to main.

## Left to do

| Item | Owner | Status |
|---|---|---|
| Listen to the mix on real speakers — loudness, and whether the radio voice reads. ben has no audio device, so nothing has been heard yet. | Benjamin | Not started |
| Boot the exported Windows build on DESKTOP-GQDRPFM, using the presets in the repo. | Benjamin | Not started |
| Playtest | Benjamin | Not started |
| Review the placeholder writing: survivor names and prose, the items in `docs/lore/placeholders.md`, and any code-drawn placeholders that remain. | Benjamin | Not started |
| itch.io / Steam store page | Benjamin | Not started |
| PR from `wip/slice5b-dog-radio` to main. Do not open it until Benjamin okays it after his playtest. | Benjamin | Waiting on the playtest |

## Known issues

- A SIGTERM kill skips the quit save.
- ben has no audio device, so audio hasn't been heard.
- The real save on ben (`~/.local/share/godot/app_userdata/Completely Alone/save.json`) is the empty one. Backups are in `/home/grokbot/CompletelyAlone-save-backups/`.
