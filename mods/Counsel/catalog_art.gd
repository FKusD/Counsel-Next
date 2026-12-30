extends RefCounted
# Small transparent side views for the stock equipment listing.
var cache := {}

func icon(key,field):
	if cache.has(key):return cache[key]
	if key=="dummy":return field.mod.globals.get_item_inventory_icon("duffel_bag")
	if key in ["knife","baton","taser","bandage","megaphone","radio"]:
		var id={"knife":"knife_A","taser":"stungun"}.get(key,key)
		cache[key]=field.mod.globals.get_item_inventory_icon(id)
		return cache[key]
	if key in ["rpg","bazooka"]:return field.mod.gm.equipment_list["rpg"].item_icon
	var image=Image.create_empty(160,64,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	match key:
		"vest","scope","silencer","pack":
			var tex=field.mod._vest_icon() if key=="vest" else field.extras.item_texture(key)
			var part=tex.get_image()
			var w=100 if key in ["scope","silencer"] else 68
			part.resize(w,64,Image.INTERPOLATE_LANCZOS)
			image.blit_rect(part,Rect2i(0,0,w,64),Vector2i((160-w)/2,0))
		"breaker":
			rect(image,53,4,54,56,"303633")
			rect(image,56,7,48,50,"8b9082")
			rect(image,63,12,34,38,"202327")
			rect(image,67,17,26,12,"9f3525")
			rect(image,67,17,26,3,"df7a49")
			rect(image,67,37,26,9,"596355")
		"coffee":
			for x in [64,77,90]:
				for i in 12:rect(image,x+roundi(2*sin(i*.5)),i,3,1,"dfcbb4")
			for i in 21:
				var rim=roundi(12*sin(i*PI/20))
				rect(image,98+rim,24+i,5,1,"edd8ae")
			for i in 35:
				var w=29-roundi(10*pow(i/34.0,3))
				rect(image,76-w,17+i,2*w,1,"eedabc")
				rect(image,76+w-8,17+i,8,1,"b99070")
				if i in [9,10,14]:rect(image,76-w,17+i,2*w,1,"8a4734")
			for i in range(-39,40):
				var r=sqrt(1.0-i*i/1521.0)
				rect(image,76+i,54-roundi(3*r),1,roundi(7*r)+1,"d4b995")
			for i in range(-29,30):
				var r=roundi(5*sqrt(1.0-i*i/841.0))
				rect(image,76+i,17-r,1,2*r+1,"fff1d2")
				if r>1:rect(image,76+i,19-r,1,2*r-2,"4b2a1c")
		"bun","pie":
			var w=46 if key=="pie" else 32
			for i in range(-w,w+1):
				var h=roundi(sqrt(w*w-i*i)*(.37 if key=="pie" else .67))
				rect(image,80+i,33-h,1,h+14,"8b4825")
				rect(image,80+i,31-h,1,h+10,"ce7539")
				rect(image,80+i,30-h,1,6,"e59c52")
			for x in [63,79,95]:
				for i in 12:rect(image,x+i/3,19+i,4,1,"f7c37a")
		"sleeve":
			pistol(image,16,6)
			pistol(image,85,14)
		"lamp":
			tube(image,21,21,85,23)
			for x in range(29,88,5):rect(image,x,23,2,18,"282d2e")
			rect(image,38,18,14,4,"23292a")
			for i in 12:tube(image,98+i,21-i/2,1,23+i)
			tube(image,110,15,22,35)
			rect(image,130,16,4,33,"222c2d")
			rect(image,134,19,3,27,"ecd599")
			rect(image,134,21,2,14,"fff5c3")
		"fpv":
			for x in [14,100]:
				for y in [10,37]:
					rect(image,x,y,45,2,"abb5ae")
					rect(image,x+19,y-2,7,5,"343b40")
					rect(image,x+17,y+3,11,8,"1b2024")
					rect(image,x+18,y+4,9,3,"ae6239")
					for i in 36:
						rect(image,x+22+(i if x==14 else -i),y+10+((i/3) if y==10 else -(i/3)),3,5,"272f32")
			rect(image,58,18,44,28,"1a2021")
			rect(image,61,19,38,9,"626a58")
			rect(image,68,31,24,16,"494e50")
			rect(image,73,32,14,13,"14191b")
			rect(image,76,34,8,7,"44808e")
			rect(image,77,34,4,2,"e6eff7")
			rect(image,58,41,5,4,"ce4226")
			rect(image,97,41,5,4,"97ba62")
		"sedan","van":vehicle(image,key=="van")
	cache[key]=ImageTexture.create_from_image(image)
	return cache[key]

func rect(im,x,y,w,h,tint):
	im.fill_rect(Rect2i(x,y,w,h),Color(tint))

func tube(im,x,y,w,h):
	rect(im,x,y,w,h,"1c2226")
	rect(im,x,y+2,w,h-6,"444c50")
	rect(im,x,y+4,w,3,"879093")
	rect(im,x,y+h-8,w,4,"353a3b")

func pistol(im,x,y):
	rect(im,x,y,63,14,"151a1c")
	rect(im,x+2,y+2,59,5,"657074")
	rect(im,x+2,y+7,57,3,"353d40")
	rect(im,x+5,y-2,5,3,"262c2b")
	for i in 6:rect(im,x+42+i*2,y+2,1,8,"282c30")
	rect(im,x+24,y+12,23,13,"242b2d")
	im.fill_rect(Rect2i(x+27,y+14,13,8),Color.TRANSPARENT)
	rect(im,x+33,y+14,2,6,"42494a")
	for i in 30:
		rect(im,x+39+i/3,y+13+i,17,1,"15191c")
		if i<26:rect(im,x+42+i/3,y+16+i,11,1,"744738" if i%4 else "522e22")

func vehicle(im,van):
	var body="475b46" if van else "c5b88d"
	var trim="273027" if van else "80765d"
	var top=7 if van else 16
	for y in range(top,32):
		var x=44+(31-y)
		rect(im,x,y,(142 if van else 126-(31-y))-x,1,body)
		if y>top+2 and y<29:
			rect(im,x+4,y,77-x,1,"283738")
			rect(im,86,y,28,1,"263132")
	rect(im,9,30,142,21,trim)
	rect(im,10,31,140,12,body)
	rect(im,10,30,139,2,"879380" if van else "e5dfc7")
	rect(im,7,43,146,3,"242a2d")
	rect(im,10,34,8,6,"f3dd9f")
	rect(im,145,34,5,7,"a13725")
	for x in [51,82,117]:
		rect(im,x,31,1,18,trim)
		rect(im,x+5,35,7,2,"222626")
	for x in [35,126]:
		for i in range(-11,12):
			for j in range(-11,12):
				var r=i*i+j*j
				if r<=121:im.set_pixel(x+i,49+j,Color("14191a" if r>44 else ("858685" if r>12 else "424748")))
