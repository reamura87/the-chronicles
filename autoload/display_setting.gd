extends Node
## Window helpers: fullscreen toggle (F11) and fixed window resolutions.
##
## Runs as: autoload "DisplaySetting" (project.godot).
## Uses: DisplayServer (engine) to change window mode, size and position.
## Used by: the settings/pause menus that offer a resolution list or a fullscreen button.
## Add here: window mode, resolution or monitor options.
## Not here: in-game camera zoom or UI scaling (scenes/ui scripts); audio options (AudioManager.gd).

## Window sizes (px) the settings menu offers, smallest to largest.
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)
]

## Global key handler: F11 (single press, not key repeat) toggles fullscreen.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		toggle_fullscreen()

## Switches between fullscreen and windowed mode (either fullscreen flavour counts as fullscreen).
func toggle_fullscreen() -> void:
	var m := DisplayServer.window_get_mode()
	var is_full: bool = (m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_full else DisplayServer.WINDOW_MODE_FULLSCREEN)

## Leaves fullscreen, resizes the window to [param size] (px) and centres it on the screen.
## Pass one of [constant RESOLUTIONS].
func set_resolution(size: Vector2i) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(size)
	# Centre: half of the leftover screen space on each axis.
	var screen: Vector2i = DisplayServer.screen_get_size()
	DisplayServer.window_set_position((screen - size) / 2)
