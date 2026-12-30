extends RefCounted
# Prototype: the host advances kinematic bodies and sends snapshots. Clients only send controls.
const FLIGHT_SECONDS=38.0
const SAFE_SECONDS=5.0
const Gear=preload("res://mods/Counsel/gear.gd")
const FPV=preload("res://mods/Counsel/fpv_models.gd")
var field
var fleet=preload("res://mods/Counsel/vehicles.gd").new()
var running={}
var visual={}
var seats={}
var camera
var before
var aim=Vector2.ZERO
var seq=0
var last_seq=0
var out_seq=0
var send_timer=0.0
var frames=0.0
var captured=false
var previous_mode=0
var radius=0.19
var air_shape=SphereShape3D.new()
var exit_shape=CapsuleShape3D.new()
func setup():
	var level=field.mod.gm.level
	if not is_instance_valid(level):return
	fleet.setup(self)
	air_shape.radius=radius
	exit_shape.height=2.1
	exit_shape.radius=.46

func reset():
	for id in visual.keys():release(id)
	running.clear()
	seats.clear()
	restore()
	fleet.reset()
	seq=0
	last_seq=0
	out_seq=0
	frames=0
	send_timer=0

func car_near(h)->bool:
	return not fleet.pick(h).is_empty()

func car_hint():
	var r=running[field.mod.uid]
	var seat="WASD · пробел · H фары · N гудок · K замок" if r.seat==0 else "Место %d · V окно с пистолетом"%(r.seat+1)
	if r.seat==0 and r.vehicle==2:seat+=" · J сирена"
	return field.ops.motor.hint(r.vehicle)+"%s   ·   %s   ·   %s — выйти на остановке"%[fleet.TITLE[r.vehicle],seat,Gear.grab_key()]

func local_kind()->String:
	return running.get(field.mod.uid,{}).get("kind","")

func status()->Dictionary:
	var result={"bodies":{}}
	for id in running:
		var r=running[id]
		result.bodies[id]={"kind":r.kind,"p":r.p,"yaw":r.yaw,"pitch":r.pitch,"time":r.time}
		if r.kind=="car":result.bodies[id].merge({"vehicle":r.vehicle,"seat":r.seat,"speed":r.speed,"window":r.get("window",false)})
	result["cars"]=fleet.parked()
	result["sequence"]=out_seq
	return result

func receive(d):
	for id in visual.keys():
		var next=d.bodies.get(id,{})
		if next.get("kind")!=running[id].kind or next.get("vehicle")!=running[id].get("vehicle") or next.get("seat")!=running[id].get("seat"):release(id)
	running=d.bodies.duplicate(true)
	last_seq=maxi(last_seq,d.get("sequence",0))
	fleet.receive(d.get("cars",{}))
	for id in running:
		if not visual.has(id):spawn(id)

func ignored(h,side):
	var out:Array[RID]=[]
	if is_instance_valid(h) and is_instance_valid(h.bones):
		for bone in h.bones.get_children():
			if bone is CollisionObject3D:out.append(bone.get_rid())
	if side and is_instance_valid(fleet.cars.get(side)):
		for part in fleet.parts(fleet.cars[side]):out.append(part.get_rid())
	return out

func clear_at(shape,pos,rot,exclude)->bool:
	var q=PhysicsShapeQueryParameters3D.new()
	q.shape=shape
	q.transform=Transform3D(Basis(Vector3.UP,rot),pos)
	q.exclude=exclude
	q.margin=.018
	var state=field.get_viewport().world_3d.direct_space_state
	return state.intersect_shape(q,1).is_empty()

