extends RefCounted
# Only cosmetic selectors are borrowed. A player's team, skeleton, face,
# inventory, hands, hitboxes, access permissions and voice remain their own.
const FIELDS=["team","top_type","top_pattern1_index","top_pattern2_index","top_pattern3_index","top_pattern4_index","pants_type","pants_pattern1_index","pants_pattern2_index","pants_pattern3_index","pants_pattern4_index"]
var worn={}
var used={}
var pending={}
var applied={}
var originals={}

func valid(h):
	return is_instance_valid(h) and "visual_layer_manager" in h and is_instance_valid(h.visual_layer_manager) and h.visual_layer_manager.has_method("spawn_top_layer")

func style(h):
	var values=[]
	for key in FIELDS:values.append(h.visual_layer_manager.get(key))
	return values

func change(h,values):
	if not valid(h) or values.size()!=FIELDS.size():return false
	var manager=h.visual_layer_manager
	var save=style(h)
	for i in values.size():manager.set(FIELDS[i],values[i])
	var shirt=manager.spawn_top_layer()
	if is_instance_valid(shirt) and not manager.pants_locked:manager.spawn_pants_layer(shirt.hide_buckle)
	for i in save.size():manager.set(FIELDS[i],save[i])
	return is_instance_valid(shirt)

func disabled(h):
	return is_instance_valid(h) and (not h.alive or h.is_arrested or h.is_stunned or h.consciousness<=.32)

func start(f,h):
	var id=h.id
	if not valid(h) or not f.empty(h) or worn.has(id) or pending.has(id):return false
	for other in f.roster:
		if f.roster[other]!=3-f.roster[id] or used.has(other) or worn.has(other):continue
		var target=f.human(other)
		if disabled(target) and valid(target) and f.mod._in_sight(h,target,1.8):
			pending[id]=[other,Time.get_ticks_msec()+3000,h.hips.global_position]
			return true
	return false

func tick(f,now):
	var changed=false
	for id in pending.keys():
		var p=pending[id]
		var h=f.human(id)
		var other=f.human(p[0])
		if not f.able(h) or not valid(other) or not disabled(other) or used.has(p[0]) or not f.empty(h) or h.hips.global_position.distance_to(p[2])>.52 or not f.mod._in_sight(h,other,1.8) or f.ride.running.has(id):
			pending.erase(id)
			changed=true
		elif now>=p[1]:
			worn[id]=style(other)
			used[p[0]]=true
			pending.erase(id)
			changed=true
	for id in worn.keys():
		var h=f.human(id)
		if not is_instance_valid(h) or not h.alive or h.is_arrested:
			worn.erase(id)
			changed=true
	return changed

func sync(f,state):
	for id in applied.keys():
		if not state.has(id):
			var entry=originals[id]
			var actor=entry[0].get_ref()
			if valid(actor) and actor.alive:change(actor,entry[1])
			applied.erase(id)
			originals.erase(id)
	for id in state:
		if applied.has(id) and applied[id]==state[id]:continue
		var h=f.human(id)
		if not valid(h) or not h.alive:continue
		if not originals.has(id):originals[id]=[weakref(h),style(h)]
		if change(h,state[id]):applied[id]=state[id].duplicate()

func reset(f):
	sync(f,{})
	worn.clear()
	used.clear()
	pending.clear()
