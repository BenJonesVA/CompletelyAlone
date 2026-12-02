extends Node

func _ready() -> void:
	_add_key("ui_left", KEY_A)
	_add_key("ui_right", KEY_D)
	_add_key("ui_up", KEY_W)
	_add_key("ui_down", KEY_S)
	_add_key("toggle_character_screen", KEY_C)
	# Pause menu: Esc, or Start on a controller. Esc is also ui_cancel, which
	# the open panels use first (see PauseMenu).
	_add_key("pause", KEY_ESCAPE)
	_add_joy_button("pause", JOY_BUTTON_START)

func _add_key(action: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)

func _add_joy_button(action: String, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventJoypadButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)
