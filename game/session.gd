class_name OfflineSession
extends Node
## Offline match for one player against bots: two teams of 1 to 3 fighters,
## a timer of 1 to 8 minutes, and the team with more kills at the end wins.
## Reuses IONFALL's simulation core: SimWorld (movement, weapons, hits,
## respawns, scoring), BotBrain + BotNavigation (enemy AI) and MatchStats.
## The player picks a primary and carries a pistol as sidearm; every bot
## carries exactly one weapon and no grenades.

signal phase_changed(phase: int)
## Emitted once when the timer runs out. `results` is also stored.
signal match_ended(results: Dictionary)
## Emitted after every simulation step (60 per second).
signal stepped

const MOVEMENT: MovementConfig = preload("res://data/movement.tres")
const LOCAL_ID := 1
const BOT_NAMES: Array[String] = ["Viper", "Ghost", "Hawk", "Raven", "Wolf", "Storm", "Blaze", "Onyx",
		"Falcon", "Titan", "Rook", "Dusk", "Cobra", "Jaguar", "Bishop", "Nomad", "Slate", "Havoc"]

var world: SimWorld
var nav: BotNavigation
var bots: Dictionary = {}  ## net id -> BotBrain
var stats := MatchStats.new()
var phase: int = MatchPhase.WAITING
var phase_ends_tick: int = 0
var time_limit_ticks: int = GameMode.DEFAULT_MINUTES * 60 * Sim.TICK_RATE
var team_size: int = 2
var difficulty: int = BotBrain.Difficulty.NORMAL
var primary: int = Loadouts.DEFAULT_PRIMARY
var seed_value: int = 1
var results: Dictionary = {}
## The local player's command for the current tick; null = stand still.
var local_command: PlayerCommand

var _events: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _next_bot_id := 1000
var _bot_seq := 0


## `gameplay`: the map's collision/geometry node (added to the tree already).
## `cfg`: team_size (1..3), minutes (1..8), primary (Loadouts.PRIMARIES
## index), difficulty (BotBrain.Difficulty), seed, name.
func start(gameplay: Node3D, cfg: Dictionary) -> void:
	team_size = clampi(int(cfg.get("team_size", 2)), GameMode.TEAM_SIZE_MIN, GameMode.TEAM_SIZE_MAX)
	time_limit_ticks = clampi(int(cfg.get("minutes", GameMode.DEFAULT_MINUTES)), 1, 8) * 60 * Sim.TICK_RATE
	primary = clampi(int(cfg.get("primary", Loadouts.DEFAULT_PRIMARY)), 0, Loadouts.PRIMARIES.size() - 1)
	difficulty = clampi(int(cfg.get("difficulty", BotBrain.Difficulty.NORMAL)), 0, BotBrain.CONFIG.difficulties.size() - 1)
	seed_value = int(cfg.get("seed", randi()))
	_rng.seed = seed_value
	# The map's colliders must be in the physics space first.
	await get_tree().physics_frame
	world = SimWorld.new()
	world.name = "World"
	add_child(world)
	world.teams_enabled = true
	world.kills_score_for_team = true
	world.friendly_fire = false
	world.respawn_ticks = Balance.MODES.respawn_ticks
	world.configure(seed_value, MOVEMENT, gameplay.spawn_points(), [])
	var me := world.add_player(LOCAL_ID, Loadouts.player(primary), str(cfg.get("name", "Player")), false)
	me.team = GameMode.TEAM_BLUE
	stats.add_player(LOCAL_ID, me.display_name, false, 0)
	nav = BotNavigation.new()
	nav.name = "BotNavigation"
	add_child(nav)
	await nav.build(gameplay)
	# Team blue: the player plus allies. Team red: the enemy team.
	for i in team_size - 1:
		_add_bot(GameMode.TEAM_BLUE)
	for i in team_size:
		_add_bot(GameMode.TEAM_RED)
	# Everybody starts fresh on their own side of the map.
	world.reset_match(seed_value)
	_set_phase(MatchPhase.COUNTDOWN, world.tick + Balance.MODES.countdown_ticks)


