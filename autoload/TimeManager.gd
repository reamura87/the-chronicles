extends Node
## The one game clock (story 003). It owns the calendar (day, month, year) and nothing else
## keeps time: other systems subscribe to the coarse tick signals below instead of running
## their own timers. It does not run while the scene tree is paused (this node is pausable),
## outside the world, or while the chief is dead.
##
## The calendar speed is the single value [member time_scale] over SECONDS_PER_DAY.
##
## Runs as: autoload "TimeManager" (project.godot).
## Uses: GameManager (is_in_world, is_dead: the clock only runs in a live world).
## Used by: GameManager.gd (save/load of the calendar, ages), scenes/ui/VillageAlmanac.gd and
##          scenes/world/VillagerBonds.gd (date/age reads); anything may listen to the tick signals.
## Add here: calendar rules (month lengths, seasons derived from the date), date formatting, age maths.
## Not here: day/night light cycle or weather (world scripts); per-system timers that are not calendar based.

## One tick per game day, month and year, sent after the date has changed.
## Sent every game day, with the new date.
signal day_passed(day: int, month: int, year: int)
## Sent when the month rolls over, with the new month and year.
signal month_passed(month: int, year: int)
## Sent when the year rolls over, with the new year.
signal year_passed(year: int)

## Real seconds one game day lasts at time_scale 1.0 (a year is 360 days = 9 minutes).
const SECONDS_PER_DAY: float = 1.5
## Days in every month (all months are equal).
const DAYS_PER_MONTH: int = 30
## Months in a year.
const MONTHS_PER_YEAR: int = 12
## Year a new world starts in.
const START_YEAR: int = 100
## Age of a new chief, and of an heir made at the moment of succession.
const CHIEF_START_AGE: int = 20
## Age (years) given to an heir created at the moment of succession.
const HEIR_AGE: int = 20
## The age a chief dies of old age is drawn from this range (years, inclusive).
const LIFESPAN_MIN: int = 55
## Upper end of the old-age death range (years, inclusive).
const LIFESPAN_MAX: int = 70
## At most this many days are advanced in one frame, so a long stall cannot flood the signals.
const MAX_DAYS_PER_FRAME: int = 60

## Calendar speed multiplier: 1.0 normal, 2.0 twice as fast, 0.0 stopped.
var time_scale: float = 1.0
## Current day of the month, 1..DAYS_PER_MONTH.
var day: int = 1
## Current month, 1..MONTHS_PER_YEAR.
var month: int = 1
## Current year (the world starts at START_YEAR).
var year: int = START_YEAR
## Real seconds collected towards the next game day (carried over between frames and saved).
var _accum: float = 0.0


## Collects real time and advances whole game days while the world is live.
## [param delta] is the frame time in seconds.
func _process(delta: float) -> void:
	# Frozen when stopped, in a menu/outside the world, or after the chief died.
	if time_scale <= 0.0 or not GameManager.is_in_world or GameManager.is_dead:
		return
	_accum += delta * time_scale
	var advanced: int = 0
	# One loop pass per finished day; capped so a long stall cannot flood the signals.
	while _accum >= SECONDS_PER_DAY and advanced < MAX_DAYS_PER_FRAME:
		_accum -= SECONDS_PER_DAY
		advanced += 1
		_advance_day()
	# Hit the cap: drop the remaining backlog instead of replaying it next frame.
	if advanced >= MAX_DAYS_PER_FRAME:
		_accum = 0.0


## Advance the calendar by [param n] days at once (for sleeping, debugging and tests).
## Emits the usual day/month/year signals for each day.
func advance_days(n: int) -> void:
	for i in range(maxi(n, 0)):
		_advance_day()


## Moves the date forward one day, rolling month and year, then emits the signals
## (day always, month and year only when they rolled over).
func _advance_day() -> void:
	day += 1
	var month_rolled: bool = false
	var year_rolled: bool = false
	if day > DAYS_PER_MONTH:
		day = 1
		month += 1
		month_rolled = true
		if month > MONTHS_PER_YEAR:
			month = 1
			year += 1
			year_rolled = true
	# Signals go out after the date is fully updated, so listeners read the new date.
	day_passed.emit(day, month, year)
	if month_rolled:
		month_passed.emit(month, year)
	if year_rolled:
		year_passed.emit(year)


## Back to the start of a new world.
func reset() -> void:
	day = 1
	month = 1
	year = START_YEAR
	_accum = 0.0


## The current date as {"day", "month", "year"}.
func get_date() -> Dictionary:
	return {"day": day, "month": month, "year": year}


## The date as shown to the player: month and day only. The year is kept internally for the
## age of the chief, and is shown only once the calendar has been designed (see the brief).
func get_date_text() -> String:
	return "Bln %d · Hr %d" % [month, day]


## Full years from [param birth] ({"day","month","year"}) to today.
func age_of(birth: Dictionary) -> int:
	var years: int = year - int(birth.get("year", year))
	# Birthday not reached yet this year: one year less.
	var before_birthday: bool = month < int(birth.get("month", month)) or (month == int(birth.get("month", month)) and day < int(birth.get("day", day)))
	if before_birthday:
		years -= 1
	return maxi(years, 0)


## The birth date of someone who is [param age] years old today (birthday is today).
func birth_date_for_age(age: int) -> Dictionary:
	return {"day": day, "month": month, "year": year - maxi(age, 0)}


## Calendar state for the save file. Called by GameManager.gd when saving.
func export_state() -> Dictionary:
	return {"day": day, "month": month, "year": year, "accum": _accum}


## Restore the calendar; a missing or empty state (an older save) starts at the default date.
## [param state] is the Dictionary written by [method export_state]. Values are clamped to valid ranges.
func import_state(state: Variant) -> void:
	reset()
	if not (state is Dictionary) or (state as Dictionary).is_empty():
		return
	var s: Dictionary = state
	year = int(s.get("year", START_YEAR))
	month = clampi(int(s.get("month", 1)), 1, MONTHS_PER_YEAR)
	day = clampi(int(s.get("day", 1)), 1, DAYS_PER_MONTH)
	_accum = clampf(float(s.get("accum", 0.0)), 0.0, SECONDS_PER_DAY)
