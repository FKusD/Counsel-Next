extends RefCounted
## Local coordinates above the floor, followed by the game's usual +0.50 m.
## Each pair was checked against the 1.0.8 and 1.0.9 scenes.
const SPAWN := "res://levels/mechanics/spawnpoint.tscn"
const PAIRS := {
	"res://mods/Counsel/yard/dvor17.tscn":[
		[Vector3(-13,0,6.85), Vector3(-11,0,6.85)],
		[Vector3(-13,0,5.23), Vector3(-11,0,5.23)]],
	"res://levels/maps/street/street_new.tscn":[
		[Vector3(5,0,18), Vector3(7,0,18)],
		[Vector3(5,0,7), Vector3(7,0,7)]],
	"res://levels/maps/firm/firm_d_new_day.tscn":[
		[Vector3(-15,5.25,5.5), Vector3(-13,5.25,5.5)],
		[Vector3(-15,5.25,2), Vector3(-13,5.25,2)]]}
var groups := []
var chosen := []
var owner_id := 0

func create(level) -> bool:
	if not is_instance_valid(level) or not level.is_inside_tree(): return false
	if level.get_instance_id() == owner_id and not groups.is_empty(): return true
	groups.clear()
	chosen.clear()
	owner_id = level.get_instance_id()
	var key: String = level.level_reference.level_path if level.level_reference != null else level.scene_file_path
	if not PAIRS.has(key): return false
	var scene := load(SPAWN) as PackedScene
	if not is_instance_valid(scene): return false
	for pair in PAIRS[key]:
		var points := []
		for v in pair:
			var p = scene.instantiate()
			p.position = v
			var office=level.get_node_or_null("map/Bureau")
			if office and key.ends_with("dvor17.tscn"):p.position+=office.position-Vector3(-12,0,6)
			p.name = "counsel_%d_%d" % [groups.size(),points.size()]
			if key.ends_with("dvor17.tscn"): p.rotation.y = -PI/2
			if key.contains("/street/") and v.z < 10: p.rotation.y = PI
			level.add_child(p)
			points.append(p)
		groups.append(points)
	return true

func begin(level, needed: int) -> bool:
	chosen.clear()
	if not create(level): return false
	for group in groups:
		var free: Array = group.filter(func(p): return not p.is_occupied())
		if free.size() >= needed:
			chosen = free
			return true
	for group in groups:
		for p in group:
			if not p.is_occupied(): chosen.append(p)
	return chosen.size() >= needed

func pool(level) -> Array:
	if owner_id!=level.get_instance_id() or chosen.is_empty(): begin(level,2)
	var free := chosen.filter(func(p): return not p.is_occupied())
	if not free.is_empty(): return free
	for group in groups:
		for p in group:
			if not p.is_occupied(): free.append(p)
	return chosen if free.is_empty() else free
