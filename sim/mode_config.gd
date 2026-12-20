class_name ModeConfig
extends Resource
## Match rules (data/match_rules.tres, read through Balance.MODES): respawn
## delay, countdown and post-match time. Times are ticks (60 per second).
## The match length is chosen per match (1 to 8 minutes) in the menu.

@export_group("Respawning")
## Seconds from death to the next spawn at a spawn point.
@export var respawn_ticks: int = 300

@export_group("Match timers")
@export var countdown_ticks: int = 180
## The results screen stays this long before the menu offers a rematch.
@export var post_match_ticks: int = 1800

@export_group("Legacy (unused flags/pickups code)")
@export var ffa_respawn_ticks: int = 300
@export var flag_return_ticks: int = 1800
@export var capture_points: int = 5
@export var return_points: int = 1
