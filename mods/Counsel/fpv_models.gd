extends MeshInstance3D
# Decorative meshes only. Motion owns the collision, pose, controls and camera.
# Millimetres in the model tables, metres in the resulting ArrayMesh.
const UP_FACE=Basis(Vector3.RIGHT,-PI/2)
const INK=Color("191d1f")
const RUBBER=Color("272c2c")
const BODY=Color("404848")
const STEEL=Color("85928d")
const OLIVE=Color("626a58")
const AMBER=Color("d89b49")
const COPPER=Color("af653d")
const MOTORS=[Vector3(-140,35,-140),Vector3(140,35,-140),Vector3(140,35,140),Vector3(-140,35,140)]
static var radio_mesh:ArrayMesh
static var frame_mesh:ArrayMesh
static var rotor_mesh:ArrayMesh
var rotors:MultiMesh
var angle:=0.0

const Parts=preload("res://mods/Counsel/model_parts.gd")

static func controller(n):
	if radio_mesh==null:radio_mesh=make_radio()
	var handset=MeshInstance3D.new()
	handset.name="FPVController"
	handset.mesh=radio_mesh
	n.add_child(handset)
	return handset

static func make_radio():
	var m=Parts.new()
	# Moulded case, split line and replaceable rear battery cover.
	m.block(Vector3(0,0,-8),Vector3(156,80,27),RUBBER,10)
	m.block(Vector3(0,0,6),Vector3(158,82,3),INK,10)
	m.block(Vector3(0,0,14),Vector3(154,79,13),BODY,9)
	m.block(Vector3(0,-8,-22),Vector3(76,45,2),BODY,4)
	for i in 4:m.block(Vector3(0,-18+i*4,-23.5),Vector3(32,1.8,1.3),INK)
	# Recessed display and a printed segmented signal meter.
	m.block(Vector3(0,0,21),Vector3(54,40,4),INK,3)
	m.block(Vector3(0,0,23),Vector3(46,32,1),Color("8ca58c"))
	var lcd=Color("304639")
	for i in 5:m.block(Vector3(-17+i*4,-9+i,24),Vector3(2.5,4+i*2,1.2),lcd)
	m.block(Vector3(13,9,24),Vector3(12,6,1),lcd)
	m.block(Vector3(19,9,24),Vector3(2,2,1.2),lcd)
	m.block(Vector3(0,28,21),Vector3(42,3,2),AMBER)
	for side in [-1,1]:
		var x=side*51.
		# Short aerials with boots, metal gimbal stems and rubber thumb pads.
		m.disc(Vector3(side*58,44,0),7,13,INK,UP_FACE)
		m.disc(Vector3(side*58,78,0),4.4,64,RUBBER,UP_FACE)
		m.disc(Vector3(side*58,54,0),4.8,4,STEEL,UP_FACE)
		m.disc(Vector3(x,0,21),20,3,STEEL)
		m.disc(Vector3(x,0,23),17,3,INK)
		m.disc(Vector3(x,0,26),10,4,RUBBER)
		m.disc(Vector3(x,0,31),3.7,8,STEEL)
		m.disc(Vector3(x,0,36),8,5,INK)
		m.disc(Vector3(x,0,38.5),5,1,BODY)
		m.block(Vector3(x,28,22),Vector3(14,7,5),INK)
		m.block(Vector3(x-3*side,28,26),Vector3(5,6,5),AMBER)
		for k in 3:m.block(Vector3(x,-26-4*k,21),Vector3(25,2,2),RUBBER)
		for k in 2:m.block(Vector3(side*(7+12*k),-28,22),Vector3(8,6,5),STEEL)
	return m.finish()

