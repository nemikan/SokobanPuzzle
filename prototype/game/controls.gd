extends RefCounted
# Gamepad bindings (Xbox layout), added to the same input actions as the keyboard so both share one path.
# Left stick and the d-pad move; A uses; B cancels; X inspects; Y opens the backpack; Back undoes; Start opens the pause menu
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
	"move_up": JOY_BUTTON_DPAD_UP,
	"move_down": JOY_BUTTON_DPAD_DOWN,
	"move_left": JOY_BUTTON_DPAD_LEFT,
	"move_right": JOY_BUTTON_DPAD_RIGHT,
	"rotate": JOY_BUTTON_X,  # inside the backpack and bag board: X turns a piece (inspect is X in the room)
	"flip": JOY_BUTTON_LEFT_STICK,  # inside the backpack: pressing the left stick flips a piece
	"pickup": JOY_BUTTON_Y,  # inside the backpack: Y drops an item (it closes the backpack in the room)
	"quick_assign": JOY_BUTTON_BACK,  # inside the backpack: puts the item under the cursor in the selected quick slot
	"combine": JOY_BUTTON_RIGHT_STICK,  # inside the backpack: press the right stick on one item, then on a second to combine them
}


static func add_bindings() -> void:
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
