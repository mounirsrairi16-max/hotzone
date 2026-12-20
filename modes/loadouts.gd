class_name Loadouts
extends RefCounted
## Spawn loadouts.
## The player picks a primary and carries a service pistol as a sidearm, and
## can switch between them at any time.
## Every bot plays with one weapon only: a single primary of its own.

const RIFLE := preload("res://data/weapons/rifle.tres")
const SMG := preload("res://data/weapons/smg.tres")
const SHOTGUN := preload("res://data/weapons/shotgun.tres")
const MARKSMAN := preload("res://data/weapons/marksman.tres")
const SNIPER := preload("res://data/weapons/sniper.tres")
const LMG := preload("res://data/weapons/lmg.tres")
const LAUNCHER := preload("res://data/weapons/launcher.tres")
const PISTOL := preload("res://data/weapons/pistol.tres")

## Weapons the player can pick as a primary (menu order).
const PRIMARIES: Array[WeaponData] = [RIFLE, SMG, SHOTGUN, MARKSMAN, SNIPER, LMG, LAUNCHER]
const DEFAULT_PRIMARY := 0
## Weapons a bot may carry (one each).
const BOT_POOL: Array[WeaponData] = [RIFLE, SMG, SHOTGUN, MARKSMAN, SNIPER, LMG]


## The player's loadout: chosen primary + the service pistol.
static func player(primary: int = 0) -> Array[WeaponData]:
	var out: Array[WeaponData] = [PRIMARIES[clampi(primary, 0, PRIMARIES.size() - 1)], PISTOL]
	return out


## A bot's loadout: exactly one weapon.
static func bot(index: int) -> Array[WeaponData]:
	var out: Array[WeaponData] = [BOT_POOL[posmod(index, BOT_POOL.size())]]
	return out
