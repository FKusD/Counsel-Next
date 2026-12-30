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
var pending_until=0
var refusal=""

func reset():
	if is_instance_valid(root):root.queue_free()
	root=null
	points.clear()
	path.clear()
	busy_until=0
	moving=false
	actor=null
	last_ticket=-1
	pending_until=0
	refusal=""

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
		var point=Gear.interaction(p,bar,Vector3.ZERO,Vector3(1.05,1.18,.54),"ПРИСТАВНАЯ ЛЕСТНИЦА","Спуститься" if end else "Подняться",use_end.bind(field,end))
		point.interact_range=2.28
		points.append(point)

# The two usable approaches face each other. Only the server and the
# returning acknowledgement allow a bounded margin for replicated motion.
func near_end(p,end,margin:=0.):
	if end not in [0,1] or path.size()!=2 or not is_instance_valid(root):return false
	var delta=p-path[end]
	var approach=delta.x if end==0 else -delta.x
	return absf(delta.z)<.94+margin and absf(delta.y)<.82 and approach<1.17+margin and approach>-.69-margin

func landing_busy(field,h,end):
	for id in field.mod.participants():
		var other=field.human(id)
		if other==h or not is_instance_valid(other) or not other.alive or not is_instance_valid(other.hips):continue
		var offset=other.hips.global_position-path[1-end]
		if absf(offset.y)<1.25 and Vector2(offset.x,offset.z).length()<1.04:return true
	return false

func update(field,h):
	if points.is_empty() or not is_instance_valid(root):return
	var available=not moving and Time.get_ticks_msec()>=pending_until and field.mod.gm.current_phase==3 and not field.blocks() and not field.mod.opened and field.able(h)
	for i in 2:points[i].enabled=available and near_end(h.hips.global_position,i)

func use_end(h,_alternate,field,end):
	if moving or Time.get_ticks_msec()<pending_until or not is_instance_valid(root):return
	if h==field.human(field.mod.uid) and points[end].enabled and field.able(h) and near_end(h.hips.global_position,end,.08):
		pending_until=Time.get_ticks_msec()+1200
		field.request("ladder_down" if end else "ladder_up")

func request(field,h,end):
	var now=Time.get_ticks_msec()
	refusal=""
	if not field.able(h) or field.mod.gm.current_phase!=3:
		refusal="Лестница доступна в боевой фазе."
	elif not near_end(h.hips.global_position,end,.32):
		refusal="Подойдите ближе к лестнице и остановитесь."
	elif field.gripping(h):
		refusal="Сначала отпустите заложника."
	elif h.id in field.ride.running:
		refusal="Сначала выйдите из транспорта."
	elif now<busy_until or moving:
		refusal="Лестница занята. Дождитесь конца подъёма или спуска."
	elif landing_busy(field,h,end):
		refusal="Освободите место у окна наверху." if end==0 else "Освободите место у лестницы внизу."
	if refusal!="":return false
	if h.id==field.mod.uid:
		if not begin(h,end,now):return false
	else:field.mod.net.send(h.id,field,"RPC_climb",[field.mod.lobby,field.gear.token,end,now])
	busy_until=now+ceili(DURATION*1000.)
	return true

func begin(h,end,ticket):
	if moving or ticket<=last_ticket or not near_end(h.hips.global_position,end,.32):return false
	pending_until=0
	last_ticket=ticket
	actor=h
	origin=h.hips.global_position
	down=end==1
	elapsed=0.
	moving=true
	return true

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
	if t>=1.:
		moving=false
		busy_until=0

func physics(field,dt):
	if not moving:return
	var h=field.human(field.mod.uid)
	if not is_instance_valid(root) or not field.able(h) or h!=actor or field.mod.gm.current_phase!=3 or field.ride.local_kind()!="":
		moving=false
		return
	step(h,dt)
