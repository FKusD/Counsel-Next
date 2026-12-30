extends Node3D
# Local cosmetics only. Proximity never changes the host's shop or quest state.
var residents=[]
var wires=[]
var mist=[]
var elapsed=0.
var hail=0.
var rain=false

func bind(section,who):
	var rig=Skeleton3D.new()
	rig.name=["Tolik","Architect"][who]
	add_child(rig)
	var origin=[Vector3(-20.487,0,-14.904),Vector3(-42.432,3.46,8.48)][who]
	var yaw=1.035 if who else 0.
	for joint in ["Root","Spine","Neck","Elbow"]:rig.add_bone(joint)
	for i in range(1,4):rig.set_bone_parent(i,0)
	var elbow=Vector3(.32,1.128,.07).rotated(Vector3.UP,yaw)
	for i in 4:
		var pivot=[Vector3.ZERO,origin+Vector3.UP*.81,origin+Vector3.UP*1.516,origin+elbow][i]
		rig.set_bone_rest(i,Transform3D(Basis.IDENTITY,pivot))
	rig.reset_bone_poses()
	section.skeleton=section.get_path_to(rig)
	section.skin=rig.create_skin_from_rest_transforms()
	section.extra_cull_margin=.31
	residents.append({"rig":rig,"who":who,"pos":origin,"yaw":yaw,"turn":0.,"nod":0.,"greet":0.,"here":false})

func move_resident(actor,eye,dt):
	var rig=actor.rig
	var d=(eye-actor.pos).rotated(Vector3.UP,-actor.yaw)
	var dist=d.length()
	var near=dist<4.21 and d.z>.38 and absf(d.y-1.6)<1.9
	if near and not actor.here:actor.greet=1.5
	if near or dist>5.04:actor.here=near
	actor.greet=maxf(0.,actor.greet-dt)
	var calling=actor.who==1 and hail>0
	var gesture=sin(actor.greet*PI/1.5)
	var t=elapsed*(1.68 if actor.who else 1.37)
	var breath=sin(t)+.23*sin(2.07*t)
	var turn=clampf(atan2(d.x,d.z),-.62,.62) if near else .091*sin(t*.4)
	var nod=clampf(atan2(1.63-d.y,maxf(.7,d.z)),-.24,.236) if near else .073
	actor.turn=lerpf(actor.turn,turn,1.-exp(-dt*5.1))
	actor.nod=lerpf(actor.nod,nod,1.-exp(-dt*4.3))
	var lift=Vector3.UP*(.006*breath)
	for i in range(1,4):rig.set_bone_pose_position(i,rig.get_bone_rest(i).origin+lift)
	rig.set_bone_pose_rotation(1,Quaternion(Vector3.UP,actor.turn*.053))
	var nodding=(.063*sin(t*4.1)-.099 if calling else .093*gesture)+actor.nod+.013*breath
	rig.set_bone_pose_rotation(2,Quaternion(Vector3.UP,actor.turn)*Quaternion(Vector3.RIGHT.rotated(Vector3.UP,actor.yaw),nodding))
	var raise_arm=.132*gesture if not actor.who else (.37+.135*sin(t*4.42) if calling else .19*gesture)
	rig.set_bone_pose_rotation(3,Quaternion(Vector3.RIGHT.rotated(Vector3.UP,actor.yaw),-raise_arm-.012*breath))

func cable(a,b,sag):
	var line=MeshInstance3D.new()
	line.mesh=ImmediateMesh.new()
	var coat=StandardMaterial3D.new()
	coat.albedo_color=Color("2d2421")
	coat.cull_mode=BaseMaterial3D.CULL_DISABLED
	line.material_override=coat
	line.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	wires.append([line.mesh,a,b,sag])

func flex(w):
	var curve=w[0]
	curve.clear_surfaces()
	var direction=(w[2]-w[1]).normalized()
	var cross_axis=direction.cross(Vector3.UP).normalized()
	var drift=.083*sin(elapsed*1.46+w[1].y)+.028*sin(elapsed*3.23)
	for axis in [Vector3.UP,cross_axis]:
		curve.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		curve.surface_set_normal(direction.cross(axis))
		for j in 25:
			var u=j/24.
			var p=w[1].lerp(w[2],u)+4.*u*(1.-u)*(Vector3.DOWN*w[3]+drift*cross_axis)
			for s in [-.013,.013]:curve.surface_add_vertex(p+axis*s)
		curve.surface_end()

func plume(point,vapor,outdoor):
	var p=CPUParticles3D.new()
	p.position=point
	p.amount=16 if vapor else 6
	p.lifetime=1.85 if vapor else .769
	p.direction=Vector3.UP if vapor else Vector3.DOWN
	p.spread=19. if vapor else 1.62
	p.initial_velocity_min=.19
	p.initial_velocity_max=.41
	p.gravity=Vector3(.088,.15,.044) if vapor else Vector3(0,-8.34,0)
	var form=SphereMesh.new()
	form.radial_segments=8
	form.rings=4
	form.radius=.049 if vapor else .009
	form.height=.098 if vapor else .046
	var material=StandardMaterial3D.new()
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo=true
	material.albedo_color=Color(.74,.82,.85,.042 if vapor else .69)
	material.roughness=.38
	form.material=material
	p.mesh=form
	p.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade=Gradient.new()
	fade.set_color(1,Color(1,1,1,0))
	p.color_ramp=fade
	if vapor:
		var curve=Curve.new()
		curve.max_value=3.1
		curve.add_point(Vector2(0,.27))
		curve.add_point(Vector2(1,3.1))
		p.scale_amount_curve=curve
	p.emitting=false
	add_child(p)
	mist.append([p,outdoor])

func _ready():
	var details=load("res://mods/Counsel/yard/locals.res")
	for key in ["Post","Landing","Stair","Kitchen","Studio","Bin","Bench"]:
		var part=MeshInstance3D.new()
		part.name=key
		part.mesh=details.get_meta(key)
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end=24.
		part.visibility_range_end_margin=2.
		add_child(part)
	cable(Vector3(-33.84,6.627,1.46),Vector3(-24.77,6.103,7.88),1.136)
	cable(Vector3(-33.84,6.478,1.46),Vector3(-24.77,6.018,7.88),1.38)
	plume(Vector3(-18.12,-.866,16.54),false,false)
	plume(Vector3(-18.23,-1.37,16.576),true,false)
	plume(Vector3(-33.676,.213,1.462),false,true)
	plume(Vector3(-33.674,.213,5.018),false,true)

func _process(dt):
	var camera=get_viewport().get_camera_3d()
	if not is_instance_valid(camera):return
	var eye=to_local(camera.global_position)
	elapsed+=dt
	hail=maxf(0.,hail-dt)
	for actor in residents:move_resident(actor,eye,dt)
	for w in wires:flex(w)
	for item in mist:
		var e=item[0]
		e.emitting=(not item[1] or rain) and eye.distance_squared_to(e.position)<225.
