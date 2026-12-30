extends RefCounted
const Gear=preload("res://mods/Counsel/gear.gd")
const Lighting=preload("res://mods/Counsel/lighting.gd")
const Models=preload("res://mods/Counsel/vehicle_models.gd")
const PARK={
	"street_new":{1:[Vector3(30.5,0,-5.75),PI/2,"у выезда со двора Зеленомаша"],2:[Vector3(-18,0,13.5),-PI/2,"у выезда со двора SMOG"]},
	"dvor17":{1:[Vector3(2.62,0,-13.28),PI,"слева от старта Зеленомаша"],2:[Vector3(-12.45,0,24.1),-PI/2,"на улице, у полицейского ВАЗа"]}}
const TITLE={1:"ВАЗ-2106",2:"Броневик SMOG",3:"Уличный ВАЗ"}
const VAZ="res://objects/props/vehicles/car_vaz2106.tscn"
const SIZE={1:Vector3(1.46,1.31,3.26),2:Vector3(1.64,1.8,3.74),3:Vector3(1.46,1.31,3.26)}
var points={}
var dormant={}
var parked_prop
var ride
var cars={}
var slots={}
var shapes={}

func setup(controller):
	ride=controller
	var level=ride.field.mod.gm.level
	slots=PARK.get(Lighting.location(level),{}).duplicate(true)
	if Lighting.location(level)=="dvor17":
		for side in slots:
			var spot=level.get_node_or_null("map/ParkVAZ" if side==1 else "map/ParkSMOG")
			if spot:slots[side][0]=spot.position
	for side in [1,2,3]:
		var q=BoxShape3D.new()
		q.size=SIZE[side]
		shapes[side]=q

func street_car():
	if ride==null or cars.has(3) or not is_instance_valid(ride.field.mod.gm.level):return null
	var original=ride.field.mod.gm.level.get_node_or_null("map/CounselCar")
	return original if is_instance_valid(original) and original.scene_file_path==VAZ else null

func mobilize(h):
	var original=street_car()
	if not original or not ride.field.mod._near(original,h.hips,2.7):return false
	var t=Transform3D(Basis(Vector3.UP,original.global_rotation.y+PI),original.global_position)
	var skip=ride.ignored(h,false)
	for part in parts(original):skip.append(part.get_rid())
	if not clear(3,t,skip):return false
	create(3,t)
	return true

func reset():
	if is_instance_valid(parked_prop):parked_prop.show()
	for part in dormant:
		if is_instance_valid(part):
			part.collision_layer=dormant[part][0]
			part.collision_mask=dormant[part][1]
	parked_prop=null
	dormant.clear()
	for car in cars.values():
		if is_instance_valid(car):car.free()
	cars.clear()
	points.clear()
	slots={}
	ride=null

func parked():
	var out={}
	for side in cars:
		if is_instance_valid(cars[side]):out[side]=cars[side].global_transform
	return out

func receive(transforms):
	for side in transforms:
		if not is_instance_valid(cars.get(side)):create(side,transforms[side])
		elif driver(side)==0:cars[side].global_transform=transforms[side]

func parts(car):
	var list=car.find_children("*","PhysicsBody3D",true,false)
	if car is PhysicsBody3D:list.append(car)
	return list

func create(side,t):
	var car
	if side==3:
		parked_prop=street_car()
		if is_instance_valid(parked_prop):
			parked_prop.hide()
			for part in parts(parked_prop):
				dormant[part]=[part.collision_layer,part.collision_mask]
				part.collision_layer=0
				part.collision_mask=0
	var native=side!=2 and ResourceLoader.exists(VAZ)
	if native:
		car=Node3D.new()
		var body=load(VAZ).instantiate()
		car.add_child(body)
		body.rotation.y=PI
		body.scale=Vector3.ONE*.76
		Models.sedan(car,true)
		if Lighting.location(ride.field.mod.gm.level)=="dvor17":
			preload("res://mods/Counsel/prop_models.gd").car_trim(body)
	else:
		car=StaticBody3D.new()
		var col=CollisionShape3D.new()
		col.shape=shapes[side]
		col.position.y=SIZE[side].y*.5+.02
		car.add_child(col)
		if side==2:
			car.add_to_group("bulletproof")
			Models.van(car)
		else:Models.sedan(car)
	car.name="CounselVehicle%d"%side
	if ResourceLoader.exists(Gear.INTERACTION):
		points[side]=[]
		for seat in (4 if side!=2 else 6):
			var center=seat_point(side,seat)
			center.y=1.01 if side==2 else .79
			center.x=signf(center.x)*(SIZE[side].x*.5+.04)
			var handle=Gear.solid(car,Vector3(.057,.065,.24),center-Vector3(signf(center.x)*.064,0,0),"a5a89d")
			var desc="За руль" if seat==0 else "Сесть на место %d"%(seat+1)
			var point=Gear.interaction(car,handle,center,Vector3(.22,.72,.59),TITLE[side],desc,board.bind(side,seat))
			point.name="Door%d"%seat
			points[side].append(point)
	var m=ride.field.mod
	if m.net.has_method("set_authority"):m.net.set_authority(car,1)
	m.gm.level.add_child(car)
	car.global_transform=t
	cars[side]=car

func board(h,_alternate,side,index):
	if ride==null or not is_instance_valid(h) or h.id!=ride.field.mod.uid:return
	if pick(h,index)==[side,index]:ride.field.request("seat_"+str(index))

