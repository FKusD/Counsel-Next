extends RefCounted
# Local display only. Keep the original rigid bodies, glass, door points and paths.
const V=preload("res://mods/Counsel/vehicle_models.gd")
const P=preload("res://mods/Counsel/model_parts.gd")
const RUBBER=Color("202329")
const CAST=Color("696e69")
const LIGHT=Color("b8bbae")
const OIL=Color("323936")
const RED=Color("aa4836")
const UP=Basis(Vector3.RIGHT,-PI/2)
var panels=[]
var engine
var luggage
var van=false
var open_front=false
var open_rear=false

func hinge(car,node,front,pivot,axis,angle):
	var local=car.global_transform.affine_inverse()*node.global_transform
	var turn=Basis(axis,angle)
	var target=Transform3D(turn,pivot-turn*pivot)*local
	panels.append([node,front,node.transform,node.transform*local.affine_inverse()*target])

func install(car,is_van):
	van=is_van
	if van:
		for side in [-1,1]:
			var door=car.get_node("RearDoor"+str(side))
			hinge(car,door,false,Vector3(side*.631,1.,1.824),Vector3.UP,side*1.41)
		hinge(car,car.get_node("ServiceHood"),true,Vector3(0,.944,-1.25),Vector3.RIGHT,1.14)
	else:
		var hood=car.find_child("vaz_2106_hood",true,false)
		var trunk=car.find_child("vaz_2106_trunk",true,false)
		if hood and trunk:
			# The 2106 bonnet is front-hinged.
			hinge(car,hood,true,Vector3(0,.654,-1.494),Vector3.RIGHT,-1.16)
			hinge(car,trunk,false,Vector3(0,.721,1.026),Vector3.RIGHT,-1.19)
		else:
			var lid=V.attach(car,V.panel(false),"FallbackHood")
			var cover=V.attach(car,V.panel(true),"FallbackBoot")
			hinge(car,lid,true,Vector3(0,.679,-1.50),Vector3.RIGHT,-1.16)
			hinge(car,cover,false,Vector3(0,.743,1.05),Vector3.RIGHT,-1.19)
	engine=V.attach(car,engine_bay(),"EngineBay")
	engine.position=Vector3(0,.94,-1.51) if van else Vector3(0,.656,-1.137)
	if van:engine.scale=Vector3(1.05,.81,.71)
	luggage=V.attach(car,cargo_bay(),"CargoBay")
	luggage.position=Vector3(0,1.014,1.798) if van else Vector3(0,.652,1.277)
	engine.hide()
	luggage.hide()

func sync(front,rear):
	if open_front==front and open_rear==rear:return
	open_front=front
	open_rear=rear
	for p in panels:
		if is_instance_valid(p[0]):p[0].transform=p[3] if (front if p[1] else rear) else p[2]
	engine.visible=front
	luggage.visible=rear

func dispose():
	for p in panels:
		if is_instance_valid(p[0]):p[0].transform=p[2]
	for n in [engine,luggage]:
		if is_instance_valid(n):n.queue_free()
	for p in panels:
		if is_instance_valid(p[0]) and str(p[0].name).begins_with("Fallback"):p[0].queue_free()
	panels.clear()

static func engine_bay():
	var m=P.new()
	m.block(Vector3.ZERO,Vector3(1032,32,678),RUBBER)
	for x in [-1,1]:
		m.block(Vector3(x*493,27,0),Vector3(34,66,672),CAST,5)
		m.disc(Vector3(x*392,30,128),76,34,OIL,UP)
		m.disc(Vector3(x*392,50,128),30,12,LIGHT,UP)
	m.block(Vector3(-62,45,38),Vector3(322,75,438),CAST,19)
	m.block(Vector3(-85,91,36),Vector3(145,52,401),LIGHT,12)
	for x in [-124,-87,-50]:m.block(Vector3(x,118,36),Vector3(8,5,367),CAST)
	for z in [-100,-20,60,140]:
		m.block(Vector3(-223,72,z),Vector3(144,54,51),Color("815039"),14)
	m.disc(Vector3(81,121,55),135,60,OIL,UP,16)
	m.disc(Vector3(81,157,55),125,12,CAST,UP,16)
	m.disc(Vector3(81,166,55),22,12,LIGHT,UP)
	m.block(Vector3(272,107,55),Vector3(147,50,74),OIL,9)
	m.block(Vector3(351,76,-150),Vector3(192,111,205),OIL,8)
	m.block(Vector3(351,136,-150),Vector3(197,15,211),RUBBER)
	for x in [287,416]:m.disc(Vector3(x,150,-219),18,19,RED if x==287 else LIGHT,UP)
	for z in [-164,-124,-84]:m.block(Vector3(351,147,z),Vector3(88,8,17),Color("c49b4d"))
	m.block(Vector3(0,46,-288),Vector3(466,61,72),CAST,8)
	for i in 16:m.block(Vector3(i*28-210,78,-288),Vector3(13,7,67),RUBBER)
	m.block(Vector3(-371,69,-143),Vector3(138,102,134),Color("c8bf9a"),14)
	m.disc(Vector3(-371,126,-143),33,21,RED,UP)
	return m.finish()

func cargo_bay():
	var m=P.new()
	if van:
		m.block(Vector3.ZERO,Vector3(1270,1018,16),RUBBER,28)
		for x in [-1,1]:
			m.block(Vector3(x*568,0,18),Vector3(87,972,23),CAST,10)
			for i in 4:m.block(Vector3(x*566,260-i*160,32),Vector3(55,40,9),OIL)
			m.block(Vector3(x*472,-226,31),Vector3(114,380,39),OIL,8)
		for i in 6:m.block(Vector3(0,354-i*113,11),Vector3(800,18,8),Color("353d42"))
		m.block(Vector3(0,-451,55),Vector3(1236,65,123),CAST,12)
		for i in 11:m.block(Vector3(i*94-470,-430,119),Vector3(35,21,9),RUBBER)
	else:
		m.block(Vector3.ZERO,Vector3(1073,25,472),RUBBER)
		for i in 9:m.block(Vector3(i*110-440,18,0),Vector3(22,16,437),OIL)
		m.disc(Vector3(-240,44,-7),202,61,Color("282a2b"),UP,18)
		m.disc(Vector3(-240,77,-7),127,10,CAST,UP,14)
		m.disc(Vector3(-240,84,-7),71,10,RUBBER,UP)
		for i in 5:
			var a=i*TAU/5
			m.disc(Vector3(-240+cos(a)*99,84,-7+sin(a)*99),16,6,OIL,UP)
		m.block(Vector3(238,49,-100),Vector3(376,77,153),Color("824437"),9)
		m.block(Vector3(238,93,-100),Vector3(385,14,161),RED)
		m.block(Vector3(238,109,-100),Vector3(117,19,24),RUBBER)
		for x in [123,353]:m.block(Vector3(x,80,-21),Vector3(28,39,12),LIGHT)
	return m.finish()
