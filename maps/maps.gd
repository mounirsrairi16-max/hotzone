class_name Maps
extends RefCounted
## Map registry: the four Blender-built maps. Each one is a MapScene (GLB).

const LIST := [
	{"id": "outpost", "name_key": "MAP_OUTPOST", "ready": true},
	{"id": "depot", "name_key": "MAP_DEPOT", "ready": true},
	{"id": "district", "name_key": "MAP_DISTRICT", "ready": true},
	{"id": "camp", "name_key": "MAP_CAMP", "ready": true},
]
const DEFAULT := "outpost"


static func index_of(id: String) -> int:
	for i in LIST.size():
		if LIST[i].id == id:
			return i
	return 0


static func name_key(id: String) -> String:
	return LIST[index_of(id)].name_key


## Builds the gameplay node (geometry, collision, lighting, spawn points) for map `id`.
static func make_gameplay(id: String) -> Node3D:
	var map := MapScene.new(id if MapScene.SCENES.has(id) else DEFAULT)
	map.name = "Map"
	return map
