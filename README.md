# Completely Alone

A grounded, hopeful isometric 2D survival game in Godot 4.7.2. See
`docs/decisions/` for design decisions and `lessonslearned.md` for
engineering pitfalls.

## Tests

Headless regression suite (exit code = number of failed checks):

    godot --headless --script res://tests/run_tests.gd

It uses its own save file and never touches a real playthrough.