func _add_bot(team: int) -> SimPlayer:
	var id := _next_bot_id
	_next_bot_id += 1
	var bot_name: String = BOT_NAMES[_bot_seq % BOT_NAMES.size()]
	_bot_seq += 1
	var p := world.add_player(id, Loadouts.bot(_rng.randi_range(0, 1000)), bot_name, true)
	p.team = team
	bots[id] = BotBrain.new(world, nav, id, _rng.randi(), difficulty)
	stats.add_player(id, bot_name, true, world.tick)
	return p


func local_player() -> SimPlayer:
	return world.get_player(LOCAL_ID) if world != null else null


func team_of(id: int) -> int:
	var p: SimPlayer = world.players.get(id) if world != null else null
	return p.team if p != null else GameMode.NO_TEAM


func is_ally(id: int) -> bool:
	return id != LOCAL_ID and team_of(id) == team_of(LOCAL_ID)


## Events of the last tick (fire, hit, death, spawn, explosion), for the
## presentation layer. Never changes simulation state.
func drain_events() -> Array[Dictionary]:
	var out := _events
	_events = []
	return out


## Scoreboard rows for the HUD, sorted by team then kills.
func roster() -> Array:
	var out := []
	var ids := world.players.keys()
	ids.sort()
	for id in ids:
		var p: SimPlayer = world.players[id]
		var l: MatchStats.Line = stats.lines.get(id)
		out.append({"id": id, "name": p.display_name, "bot": p.is_bot, "team": p.team,
			"score": world.scores.get(id, 0), "kills": l.kills if l else 0,
			"deaths": l.deaths if l else 0, "assists": l.assists if l else 0,
			"headshot_kills": l.headshot_kills if l else 0})
	return out


func _physics_process(_delta: float) -> void:
	if world == null or (phase != MatchPhase.COUNTDOWN and phase != MatchPhase.PLAYING):
		return
	var commands := {}
	var me: SimPlayer = world.get_player(LOCAL_ID)
	commands[LOCAL_ID] = local_command if local_command != null \
			else PlayerCommand.neutral_from(me.last_command, world.tick)
	for id in bots:
		commands[id] = bots[id].command_for(world.tick, world.get_player(id))
	world.step(commands)
	for e in world.drain_events():
		_events.append(e)
		stats.on_event(e)
		if e.type == "hit":
			var brain: Variant = bots.get(e.target)
			if brain is BotBrain:
				brain.on_event(e)
	_update_phase()
	stepped.emit()


func _update_phase() -> void:
	match phase:
		MatchPhase.COUNTDOWN:
			if world.tick >= phase_ends_tick:
				world.reset_match(seed_value)
				_set_phase(MatchPhase.PLAYING, world.tick + time_limit_ticks)
		MatchPhase.PLAYING:
			if world.tick >= phase_ends_tick:
				_end_match()


func _set_phase(p: int, ends: int) -> void:
	phase = p
	phase_ends_tick = ends
	world.damage_enabled = MatchPhase.allows_damage(p)
	phase_changed.emit(p)


func _end_match() -> void:
	var blue: int = world.team_scores[0]
	var red: int = world.team_scores[1]
	var winner := -1
	if blue > red:
		winner = GameMode.TEAM_BLUE
	elif red > blue:
		winner = GameMode.TEAM_RED
	var rows := []
	for id in stats.lines:
		var l: MatchStats.Line = stats.lines[id]
		var p: SimPlayer = world.players.get(id)
		rows.append({"id": id, "name": l.name, "bot": l.bot, "team": p.team if p != null else -1,
			"kills": l.kills, "deaths": l.deaths, "assists": l.assists, "suicides": l.suicides,
			"headshot_kills": l.headshot_kills, "best_streak": l.best_streak,
			"shots": l.shots, "hits": l.hits, "damage_dealt": l.damage_dealt})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.team < b.team or (a.team == b.team and a.kills > b.kills))
	results = {"winner_team": winner, "team_scores": [blue, red], "rows": rows,
		"ticks_played": world.tick, "team_size": team_size}
	_set_phase(MatchPhase.POST_MATCH, world.tick + Balance.MODES.post_match_ticks)
	match_ended.emit(results)
