extends RefCounted
# Local artwork only. +Y up, -Z forward. All dimensions below in millimetres.
const Parts=preload("res://mods/Counsel/model_parts.gd")
const SIDE=Basis(Vector3.UP,-PI/2)
const UP=Basis(Vector3.RIGHT,-PI/2)
const TRIM=Color("20272b")
const TIRE=Color("1c2021")
const IRON=Color("485154")
const CHROME=Color("a3a99e")
const LIGHT=Color("ebdeb6")
const TURN=Color("d48230")
const STOP=Color("a13429")
const GLASS=Color("293e49")
const BLUE=Color("394f60")
const EDGE=Color("506677")
const WHITE=Color("ccd2c9")
const CREAM=Color("c2b795")
static var van_mesh:ArrayMesh
static var sedan_mesh:ArrayMesh
static var rack_mesh:ArrayMesh

static func attach(n,mesh,title):
	var shell=MeshInstance3D.new()
	shell.name=title
	shell.mesh=mesh
	n.add_child(shell)
	return shell

static func marking(n,p,yaw,caption,height,ink):
	var label=Label3D.new()
	label.position=p*.001
	label.rotation.y=yaw
	label.text=caption
	label.font_size=64
	label.pixel_size=height*.001/64
	label.outline_size=0
	label.shaded=true
	label.modulate=ink
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(label)

static func van(n):
	if van_mesh==null:van_mesh=make_van()
	var shell=attach(n,van_mesh,"ArmouredVan")
	attach(n,bonnet(),"ServiceHood")
	for side in [-1,1]:attach(n,rear_door(side),"RearDoor"+str(side))
	for side in [-1,1]:
		marking(shell,Vector3(side*782,1198,708),side*PI/2,"SMOG",258,WHITE)
		marking(shell,Vector3(0,395,side*1868),PI if side<0 else 0.,"М 017 СМ",72,TRIM)
	return shell

# The native scene retains its own glass, body and wheels. The extra rack
# attaches to the roof without changing the car or any of its physics nodes.
static func roof_height(n,pose:=Transform3D.IDENTITY):
	var h:=0.
	if n is MeshInstance3D and n.mesh!=null:h=(pose*n.get_aabb()).end.y
	for child in n.get_children():
		if child is Node3D:h=maxf(h,roof_height(child,pose*child.transform))
	return h

static func sedan(n,native:=false):
	if not native:
		if sedan_mesh==null:sedan_mesh=make_sedan()
		attach(n,sedan_mesh,"Saloon")
	if rack_mesh==null:rack_mesh=make_rack()
	var top=roof_height(n) if native else 1.137
	var rack=attach(n,rack_mesh,"RoofRack")
	rack.position=Vector3(0,top,.072)
	rack.scale.y=clampf((1.31-top)/.114,.55,1.)
	return rack

static func make_rack():
	var m=Parts.new()
	# Pressed steel gutter feet, two crossbars and varnished slats.
	for s in [-1,1]:
		for z in [-360,360]:
			m.block(Vector3(s*463,-4,z),Vector3(60,40,92),TRIM,7)
			m.block(Vector3(s*463,22,z),Vector3(31,35,62),IRON)
			m.block(Vector3(s*520,69,z),Vector3(20,73,18),CHROME)
		m.block(Vector3(0,36,s*360),Vector3(1064,22,32),IRON)
		m.block(Vector3(s*520,104,0),Vector3(20,20,1090),CHROME)
		m.block(Vector3(0,104,s*534),Vector3(1020,20,20),IRON)
		m.block(Vector3(0,54,s*524),Vector3(1060,25,24),IRON)
		for z in [-524,524]:m.block(Vector3(s*520,79,z),Vector3(20,48,20),IRON)
	for i in range(-3,4):
		m.block(Vector3(i*144,55,0),Vector3(94,16,1024),Color("856445" if i%2 else "987855"))
		for z in [-360,360]:m.disc(Vector3(i*144,64,z),8,3,CHROME,UP)
	return m.finish()

