extends RefCounted
## Local decoration only. All positions are in metres. Interaction, pickups,
## power state and the watch face stay on their original nodes.
static var meshes := {}

# One cached, flat-shaded surface per prop or group of stationary props.
class Builder:
	var surface := SurfaceTool.new()

	func _init():
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Geometry is described in outward cross-product order. Godot draws clockwise.
	func tri(a:Vector3,b:Vector3,c:Vector3,tint:Color):
		surface.set_color(tint)
		surface.add_vertex(a)
		surface.add_vertex(c)
		surface.add_vertex(b)

	func quad(a,b,c,d,tint):
		tri(a,b,c,tint)
		tri(a,c,d,tint)

	func block(p:Vector3,size:Vector3,tint:Color,axes:=Basis.IDENTITY):
		var x=axes.x*size.x*.5
		var y=axes.y*size.y*.5
		var z=axes.z*size.z*.5
		quad(p-x-y+z,p+x-y+z,p+x+y+z,p-x+y+z,tint)
		quad(p+x-y-z,p-x-y-z,p-x+y-z,p+x+y-z,tint)
		quad(p+x-y+z,p+x-y-z,p+x+y-z,p+x+y+z,tint)
		quad(p-x-y-z,p-x-y+z,p-x+y+z,p-x+y-z,tint)
		quad(p-x+y+z,p+x+y+z,p+x+y-z,p-x+y-z,tint)
		quad(p-x-y-z,p+x-y-z,p+x-y+z,p-x-y+z,tint)

	func tube(start:Vector3,end:Vector3,r1:float,r2:float,tint:Color,count:=10):
		var direction=start.direction_to(end)
		var x=Vector3.RIGHT if absf(direction.x)<.95 else Vector3.UP
		var y=direction.cross(x).normalized()
		x=y.cross(direction)
		var a=x
		for i in count:
			var angle=TAU*(i+1)/count
			var b=x*cos(angle)+y*sin(angle)
			quad(start+a*r1,start+b*r1,end+b*r2,end+a*r2,tint)
			tri(start,start+b*r1,start+a*r1,tint)
			tri(end,end+a*r2,end+b*r2,tint)
			a=b

	func finish(metal:float):
		var material=StandardMaterial3D.new()
		material.vertex_color_use_as_albedo=true
		material.vertex_color_is_srgb=true
		material.metallic=metal
		material.roughness=lerpf(.88,.37,metal)
		surface.set_material(material)
		surface.generate_normals()
		surface.index()
		return surface.commit()

static func _attach(parent:Node3D,key:String,make:Callable,pos:=Vector3.ZERO,metal:=0.0):
	var node_name="CounselVisual_"+key
	var previous=parent.get_node_or_null(node_name)
	if previous:
		if not previous.is_queued_for_deletion():return previous
		parent.remove_child(previous)
	if not meshes.has(key):
		var builder=Builder.new()
		make.call(builder)
		meshes[key]=builder.finish(metal)
	var node=MeshInstance3D.new()
	node.name=node_name
	node.mesh=meshes[key]
	node.position=pos
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

static func document(n,kind:String):
	if kind not in ["file","evidence","contract"]:return
	var frame=n.get_node_or_null("ViewportFrame")
	if not frame:return
	# Keep the existing square artwork just proud of the new folded cover.
	frame.position.z=.0008
	_attach(n,kind,_book.bind(kind),Vector3(0,.06,0))

