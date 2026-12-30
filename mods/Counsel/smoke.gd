extends Node3D
# One local visual per replicated serving. Time is recovered from the host's
# remaining duration. No forces, inventory events or per-frame RPCs here.
const DURATION=12000
const DRAGS=[1.18,4.8,8.47]
static var haze
var deadline:int
var actor
var origin_arm
var free_arm
var side:float
var holders=[]
var stick=Node3D.new()
var paper
var coal
var ash
var puffs=[]
var last_tick=-1
var breath=0.0
var draw=0.0
var taking=false
var hand_mix=0.0

# Runs after the base pose. Godot restores the pose after skinning. The
# rigid hands, aim, attachments and the game's own IK targets never move.
class Reach extends SkeletonModifier3D:
	var upper:int
	var elbow:int
	var wrist:int
	var fingers:int
	var goal:Vector3
	var grip:Vector3
	var pole:Vector3
	func turn(s,i,tip,target):
		var t=s.get_bone_global_pose(i)
		var v=s.get_bone_global_pose(tip).origin-t.origin
		var w=target-t.origin
		if minf(v.length(),w.length())<.0001:return
		t.basis=Basis(Quaternion(v.normalized(),w.normalized()))*t.basis
		s.set_bone_global_pose(i,t)

	func _process_modification():
		var s=get_skeleton()
		if not s or influence<=0.0:return
		var a=s.get_bone_global_pose(upper).origin
		var b=s.get_bone_global_pose(elbow).origin
		var c=s.get_bone_global_pose(wrist).origin
		var u=a.distance_to(b)
		var v=b.distance_to(c)
		var line=s.to_local(goal)-a
		if minf(u,v)<.01 or line.length()<.001:return
		var d=clampf(line.length(),absf(u-v)+.001,u+v-.001)
		line=line.normalized()
		var x=(u*u+d*d-v*v)/(2*d)
		var bend=(s.to_local(pole)-a).slide(line).normalized()
		turn(s,upper,elbow,a+line*x+bend*sqrt(maxf(0,u*u-x*x)))
		turn(s,elbow,wrist,a+line*d)
		turn(s,wrist,fingers,s.to_local(grip))

func setup(h,left,until):
	name="CounselSmoke"
	actor=h
	deadline=until
	side=1.0 if left else -1.0
	origin_arm=h.armL_manager if left else h.armR_manager
	free_arm=h.armR_manager if left else h.armL_manager
	var suffix=".R" if left else ".L"
	for s in h.find_children("*","Skeleton3D",true,false):
		if s.get_parent().name!="demo_man_rig_v2":continue
		var reach=Reach.new()
		reach.upper=s.find_bone("upper_arm"+suffix)
		reach.elbow=s.find_bone("forearm"+suffix)
		reach.wrist=s.find_bone("hand"+suffix)
		reach.fingers=s.find_bone("hand"+suffix+"_end")
		if [reach.upper,reach.elbow,reach.wrist,reach.fingers].has(-1):
			reach.free()
			continue
		reach.influence=0.0
		s.add_child(reach)
		holders.append(reach)
	add_child(stick)
	tube(.004,.022,.011,"cb9454")
	tube(.0041,.001,.018,"95633a")
	tube(.0041,.001,.021,"efd48c")
	paper=tube(.004,.059,.0515,"f2ecd9")
	coal=tube(.00436,.003,.082,"8f4728")
	ash=tube(.004,.004,.085,"857e74")
	coal.material_override.emission_enabled=true
	coal.material_override.emission=Color("ff591c")
	if haze==null:haze=make_haze()
	for i in 48:
		var puff=MeshInstance3D.new()
		puff.mesh=haze
		puff.material_override=haze.material.duplicate()
		puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.top_level=true
		puff.hide()
		add_child(puff)
		puffs.append(puff)
	hand_mix=1.0 if available() else 0.0
	seek(12.0-(deadline-Time.get_ticks_msec())*.001)

func tube(r,length,z,color):
	var n=MeshInstance3D.new()
	var m=CylinderMesh.new()
	m.height=length
	m.top_radius=r
	m.bottom_radius=r
	m.radial_segments=16
	m.rings=1
	n.mesh=m
	n.rotation.x=-PI/2
	n.position.z=-z
	n.material_override=StandardMaterial3D.new()
	n.material_override.albedo_color=Color(color)
	stick.add_child(n)
	return n

static func make_haze():
	var tex=Image.create_empty(96,96,false,Image.FORMAT_RGBA8)
	var noise=FastNoiseLite.new()
	noise.frequency=.084
	for y in 96:
		for x in 96:
			var r=Vector2(x-48,y-48).length()/48.0
			var alpha=(1.0-smoothstep(.05,1.0,r))*(.61+.74*noise.get_noise_2d(x,y))
			tex.set_pixel(x,y,Color(1,1,1,clampf(alpha,0,1)))
	tex.generate_mipmaps()
	var q=QuadMesh.new()
	var m=StandardMaterial3D.new()
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale=true
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture=ImageTexture.create_from_image(tex)
	q.material=m
	return q