# Recess the tyres beneath a faceted wheel arch instead of passing them through
# the body's side panels. r, axle spacing and ground plane are shared by both sides.
static func chassis(m,van_body):
	var w=770 if van_body else 678
	var length=1790 if van_body else 1550
	var r=300 if van_body else 227
	var z0=1135 if van_body else 1000
	var paint=BLUE if van_body else CREAM
	var span=r+56
	var high=r*2+54
	var bottom=r-26
	m.block(Vector3(0,r*1.35,0),Vector3(w*2-420,high-r*.65,length*2-52),TRIM)
	m.block(Vector3(0,(high+bottom)*.5,0),Vector3(w*2,high-bottom,(z0-span)*2),paint)
	for s in [-1,1]:
		var end=length-z0-span
		m.block(Vector3(0,(high+bottom)*.5,s*(length-end*.5)),Vector3(w*2,high-bottom,end),paint)
		for z in [-z0,z0]:
			var p=Vector3(s*(w-70),r,z)
			m.disc(p,r,182,TIRE,SIDE,16)
			m.disc(p+Vector3(s*92,0,0),r*.69,10,TRIM,SIDE,16)
			m.disc(p+Vector3(s*99,0,0),r*.56,13,IRON if van_body else CHROME,SIDE,16)
			m.disc(p+Vector3(s*107,0,0),r*.39,8,TRIM,SIDE)
			m.disc(p+Vector3(s*116,0,0),r*.28,23,IRON if van_body else CHROME,SIDE)
			for i in 6:
				var a=i*TAU/6
				m.disc(p+Vector3(s*113,r*.46*cos(a),r*.46*sin(a)),r*.045,14,CHROME if van_body else IRON,SIDE,6)
			var corners=[Vector2(-span,bottom),Vector2(-span,r*1.56),Vector2(-r*.69,high),
				Vector2(r*.69,high),Vector2(span,r*1.56),Vector2(span,bottom)]
			for i in [1,3]:
				var a=corners[i]
				var b=corners[i+1]
				m.prism(Vector3(s*(w-100),0,z),[a,b,Vector2(a.x if i==1 else b.x,high)],200,paint,SIDE)
			for i in 5:
				var d=corners[i+1]-corners[i]
				var center=(corners[i+1]+corners[i])*.5
				m.block(Vector3(s*(w+6),center.y,z+center.x),Vector3(d.length()+14,35 if van_body else 20,46),
					TRIM if van_body else CREAM,0,SIDE*Basis(Vector3.BACK,d.angle()))
		m.block(Vector3(s*(w+4),bottom,0),Vector3(48,38,(z0-span)*2),TRIM)