static func make_frame():
	var m=Parts.new()
	for i in [-1,1]:
		var slant=Basis(Vector3.UP,i*PI*.25)
		m.block(Vector3.ZERO,Vector3(415,18,29),RUBBER,5,slant)
		m.block(Vector3(0,10,0),Vector3(392,4,12),BODY,0,slant)
	for motor in MOTORS:
		var p=Vector3(motor.x,0,motor.z)
		m.disc(p,20,20,INK,UP_FACE)
		m.disc(p+Vector3.UP*15,16,12,COPPER,UP_FACE)
		m.disc(p+Vector3.UP*24,18,9,BODY,UP_FACE)
		m.disc(p+Vector3.UP*29,12,4,AMBER if p.z<0 else STEEL,UP_FACE)
		m.disc(p+Vector3.UP*35,5,12,STEEL,UP_FACE)
	# Bottom plate, avionics, fabric retainers and removable olive pack.
	m.block(Vector3(0,-17,0),Vector3(140,219,16),INK,24,UP_FACE)
	m.block(Vector3.ZERO,Vector3(116,204,36),BODY,19,UP_FACE)
	m.block(Vector3(0,15,0),Vector3(129,213,7),RUBBER,22,UP_FACE)
	m.block(Vector3(0,28,3),Vector3(82,153,19),OLIVE,7,UP_FACE)
	for side in [-1,1]:
		m.block(Vector3(0,26,3+side*45),Vector3(86,15,28),INK,2,UP_FACE)
		m.block(Vector3(0,40,3+side*45),Vector3(12,3,17),STEEL)
		m.block(Vector3(side*50,-31,0),Vector3(12,14,144),RUBBER,3)
		m.block(Vector3(side*52,0,-102),Vector3(15,9,5),Color("b93826" if side<0 else "8bad52"))
		m.block(Vector3(side*33,0,-96),Vector3(10,55,33),INK,4)
		for j in 5:m.block(Vector3(side*59,0,-28+j*14),Vector3(4,17,7),INK)
	# Lens faces -Z. The stock FPV viewpoint remains ahead of it at -136 mm.
	m.block(Vector3(0,0,-97),Vector3(56,51,29),STEEL,8)
	m.disc(Vector3(0,0,-114),22,10,INK)
	m.disc(Vector3(0,0,-120),15,4,Color("346a75"))
	m.block(Vector3(4,6,-123),Vector3(9,4,2),Color("aeced1"))
	m.block(Vector3(0,0,105),Vector3(66,22,12),INK,5)
	m.block(Vector3(0,0,112),Vector3(40,8,4),COPPER)
	return m.finish()

static func make_rotor():
	var m=Parts.new()
	for side in [-1,1]:
		var axis=Basis(Vector3.UP,PI if side<0 else 0.)*UP_FACE
		m.prism(Vector3.ZERO,[Vector2(0,-4),Vector2(41,-6),Vector2(48,-4),
			Vector2(48,6),Vector2(34,8),Vector2(0,4)],3,STEEL,axis)
		m.prism(Vector3.ZERO,[Vector2(48,-4),Vector2(55,-1),Vector2(55,5),Vector2(48,6)],3,AMBER,axis)
	m.disc(Vector3.ZERO,8,8,INK,UP_FACE)
	return m.finish()

func _init():
	if frame_mesh==null:frame_mesh=make_frame()
	if rotor_mesh==null:rotor_mesh=make_rotor()
	mesh=frame_mesh
	rotors=MultiMesh.new()
	rotors.transform_format=MultiMesh.TRANSFORM_3D
	rotors.mesh=rotor_mesh
	rotors.instance_count=MOTORS.size()
	rotors.custom_aabb=AABB(Vector3(-.2,.03,-.2),Vector3(.4,.01,.4))
	var blades=MultiMeshInstance3D.new()
	blades.name="Propellers"
	blades.multimesh=rotors
	blades.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blades)
	_process(0.)

func _process(delta):
	angle=fmod(angle+delta*73.,TAU)
	for i in MOTORS.size():
		var yaw=angle if i%2==0 else PI*.5-angle
		rotors.set_instance_transform(i,Transform3D(Basis(Vector3.UP,yaw),MOTORS[i]*.001))
