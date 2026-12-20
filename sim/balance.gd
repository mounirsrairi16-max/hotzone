class_name Balance
extends RefCounted
## The balance configuration files, loaded once (data/player.tres,
## data/match_rules.tres). Weapons live in data/weapons (Weapons), movement
## in data/movement.tres and bots in data/bots.tres (BotBrain.CONFIG).

const PLAYER: PlayerConfig = preload("res://data/player.tres")
const MODES: ModeConfig = preload("res://data/match_rules.tres")
