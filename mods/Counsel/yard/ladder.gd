extends RefCounted
# Only the host accepts an ascent or descent. The owning client moves its rig
# as for vehicle seats. Native bone replication carries that motion to peers.
const Gear=preload("res://mods/Counsel/gear.gd")
const DURATION=2.65
var root
var points=[]
var path=[]
var moving=false
var elapsed=0.
var down=false
var origin=Vector3.ZERO
var busy_until=0
var actor
var last_ticket=-1

func reset():
	if is_instance_valid(root):root.queue_free()
	root=null
	points.clear()
	path.clear()
	busy_until=0
	moving=false
	actor=null
	last_ticket=-1

func mount(level,field):
	if is_instance_valid(root) or not level.has_node("map/LadderFoot"):return
	root=Node3D.new()
	root.name="WindowLadder"
	level.add_child(root)
	var a=level.get_node("map/LadderFoot").global_position
	var b=level.get_node("map/WindowLanding").global_position
	path=[a+Vector3.UP*1.07,b+Vector3.UP*1.09]
	for end in 2:
		var p=Node3D.new()
		root.add_child(p)
		p.global_position=a+Vector3(-.861,1.719,-.022) if end==0 else b+Vector3(.992,.627,.017)
		p.rotation.y=-1.736
		var bar=Gear.solid(p,Vector3(.709,.036,.041),Vector3.ZERO,"74442a")
		bar.visible=false
		var point=Gear.interaction(p,bar,Vector3.ZERO,Vector3(.92,.93,.471),"ПРИСТАВНАЯ ЛЕСТНИЦА","Спуститься" if end else "Подняться",use_end.bind(field,end))
		points.append(point)

func near_end(p,end):
	if path.size()!=2 or not is_instance_valid(root):return false
	var delta=p-path[end]
	return absf(delta.z)<.835 and absf(delta.y)<.76 and delta.x<.98 and delta.x>-.68

func update(field,h):
	if points.is_empty() or not is_instance_valid(root):return
	var available=not moving and field.mod.gm.current_phase==3 and not field.blocks() and not field.mod.opened and field.able(h)
	for i in 2:points[i].enabled=available and near_end(h.hips.global_position,i)

func use_end(h,_alternate,field,end):
	if h==field.human(field.mod.uid) and points[end].enabled and near_end(h.hips.global_position,end):
		field.request("ladder_down" if end else "ladder_up")

func request(field,h,end):
	var now=Time.get_ticks_msec()
	if now<busy_until or not near_end(h.hips.global_position,end) or not field.able(h):return false
	if field.gripping(h) or h.id in field.ride.running:return false
	for id in field.mod.participants():
		var other=field.human(id)
		if other!=h and is_instance_valid(other) and is_instance_valid(other.hips) and near_end(other.hips.global_position,1-end):return false
	busy_until=now+3100
	if h.id==field.mod.uid:begin(h,end,now)
	else:field.mod.net.send(h.id,field,"RPC_climb",[field.mod.lobby,field.gear.token,end,now])
	return true

func begin(h,end,ticket):
	if moving or ticket<=last_ticket or not near_end(h.hips.global_position,end):return
	last_ticket=ticket
	actor=h
	origin=h.hips.global_position
	down=end==1
	elapsed=0.
	moving=true

func location(t):
	# Reach the height of the landing before stepping across the slab edge.
	var lower=path[0]
	var upper=path[1]
	var crest=Vector3(-33.275,upper.y+.766,upper.z)
	if t<.68:
		var a=t/.68
		return lower.lerp(crest,a)+Vector3.UP*.018*sin(TAU*14*a)
	var across=Vector3(upper.x,crest.y,upper.z)
	if t<.863:
		var a=smoothstep(.68,.863,t)
		return crest.lerp(across,a)+Vector3.UP*.033*sin(PI*a)
	return across.lerp(upper,smoothstep(.863,1.,t))

func step(h,dt):
	elapsed+=dt
	var t=clampf(elapsed/DURATION,0.,1.)
	var dest=location(1.-t if down else t)
	var shift=origin.lerp(dest,smoothstep(0.,.144,t))-h.hips.global_position
	if shift.length()>1.55:
		moving=false
		return
	for bone in h.bones.get_children():
		if bone is RigidBody3D:
			bone.global_position+=shift
			bone.linear_velocity=Vector3.ZERO
	if t>=1.:moving=false

func physics(field,dt):
	if not moving:return
	var h=field.human(field.mod.uid)
	if not is_instance_valid(root) or not field.able(h) or h!=actor or field.mod.gm.current_phase!=3 or field.ride.local_kind()!="":
		moving=false
		return
	step(h,dt)
