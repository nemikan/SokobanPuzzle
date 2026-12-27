extends RefCounted
# Gamepad bindings (Xbox layout), added to the same input actions as the keyboard so both share one path.
# Left stick moves the hero; the D-pad picks a quick slot in a room and moves the cursor in menus; A uses; B cancels; X inspects; Y opens the backpack; Back undoes; Start opens the pause menu
# (the pause menu comes later); the bumpers pick a tool and the right trigger uses it. Deadzone 0.35 on the stick.

const DEADZONE := 0.35

const BUTTONS := {
	"interact": JOY_BUTTON_A,
	"cancel": JOY_BUTTON_B,
	"inspect": JOY_BUTTON_X,
	"inventory": JOY_BUTTON_Y,
	"undo": JOY_BUTTON_BACK,
	"pause": JOY_BUTTON_START,  # the pause menu: Resume, Reset room, Controls
	"tool_prev": JOY_BUTTON_LEFT_SHOULDER,
	"tool_next": JOY_BUTTON_RIGHT_SHOULDER,
	# the D-pad: in menus and panels it moves the cursor; in a room one press picks a quick slot (up, right, down, left)
	"dpad_up": JOY_BUTTON_DPAD_UP,
	"dpad_down": JOY_BUTTON_DPAD_DOWN,
	"dpad_left": JOY_BUTTON_DPAD_LEFT,
	"dpad_right": JOY_BUTTON_DPAD_RIGHT,
	"rotate": JOY_BUTTON_X,  # inside the backpack and bag board: X turns a piece (inspect is X in the room)
	"flip": JOY_BUTTON_LEFT_STICK,  # inside the backpack: pressing the left stick flips a piece
	"pickup": JOY_BUTTON_Y,  # inside the backpack: Y drops an item (it closes the backpack in the room)
	"quick_assign": JOY_BUTTON_BACK,  # inside the backpack: puts the item under the cursor in the selected quick slot
	"combine": JOY_BUTTON_RIGHT_STICK,  # inside the backpack: press the right stick on one item, then on a second to combine them
}


# Chest puzzle panels have their own actions, so their keys can follow what a puzzle player expects without
# changing anything in the room: E, Enter, Space or A presses; Q or LB turns a pipe the other way (RB turns it
# forward); Z, Backspace or X undoes; R or Y resets; Esc or B leaves.
const PANEL_KEYS := {
	"panel_press": [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE],
	"panel_back": [KEY_Q],
	"panel_undo": [KEY_Z, KEY_BACKSPACE],
	"panel_reset": [KEY_R],
	"panel_leave": [KEY_ESCAPE],
}
const PANEL_BUTTONS := {
	"panel_press": [JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER],
	"panel_back": [JOY_BUTTON_LEFT_SHOULDER],
	"panel_undo": [JOY_BUTTON_X],
	"panel_reset": [JOY_BUTTON_Y],
	"panel_leave": [JOY_BUTTON_B],
}


# A menu direction was pressed: on the keys, the stick or the D-pad. The room's walking uses move_* (keys and stick only).
static func menu_just(dir: String) -> bool:
	return Input.is_action_just_pressed("move_" + dir) or Input.is_action_just_pressed("dpad_" + dir)


static func add_bindings() -> void:
	for action in PANEL_KEYS:
		_ensure(action)
		InputMap.action_erase_events(action)
		for key in PANEL_KEYS[action]:
			var k := InputEventKey.new()
			k.keycode = key
			InputMap.action_add_event(action, k)
		for button in PANEL_BUTTONS[action]:
			var b := InputEventJoypadButton.new()
			b.button_index = button
			InputMap.action_add_event(action, b)
	# the project's input map also puts "reset" on Y, which opens the backpack: one press did both. On a pad the
	# room is reset from the pause menu.
	_ensure("reset")
	for ev in InputMap.action_get_events("reset"):
		if ev is InputEventJoypadButton:
			InputMap.action_erase_event("reset", ev)
	for action in BUTTONS:
		_ensure(action)
		var ev := InputEventJoypadButton.new()
		ev.button_index = BUTTONS[action]
		InputMap.action_add_event(action, ev)
	# sticks: left stick directions, with the deadzone
	var stick := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0], "move_up": [JOY_AXIS_LEFT_Y, -1.0], "move_down": [JOY_AXIS_LEFT_Y, 1.0]}
	for action in stick:
		var mv := InputEventJoypadMotion.new()
		mv.axis = stick[action][0]
		mv.axis_value = stick[action][1]
		InputMap.action_add_event(action, mv)
	# the right trigger uses the selected tool
	_ensure("tool_use")
	var trig := InputEventJoypadMotion.new()
	trig.axis = JOY_AXIS_TRIGGER_RIGHT
	trig.axis_value = 0.5
	InputMap.action_add_event("tool_use", trig)
	for action in ["move_up", "move_down", "move_left", "move_right"]:
		InputMap.action_set_deadzone(action, DEADZONE)


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
