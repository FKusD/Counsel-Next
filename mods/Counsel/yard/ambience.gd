extends RefCounted
# Only local audio. The field packet already carries grid state, door poses
# and confirmed purchases. No inventory or RPC changes are required.
var voices={}
var doors=[]
var powered=false
var next_step=0.
var previous=null
var street_clock=0.
var next_tram=16.
var next_dog=39.
var home

func setup(level,city):
	if not city.mesh.has_meta("sounds"):return
	home=Node3D.new()
	home.name="YardSound"
	level.add_child(home)
	var sounds=city.mesh.get_meta("sounds").duplicate()
	for k in ["lane","leak","tin","tv","tram","dog"]:
		var clip=AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes("res://mods/Counsel/yard/"+k+".ogg"))
		clip.loop=k not in ["tram","dog"]
		sounds[k]=clip
	for item in [
		["tram",Vector3(-29,1.61,24.67),-12.,34.,9.2],
		["dog",Vector3(-25,2.4,-12.67),-19.,26.,7.14],
		["lane",Vector3(-29.85,2.52,3.54),-14.,21.,5.3],
		["tin",Vector3(15.75,2.55,-7.85),-10.,13.,4.75],
		["leak",Vector3(-18.12,-1.29,16.54),-12.,10.,2.2],
		["tv",Vector3(-35.224,4.421,2.476),-20.,5.6,1.3],
		["street",Vector3(0,1.45,28.4),-24.,54.,14.],
		["pipe",Vector3(-10.2,-1.1,16.74),-25.,15.,4.],
		["cabinet",Vector3(-12,1.27,-8.76),-24.,6.,1.45],
		["cooler",Vector3(20.2,1.3,12.16),-26.,5.,1.35],
		["coffee",Vector3(16.84,1.52,12.04),-17.,6.5,1.95],
		["wood",Vector3.ZERO,-24.,4.3,1.35],
		["hinge",Vector3.ZERO,-20.,8.,2.4]]:
		var key=item[0]
		var sound=AudioStreamPlayer3D.new()
		sound.name=key
		sound.stream=sounds[key]
		sound.position=item[1]
		sound.volume_db=item[2]
		sound.max_distance=item[3]
		sound.unit_size=item[4]
		sound.max_db=-11.
		sound.attenuation_filter_cutoff_hz=2700
		home.add_child(sound)
		voices[key]=sound
		if key in ["street","pipe","leak","lane"]:sound.play()
	for key in ["KitchenLeft","KitchenRight","GarageLeft","GarageRight","SideLeft","SideRight"]:
		var door=level.get_node_or_null("map/"+key)
		if door and is_instance_valid(door.door_body):
			var body=door.door_body
			doors.append([body,body.rotation.y])
	set_power(true)

func set_power(on):
	if powered==on or not is_instance_valid(home):return
	powered=on
	for key in ["cabinet","cooler","tv"]:
		if on:voices[key].play()
		else:voices[key].stop()
	if not on:voices.coffee.stop()

func rain(on):
	if not is_instance_valid(home) or voices.tin.playing==on:return
	if on:voices.tin.play()
	else:voices.tin.stop()

func brew():
	if powered and is_instance_valid(home):voices.coffee.play()

func tick(local,dt):
	if not is_instance_valid(home):return
	street_clock+=dt
	if street_clock>=next_tram:
		next_tram=street_clock+89.+11.*sin(street_clock)
		voices.tram.play()
	if voices.tram.playing:
		voices.tram.position.x=lerpf(-29.,29.,clampf(voices.tram.get_playback_position()/12.,0.,1.))
	if street_clock>=next_dog:
		next_dog=street_clock+73.+16.*cos(street_clock)
		voices.dog.play()
	for entry in doors:
		var body=entry[0]
		if not is_instance_valid(body):continue
		if absf(angle_difference(body.rotation.y,entry[1]))>.26:
			entry[1]=body.rotation.y
			if not voices.hinge.playing:
				voices.hinge.global_position=body.global_position
				voices.hinge.play()
	next_step=maxf(0.,next_step-dt)
	if not is_instance_valid(local) or not local.alive or not is_instance_valid(local.hips):
		previous=null
		return
	var pos=local.hips.global_position
	var floor_y=7.04 if pos.y>6.85 else 3.46
	var inside=(pos.x>=6.5 and pos.x<21.9) or (floor_y<4 and pos.x> -27.7 and pos.x< -20.26)
	if not inside or pos.z<8.25 or pos.z>16.76 or pos.y<floor_y+.2 or pos.y>floor_y+1.39:
		previous=null
		return
	if previous==null:
		previous=pos
	elif next_step<=0 and pos.distance_to(previous)>1.87 and local.is_moving:
		previous=pos
		next_step=1.18
		voices.wood.global_position=Vector3(pos.x,floor_y+.03,pos.z)
		voices.wood.pitch_scale=1.+.09*sin(pos.x*pos.z)
		voices.wood.play()

func reset():
	if is_instance_valid(home):
		for sound in voices.values():sound.stop()
		home.free()
	home=null
	street_clock=0.
	next_tram=16.
	next_dog=39.
	voices.clear()
	doors.clear()
	powered=false
	next_step=0.
	previous=null