func enter(h,air,seat=-1)->bool:
	if not field.able(h) or running.has(h.id):return false
	var p:Vector3
	var yaw:float
	var selection=[]
	if air:
		yaw=h.pivot.global_rotation.y+PI
		p=h.head.global_position+Vector3.UP*.41
		if not clear_at(air_shape,p,0,ignored(h,false)):return false
	else:
		selection=fleet.pick(h,seat)
		if selection.is_empty():return false
		var car=fleet.cars[selection[0]]
		p=car.global_position
		yaw=car.global_rotation.y
	running[h.id]={"p":p,"yaw":yaw,"pitch":0.0,"time":FLIGHT_SECONDS,"kind":"fpv" if air else "car","speed":0.0,
		"axes":Vector3.ZERO,"brake":false,"when":Time.get_ticks_msec(),"seq":-1,"excluded":ignored(h,false)}
	if not air:
		running[h.id].vehicle=selection[0]
		running[h.id].seat=selection[1]
	field.power.toggle(h.id,false)
	spawn(h.id)
	return true

func spawn(id):
	var r=running[id]
	if r.kind=="fpv":
		var n=FPV.new()
		field.mod.gm.level.add_child(n)
		n.global_position=r.p
		visual[id]=n
	else:
		var car=fleet.cars[r.vehicle]
		visual[id]=car
		var h=field.human(id)
		if is_instance_valid(h) and is_instance_valid(car):
			seats[id]=weakref(h)
			for bone in h.bones.get_children():
				if bone is PhysicsBody3D:
					for part in fleet.parts(car):bone.add_collision_exception_with(part)
	if id==field.mod.uid:
		aim=Vector2(r.yaw,0)
		before=field.get_viewport().get_camera_3d()
		camera=Camera3D.new()
		camera.near=.055
		camera.fov=81
		field.mod.gm.level.add_child(camera)
		camera.make_current()
		previous_mode=Input.mouse_mode
		captured=true
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		camera_pose(r)

func restore():
	if is_instance_valid(camera):camera.queue_free()
	if is_instance_valid(before) and before.is_inside_tree():before.make_current()
	camera=null
	before=null
	if captured:
		Input.mouse_mode=previous_mode
		field.mod.cooldown=Time.get_ticks_msec()+220
	captured=false

func release(id):
	if id==field.mod.uid:restore()
	var n=visual.get(id)
	if seats.has(id):
		var h=seats[id].get_ref()
		if is_instance_valid(h) and is_instance_valid(n):
			for bone in h.bones.get_children():
				if bone is PhysicsBody3D:
					for part in fleet.parts(n):bone.remove_collision_exception_with(part)
		seats.erase(id)
	elif is_instance_valid(n) and n not in fleet.cars.values():n.queue_free()
	visual.erase(id)

func wait_seconds(r)->float:
	return maxf(0.0,r.time-(FLIGHT_SECONDS-SAFE_SECONDS))

func armed(r)->bool:
	return r.kind=="fpv" and r.time>0.0 and wait_seconds(r)<=0.0

func air_contact(r,motion:Vector3)->bool:
	var q=PhysicsShapeQueryParameters3D.new()
	q.shape=air_shape
	q.transform=Transform3D(Basis.IDENTITY,r.p)
	q.exclude=r.excluded
	q.margin=.018
	var space=field.get_viewport().world_3d.direct_space_state
	if not space.intersect_shape(q,1).is_empty():return true
	if motion.is_zero_approx():return false
	q.motion=motion
	var sweep=space.cast_motion(q)
	if sweep.size()==2 and sweep[0]<1.0:
		r.p+=motion*maxf(0.0,sweep[0]-.002)
		return true
	if not clear_at(air_shape,r.p+motion,0,r.excluded):return true
	r.p+=motion
	return false

func leave(id,burst=false,force=false)->bool:
	if not running.has(id):return false
	var r=running[id]
	if burst and not armed(r):return false
	var h=field.human(id)
	if r.kind=="car":
		if burst or (not force and fleet.moving(r.vehicle)):return false
		var car=fleet.cars.get(r.vehicle)
		if is_instance_valid(h) and is_instance_valid(car):
			var dest=fleet.exit_at(r.vehicle,car.global_transform,h,r.seat)
			if dest==null and not force:return false
			if dest!=null:field.mod.net.send(0,h,"RPC_teleport_to",[dest,Vector3(0,car.global_rotation.y,0)])
	# Remove control first, so repeated input packets cannot replay an effect.
	running.erase(id)
	if "ops" in field:field.ops.motor.track.erase(id)
	release(id)
	field.changed=true
	if burst and r.kind=="fpv" and field.able(h) and is_instance_valid(h.player):
		field.mod.on_shot(id)
		var event=field.mod.globals.spawn_object("burst_area",1,r.p)
		if is_instance_valid(event):
			event.initialize(3.5,h.player)
			field.mod.globals.spawn_effect("explosion",r.p)
	return true

