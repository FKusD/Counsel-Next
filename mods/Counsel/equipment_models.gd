extends RefCounted
# Build one shared, vertex-coloured surface for each piece of equipment.
# Dimensions below are millimetres. Nothing here participates in physics.
static var meshes={}
const BLACK="171c1b"
const STEEL="414a48"
const EDGE="75807b"
const CANVAS="526047"
const WEBBING="343f31"
const WEAVE="788158"
const PAPER="e2d4aa"
const RED="8f3426"

class Builder:
	var surface=SurfaceTool.new()

	func _init():
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Clockwise triangles, explicit flat normals for the faceted finish.
	func face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color):
		surface.set_normal((b-a).cross(c-a).normalized())
		surface.set_color(Color(color))
		for p in [a,c,b,a,d,c]:surface.add_vertex(p*.001)

	func box(x,y,z,w,h,depth,color):
		var mid=Vector3(x,y,z)
		var axes=[Vector3.RIGHT*w*.5,Vector3.UP*h*.5,Vector3.BACK*depth*.5]
		for i in 3:
			for side in [-1,1]:
				var center=mid+axes[i]*side
				var a=axes[(i+1)%3]
				var b=axes[(i+2)%3]*side
				face(center-a-b,center+a-b,center+a+b,center-a+b,color)

	# A revolved profile, with an uninterrupted open bore along +Y.
	# Each stop is [axial position, radius, finish on the following segment].
	func lathe(stops,bore,inside,sides=12):
		for i in sides:
			var a=Vector3(cos(TAU*i/sides),0,sin(TAU*i/sides))
			var b=Vector3(cos(TAU*(i+1)/sides),0,sin(TAU*(i+1)/sides))
			for j in stops.size()-1:
				var p=stops[j]
				var q=stops[j+1]
				var lo=Vector3.UP*p[0]
				var hi=Vector3.UP*q[0]
				face(lo+a*p[1],hi+a*q[1],hi+b*q[1],lo+b*p[1],p[2])
			var bottom=stops.front()
			var top=stops.back()
			var start=Vector3.UP*bottom[0]
			var end=Vector3.UP*top[0]
			face(end+a*top[1],end+a*bore,end+b*bore,end+b*top[1],top[2])
			face(start+a*bore,start+a*bottom[1],start+b*bottom[1],start+b*bore,bottom[2])
			face(start+b*bore,end+b*bore,end+a*bore,start+a*bore,inside)

	func finish():
		surface.index()
		var mat=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.vertex_color_is_srgb=true
		mat.roughness=.78
		surface.set_material(mat)
		return surface.commit()

static func add(parent,key:String):
	var node_name="Counsel"+key.capitalize()
	if key=="silencer":node_name="CounselSuppressor"
	if parent.has_node(node_name):return parent.get_node(node_name)
	if not meshes.has(key):
		var builder=Builder.new()
		match key:
			"vest","worn":vest(builder,key=="worn")
			"scope","optic":scope(builder,key=="optic")
			"silencer":silencer(builder)
			"pack":pack(builder)
			"bazooka":launcher(builder)
			"sleeve":sleeve(builder)
			_:return null
		meshes[key]=builder.finish()
	var mesh=MeshInstance3D.new()
	mesh.name=node_name
	mesh.mesh=meshes[key]
	parent.add_child(mesh)
	if key=="pack":
		if not meshes.has("filter"):
			var tip=Builder.new()
			tip.lathe([[0,4,"b17543"],[8,4,"875226"],[8.4,4,"d49f5d"],[11.8,4,"b4783a"],[12,3.7,"f6e5bd"]],.01,"d69f63",16)
			meshes.filter=tip.finish()
		for i in 3:
			var filter=MeshInstance3D.new()
			filter.mesh=meshes.filter
			filter.position=Vector3((i-1)*.013,.041+i*.001,(i%2)*.005-.003)
			mesh.add_child(filter)
	return mesh

