class_name Loadouts
extends RefCounted
## Spawn loadouts.
## The player picks a primary and carries a service pistol as a sidearm, and
## can switch between them at any time.
## Every bot plays with one weapon only: a single primary of its own.

const AK47 := preload("res://data/weapons/ak47.tres")
const MP5 := preload("res://data/weapons/mp5.tres")
const SHOTGUN := preload("res://data/weapons/shotgun.tres")
const M14 := preload("res://data/weapons/m14.tres")
const M700 := preload("res://data/weapons/m700.tres")
const SUOMI := preload("res://data/weapons/suomi.tres")
const LEVER := preload("res://data/weapons/lever.tres")
const M1911 := preload("res://data/weapons/m1911.tres")

## Weapons the player can pick as a primary (menu order).
const PRIMARIES: Array[WeaponData] = [AK47, MP5, SHOTGUN, M14, M700, SUOMI, LEVER]
const DEFAULT_PRIMARY := 0
## Weapons a bot may carry (one each).
const BOT_POOL: Array[WeaponData] = [AK47, MP5, SHOTGUN, M14, M700, SUOMI]


## The player's loadout: chosen primary + the service pistol.
static func player(primary: int = 0) -> Array[WeaponData]:
	var out: Array[WeaponData] = [PRIMARIES[clampi(primary, 0, PRIMARIES.size() - 1)], M1911]
	return out


## A bot's loadout: exactly one weapon.
static func bot(index: int) -> Array[WeaponData]:
	var out: Array[WeaponData] = [BOT_POOL[posmod(index, BOT_POOL.size())]]
	return out
