extends RefCounted
# Only the host rolls timers. Peers receive transitions, not an absolute clock.
var squall_at=0
var clear_at=0
var scare_at=0
var until=0
var cooldown=0
var next_roll=0
var away=Vector3.ZERO
var running=false

func reset():
	squall_at=0
	clear_at=0
	scare_at=0
	until=0
	cooldown=0
	next_roll=0
	away=Vector3.ZERO
	running=false

func start(f,now):
	reset()
	if f.power.weather.kind in [1,2] and f.rng.randi_range(0,99)<15:
		squall_at=now+f.rng.randi_range(20,60)*1000
	if f.rng.randi_range(0,99)<3:scare_at=now+f.rng.randi_range(30,90)*1000

func free_to_run(f):
	if not f.awake_hostage() or f.gear.watch!=0:return false
	for car in f.ops.motor.cars.values():
		if car.person==-1:return false
	for id in f.roster:
		var actor=f.human(id)
		if is_instance_valid(actor) and f.gripping(actor):return false
	return true

func shot(f,id,now):
	if f.mod.gm.current_phase!=3 or now<cooldown or now<next_roll or not free_to_run(f):return
	var who=f.human(id)
	var captive=f.mod.gm.hostage
	if not is_instance_valid(who) or not f.mod._near(who.hips,captive.hips,5.):return
	next_roll=now+3000
	if f.rng.randi_range(0,99)<25:panic(f,now,captive.hips.global_position-who.hips.global_position)

func panic(f,now,dir):
	if now<cooldown or not free_to_run(f):return
	dir.y=0.
	if dir.length_squared()<.001:dir=Vector3.FORWARD.rotated(Vector3.UP,f.rng.randf()*TAU)
	until=now+4000
	cooldown=now+30000
	away=dir.normalized()
	f.changed=true

func tick(f,now):
	if squall_at and now>=squall_at:
		squall_at=0
		clear_at=now+f.rng.randi_range(30,60)*1000
		f.power.weather.storm(true)
		f.changed=true
	if clear_at and now>=clear_at:
		clear_at=0
		f.power.weather.storm(false)
		f.changed=true
	if scare_at and now>=scare_at:
		scare_at=0
		panic(f,now,Vector3.ZERO)
	if until and (now>=until or not free_to_run(f)):
		until=0
		away=Vector3.ZERO
		f.changed=true

func receive(f,direction):
	var was=running
	running=direction!=Vector3.ZERO
	away=direction
	if running and not was:f.protest_line("Не стреляйте!")
	if was and not running and is_instance_valid(f.mod.gm.hostage):
		var h=f.mod.gm.hostage
		h.input_dir=Vector3.ZERO
		h.is_moving=false

func walk(h,delta):
	var pos=h.hips.global_position
	var space=h.get_world_3d().direct_space_state
	h.travel_points.clear()
	h.input_dir=Vector3.ZERO
	h.is_moving=false
	for angle in [0.,1.15,-1.15,PI]:
		var dir=away.rotated(Vector3.UP,angle)
		var dest=pos+dir*1.1
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(pos,dest,1)).is_empty():continue
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(dest,dest-Vector3.UP*1.85,1)).is_empty():continue
		h.input_movement_state=1
		h.is_moving=true
		h.pivot.global_rotation.y=lerp_angle(h.pivot.global_rotation.y,atan2(dir.x,dir.z),minf(1.0,delta*8.0))
		h.input_dir=dir.rotated(Vector3.UP,-h.pivot.global_rotation.y)
		break