static func make_van():
	var m=Parts.new()
	chassis(m,true)
	# Sloping hood, armoured cab with a raked split windscreen and rain gutter.
	m.prism(Vector3.ZERO,[Vector2(-1790,654),Vector2(1790,654),Vector2(1790,1594),
		Vector2(-1035,1594),Vector2(-1240,936),Vector2(-1790,880)],1540,BLUE,SIDE)
	m.block(Vector3(0,1607,378),Vector3(1606,2910,61),EDGE,58,UP)
	m.block(Vector3(0,1565,375),Vector3(1580,37,2900),TRIM)
	var rake=Basis(Vector3.RIGHT,.302)
	for s in [-1,1]:
		var pivot=Vector3(s*359,1240,-1153)
		m.block(pivot,Vector3(676,548,30),TRIM,28,rake)
		m.block(pivot-rake.z*16,Vector3(627,489,12),GLASS,19,rake)
		m.block(pivot+rake*Vector3(0,217,-24),Vector3(620,50,5),Color("1e303a"),0,rake)
		m.block(pivot+rake*Vector3(0,-144,-33),Vector3(502,19,21),TRIM,0,rake*Basis(Vector3.BACK,s*.13))
		m.block(pivot+rake*Vector3(-s*153,-215,-37),Vector3(13,127,24),IRON,0,rake*Basis(Vector3.BACK,-s*.44))
		m.block(Vector3(s*823,1110,-1125),Vector3(150,28,34),TRIM)
		m.block(Vector3(s*878,1206,-1125),Vector3(101,218,72),TRIM,14)
		m.block(Vector3(s*878,1209,-1086),Vector3(83,188,12),CHROME,11)
		# Side door seal, window and low-profile ports. Leave the stock handles
		# proud of the panels at Y=1010 for the separate interactive meshes.
		m.prism(Vector3(s*772,0,0),[Vector2(-1187,1060),Vector2(-373,1060),
			Vector2(-373,1517),Vector2(-1045,1517)],14,TRIM,SIDE)
		m.prism(Vector3(s*780,0,0),[Vector2(-1144,1092),Vector2(-404,1092),
			Vector2(-404,1486),Vector2(-1025,1486)],10,GLASS,SIDE)
		m.block(Vector3(s*786,1288,-950),Vector3(12,407,23),TRIM)
		m.block(Vector3(s*774,829,275),Vector3(16,111,2980),WHITE)
		m.block(Vector3(s*772,914,275),Vector3(11,26,2980),EDGE)
		m.block(Vector3(s*773,545,-10),Vector3(12,42,1500),EDGE)
		for z in [-314,1685]:
			m.block(Vector3(s*781,1104,z),Vector3(20,904,30),TRIM)
			m.block(Vector3(s*793,1104,z),Vector3(16,904,18),EDGE)
		for z in [-62,502,1066,1460]:
			m.block(Vector3(s*782,1410,z),Vector3(30,146,328),TRIM)
			m.block(Vector3(s*801,1458,z),Vector3(38,42,363),EDGE)
			m.block(Vector3(s*799,1398,z),Vector3(10,58,271),GLASS)
		for z in [-830,0,830]:
			m.block(Vector3(s*778,1010,z),Vector3(274,88,20),TRIM,7,SIDE)
		for z in [-1420,1583]:
			m.block(Vector3(s*778,739,z),Vector3(22,39,103),TURN)
		# Front cages, pair of rear doors and stacked brake lamps.
		m.block(Vector3(s*599,691,-1791),Vector3(312,219,38),TRIM,15)
		m.block(Vector3(s*569,696,-1810),Vector3(205,136,18),LIGHT,10)
		m.block(Vector3(s*710,696,-1810),Vector3(53,136,18),TURN)
		for y in [656,728]:m.block(Vector3(s*598,y,-1826),Vector3(346,16,24),IRON)
		m.block(Vector3(s*708,784,1792),Vector3(111,393,38),TRIM,13)
		for i in 3:
			m.block(Vector3(s*708,678+i*111,1814),Vector3(85,92,16),[LIGHT,STOP,TURN][i])
		m.block(Vector3(0,395,s*1810),Vector3(1610,178,96),TRIM,21)
		m.block(Vector3(0,395,s*1859),Vector3(396,99,10),WHITE)
		for x in [-575,575]:m.block(Vector3(x,395,s*1859),Vector3(115,60,14),IRON)
		# Two lamp modules on a rubber mount, no added lights.
		m.block(Vector3(s*357,1731,-646),Vector3(414,105,182),Color("3269a1") if s>0 else STOP,15)
		m.block(Vector3(s*357,1738,-646),Vector3(418,17,186),Color("5685b2") if s>0 else Color("be4836"))
		for j in 3:m.block(Vector3(s*(218+140*j),1732,-646),Vector3(12,105,189),TRIM)
	m.block(Vector3(0,1658,-646),Vector3(1198,44,244),TRIM)
	m.block(Vector3(0,671,-1798),Vector3(848,374,38),TIRE,16)
	for i in 6:m.block(Vector3(0,539+53*i,-1822),Vector3(793,23,29),EDGE)
	for x in [-414,414]:m.block(Vector3(x,660,-1838),Vector3(40,430,48),TRIM)
	return m.finish()