func turn(rel):
	if local_kind()=="fpv":
		aim.x=wrapf(aim.x-rel.x*.003,-PI,PI)
		aim.y=clampf(aim.y-rel.y*.003,-1.35,1.35)

func command(id,s,controls:Vector3,look:Vector2,stop:bool):
	if not running.has(id) or not controls.is_finite() or not look.is_finite():return
	var r=running[id]
	if s<=r.seq or r.get("seat",0)!=0:return
	r.seq=s
	r.when=Time.get_ticks_msec()
	r.axes=controls.limit_length(1.0)
	r.brake=stop
	if r.kind=="fpv":
		r.yaw=wrapf(look.x,-PI,PI)
		r.pitch=clampf(look.y,-1.35,1.35)

func simulate(id,dt,elapsed=-1.0):
	var r=running[id]
	var h=field.human(id)
	if not field.able(h) or id not in field.mod.participants():
		leave(id,false,true)
		return
	if Time.get_ticks_msec()-r.when>420:r.axes=Vector3.ZERO
	if r.kind=="fpv":
		r.time-=dt if elapsed<0 else elapsed
		if r.time<=0:
			leave(id,false,true)
			return
		var delta:Vector3=Basis.from_euler(Vector3(r.pitch,r.yaw,0))*r.axes*dt*7.8
		var next:Vector3=r.p+delta
		var distance=next.distance_to(h.hips.global_position)
		if distance>58 or absf(next.y-h.hips.global_position.y)>19:return
		if air_contact(r,delta) and armed(r):leave(id,true)
	else:
		var car=fleet.cars.get(r.vehicle)
		if not is_instance_valid(car):
			leave(id,false,true)
			return
		if r.seat!=0:return
		var target=-r.axes.z*((7.8 if r.vehicle!=2 else 5.4) if r.axes.z<0 else 3.4)
		if "ops" in field:target*=field.ops.motor.speed(r.vehicle)
		r.speed=move_toward(r.speed,0.0 if r.brake else target,dt*(10.0 if r.brake else 4.7))
		var ang=r.yaw-r.axes.x*dt*clampf(r.speed*.58,-1.85,1.85)
		var p:Vector3=r.p+Vector3.FORWARD.rotated(Vector3.UP,ang)*r.speed*dt
		if is_zero_approx(r.speed):return
		var excluded=ignored(h,r.vehicle)
		if "ops" in field and field.ops.motor.cars.get(r.vehicle,{}).get("person",0):
			excluded.append_array(ignored(field.ops.motor.passenger(r.vehicle),false))
		for occupant in running:
			if occupant!=id and running[occupant].get("vehicle")==r.vehicle:
				excluded.append_array(ignored(field.human(occupant),false))
		var t=Transform3D(Basis(Vector3.UP,ang),p)
		var road=fleet.road(r.vehicle,t,excluded)
		if road!=null:
			r.p=road.origin
			r.yaw=ang
			car.global_transform=road
		else:r.speed=0.0

func snapshot(s,bodies):
	if s<=last_seq:return
	last_seq=s
	for id in bodies:
		if not running.has(id):continue
		var a=bodies[id]
		if a.size()!=6 or a[4]!=running[id].get("vehicle",0):continue
		running[id].speed=a[5]
		running[id].p=a[0]
		running[id].yaw=a[1]
		running[id].pitch=a[2]
		running[id].time=a[3]

