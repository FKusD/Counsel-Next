extends MeshInstance3D
# The root holds switchable window backings only. Local surfaces share materials
# but have independent light lists and culling bounds on the GL renderer.
@export var native:Array[Material]
var enabled_culling=false
var damp=[]
var variants={}
var street_life

func rain_finish(state):
	street_life.rain=state>=2
	# Copy only the outdoor surfaces shared by this level. The resource on
	# disk and the basement and workshop materials are never altered.
	for entry in damp:
		var layer=entry[2]
		var key=Vector2i(state,layer)
		if state<=0:
			entry[0].set_surface_override_material(entry[1],null)
			continue
		if not variants.has(key):
			var m=entry[0].mesh.surface_get_material(entry[1]).duplicate()
			var strength=[0.,.19,.73,.91][state]
			m.roughness=lerpf(m.roughness,.125,strength)
			m.normal_scale*=1.-.54*strength
			m.metallic_specular=lerpf(m.metallic_specular,.73,strength)
			m.albedo_color=Color.WHITE.darkened(.36*strength)
			variants[key]=m
		entry[0].set_surface_override_material(entry[1],variants[key])


func _exit_tree():
	if enabled_culling and is_instance_valid(get_viewport()):
		get_viewport().use_occlusion_culling=false

func _ready():
	fittings()
	var rooms=load("res://mods/Counsel/yard/offices.res")
	for key in ["Reception","Meeting","Housing","Archive","GarageInk"]:
		var office=MeshInstance3D.new()
		office.name=key
		office.mesh=rooms.get_meta(key)
		office.visibility_range_end=45.
		office.visibility_range_end_margin=4.
		office.cast_shadow=SHADOW_CASTING_SETTING_OFF
		add_child(office)
	assemble_bay()
	window_boxes()
	var view=get_viewport()
	if not view.use_occlusion_culling and not OS.has_environment("COURT_NO_CULL"):
		view.use_occlusion_culling=true
		enabled_culling=true
	cast_shadow=SHADOW_CASTING_SETTING_OFF
	var proxy=MeshInstance3D.new()
	proxy.name="ShadowHull"
	proxy.mesh=mesh.get_meta("shadow_proxy")
	proxy.cast_shadow=SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(proxy)
	street_life=preload("res://mods/Counsel/yard/life.gd").new()
	street_life.name="StreetLife"
	add_child(street_life,false,Node.INTERNAL_MODE_BACK)
	for part in mesh.get_meta("zones"):
		var section=MeshInstance3D.new()
		section.mesh=part
		section.cast_shadow=SHADOW_CASTING_SETTING_OFF
		section.name=part.resource_name
		if part.has_meta("detail_range"):
			section.visibility_range_end=part.get_meta("detail_range")
			section.visibility_range_end_margin=1.5
		for i in part.get_surface_count():
			var layer=int(part.surface_get_name(i))
			if layer in [11,34] or (layer in [29,30] and part.get_aabb().get_center().z>17.):
				damp.append([section,i,layer])
			if layer>=1 and layer<=native.size():
				section.set_surface_override_material(i,native[layer-1])
		add_child(section)
		if part.has_meta("resident"):street_life.bind(section,part.get_meta("resident"))

