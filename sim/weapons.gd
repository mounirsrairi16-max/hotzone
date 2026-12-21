class_name Weapons
extends RefCounted
## Every weapon by its slot index. Player state holds these indices, so a
## pickup can put any weapon in a slot. Append only.

const ALL: Array[WeaponData] = [
	preload("res://data/weapons/ak47.tres"),        # 0
	preload("res://data/weapons/lever.tres"),       # 1
	preload("res://data/weapons/m14.tres"),         # 2
	preload("res://data/weapons/m1911.tres"),       # 3
	preload("res://data/weapons/m700.tres"),        # 4
	preload("res://data/weapons/shotgun.tres"),     # 5
	preload("res://data/weapons/frag_grenade.tres"),# 6
	preload("res://data/weapons/knife.tres"),       # 7
	preload("res://data/weapons/mp5.tres"),         # 8
	preload("res://data/weapons/suomi.tres"),       # 9
]
const AK47 := 0
const LEVER := 1
const M14 := 2
const M1911 := 3
const M700 := 4
const SHOTGUN := 5
const FRAG := 6
const MELEE := 7
const MP5 := 8
const SUOMI := 9


static func at(index: int) -> WeaponData:
	return ALL[index] if index >= 0 and index < ALL.size() else null


static func index_of(id: StringName) -> int:
	for i in ALL.size():
		if ALL[i].id == id:
			return i
	return -1


static func by_id(id: StringName) -> WeaponData:
	return at(index_of(id))
