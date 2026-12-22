extends RefCounted
# Input actions registered in code, so keyboard and controller bindings live in one table and
# gameplay code only asks for action names. install() is safe to call more than once.
# Keyboard keys match the starter's letters (logical keycodes). Controller layout (standard pad):
#   RT throttle, LT brake, left stick steer, Y reverse, B park brake, A interact, RB camera,
#   LB rear view (hold), D-pad left/right move cargo, D-pad up/down save/load, Back reset, Start exit,
#   left-stick click (H) shows or hides the info panels, right-stick click (U) opens the office at a depot.

# name -> {"keys": [...], "buttons": [...], "axes": [[axis, sign], ...], "dead": float}
const TABLE := {
	"throttle": {"keys": [KEY_W, KEY_UP], "axes": [[JOY_AXIS_TRIGGER_RIGHT, 1.0]], "dead": 0.05},
	"brake": {"keys": [KEY_S, KEY_DOWN], "axes": [[JOY_AXIS_TRIGGER_LEFT, 1.0]], "dead": 0.05},
	"steer_left": {"keys": [KEY_A, KEY_LEFT], "axes": [[JOY_AXIS_LEFT_X, -1.0]], "dead": 0.2},
	"steer_right": {"keys": [KEY_D, KEY_RIGHT], "axes": [[JOY_AXIS_LEFT_X, 1.0]], "dead": 0.2},
	"reverse": {"keys": [KEY_R], "buttons": [JOY_BUTTON_Y]},
	"park": {"keys": [KEY_SPACE], "buttons": [JOY_BUTTON_B]},
	"interact": {"keys": [KEY_ENTER, KEY_KP_ENTER], "buttons": [JOY_BUTTON_A]},
	"camera": {"keys": [KEY_C], "buttons": [JOY_BUTTON_RIGHT_SHOULDER]},
	"rear_view": {"keys": [KEY_Z], "buttons": [JOY_BUTTON_LEFT_SHOULDER]},
	"cargo_forward": {"keys": [KEY_COMMA], "buttons": [JOY_BUTTON_DPAD_LEFT]},
	"cargo_back": {"keys": [KEY_PERIOD], "buttons": [JOY_BUTTON_DPAD_RIGHT]},
	"save": {"keys": [KEY_K], "buttons": [JOY_BUTTON_DPAD_UP]},
	"load": {"keys": [KEY_L], "buttons": [JOY_BUTTON_DPAD_DOWN]},
	"load_auto": {"keys": [KEY_F9]},
	"reset": {"keys": [KEY_TAB], "buttons": [JOY_BUTTON_BACK]},
	"bench": {"keys": [KEY_B]},
	"resolution": {"keys": [KEY_G]},
	"perf": {"keys": [KEY_F3]},
	"hud": {"keys": [KEY_H], "buttons": [JOY_BUTTON_LEFT_STICK]},
	"wet": {"keys": [KEY_F4]},
	"quit": {"keys": [KEY_ESCAPE], "buttons": [JOY_BUTTON_START]},
	# Road scene (Phase 2). The yard ignores everything below except "scene".
	"scene": {"keys": [KEY_N]},
	"spawn_1": {"keys": [KEY_1]},
	"spawn_2": {"keys": [KEY_2]},
	"spawn_3": {"keys": [KEY_3]},
	"autopilot": {"keys": [KEY_X], "buttons": [JOY_BUTTON_X]},
	"road_load": {"keys": [KEY_T]},
	"credits": {"keys": [KEY_F1]},
	# Road job (Phase 3), road scene only.
	"next_order": {"keys": [KEY_J]},
	"owner_mode": {"keys": [KEY_E]},
	"map": {"keys": [KEY_M]},
	"rest": {"keys": [KEY_V]},
	"office": {"keys": [KEY_U], "buttons": [JOY_BUTTON_RIGHT_STICK]},
	"traffic": {"keys": [KEY_Y]},
	# How the road scene looks.
	"region": {"keys": [KEY_O]},
	"quality": {"keys": [KEY_F2]},
}

# Actions handled as one-shot presses. The analogue ones (throttle, brake, steering) are polled.
const PRESS_ACTIONS := ["reverse", "park", "interact", "camera", "cargo_forward", "cargo_back",
	"save", "load", "load_auto", "reset", "bench", "resolution", "perf", "hud", "wet", "quit",
	"scene", "spawn_1", "spawn_2", "spawn_3", "autopilot", "road_load", "credits",
	"next_order", "owner_mode", "rest", "office", "map", "traffic", "region", "quality"]

static func install() -> void:
	for action in TABLE:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		var def: Dictionary = TABLE[action]
		InputMap.add_action(action, float(def.get("dead", 0.5)))
		for code in def.get("keys", []):
			var e := InputEventKey.new()
			e.keycode = code
			InputMap.action_add_event(action, e)
		for b in def.get("buttons", []):
			var jb := InputEventJoypadButton.new()
			jb.device = -1
			jb.button_index = b
			InputMap.action_add_event(action, jb)
		for pair in def.get("axes", []):
			var jm := InputEventJoypadMotion.new()
			jm.device = -1
			jm.axis = pair[0]
			jm.axis_value = pair[1]
			InputMap.action_add_event(action, jm)

# The one-shot action an event triggers, or "" if none.
static func press_action(event: InputEvent) -> String:
	if not event.is_pressed() or (event is InputEventKey and event.echo):
		return ""
	for action in PRESS_ACTIONS:
		if InputMap.event_is_action(event, action):
			return action
	return ""

static func throttle() -> float:
	return Input.get_action_strength("throttle")

static func brake() -> float:
	return Input.get_action_strength("brake")

static func steer() -> float:
	return Input.get_axis("steer_left", "steer_right")
