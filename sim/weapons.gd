class_name Weapons
extends RefCounted
## Every weapon by its slot index. Player state holds these indices, so a
## pickup can put any weapon in a slot. Append only.

const ALL: Array[WeaponData] = [
	preload("res://data/weapons/rifle.tres"),       # 0
	preload("res://data/weapons/launcher.tres"),    # 1
	preload("res://data/weapons/marksman.tres"),    # 2
	preload("res://data/weapons/pistol.tres"),      # 3
	preload("res://data/weapons/sniper.tres"),      # 4
	preload("res://data/weapons/shotgun.tres"),     # 5
	preload("res://data/weapons/frag_grenade.tres"),# 6
	preload("res://data/weapons/knife.tres"),       # 7
	preload("res://data/weapons/smg.tres"),         # 8
	preload("res://data/weapons/lmg.tres"),         # 9
]
const RIFLE := 0
const LAUNCHER := 1
const MARKSMAN := 2
const PISTOL := 3
const SNIPER := 4
const SHOTGUN := 5
const FRAG := 6
const MELEE := 7
const SMG := 8
const LMG := 9


static func at(index: int) -> WeaponData:
	return ALL[index] if index >= 0 and index < ALL.size() else null


static func index_of(id: StringName) -> int:
	for i in ALL.size():
		if ALL[i].id == id:
			return i
	return -1


static func by_id(id: StringName) -> WeaponData:
	return at(index_of(id))