func available():
	if not is_instance_valid(free_arm) or is_instance_valid(free_arm.attached_item):return false
	if not is_instance_valid(free_arm.hand) or free_arm.hand.disabled:return false
	return not is_instance_valid(actor.grabbed_object_R if side>0 else actor.grabbed_object_L)

func _process(dt):
	if not is_instance_valid(actor) or not actor.alive or Time.get_ticks_msec()>=deadline:
		finish()
		return
	hand_mix=move_toward(hand_mix,1.0 if available() else 0.0,dt*6.0)
	seek(12.0-(deadline-Time.get_ticks_msec())*.001)

func seek(t):
	t=clampf(t,0,12)
	draw=0.0
	breath=0.0
	var lift=0.0
	for start in DRAGS:
		var u=t-start
		draw+=smoothstep(0,.38,u)*(1-smoothstep(.76,1.22,u))
		breath+=smoothstep(1.07,1.35,u)*(1-smoothstep(1.73,2.13,u))
		lift+=smoothstep(-.83,-.06,u)*(1-smoothstep(.77,1.55,u))
	taking=t<1.13
	var lip=Vector3(side*.012,-.042,-.044)
	var rest=Vector3(side*.162,-.216,-.232)
	var start_pos=Vector3(-side*.145,-.31,-.28)
	if is_instance_valid(origin_arm) and is_instance_valid(origin_arm.hand):
		var hand=to_local(origin_arm.hand.global_position)
		if hand.z<-.08 and hand.length()<.81:start_pos=hand+Vector3(0,.042,0)
	var end=smoothstep(10.98,11.58,t)
	var grip=lerpf(1.0,lift,hand_mix)
	stick.position=start_pos.lerp(rest.lerp(lip,grip),smoothstep(.23,1.13,t))
	stick.position.y+=.012*sin(t*4.08)*(1-grip)-end*.19
	stick.position.x+=end*.09*side
	stick.rotation=Vector3(lerpf(.92,-.18,grip)-.08*sin(t*4.2)-end*2.9,-side*(.77-.54*grip),0)
	stick.visible=t>.21 and t<11.59
	var length=lerpf(.059,.018,t/12.0)
	paper.scale.y=length/.059
	paper.position.z=-.022-length*.5
	coal.position.z=-.0235-length
	ash.position.z=coal.position.z-.0035
	ash.scale.y=.55+fmod(t,3.62)*.28
	coal.material_override.emission_energy_multiplier=smoothstep(1.09,1.37,t)*(.58+draw*3.9)
	var target=stick.to_global(Vector3(0,0,-.024))
	for m in holders:
		if not is_instance_valid(m):continue
		m.grip=target
		m.goal=target+global_basis*Vector3(.101*side,-.095,-.008)
		m.pole=to_global(Vector3(side*.36,-.57,-.26))
		m.influence=hand_mix*smoothstep(0,.37,t)*(1-smoothstep(11.16,11.64,t))
	var tick=int(t*20)
	if tick!=last_tick and t>1.27 and t<11.48:
		last_tick=tick
		var p=puffs[tick%puffs.size()]
		var exhale=breath>.02
		p.set_meta("born",t)
		p.set_meta("strength",breath if exhale else .42)
		p.set_meta("source",to_global(lip) if exhale else coal.global_position)
		p.set_meta("jet",global_basis*Vector3(-.22*side,-.10,-1.47) if exhale else Vector3.ZERO)
		p.show()
	for p in puffs:
		if not p.visible:continue
		var born=p.get_meta("born")
		var age=t-born
		if age<0 or age>=2.34:
			p.hide()
			continue
		var jet=p.get_meta("jet")
		var exhale=not jet.is_zero_approx()
		# A deliberately outsized, rolling plume. Keep the centre readable
		# from the smoker's camera and avoid stacking opaque sprites up close.
		var swirl=Vector3(sin(6*age+born*11),.63*cos(4*age+born*15),cos(5*age+born*9))
		var drift=Vector3.UP*(.20*age+.19*age*age)+swirl*.255*minf(1.35,age)
		var radius=.06+.24*age
		if exhale:
			radius=.083+1.91*(1.-exp(-1.32*age))
			drift+=Vector3.UP*.18*age
		else:drift*=.62
		var point=p.get_meta("source")+jet*(1-exp(-1.79*age))+drift
		p.global_transform=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*radius),point)
		var fade=smoothstep(.02,.15,age)*(1-smoothstep(.43,2.34,age))*(1-smoothstep(11.38,12,t))
		var cam=get_viewport().get_camera_3d()
		if cam:
			fade*=smoothstep(.10,.51,cam.global_position.distance_to(point))
			if cam.global_position.distance_to(global_position)<.38:fade*=.25
		p.material_override.albedo_color=Color(.843,.873,.90,(.55 if exhale else .35)*fade*p.get_meta("strength"))

func _exit_tree():
	for m in holders:
		if is_instance_valid(m):
			m.active=false
			m.queue_free()
	holders.clear()

func finish():
	hide()
	set_process(false)
	for m in holders:
		if is_instance_valid(m):m.active=false
	queue_free()
