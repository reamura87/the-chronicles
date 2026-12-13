class_name GameSettings
extends RefCounted
## The player's settings (music and sound volume, mute, full screen), kept in
## user://settings.cfg so they last between sessions.
##
## Runs as: static helper class, never instanced (all functions are static).
## Uses: AudioManager (bgm/sfx volume and mute), DisplayServer (window mode).
## Used by: MainMenu.gd (applies saved settings at startup, reads/writes them from the settings panel).
## Add here: new persisted player options (add a key to DEFAULTS and handle it in apply()).
## Not here: the settings panel UI -> MainMenu.gd; audio playback itself -> AudioManager.gd.

## Where the settings file lives (per-user data folder).
const PATH: String = "user://settings.cfg"
## Default value for every setting key; also the list of keys that get saved.
## music/sfx are 0..1 volumes, muted and fullscreen are flags.
const DEFAULTS: Dictionary = {"music": 0.28, "sfx": 1.0, "muted": false, "fullscreen": false}


## The saved settings, with defaults for anything not saved yet.
static func read() -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in DEFAULTS:
			out[k] = cfg.get_value("settings", k, DEFAULTS[k])
	return out


## Saves [param s] (the shape [method read] returns) and applies it.
static func write(s: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k in DEFAULTS:
		cfg.set_value("settings", k, s.get(k, DEFAULTS[k]))
	cfg.save(PATH)
	apply(s)


## Puts [param s] into effect: audio levels and the window mode.
static func apply(s: Dictionary) -> void:
	AudioManager.set_bgm_volume(float(s.get("music", DEFAULTS["music"])))
	AudioManager.set_sfx_volume(float(s.get("sfx", DEFAULTS["sfx"])))
	if bool(s.get("muted", false)) != AudioManager.is_muted:
		AudioManager.toggle_mute()
	var full: bool = bool(s.get("fullscreen", false))
	var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode and not (not full and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED):
		DisplayServer.window_set_mode(mode)