# Shared, noninteractive flower boxes. One instanced draw per facade segment.
func window_boxes():
	var parent=get_node("../WindowBoxes")
	var unit=SurfaceTool.new()
	unit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a=Vector3(.452,0,.094)
	var b=Vector3(.489,.157,.122)
	for sign_x in [-1,1]:
		var lo=a*Vector3(sign_x,1,1)
		var hi=b*Vector3(sign_x,1,1)
		var other=Vector3(1,1,-1)
		face(unit,lo,hi,hi*other,lo*other,"75452d")
	for sign_z in [-1,1]:
		var lo=a*Vector3(1,1,sign_z)
		var hi=b*Vector3(1,1,sign_z)
		var other=Vector3(-1,1,1)
		face(unit,lo,hi,hi*other,lo*other,"994c31")
		var rim=hi-Vector3.UP*.021
		face(unit,rim,hi,hi*other,rim*other,"db9162")
	face(unit,b,b*Vector3(-1,1,1),b*Vector3(-1,1,-1),b*Vector3(1,1,-1),"3b2b1c")
	var rng=RandomNumberGenerator.new()
	rng.seed=1993
	for i in 15:
		var root=Vector3(rng.randf_range(-.418,.418),.149,rng.randf_range(-.054,.054))
		var p=root+Vector3(rng.randf_range(-.133,.133),rng.randf_range(.15,.34),rng.randf_range(-.163,.169))
		var mid=root.lerp(p,.65)
		face(unit,root,mid+Vector3.LEFT*.108,p,mid+Vector3.RIGHT*.103,"6c8335" if i%2 else "475f23")
		if i%2:
			var u=Vector3.RIGHT*.055
			var v=Vector3.UP*.05
			face(unit,p-u,p+v,p+u,p-v,"e85943" if i%3 else "ffdba9")
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	unit.set_material(mat)
	unit.generate_normals()
	unit.index()
	var shared=unit.commit()
	for bays in [
		[Vector3(-11.344,4.27,17.245),Vector3(-8.327,4.27,17.245),Vector3(-8.327,7.52,17.245)],
		[Vector3(-5.306,4.27,7.755),Vector3(-5.306,7.52,7.755),Vector3(-11.344,7.52,7.755)],
		[Vector3(-6.333,4.27,-17.752),Vector3(.333,4.27,-17.752),Vector3(-3,7.52,-17.752)],
		[Vector3(8.13,7.905,7.737),Vector3(11.4,7.905,7.737),Vector3(17.06,10.77,7.755)]
	]:
		var batch=MultiMeshInstance3D.new()
		batch.multimesh=MultiMesh.new()
		batch.multimesh.transform_format=MultiMesh.TRANSFORM_3D
		batch.multimesh.mesh=shared
		batch.multimesh.instance_count=bays.size()
		for j in bays.size():
			batch.multimesh.set_instance_transform(j,Transform3D(Basis.IDENTITY,bays[j]))
		batch.visibility_range_end=34
		batch.visibility_range_end_margin=2.
		batch.cast_shadow=SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch)

func face(st,a,b,c,d,colour):
	st.set_color(Color(colour))
	for p in [a,b,c,a,c,d]:st.add_vertex(p)

# Shared, local-only meshes. No additional damage, inventory or network nodes.
func fittings():
	var group=get_node("../Fittings")
	var models=mesh.get_meta("props")
	var pieces=[
		["painted_wooden_stool",Vector3(7.938,7.057,14.31),-83.,.958],
		["wooden_bookshelf_worn",Vector3(12.528,7.042,10.05),-90.,1.],
		["mid_century_lounge_chair",Vector3(11.45,7.042,15.46),-129.,1.04],
		["Sofa_01",Vector3(21.18,7.045,14.12),-90.,1.22],
		["painted_wooden_chair_01",Vector3(14.03,7.045,14.57),36.,1.],
		["vintage_day_bed",Vector3(21.29,7.042,9.78),-90.,1.17],
		["painted_wooden_stool",Vector3(19.21,7.042,10.42),9.,1.],
		["painted_wooden_stool",Vector3(-22.04,3.462,10.37),21.,1.],
		["painted_wooden_shelves",Vector3(-27.69,3.462,9.25),90.,1.43],
		["wooden_bookshelf_worn",Vector3(-26.48,3.462,12.99),0.,1.],
		["vintage_day_bed",Vector3(-20.94,3.462,14.73),-90.,1.13],
		["mid_century_lounge_chair",Vector3(-26.57,3.462,15.21),141.,1.],
		["painted_wooden_chair_01",Vector3(-25.78,3.462,9.023),-21.,1.],
		["wall_clock",Vector3(17.224,5.817,11.316),180.,1.43],
		["Television_01",Vector3(17.775,4.283,12.887),0.,1.053],
		["Sofa_01",Vector3(12.948,3.465,9.977),-90.,1.222],
		["pot_enamel_01",Vector3(-36.753,4.323,-4.238),12.,1.],
		["vintage_electric_kettle",Vector3(-35.164,4.323,-4.439),-53.,1.],
		["Television_01",Vector3(-35.224,4.104,2.476),-39.,.98],
		["painted_wooden_chair_01",Vector3(-38.626,3.465,.629),137.,1.],
		["mid_century_lounge_chair",Vector3(-38.724,3.465,8.984),24.,1.02],
		["painted_wooden_shelves",Vector3(-38.911,3.466,11.672),-7.,1.2],
		["pot_enamel_01",Vector3(19.405,4.441,10.81),-14.,1.057],
		["vintage_electric_kettle",Vector3(20.306,4.414,10.827),166.,1.]]
	for x in [2.,3.9]:
		for u in [x-.227,x+.227]:
			pieces.append(["gauge",Vector3(u,-1.709,11.399),0.,1.])
	for e in pieces:
		var obj=MeshInstance3D.new()
		obj.name=e[0]+str(group.get_child_count())
		obj.mesh=models[e[0]]
		obj.position=e[1]
		obj.rotation_degrees.y=e[2]
		obj.scale=Vector3.ONE*e[3]
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obj.visibility_range_end=26. if e[0] in ["Television_01","Sofa_01","vintage_day_bed","wooden_bookshelf_worn","mid_century_lounge_chair"] else 16.
		obj.visibility_range_end_margin=1.
		group.add_child(obj)

