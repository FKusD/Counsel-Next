extends RefCounted
# Small objects for the existing Task buttons. Render once in dev, not per frame.
const Parts=preload("res://mods/Counsel/model_parts.gd")
const BRASS=Color("dfb768")
const INK=Color("263344")
const STEEL=Color("b8c5cc")
const DARK=Color("343837")
const RED=Color("a63524")
const PAPER=Color("eee3bb")
const SIDE=Basis(Vector3.UP,PI/2)

static func ring(m,p,r,w,t,c):
	for i in 16:
		var b=Basis(Vector3.BACK,i*PI/8.)
		m.block(p+b.x*r,Vector3(w,r*.42,t),c,0,b)

static func key(m,p,a,c):
	var b=Basis(Vector3.BACK,a)
	m.block(p,Vector3(23,22,6),DARK,5,b)
	m.block(p+b.z*3,Vector3(15,10,1),c,2,b)
	m.block(p-b.y*28,Vector3(9,39,3),c,2,b)
	m.block(p-b.y*28+b.x*2+b.z*1.6,Vector3(1,33,.3),Color("866746"),0,b)
	for j in [17,22,31,37,43]:m.block(p-b.y*j-b.x*5,Vector3(3 if j==22 else 6,4,3),c,1,b)

static func build(k):
	var m=Parts.new()
	match k:
		"keys":
			key(m,Vector3(-7,9,-3),-.86,STEEL)
			key(m,Vector3(8,10,4),.28,BRASS)
			ring(m,Vector3(0,27,6),13,3,3,STEEL)
			m.block(Vector3(29,20,1),Vector3(23,37,5),Color("7c3323"),5,Basis(Vector3.BACK,.85))
			m.disc(Vector3(20,29,5),3,3,BRASS)
		"record":
			m.block(Vector3.ZERO,Vector3(221,299,13),Color("854c2e"),8)
			m.block(Vector3(0,-2,8),Vector3(198,274,5),PAPER,2)
			m.block(Vector3(0,132,15),Vector3(93,39,10),STEEL,6)
			m.block(Vector3(0,129,20),Vector3(65,13,4),DARK,3)
			m.block(Vector3(0,86,12),Vector3(104,14,2),INK)
			for i in 6:m.block(Vector3(-10,52-21*i,12),Vector3(137 if i%2 else 158,6,2),Color("495568"))
			ring(m,Vector3(41,-78,13),29,6,3,RED)
			m.block(Vector3(41,-78,14),Vector3(30,11,3),RED,1,Basis(Vector3.BACK,-.28))
			var b=Basis(Vector3.BACK,-.34)
			m.block(Vector3(-68,-14,22),Vector3(14,202,15),INK,4,b)
			m.block(Vector3(-68,-14,22)+b.y*84,Vector3(17,21,17),BRASS,3,b)
		"seal":
			ring(m,Vector3(0,14,0),18,2,2,STEEL)
			for x in [-1,1]:m.block(Vector3(x*6,-12,1),Vector3(3,25,3),STEEL)
			m.disc(Vector3(0,-19,1),20,10,RED,Basis.IDENTITY,16)
			ring(m,Vector3(0,-19,7),16,2,2,Color("f48d4b"))
			for x in [-1,1]:m.block(Vector3(x*4,-19,7),Vector3(3,15,2),BRASS)
			m.block(Vector3(0,-13,7),Vector3(9,3,2),BRASS)
		"wrench":
			m.block(Vector3(0,-9,0),Vector3(23,138,11),STEEL,5)
			m.block(Vector3(0,-5,6),Vector3(11,95,2),Color("62747f"),4)
			ring(m,Vector3(0,-85,0),17,10,12,STEEL)
			m.block(Vector3(0,58,0),Vector3(62,27,14),STEEL,8)
			for x in [-1,1]:m.block(Vector3(x*25,81,0),Vector3(15,43,14),STEEL,5,Basis(Vector3.BACK,-x*.13))
	return m.finish()