static func _book(b:Builder,kind:String):
	var paper=Color("dfd0aa")
	var brass=Color("d4ae69")
	if kind=="contract":
		# Two sheets of carbon-copy stationery and the folded brass fastener.
		b.block(Vector3(0,0,-.0018),Vector3(.108,.14,.001),Color("c4b799"),Basis(Vector3.BACK,-.04))
		b.block(Vector3(0,0,-.00035),Vector3(.11,.142,.0015),Color("e5d6b2"))
		b.block(Vector3(-.043,.061,.0011),Vector3(.014,.0013,.0013),Color("4e5048"),Basis(Vector3.BACK,.2))
		b.block(Vector3(.004,-.055,.0008),Vector3(.075,.0008,.0006),Color("93876a"))
		b.block(Vector3(0,-.062,.0008),Vector3(.09,.0006,.0006),Color("ad9e7a"))
		return
	var red=kind=="evidence"
	var cover=Color("992524") if red else Color("243d38")
	var spine=Color("65191e") if red else Color("142b29")
	var depth=.007 if red else .0096
	var width=.115 if red else .108
	b.block(Vector3(0,0,-depth),Vector3(width,.144,.0015),cover)
	b.block(Vector3(0,0,-depth*.5),Vector3(width-.005,.138,depth-.001),paper)
	b.block(Vector3(0,0,-.0003),Vector3(width,.144,.0015),cover)
	b.block(Vector3(-width*.5,0,-depth*.5),Vector3(.007,.145,depth+.003),spine)
	for i in [-1,1]:
		b.block(Vector3(-width*.5,i*.053,-depth*.5),Vector3(.0078,.003,depth+.0036),brass)
		b.block(Vector3(0,.067*i,.001),Vector3(.087,.001,.0008),brass)
	if red:
		# Case tab, binding eyelets and a cotton tie on the spine.
		b.block(Vector3(.027,.073,-.005),Vector3(.041,.011,.002),Color("9c3025"))
		b.block(Vector3(.027,.075,-.0035),Vector3(.029,.003,.001),paper)
		for y in [-.033,.033]:
			b.tube(Vector3(-.05,y,.0005),Vector3(-.05,y,.0015),.003,.003,brass,8)
		b.block(Vector3(-.05,0,.0017),Vector3(.0017,.069,.001),paper)
		b.block(Vector3(.052,-.014,.001),Vector3(.007,.027,.0012),Color("50151b"))
	else:
		# Ribbon bookmark, foil corner guards and title rule.
		b.block(Vector3(.024,-.071,-.006),Vector3(.007,.017,.001),Color("8b3022"))
		for i in [-1,1]:
			b.block(Vector3(.05,.068*i,.0009),Vector3(.008,.008,.001),brass)
		for y in [-.055,-.059]:
			b.block(Vector3(0,y,.001),Vector3(.045,.0009,.0006),brass)

static func wrist(arm,model):
	return _attach(arm,"watch_"+model.id,_watch.bind(model),Vector3(0,.083,0),.44)

static func _watch(b:Builder,model):
	var rim=Color(model.rim)
	var band=Color(model.band)
	var dark=Color("232728")
	var metal=model.id in ["director","neva"]
	var width=.031 if model.id=="diver" else .024
	b.tube(Vector3(0,-width*.5,0),Vector3(0,width*.5,0),.045,.045,band,16)
	if metal:
		for i in 16:
			var axes=Basis(Vector3.UP,TAU*i/16)
			b.block(axes.z*.045,Vector3(.015,width-.001,.002),rim,axes)
	else:
		b.block(Vector3(0,0,-.045),Vector3(.025,width+.002,.003),rim)
		b.block(Vector3(0,0,-.047),Vector3(.019,width-.004,.002),band)
	if model.id=="electron":
		b.block(Vector3(0,0,.045),Vector3(.047,.036,.014),rim)
		b.block(Vector3(0,0,.0517),Vector3(.044,.032,.0015),dark)
	else:
		var r=.024 if model.id=="diver" else .021
		b.tube(Vector3(0,0,.038),Vector3(0,0,.049),r,r,rim,16)
		b.tube(Vector3(0,0,.049),Vector3(0,0,.052),r,r-.002,dark,16)
	b.tube(Vector3(.019,0,.046),Vector3(.026,0,.046),.004,.003,rim,8)
	for side in [-1,1]:
		b.block(Vector3(.021*side,0,.039),Vector3(.008,width+.002,.006),rim)

