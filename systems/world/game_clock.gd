class_name GameClock
extends RefCounted
## The in-game calendar, ported from the Python clock.py: minutes since Year 1, Day 1, 00:00.
## A year is 365 days (no leap years). On the world map one End Turn advances it by one day.

const MINUTES_PER_HOUR: int = 60
const HOURS_PER_DAY: int = 24
const MINUTES_PER_DAY: int = MINUTES_PER_HOUR * HOURS_PER_DAY
const DAYS_PER_YEAR: int = 365
const MINUTES_PER_YEAR: int = MINUTES_PER_DAY * DAYS_PER_YEAR

var elapsed_minutes: int = 0


static func create(minutes: int = 0) -> GameClock:
	var clock: GameClock = GameClock.new()
	clock.elapsed_minutes = maxi(0, minutes)
	return clock


## Days since the start, counting from 1 (never resets at a new year).
func day() -> int:
	return elapsed_minutes / MINUTES_PER_DAY + 1


func year() -> int:
	return elapsed_minutes / MINUTES_PER_YEAR + 1


func day_of_year() -> int:
	return (elapsed_minutes % MINUTES_PER_YEAR) / MINUTES_PER_DAY + 1


func hour() -> int:
	return (elapsed_minutes % MINUTES_PER_DAY) / MINUTES_PER_HOUR


func minute() -> int:
	return elapsed_minutes % MINUTES_PER_HOUR


## "Year 1, Day 1, 00:00".
func timestamp() -> String:
	return "Year %d, Day %d, %02d:%02d" % [year(), day_of_year(), hour(), minute()]


## Move time forward (never back). Returns the minutes added, or -1 (and changes nothing) for a
## negative amount.
func advance(days: int = 0, hours: int = 0, minutes: int = 0) -> int:
	var delta: int = days * MINUTES_PER_DAY + hours * MINUTES_PER_HOUR + minutes
	if delta < 0 or days < 0 or hours < 0 or minutes < 0:
		push_error("GameClock can't go backwards.")
		return -1
	elapsed_minutes += delta
	return delta


func to_dict() -> Dictionary:
	return {"elapsed_minutes": elapsed_minutes}


static func from_dict(data: Dictionary) -> GameClock:
	return create(int(data.get("elapsed_minutes", 0)))
