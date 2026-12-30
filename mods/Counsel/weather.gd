extends RefCounted
# Weather is replicated once per round. Drops and audio are local to the camera.
const NAMES=["Ясно","Пасмурно","Дождь","Туман","Дымка","Густой туман"]
const DENSITY=[0.,.003,.009,.058,.018,.145]
var outdoor_fog=0.
var kind=0
var storming=false
var scene
var sky
var rain
var drops=[]
var sound
var timer=0.
var outside=false
var steps={}
var step_clock=0.
static func draw(n:int,courtyard=false)->int:
	# Keep legacy IDs 0..3. Only the host draws, once per round.
	if courtyard:
		if n<25:return 0
		if n<55:return 1
		if n<80:return 2
		if n<92:return 4
		return 3 if n<99 else 5
	return 0 if n<25 else (1 if n<65 else (2 if n<90 else 3))

func apply(level,baseline,env,index,courtyard=false):
	scene=level
	sky=env
	kind=clampi(index,0,5 if courtyard else 3)
	outdoor_fog=0.
	if not kind:return
	for l in baseline:
		if typeof(l)==TYPE_OBJECT and is_instance_valid(l) and l is DirectionalLight3D:
			l.light_energy*=[1.,.51,.29,.37,.71,.18][kind]
	if env:
		env.background_energy_multiplier*=[1.,.72,.55,.69,.88,.53][kind]
		env.fog_enabled=true
		env.fog_density=DENSITY[kind]
		if courtyard and kind>=3:
			# Retain the period's sky tint and energy, including the night blackout.
			outdoor_fog=DENSITY[kind]
			env.fog_sky_affect=[.87,.46,.985][kind-3]
		else:
			env.fog_light_color=Color("a1adb4") if kind!=2 else Color("829399")
			env.fog_sky_affect=.83
	if kind==2:make_rain(level)

func storm(enable):
	if enable==storming or kind not in [1,2]:return
	storming=enable
	if is_instance_valid(sky):sky.fog_density=.028 if enable else (.003 if kind==1 else .009)
	if enable and not is_instance_valid(rain) and is_instance_valid(scene):make_rain(scene)
	if is_instance_valid(rain):
		for drop in drops:drop.amount=172 if enable else 94
		timer=0.
		if not enable and kind==1:stop_rain()

func make_rain(level):
	rain=Node3D.new()
	rain.name="CounselRain"
	level.add_child(rain)
	var mesh=BoxMesh.new()
	mesh.size=Vector3(.007,.135,.007)
	var mat=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color(.72,.79,.87,.44)
	mesh.material=mat
	for x in [-1,0,1]:
		for z in [-1,0,1]:
			var p=CPUParticles3D.new()
			p.emitting=false
			p.amount=94
			p.lifetime=.86
			p.local_coords=false
			p.direction=Vector3(.035,-1,.014)
			p.gravity=Vector3(0,-6,0)
			p.initial_velocity_min=9.
			p.initial_velocity_max=11.
			p.spread=2.
			p.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents=Vector3(1.94,.2,1.94)
			p.mesh=mesh
			p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rain.add_child(p)
			p.position=Vector3(4*x,6,4*z)
			drops.append(p)
	sound=AudioStreamPlayer.new()
	rain.add_child(sound)
	var clip=AudioStreamWAV.new()
	var noise=PackedByteArray()
	noise.resize(44100)
	var rand=RandomNumberGenerator.new()
	rand.seed=947
	var v=0.
	for i in noise.size():
		v=v*.65+rand.randf_range(-32.,32.)
		noise[i]=int(v)&255
	clip.format=AudioStreamWAV.FORMAT_8_BITS
	clip.mix_rate=22050
	clip.data=noise
	clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
	clip.loop_end=noise.size()
	sound.stream=clip
	sound.volume_db=-38.
	sound.play()

func adjust_height(eye_y:float):
	if outdoor_fog>0. and is_instance_valid(sky):
		sky.fog_density=lerpf(.004,outdoor_fog,smoothstep(-1.32,1.05,eye_y))

func tick(field,dt):
	if outdoor_fog>0.:
		var eye=field.get_viewport().get_camera_3d()
		if is_instance_valid(eye):adjust_height(eye.global_position.y)
	if not is_instance_valid(rain):return
	var cam=field.get_viewport().get_camera_3d()
	if not is_instance_valid(cam):return
	timer-=dt
	if timer<=0:
		timer=.18
		var point=cam.global_position
		rain.global_position=point
		var space=rain.get_world_3d().direct_space_state
		for p in drops:
			var start=p.global_position-Vector3.UP*6.
			var query=PhysicsRayQueryParameters3D.create(start,start+Vector3.UP*36.,1)
			p.emitting=space.intersect_ray(query).is_empty()
		outside=drops[4].emitting
		sound.volume_db=(-15. if outside else -34.)+(6. if storming else 0.)
	step_clock-=dt
	if step_clock<=0:
		step_clock=1.
		for id in field.mod.participants():
			var h=field.human(id)
			if not is_instance_valid(h) or steps.has(h):continue
			steps[h]=[]
			for node in h.find_children("*footstep_sfx","AudioStreamPlayer3D",true,false):
				steps[h].append([node,node.unit_size])
	for owner in steps:
		for pair in steps[owner]:
			if is_instance_valid(pair[0]):pair[0].unit_size=pair[1]*(.58 if outside else 1.)

func stop_rain():
	for owner in steps:
		for pair in steps[owner]:
			if is_instance_valid(pair[0]):pair[0].unit_size=pair[1]
	steps.clear()
	if is_instance_valid(rain):
		sound.stop()
		rain.queue_free()
	rain=null
	drops.clear()
	outside=false
	timer=0.
	step_clock=0.

func reset():
	stop_rain()
	storming=false
	kind=0
	outdoor_fog=0.
	scene=null
	sky=null