static func panel(cabinet):
	return _attach(cabinet,"breaker",_switchbox,Vector3.ZERO,.21)

static func _switchbox(b:Builder):
	var painted=Color("72817a")
	var iron=Color("394044")
	var charcoal=Color("252a2a")
	var rim=Color("a7afa2")
	var yellow=Color("deac42")
	b.block(Vector3(0,.035,0),Vector3(.51,.07,.29),iron)
	b.block(Vector3(0,.51,0),Vector3(.26,.9,.175),iron)
	b.block(Vector3(0,.47,.091),Vector3(.215,.76,.018),Color("53615d"))
	# Two metal conduits running into the bottom of the box.
	for side in [-1,1]:
		var x=.232*side
		b.tube(Vector3(x,0,0),Vector3(x,.87,0),.024,.024,iron,8)
		b.tube(Vector3(x,.8,0),Vector3(x,.87,0),.032,.032,rim,8)
	b.block(Vector3(0,1.31,0),Vector3(.72,.89,.31),iron)
	b.block(Vector3(0,1.31,.153),Vector3(.671,.842,.027),charcoal)
	b.block(Vector3(0,1.31,.17),Vector3(.656,.826,.022),painted)
	b.block(Vector3(0,1.759,0),Vector3(.752,.022,.354),Color("55635e"))
	for y in [1.035,1.57]:
		b.tube(Vector3(-.328,y-.053,.173),Vector3(-.328,y+.053,.173),.015,.015,iron,8)
		b.tube(Vector3(.295,y,.18),Vector3(.295,y,.191),.014,.011,rim,6)
		b.block(Vector3(.295,y,.192),Vector3(.018,.003,.003),charcoal)
	b.block(Vector3(0,1.56,.183),Vector3(.401,.141,.008),rim)
	b.block(Vector3(0,1.56,.189),Vector3(.384,.126,.008),charcoal)
	# Lever is dynamic. Leave its entire existing vertical travel unobstructed.
	b.block(Vector3(0,1.23,.184),Vector3(.376,.355,.009),iron)
	b.block(Vector3(0,1.23,.19),Vector3(.14,.306,.009),charcoal)
	b.block(Vector3(.119,1.32,.19),Vector3(.013,.052,.009),rim)
	for y in [1.119,1.161]:
		b.block(Vector3(.119,y,.19),Vector3(.042,.009,.009),rim)
	for x in [.102,.136]:
		b.block(Vector3(x,1.14,.19),Vector3(.009,.039,.009),rim)
	for i in 5:
		b.block(Vector3(-.118,1.105+i*.061,.19),Vector3(.059,.026,.008),yellow,Basis(Vector3.BACK,-.37))
	for x in [-.126,.126]:
		for i in 3:
			var y=.955+i*.027
			b.block(Vector3(x,y,.182),Vector3(.19,.012,.007),charcoal)
			b.block(Vector3(x,y+.008,.188),Vector3(.197,.009,.017),painted)

static func flashlight(light):
	# A SpotLight3D points down -Z. Housing never crosses the beam origin.
	return _attach(light,"flashlight",_torch,Vector3.ZERO,.38)

static func _torch(b:Builder):
	var black=Color("181d20")
	var steel=Color("4b5557")
	b.block(Vector3(0,.012,.064),Vector3(.037,.031,.038),black)
	b.tube(Vector3(0,0,.026),Vector3(0,0,.106),.014,.014,steel)
	for i in 5:
		var z=.047+i*.01
		b.tube(Vector3(0,0,z),Vector3(0,0,z+.006),.015,.015,black)
	b.tube(Vector3(0,0,.011),Vector3(0,0,.039),.024,.015,black,12)
	b.tube(Vector3(0,0,.003),Vector3(0,0,.012),.024,.024,steel,12)
	b.tube(Vector3(0,0,.002),Vector3(0,0,.004),.019,.019,Color("d4e5e3"),12)
	b.tube(Vector3(0,0,.001),Vector3(0,0,.003),.008,.008,Color("fff3c8"))