static func set_count(item,count):
	var wrap=item.get_node_or_null("CounselPack")
	if wrap:
		for i in wrap.get_child_count():wrap.get_child(i).visible=i<count

# The folded hand prop and the open carrier share pocket and strap details.
static func vest(g,worn):
	var front=115 if worn else 12
	var gap=front*2
	for side in [-1,1]:
		var z=front*side
		g.box(0,-29,z,226,210,25,WEBBING)
		g.box(0,-27,z+side*9,217,192,14,CANVAS)
		g.box(0,89,z,182,89,25,CANVAS)
		g.box(0,81,z+side*14,154,66,8,WEBBING)
		g.box(0,81,z+side*19,128,40,4,WEAVE)
		for x in [-1,1]:
			g.box(x*101,48,z,16,76,23,WEBBING)
			g.box(x*80,148,z,51,93,20,WEBBING)
			g.box(x*80,151,z+side*11,41,85,6,WEAVE)
			g.box(x*80,129,z+side*16,51,26,6,BLACK)
			g.box(x*80,129,z+side*20,38,12,4,STEEL)
		for y in [-120,-74,-22,27]:
			g.box(0,y,z+side*17,215,13,5,WEBBING)
			for x in [-76,-38,0,38,76]:g.box(x,y,z+side*20,4,13,2,WEAVE)
	for side in [-1,1]:
		g.box(side*80,192,0,51,14,gap+12,CANVAS)
		for y in [-103,-45]:
			g.box(side*109,y,0,12,44,gap+6,WEBBING)
			g.box(side*115,y,0,4,26,gap,CANVAS)
	# Three raised, folded pouch flaps with reinforced tabs and brass snaps.
	for x in [-70,0,70]:
		g.box(x,-45,front+27,62,132,22,WEBBING)
		g.box(x,-52,front+36,54,112,12,CANVAS)
		g.box(x,-57,front+43,36,93,3,WEAVE)
		g.box(x,1,front+42,63,45,11,WEAVE)
		g.box(x,-22,front+47,62,6,4,WEBBING)
		g.box(x,-19,front+50,16,34,4,WEBBING)
		g.box(x,-27,front+53,7,7,3,"a68752")

static func scope(g,mounted):
	# A clear central aperture is essential for the stock aiming camera.
	g.lathe([[-73,27,STEEL],[-70,29,BLACK],[-54,29,STEEL],[-48,24,"354340"],
		[-26,24,BLACK],[-22,25,STEEL],[20,25,BLACK],[25,24,"354340"],
		[43,24,STEEL],[52,29,BLACK],[67,29,EDGE],[70,28,STEEL]],21,BLACK)
	for y in [-63,60]:
		g.lathe([[y-4,29,EDGE],[y-3,30,STEEL],[y+3,30,BLACK],[y+4,29,STEEL]],29,BLACK,24)
		for i in 24:
			var n=Vector3(cos(TAU*i/24),0,sin(TAU*i/24))
			var t=n.cross(Vector3.UP)*.55
			var a=n*30.2+Vector3.UP*(y-2.8)
			var b=a+Vector3.UP*5.6
			g.face(a+t,b+t,b-t,a-t,EDGE if i%4==0 else BLACK)
	# Blue-green edge coating. The carried item has a recessed lens.
	g.lathe([[64,21,"548d96"],[66,21,"82c1c6"]],19.5,"427075")
	if not mounted:g.box(0,62,0,40,1,40,"35595f")
	g.box(0,-4,26,21,22,7,BLACK)
	g.box(0,-4,32,24,24,7,STEEL)
	for x in [-7,0,7]:g.box(x,-4,36,2,18,1,EDGE)
	g.box(26,0,0,8,19,18,BLACK)
	g.box(31,0,0,4,16,16,EDGE)
	g.box(0,0,-44,34,105,14,STEEL)
	g.box(0,0,-51,37,110,5,BLACK)
	for y in [-34,34]:
		g.box(0,y,-30,22,14,22,BLACK)
		for side in [-1,1]:g.box(side*17,y,-44,4,10,8,EDGE)