func physics(dt):
	if running.is_empty() or field.mod.gm.current_phase!=3:return
	var mod=field.mod
	if mod.is_host():
		for id in running.keys():simulate(id,minf(dt,.025),dt)
		for r in running.values():
			if r.get("seat",0)>0:
				var car=fleet.cars[r.vehicle]
				r.p=car.global_position
				r.yaw=car.global_rotation.y
		frames-=dt
		if frames<=0 and not running.is_empty():
			frames=.05
			out_seq+=1
			var bodies={}
			for id in running:
				var r=running[id]
				bodies[id]=[r.p,r.yaw,r.pitch,r.time,r.get("vehicle",0),r.speed]
			mod.net.send(-1,field,"RPC_rigs",[mod.lobby,field.data.token,out_seq,bodies],2)
	for id in running:
		var r=running[id]
		if not is_instance_valid(visual.get(id)):continue
		var n=visual[id]
		var t=1.0 if mod.is_host() else minf(1.0,dt*25.0)
		if r.get("seat",0)==0:
			n.global_position=n.global_position.lerp(r.p,t)
			n.global_rotation=Vector3(r.pitch,lerp_angle(n.global_rotation.y,r.yaw,t),0)
		if r.kind=="car" and id==mod.uid:
			var h=field.human(id)
			if not is_instance_valid(h):continue
			var shift=n.to_global(window_seat(r))-h.hips.global_position
			for bone in h.bones.get_children():
				if bone is RigidBody3D:
					bone.global_position+=shift
					bone.linear_velocity=Vector3.ZERO

func leaning():
	return running.get(field.mod.uid,{}).get("window",false)

func window_seat(r):
	var pos=fleet.seat_point(r.vehicle,r.seat)
	if r.get("window",false):pos.x=signf(pos.x)*(fleet.SIZE[r.vehicle].x*.5+.17)
	return pos

func can_lean(r,h):
	var car=fleet.cars[r.vehicle]
	var dst=fleet.seat_point(r.vehicle,r.seat)
	dst.x=signf(dst.x)*(fleet.SIZE[r.vehicle].x*.5+.17)
	var eye=car.to_global(dst+Vector3.UP*.43)
	return fleet.door_clear(car.to_global(fleet.seat_point(r.vehicle,r.seat)+Vector3.UP*.43),eye,h,r.vehicle) and clear_at(air_shape,eye,0,ignored(h,r.vehicle))

func camera_pose(r):
	if not is_instance_valid(camera):return
	if r.get("window",false) and is_instance_valid(before):
		if not before.current:before.make_current()
		return
	var n=visual.get(field.mod.uid)
	if not is_instance_valid(n):return
	if r.kind=="fpv":
		camera.global_transform=Transform3D(Basis.from_euler(Vector3(aim.y,aim.x,0)),n.global_position)
		camera.position+=camera.basis*Vector3(0,0,-.136)
	else:
		var target=n.to_global(Vector3(0,1.97 if r.vehicle==2 else 1.25,-1.1))
		var eye=n.to_global(Vector3(0,3.65 if r.vehicle==2 else 2.95,5.1))
		var q=PhysicsRayQueryParameters3D.create(target,eye,1,ignored(field.human(field.mod.uid),r.vehicle))
		var ray=field.get_viewport().world_3d.direct_space_state.intersect_ray(q)
		if not ray.is_empty():eye=ray.position.lerp(target,.12)
		camera.global_position=eye
		if not eye.is_equal_approx(target):camera.look_at(target,Vector3.UP)
	if not camera.current:camera.make_current()

func tick(dt):
	fleet.controls()
	if local_kind()=="":return
	var m=field.mod
	camera_pose(running[m.uid])
	if running[m.uid].get("seat",0)>0:return
	send_timer-=dt
	if send_timer>0:return
	send_timer=.048
	seq+=1
	var v=Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	var brake=Input.is_physical_key_pressed(KEY_SPACE)
	if local_kind()=="fpv":v.y=float(brake)-float(Input.is_physical_key_pressed(KEY_CTRL))
	if field.input_blocked() or m.opened:
		v=Vector3.ZERO
		brake=true
	if m.is_host():command(m.uid,seq,v,aim,brake)
	else:m.net.send(1,field,"RPC_pilot",[m.lobby,field.data.token,seq,v,aim,brake],2)
