class_name GameMode
extends RefCounted
## One mode: a two-team kill race (1v1, 2v2, 3v3). The team with more kills
## when the timer runs out wins. Adapted from IONFALL's GameMode, trimmed to
## what the offline team match needs.

## Team 0 is always the player's team (blue), team 1 the enemy (red).
const TEAM_BLUE := 0
const TEAM_RED := 1
const TEAM_PALETTE := [Color(0.24, 0.62, 1.0), Color(1.0, 0.36, 0.28)]
const TEAM_KEYS := ["TEAM_BLUE", "TEAM_RED"]
const NO_TEAM := 255
const TEAM_SIZE_MIN := 1
const TEAM_SIZE_MAX := 3
## Match lengths the menu offers, in minutes.
const DURATIONS := [1, 2, 3, 4, 5, 6, 7, 8]
const DEFAULT_MINUTES := 5
const COUNTDOWN_PER_TEAM: int = 3 + 3  ## combatants (both teams) for 1v1..3v3


static func is_team_mode(_mode: int = 0) -> bool:
	return true


## The side of the map a team spawns on (-1 west, +1 east).
static func team_side(team: int) -> float:
	return -1.0 if team == 0 else 1.0


static func team_color(team: int) -> Color:
	return TEAM_PALETTE[clampi(team, 0, 1)]


static func team_name(team: int) -> String:
	return TranslationServer.translate(TEAM_KEYS[clampi(team, 0, 1)])