func controls():
	if ride==null or points.is_empty():return
	var f=ride.field
	for side in points:
		var active=f.mod.gm.current_phase==3 and ride.local_kind()=="" and not moving(side)
		for i in points[side].size():
			points[side][i].enabled=active and not occupied(side,i) and access(side,f.mod.uid,f.data.get("team"),i)

func occupied(side,i):
	for r in ride.running.values():
		if r.get("vehicle")==side and r.seat==i:return true
	return false

func driver(side):
	for id in ride.running:
		var r=ride.running[id]
		if r.get("vehicle")==side and r.seat==0:return id
	return 0

func moving(side):
	var id=driver(side)
	return id!=0 and absf(ride.running[id].get("speed",0.))>.65

# Follow the ramp and the shallow curb on Street. Never bridge a gap or snap onto props.
func road(side,t,excluded):
	var space=ride.field.get_viewport().world_3d.direct_space_state
	var low=INF
	var high=-INF
	var sum=0.
	for x in [-.56,.56]:
		for z in [-1.05,1.05]:
			var p=t*Vector3(x,0,z)
			var q=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.31,p-Vector3.UP*.31,1,excluded)
			var hit=space.intersect_ray(q)
			if hit.is_empty() or hit.normal.y<.91 or not hit.collider is StaticBody3D:return null
			low=minf(low,hit.position.y)
			high=maxf(high,hit.position.y)
			sum+=hit.position.y
	if high-low>.255:return null
	t.origin.y=sum*.25
	var center=t.origin+Vector3.UP*(SIZE[side].y*.5+.176)
	if not ride.clear_at(shapes[side],center,t.basis.get_euler().y,excluded):return null
	return t

func clear(side,t,excluded):
	if not ride.clear_at(shapes[side],t.origin+Vector3.UP*(SIZE[side].y*.5+.095),t.basis.get_euler().y,excluded):return false
	for x in [-.56,.56]:
		for z in [-1.05,1.05]:
			if not floor_at(t*Vector3(x,0,z),excluded):return false
	return true

func floor_at(p,excluded):
	var q=PhysicsRayQueryParameters3D.create(p+Vector3.UP*.18,p-Vector3.UP*.15,1,excluded)
	var hit=ride.field.get_viewport().world_3d.direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit.normal.y>.945 and absf(hit.position.y-p.y)<.085

func purchase(side):
	if not slots.has(side) or cars.has(side):return false
	var spot=slots[side]
	var t=Transform3D(Basis(Vector3.UP,spot[1]),spot[0])
	var excluded:Array[RID]=[]
	if not clear(side,t,excluded) or exit_at(side,t,null,0)==null:return false
	var door=t*Vector3(-1.51,1.13,seat_point(side,0).z)
	if not ride.clear_at(ride.exit_shape,door,0,excluded):return false
	create(side,t)
	return true

func seat_point(side,index):
	return Vector3((-.33 if index%2==0 else .33),.53 if side!=2 else .73,(-.45 if side!=2 else -.83)+floori(index/2.)*.83)

func door_clear(a,b,h,side):
	var q=PhysicsRayQueryParameters3D.create(a,b,1|16|64,ride.ignored(h,side))
	q.hit_from_inside=true
	return ride.field.get_viewport().world_3d.direct_space_state.intersect_ray(q).is_empty()

func exit_at(side,t,h,index):
	var sign_x=-1 if index%2==0 else 1
	var z=seat_point(side,index).z
	var excluded=ride.ignored(h,false)
	for off in [Vector3(sign_x*1.52,0,z),Vector3(-sign_x*1.52,0,z),Vector3(0,0,2.68),Vector3(0,0,-2.68)]:
		var p=t*off
		var dest=p+Vector3.UP*1.13
		if floor_at(p,excluded) and ride.clear_at(ride.exit_shape,dest,0,excluded) and door_clear(t*seat_point(side,index),dest,h,side):return dest
	return null

func access(s,id,team,seat):
	if not "ops" in ride.field:return s==team
	return ride.field.ops.motor.allowed(s,id,team,seat)

func pick(h,exact=-1):
	if ride==null or cars.is_empty():return []
	if not ride.field.able(h):return []
	var team=ride.field.data.get("team",0)
	if ride.field.mod.is_host():team=ride.field.roster.get(h.id,0)
	for s in cars:
		var seat=select_door(s,h,exact,team)
		if not seat.is_empty():return seat
	return []

func select_door(team,h,exact,original):
	if not is_instance_valid(cars.get(team)) or moving(team):return []
	var car=cars[team]
	var local=car.to_local(h.hips.global_position)
	if absf(local.x)>2.21 or absf(local.x)<.58 or absf(local.z)>2.12 or absf(local.y-1.)>1.:return []
	var best=[]
	var nearest=2.18
	for i in (4 if team!=2 else 6):
		if exact!=-1 and i!=exact:continue
		if not access(team,h.id,original,i):continue
		var seat=seat_point(team,i)
		if seat.x*local.x<0 or absf(seat.z-local.z)>1.15:continue
		var dist=local.distance_to(seat)
		if dist>=nearest:continue
		if occupied(team,i) or not door_clear(h.hips.global_position,car.to_global(seat),h,team):continue
		nearest=dist
		best=[team,i]
	return best