static func bakery(level):
	var point=level.get_node_or_null("map/Trays")
	return _attach(level,"bakery",_trays,point.position if point else Vector3(18.7,1.133,12.85))

static func _trays(b:Builder):
	# A fluted roll, a crimped pie and an open curd bun in a single cached mesh.
	for tray in [-1,0,1]:
		for column in [-1,0,1]:
			for row in [-1,1]:
				var p=Vector3(1.2*tray+.32*column+.01*row,.002,.131*row)
				var axes=Basis(Vector3.UP,(column+row+tray)*.091)
				var crust=Color("bd6726").lightened(.05*(column+1))
				var edge=Color("f1bc72")
				var pie=tray==0
				var shape=Vector3(.142,0,.076) if pie else Vector3(.116,0,.098)
				var rings=[Vector2(.84,0),Vector2(1,.037),Vector2(.87,.079),Vector2(.45,.095),Vector2(.37,.073)]
				if pie:rings=[Vector2(.73,0),Vector2(1,.041),Vector2(.78,.087),Vector2(.42,.12)]
				if tray==-1:rings=[Vector2(.89,0),Vector2(1,.04),Vector2(.9,.088),Vector2(.51,.119),Vector2(.25,.126)]
				var tones=[Color("95531f"),edge,crust,crust.darkened(.17)]
				var centre=Color("f2cc89") if tray==1 else crust
				var n=16 if tray==-1 else 12
				var last=rings[-1]
				for i in n:
					var f=TAU*i/n
					var g=TAU*(i+1)/n
					var a=axes*(shape*Vector3(cos(f),0,sin(f)))
					var d=axes*(shape*Vector3(cos(g),0,sin(g)))
					if tray==-1:
						if i%2:a*=.86
						else:d*=.86
					for k in range(rings.size()-1):
						var lower=rings[k]
						var upper=rings[k+1]
						var tint=tones[k].darkened(.065*absf(sin(i*1.71+column)))
						b.quad(p+a*lower.x+Vector3.UP*lower.y,p+a*upper.x+Vector3.UP*upper.y,
							p+d*upper.x+Vector3.UP*upper.y,p+d*lower.x+Vector3.UP*lower.y,tint)
					b.tri(p+Vector3.UP*(last.y+.009),p+d*last.x+Vector3.UP*last.y,p+a*last.x+Vector3.UP*last.y,centre)
				if pie:
					for k in range(-3,4):
						b.block(p+axes*Vector3(.021*k,.128-.00125*k*k,.004*(k%2)),Vector3(.022,.011,.018),edge,axes*Basis(Vector3.UP,.46))
				elif tray==1:
					for k in 3:
						var t=TAU*k/3+column
						b.block(p+Vector3(.016*cos(t),.082,.015*sin(t)),Vector3(.012,.008,.013),Color("753624"),axes)
				else:
					for k in range(7):
						var t=TAU*k/7+column
						var u=p+Vector3(.03*cos(t),.128,.021*sin(t))
						b.tri(u+Vector3.LEFT*.005,u+Vector3.BACK*.008,u+Vector3.RIGHT*.004,Color("fff1ba"))

# Trim follows the stock door leaf, including the transition to its damaged model.
static func yard_details(level):
	for door_name in ["KitchenLeft","KitchenRight","GarageLeft","GarageRight","SideLeft","SideRight"]:
		var door=level.get_node_or_null("map/"+door_name)
		if not door:continue
		var stage=door.find_child("stage0_mesh0",true,false)
		if stage and not stage.has_node("CounselVisual_Latch"):
			var part=_attach(stage,"Latch",_latch,Vector3.ZERO,.49)
			part.transform=stage.global_transform.affine_inverse()*door.global_transform
			part.visibility_range_end=12.
	for body in level.get_node("map").get_children():
		if body.scene_file_path.ends_with("/car_vaz2106.tscn"):car_trim(body)

