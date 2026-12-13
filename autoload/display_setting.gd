extends Node
## Window helpers: fullscreen toggle (F11) and fixed window resolutions.
##
## Runs as: autoload "DisplaySetting" (project.godot).
## Uses: DisplayServer (engine) to change window mode, size and position.
## Used by: the settings/pause menus that offer a resolution list or a fullscreen button.
## Add here: window mode, resolution or monitor options.
## Not here: in-game camera zoom or UI scaling (scenes/ui scripts); audio options (AudioManager.gd).


## Global key handler: F11 (single press, not key repeat) toggles fullscreen.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		toggle_fullscreen()

## Switches between fullscreen and windowed mode (either fullscreen flavour counts as fullscreen).
func toggle_fullscreen() -> void:
	var m := DisplayServer.window_get_mode()
	var is_full: bool = (m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_full else DisplayServer.WINDOW_MODE_FULLSCREEN)