static func silencer(g):
	g.lathe([[-81,16,STEEL],[-77,21,BLACK],[-66,21,EDGE],[-65,22.5,STEEL],
		[-48,22.5,BLACK],[-46,21,"303739"],[48,21,BLACK],[50,22.5,STEEL],
		[64,22.5,BLACK],[66,21,"303739"],[76,21,STEEL],[81,17,BLACK]],6,BLACK)
	for y in [-62,-55,54,61]:g.lathe([[y-1,23,BLACK],[y+1,23,BLACK]],22.5,BLACK)
	for y in [-42,-38,-34,34,38,42]:
		g.lathe([[y-1,21,STEEL],[y,21.65,BLACK],[y+1,21,BLACK]],20,BLACK,24)
	g.box(0,18,21,6,16,1,EDGE)

static func pack(g):
	# Folded shoulders, two print colours, gilt pinstripes, foil inset.
	var rim=[Vector3(-28,0,13),Vector3(28,0,13),Vector3(30,0,11),Vector3(30,0,-11),Vector3(28,0,-13),Vector3(-28,0,-13),Vector3(-30,0,-11),Vector3(-30,0,11)]
	var bands=[[-47,PAPER],[-42,RED],[-38,"ba9653"],[-37,PAPER],[-2,"b18e51"],[0,PAPER],[2,RED],[34,"b58f4e"],[35,PAPER],[40,PAPER]]
	for i in rim.size():
		var u=rim[i]
		var v=rim[(i+1)%rim.size()]
		for j in bands.size()-1:
			var a=Vector3.UP*bands[j][0]
			var b=Vector3.UP*bands[j+1][0]
			g.face(u+a,v+a,v+b,u+b,bands[j][1])
	g.box(0,-46,0,57,2,24,PAPER)
	g.box(0,41,0,56,4,22,"b9b5a3")
	g.box(0,43,0,50,1,18,"40382e")
	for side in [-1,1]:
		g.box(0,16,14*side,41,2,1,PAPER)
		for x in [-15,-5,5,15]:
			g.box(x,20,14*side,2,9,1,PAPER)
			g.box(x,25,14*side,5,1,1,PAPER)
		g.box(0,-14,13.5*side,34,4,1,"533c32")
		g.box(0,-21,13.5*side,24,2,1,"a74c2e")

static func launcher(g):
	# Slip-on blue identity bands. Keep both factory cap and sights clear.
	g.lathe([[-137,58,BLACK],[-130,65,"203a50"],[-112,65,"42627b"],
		[-108,62,"243e56"],[-76,62,"b6c8c3"],[-57,62,"243e56"],
		[-36,62,BLACK],[-31,66,STEEL],[-23,66,BLACK]],55,BLACK)
	g.lathe([[-814,58,"213951"],[-810,62,"2d4960"],[-779,62,BLACK],
		[-775,62,"b6c8c3"],[-767,62,STEEL],[-763,58,BLACK]],55,BLACK)
	for x in [-1,1]:
		g.box(62*x,-96,0,5,23,22,BLACK)
		g.box(65*x,-96,0,3,13,12,"b6c8c3")

static func sleeve(g):
	# A leather wrap sits below the trigger guard, clear of the moving slide.
	for side in [-1,1]:
		for i in 6:
			var y=14-i
			var z=4-i*8
			g.box(15*side,y,z,5,39,9,"392620")
			g.box(17*side,y,z,3,36,5,"724435")
		for row in 8:
			var h=16-row*5
			for j in 5:
				g.box(18.55*side,h+j*5-12,h,1,1.4,2,"47291c")
		for z in [-31,-12]:
			g.box(19*side,12,z,2,6,6,"ae8652")
			g.box(20*side,12,z,.5,4,1,"523c25")