static func _latch(b:Builder):
	for s in [-1,1]:
		var brass=Color("b79056")
		b.block(Vector3(.822,1.023,s*.044),Vector3(.071,.223,.026),Color("564738"))
		b.block(Vector3(.822,1.023,s*.059),Vector3(.062,.207,.01),brass)
		b.tube(Vector3(.822,.983,s*.061),Vector3(.822,.983,s*.07),.016,.016,Color("2c2118"),8)
		b.block(Vector3(.822,.964,s*.069),Vector3(.012,.024,.004),Color("2c2118"))
		for y in [.271,1.834]:
			b.block(Vector3(.109,y,.042*s),Vector3(.092,.118,.013),brass)
			b.tube(Vector3(.065,y-.062,.049*s),Vector3(.065,y+.062,.049*s),.014,.014,brass,7)
			for h in [-.034,.034]:
				b.tube(Vector3(.126,y+h,.048*s),Vector3(.126,y+h,.053*s),.008,.008,Color("33281f"),5)

static func car_trim(body):
	if body.has_node("CounselVisual_SaloonTrim"):return
	var part=_attach(body,"SaloonTrim",_saloon,Vector3.ZERO,.39)
	part.visibility_range_end=19.
	part.visibility_range_end_margin=1.
	for s in [-1,1]:
		var plate=Label3D.new()
		plate.position=Vector3(0,.421,2.053 if s>0 else -2.12)
		plate.rotation.y=0. if s>0 else PI
		plate.text="л 37 26 ЛГ" if body.name=="CounselCar" or body.get_parent().name!="map" else ("в 20 94 ЛГ" if body.position.x<0 else "к 51 23 ЛГ")
		plate.font_size=60
		plate.pixel_size=.00132
		plate.outline_size=0
		plate.shaded=true
		plate.modulate=Color("181d1d")
		plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(plate)
	for glass in body.find_children("*windshield*","MeshInstance3D",true,false):
		if not glass.mesh:continue
		for i in glass.mesh.get_surface_count():
			var mat=glass.get_active_material(i)
			if mat is StandardMaterial3D:
				var pane=mat.duplicate()
				pane.roughness=.135
				pane.metallic_specular=.67
				glass.set_surface_override_material(i,pane)

static func _saloon(b:Builder):
	var rim=Color("d5cebb")
	var boot=Color("332e29")
	for s in [-1,1]:
		var f=2.027 if s>0 else -2.094
		b.block(Vector3(0,.421,f),Vector3(.541,.129,.037),boot)
		b.block(Vector3(0,.421,f+s*.021),Vector3(.514,.104,.006),Color("eee8d8"))
		for x in [-.236,.236]:
			b.block(Vector3(x,.421,f+s*.025),Vector3(.011,.011,.004),boot)
		for z in [1.399,-1.019]:
			b.tube(Vector3(s*.778,.288,z),Vector3(s*.811,.288,z),.133,.119,rim,16)
			b.tube(Vector3(s*.811,.288,z),Vector3(s*.823,.288,z),.104,.091,Color("797771"),16)
			b.tube(Vector3(s*.823,.288,z),Vector3(s*.842,.288,z),.071,.049,rim,12)
			for i in 8:
				var y=.288+.086*sin(i*PI/4)
				var p=z+.086*cos(i*PI/4)
				b.block(Vector3(.824*s,y,p),Vector3(.005,.017,.017),boot)
			b.block(Vector3(.709*s,.249,z-.314),Vector3(.17,.235,.022),boot)
			for i in 9:
				var u=.814*s
				var k=z-.371-i*.047
				var y=.339+.052*sin(i*17.)
				b.block(Vector3(u,y,k),Vector3(.008,.014+.006*(i%3),.039),Color("796a52"))
		b.block(Vector3(s*.819,.333,.178),Vector3(.018,.028,1.712),Color("857866"))