# Standalone preview / offline fallback only. The installed game always uses
# the original sedan scene with its breakable windows.
static func make_sedan():
	var m=Parts.new()
	chassis(m,false)
	m.prism(Vector3.ZERO,[Vector2(-1550,508),Vector2(1550,508),Vector2(1550,701),
		Vector2(1007,738),Vector2(-804,738),Vector2(-1550,656)],1356,CREAM,SIDE)
	m.prism(Vector3.ZERO,[Vector2(-804,738),Vector2(1007,738),Vector2(626,1116),
		Vector2(-489,1116)],1210,CREAM,SIDE)
	m.block(Vector3(0,1117,68),Vector3(1246,1150,40),CREAM,78,UP)
	m.block(Vector3(0,920,-661),Vector3(1154,433,24),TRIM,24,Basis(Vector3.RIGHT,.694))
	m.block(Vector3(0,928,-671),Vector3(1117,404,17),GLASS,16,Basis(Vector3.RIGHT,.694))
	m.block(Vector3(0,927,823),Vector3(1126,460,24),TRIM,26,Basis(Vector3.RIGHT,-.789))
	m.block(Vector3(0,937,833),Vector3(1087,431,15),GLASS,17,Basis(Vector3.RIGHT,-.789))
	m.block(Vector3(0,514,-1553),Vector3(1315,239,37),TRIM,13)
	for i in 6:m.block(Vector3(0,442+i*30,-1575),Vector3(580,9,10),IRON)
	for s in [-1,1]:
		m.prism(Vector3(s*608,0,0),[Vector2(-741,762),Vector2(884,762),
			Vector2(572,1083),Vector2(-466,1083)],12,TRIM,SIDE)
		m.prism(Vector3(s*616,0,0),[Vector2(-692,781),Vector2(16,781),Vector2(16,1066),
			Vector2(-455,1066)],8,GLASS,SIDE)
		m.prism(Vector3(s*616,0,0),[Vector2(69,781),Vector2(835,781),
			Vector2(564,1066),Vector2(69,1066)],8,GLASS,SIDE)
		m.block(Vector3(s*679,562,0),Vector3(16,32,3090),IRON)
		m.block(Vector3(s*677,631,-1413),Vector3(22,31,104),TURN)
		m.block(Vector3(s*668,787,-591),Vector3(153,26,37),IRON)
		m.block(Vector3(s*726,819,-593),Vector3(106,73,55),CHROME,9)
		for z in [-115,633]:m.block(Vector3(s*683,669,z),Vector3(30,35,131),CHROME)
		for x in [388,552]:
			m.disc(Vector3(s*x,528,-1576),75,25,IRON)
			m.disc(Vector3(s*x,528,-1590),62,14,LIGHT)
		m.block(Vector3(0,322,s*1562),Vector3(1395,90,90),CHROME,17)
		m.block(Vector3(0,322,s*1609),Vector3(1357,24,9),TRIM)
		m.block(Vector3(s*382,322,-1605),Vector3(59,127,45),TRIM,7)
		m.block(Vector3(s*492,518,1554),Vector3(298,149,25),TRIM,12)
		m.block(Vector3(s*442,518,1571),Vector3(174,122,15),STOP)
		m.block(Vector3(s*580,518,1571),Vector3(80,122,15),TURN)
		m.block(Vector3(0,430,s*1584),Vector3(358,90,16),WHITE)
	return m.finish()

static func rear_door(s):
	var m=Parts.new()
	m.block(Vector3(s*327,1014,1792),Vector3(639,1060,25),TRIM,22)
	m.block(Vector3(s*327,1014,1806),Vector3(605,1024,14),BLUE,16)
	m.block(Vector3(s*327,1309,1815),Vector3(476,221,22),TRIM,18)
	m.block(Vector3(s*327,1309,1830),Vector3(441,178,15),GLASS,12)
	m.block(Vector3(s*327,829,1817),Vector3(605,111,12),WHITE)
	m.block(Vector3(s*107,964,1824),Vector3(140,32,28),TRIM)
	for y in [614,1098,1439]:m.block(Vector3(s*628,y,1817),Vector3(94,57,38),IRON)
	# Interior trim, grab strap and hinges.
	m.block(Vector3(s*327,832,1771),Vector3(553,498,20),IRON,12)
	m.block(Vector3(s*327,1309,1772),Vector3(449,188,23),GLASS,10)
	for x in [-165,0,165]:m.block(Vector3(s*327+x,853,1756),Vector3(25,396,17),EDGE)
	m.block(Vector3(s*181,978,1738),Vector3(135,36,26),TRIM)
	return m.finish()

static func bonnet():
	var m=Parts.new()
	m.block(Vector3(0,912,-1514),Vector3(1110,24,515),EDGE,0,Basis(Vector3.RIGHT,-.101))
	for x in [-439,439]:m.block(Vector3(x,892,-1514),Vector3(28,32,472),IRON,4,Basis(Vector3.RIGHT,-.101))
	for i in 6:m.block(Vector3(0,927+i*5,-1570+i*47),Vector3(481,14,25),TRIM,5)
	return m.finish()

static func panel(rear):
	var m=Parts.new()
	var z=1290 if rear else -1140
	m.block(Vector3(0,742,z),Vector3(1050,38,485 if rear else 742),CREAM,12)
	for x in [-400,400]:m.block(Vector3(x,713,z),Vector3(41,32,443 if rear else 700),IRON)
	return m.finish()