# Blender origins stay in map coordinates. Each pivot owns both the visual
# and the blocking shape. This also keeps the entrance locked in setup.
var bay_parts=[]
var state_bay=-1
var current_car=-1
var hulls=[]
var fleet_mesh={}
var broken_hatch=false
func wagon_plate(model,front):
	var plate=MeshInstance3D.new()
	plate.mesh=BoxMesh.new()
	plate.mesh.size=Vector3(.451,.109,.014)
	plate.material_override=StandardMaterial3D.new()
	plate.material_override.albedo_color=Color("ddd8c4")
	plate.position=Vector3(0,.48,-4.854) if front else Vector3(0,.713,-9.495)
	if not front:plate.rotation.y=PI
	model.add_child(plate)
	var tag=Label3D.new()
	tag.text="Р 843 ВС | 78"
	tag.font_size=54
	tag.pixel_size=.00127
	tag.outline_size=0
	tag.modulate=Color("171812")
	tag.shaded=true
	tag.position.z=.009
	plate.add_child(tag)

func add_fleet(parts):
	var lib=load("res://mods/Counsel/yard/fleet.res")
	for key in ["body38","lid38","body850","lid850","glass850","shards850","cargo","workshop"]:
		var pivot=Node3D.new()
		pivot.name=key
		parts.add_child(pivot)
		var model=MeshInstance3D.new()
		model.mesh=lib.get_meta(key)
		pivot.add_child(model)
		pivot.position.x=15.75
		if key=="lid38":model.position=-Vector3(0,1.035,-8.762)
		if key=="lid850":model.position=-Vector3(0,1.419,-9.21)
		if key=="cargo":
			model.scale=Vector3.ONE*.899
			model.rotation.y=-PI/2
			model.position=Vector3(-.093,1.001,-9.488)
		if key in ["glass850","shards850"]:
			pivot.reparent(fleet_mesh.lid850.get_child(0),false)
			pivot.position=Vector3.ZERO
		if key in ["body850","lid850"]:wagon_plate(model,key=="body850")
		if key=="workshop":model.visibility_range_end=31.
		if key.begins_with("lid"):pivot.position-=model.position
		fleet_mesh[key]=pivot
	for child in parts.get_parent().get_children():
		if not child is CollisionShape3D or not child.shape is BoxShape3D:continue
		if not child.position.is_equal_approx(Vector3(15.75,.502,-6.947)) and not child.position.is_equal_approx(Vector3(15.75,1.216,-6.997)):continue
		child.shape=child.shape.duplicate()
		hulls.append([child,child.position,child.shape.size])
	# Shelving along the walls leaves both routes to the hatch clear.
	for s in [-1,1]:
		for spec in [[2.262,-7.87 if s<0 else -6.14,.402,1.91,2.51],[2.312,-10.837 if s<0 else -4.159,.24,1.987,.624]]:
			var col=CollisionShape3D.new()
			col.shape=BoxShape3D.new()
			col.shape.size=Vector3(spec[2],spec[3],spec[4])
			col.position=Vector3(15.75+s*spec[0],spec[3]/2,spec[1])
			parts.get_parent().add_child(col)

func resize_hull(car):
	for entry in hulls:
		var col=entry[0]
		var low=entry[1].y<1
		col.position=entry[1]
		col.shape.size=entry[2]
		if car==4:
			col.position=Vector3(15.75,.466 if low else 1.155,-7.21 if low else -7.70)
			col.shape.size=Vector3(1.745,.9,4.66) if low else Vector3(1.593,.49,2.88)
		elif car==3:
			col.position.z=-7.0
			col.shape.size=Vector3(1.823,.973,5.10) if low else Vector3(1.529,.428,2.704)
