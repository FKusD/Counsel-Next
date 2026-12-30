extends RefCounted
# Coordinates in millimetres. Counterclockwise convex profiles, extruded along local Z.
# All the solid parts of a model use one vertex-coloured surface. Generate flat
# faces explicitly so the silhouette stays crisp at the game's pixel scale.
var st:=SurfaceTool.new()

func _init():
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func triangle(a:Vector3,b:Vector3,c:Vector3):
	st.set_normal((b-a).cross(c-a).normalized())
	st.add_vertex(a*.001)
	st.add_vertex(c*.001)
	st.add_vertex(b*.001)

func prism(p:Vector3,outline:PackedVector2Array,depth:float,tint:Color,axis:Basis):
	st.set_color(tint)
	var offset=axis.z*depth
	var face=PackedVector3Array()
	for q in outline:
		face.append(p+axis*Vector3(q.x,q.y,depth*.5))
	for i in range(2,face.size()):
		triangle(face[0],face[i-1],face[i])
		triangle(face[0]-offset,face[i]-offset,face[i-1]-offset)
	for i in face.size():
		var a=face[i-1]
		var b=face[i]
		triangle(a-offset,b-offset,b)
		triangle(a-offset,b,a)

func block(p:Vector3,size:Vector3,tint:Color,cut:=0.,axis:=Basis.IDENTITY):
	var x=size.x*.5
	var y=size.y*.5
	if cut>0.:
		prism(p,[Vector2(-x+cut,-y),Vector2(x-cut,-y),Vector2(x,-y+cut),
			Vector2(x,y-cut),Vector2(x-cut,y),Vector2(-x+cut,y),
			Vector2(-x,y-cut),Vector2(-x,-y+cut)],size.z,tint,axis)
	else:
		prism(p,[Vector2(-x,-y),Vector2(x,-y),Vector2(x,y),Vector2(-x,y)],size.z,tint,axis)

func disc(p:Vector3,radius:float,depth:float,tint:Color,axis:=Basis.IDENTITY,segments:=10):
	var ring=PackedVector2Array()
	for i in segments:ring.append(Vector2.from_angle(i*TAU/segments)*radius)
	prism(p,ring,depth,tint,axis)

func finish():
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=.76
	st.set_material(mat)
	st.index()
	return st.commit()