var motion_bay
var hinge_bay
func assemble_bay():
	var parts=Node3D.new()
	parts.name="Bay"
	get_node("../Walls").add_child(parts)
	var pivots=[Vector3(13.71,0,-3.56),Vector3(17.79,0,-3.56),Vector3(15.75,1.083,-8.501),Vector3.ZERO,Vector3(-37.997,3.847,4.89)]
	pivots.append_array([Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])
	pivots.append_array([Vector3.ZERO,Vector3(15.75,1.148,-8.738)])
	for i in pivots.size():
		var pivot=StaticBody3D.new() if i<2 else Node3D.new()
		pivot.position=pivots[i]
		parts.add_child(pivot)
		bay_parts.append(pivot)
		var visual=MeshInstance3D.new()
		visual.mesh=mesh.get_meta("garage_piece_"+str(i))
		visual.position=-pivots[i]
		pivot.add_child(visual)
		if i<2:
			var shape=CollisionShape3D.new()
			shape.shape=BoxShape3D.new()
			shape.shape.size=Vector3(2.04,2.411,.125)
			shape.position=Vector3(1.02 if i==0 else -1.02,1.21,0)
			pivot.add_child(shape)
	add_fleet(parts)
	hinge_bay=AudioStreamPlayer3D.new()
	hinge_bay.stream=mesh.get_meta("sounds").hinge
	hinge_bay.max_distance=16.
	hinge_bay.volume_db=-6
	parts.add_child(hinge_bay)
	bay(0,false)

func place_bar(p):
	bay_parts[4].position=Vector3(-37.997,3.847,4.89) if p==null else p
	bay_parts[4].rotation.z=0. if p==null else -PI/2.

func contents(car,loot,step):
	bay_parts[2].visible=car<2
	bay_parts[9].visible=car<2
	for key in ["body38","lid38"]:fleet_mesh[key].visible=car==3
	for key in ["body850","lid850"]:fleet_mesh[key].visible=car==4
	fleet_mesh.cargo.visible=car==4 and loot==4 and step in [2,3]
	fleet_mesh.shards850.visible=car==4 and loot==4
	fleet_mesh.glass850.visible=car==4 and loot!=4
	bay_parts[10].visible=car==2
	bay_parts[11].visible=car==2
	for i in [3,7,8]:
		bay_parts[i].position=Vector3(0,0,.099) if car==2 else Vector3(0,.356,.061)
		if car==3:bay_parts[i].position=Vector3(0,.113,.151)
		if car==4:bay_parts[i].position=Vector3(0,.024,.272)
	bay_parts[5].visible=car==0
	bay_parts[6].visible=car==1
	bay_parts[3].visible=loot==3 and step==3
	bay_parts[7].visible=loot==1 and step==3
	bay_parts[8].visible=loot==2 and step==3

func bay(step,animate=true,car=0,loot=3):
	contents(car,loot,step)
	var broken=car==4 and loot==4
	if step==state_bay and current_car==car and broken==broken_hatch:return
	broken_hatch=broken
	if current_car!=car:
		resize_hull(car)
		current_car=car
	var old=state_bay
	state_bay=step
	bay_parts[4].visible=step==0
	var gate=-1.54 if step>=2 else 0.
	var lid=1.24 if step>=3 else 0.
	var cloud_lid=1.56 if step>=3 else 0.
	if motion_bay and motion_bay.is_valid():motion_bay.kill()
	if animate and old>=0 and step>old and step in [2,3]:
		hinge_bay.position=Vector3(15.75,1,-3.56 if step==2 else -9.43)
		hinge_bay.pitch_scale=.72 if step==2 else 1.21
		if step==2 or not broken:hinge_bay.play()
		motion_bay=create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		motion_bay.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		motion_bay.tween_property(bay_parts[0],"rotation:y",gate,.74 if step==2 else .01)
		motion_bay.tween_property(bay_parts[1],"rotation:y",-gate,.83 if step==2 else .01)
		motion_bay.tween_property(bay_parts[2],"rotation:x",lid,.55)
		motion_bay.tween_property(fleet_mesh.lid38,"rotation:x",lid,.55)
		motion_bay.tween_property(fleet_mesh.lid850,"rotation:x",2.52 if step>=3 and not broken else 0.,.56)
		motion_bay.tween_property(bay_parts[11],"rotation:x",cloud_lid,.55)
	else:
		bay_parts[0].rotation.y=gate
		bay_parts[1].rotation.y=-gate
		bay_parts[2].rotation.x=lid
		bay_parts[11].rotation.x=cloud_lid
		fleet_mesh.lid38.rotation.x=lid
		fleet_mesh.lid850.rotation.x=2.52 if step>=3 and not broken else 0.
