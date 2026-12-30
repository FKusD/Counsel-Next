extends RefCounted

const Gear=preload("res://mods/Counsel/gear.gd")
const Watch=preload("res://mods/Counsel/watch.gd")
const PARTS=["scope","silencer","pack","remote"]
var field
var watch
var icons={}
var packs={}
const Smoke=preload("res://mods/Counsel/smoke.gd")
var serial=0
var smokers={}
var playback={}
var effects={}

func reset():
	restore_controls()
	sync_hand_vests(null)
	if is_instance_valid(help_line):help_line.queue_free()
	help_line=null
	discard_watch()
	for id in effects.keys():stop_effect(id)
	packs.clear()
	smokers.clear()
	playback.clear()

func held_wallet(h):
	if not is_instance_valid(h):return null
	for arm in [h.armR_manager,h.armL_manager]:
		if not is_instance_valid(arm):continue
		var w=arm.attached_item
		if is_instance_valid(w) and "document_container" in w and "hostage" in w and w.hostage==field.mod.gm.hostage and w.anchor_master==arm:
			return w
	return null

func discard_watch():
	if is_instance_valid(watch):
		watch.hide()
		watch.queue_free()
	watch=null

func take_watch():
	if not field.live() or not is_instance_valid(watch) or field.data.watch:return
	var w=held_wallet(field.human(field.mod.uid))
	if is_instance_valid(w) and w.contents_canvas.visible and w.document_container==watch.get_parent():
		field.request("watch")

func show_watch(h):
	var gm=field.mod.gm
	var w=held_wallet(h) if field.data.team==1 and not field.data.watch and gm.current_phase==3 and is_instance_valid(gm.hostage) and gm.hostage.alive and field.able(h) else null
	if not is_instance_valid(w) or not w.contents_canvas.visible or not is_instance_valid(w.document_container):
		discard_watch()
		return
	var panel=w.document_container
	if not is_instance_valid(watch) or watch.get_parent()!=panel or watch.model!=field.data.watch_type:
		discard_watch()
		watch=Watch.new(field.data.watch_type)
		panel.add_child(watch)
		watch.take.connect(take_watch)
	watch.position=Vector2(maxf(0,panel.size.x-watch.size.x-13),12)
	if watch.get_index()!=panel.get_child_count()-1:watch.move_to_front()

func draw_pair(h)->bool:
	var id=h.id
	if not field.gear.sleeve.has(id) or not field.empty(h):return false
	var arms=[h.armR_manager,h.armL_manager]
	for arm in arms:
		if not is_instance_valid(arm.hand) or arm.hand.disabled:return false
	var made=[]
	for arm in arms:
		var pm=field.mod.globals.spawn_object("counsel_sleeve",id,arm.hand.global_position)
		if not is_instance_valid(pm):
			for other in made:field.mod.globals.remove_object(other)
			return false
		pm.bullets_left=1
		made.append(pm)
	var magazines=[]
	for pm in made:
		var mag=Gear.load_pm(field,pm,id)
		if not is_instance_valid(mag):
			for obj in magazines+made:field.mod.globals.remove_object(obj)
			return false
		magazines.append(mag)
	field.gear.sleeve.erase(id)
	# Explicit anchors avoid two simultaneous equip requests picking the same hand.
	for i in 2:
		field.mod.net.send(0,made[i],"RPC_attach",[arms[i].hand.get_path(),arms[i].get_path()])
	return true

static func kind(item)->String:
	if is_instance_valid(item):
		for k in PARTS:
			if str(item.name).begins_with("object_counsel_"+k+"_"):return k
	return ""

func owned(h,item)->bool:
	if not is_instance_valid(item) or item.has_meta("counsel_spent"):return false
	if item.anchor_master==h:return true
	for arm in [h.armR_manager,h.armL_manager]:
		if item.anchor_master==arm and arm.attached_item==item:return true
	return false

func fit(h,part,gun)->bool:
	if not field.able(h) or field.ride.running.has(h.id) or part==gun:return false
	var k=kind(part)
	if k not in ["scope","silencer"] or not owned(h,part) or not owned(h,gun):return false
	if not "muzzle_point" in gun or not is_instance_valid(gun.muzzle_point):return false
	if gun.id not in Gear.GUNS and not (k=="scope" and gun.id in Gear.SCOPE_RIFLES):return false
	if gun.has_meta(k) or (k=="scope" and gun.zoom_point!=null):return false
	var path=str(gun.get_path())
	if not field.gear.attachments.has(path):field.gear.attachments[path]=[]
	if k in field.gear.attachments[path]:return false
	field.gear.attachments[path].append(k)
	Gear.install(gun,k)
	consume(part)
	return true

func consume(obj):
	obj.set_meta("counsel_spent",true)
	field.mod.net.send(0,obj,"RPC_detach",[])
	field.mod._retire(obj)

func drop_accessory(icon,event)->bool:
	if event.button_index!=MOUSE_BUTTON_LEFT or kind(icon.item) not in ["scope","silencer"]:return false
	if not is_instance_valid(icon.inventory) or not icon.inventory.is_open or icon.capture_master!=icon:return false
	var h=field.human(field.mod.uid)
	if not field.able(h) or h.inventory!=icon.inventory:return false
	var best=null
	var distance=INF
	var cursor=icon.get_global_mouse_position()
	for target in icon.inventory.inventory_item_container.get_children():
		if target==icon or not "item" in target or not is_instance_valid(target.item):continue
		if not "muzzle_point" in target.item:continue
		var detector=target.get_node_or_null("input_detector")
		var over=is_instance_valid(detector) and detector.get_global_rect().has_point(cursor)
		# Long guns extend past the detector. Accept the visible sprite too.
		var sprite=target.get_node_or_null("item_icon_sprite")
		if not over and is_instance_valid(sprite) and sprite is Sprite2D and sprite.texture:
			over=sprite.get_rect().has_point(sprite.to_local(cursor))
		if not over and not icon.overlaps_area(target):continue
		var d=target.global_position.distance_squared_to(cursor)
		if not over:d+=1000000.0
		if d<distance:
			best=target.item
			distance=d
	if not is_instance_valid(best):return false
	icon.capture(null)
	icon.send_home()
	field.send_fit(icon.item,best)
	return true

# Match Inventory.item_entered for the primary kit item. Never displace a slot.
func quick_slot(icon):
	if not is_instance_valid(icon.inventory) or icon.capture_master!=null:return
	for i in range(1,5):
		var slot=icon.inventory.get("inventory_item_capture_slot_"+str(i))
		if is_instance_valid(slot) and not is_instance_valid(slot.inventory_item):
			icon.capture(slot)
			slot.set_item(icon)
			return

# Only mask the controls column while a full panel covers it. The game
# still owns the visibility of HelpMenu and the player's preference.
var hidden_controls
func restore_controls():
	if is_instance_valid(hidden_controls):hidden_controls.show()
	hidden_controls=null

func sync_controls(h,covered):
	if is_instance_valid(hidden_controls):
		if covered and is_instance_valid(h) and h.is_ancestor_of(hidden_controls):return
		restore_controls()
	if not covered or not is_instance_valid(h):return
	var column=h.find_child("help_vbox",true,false)
	if is_instance_valid(column) and column.visible:
		hidden_controls=column
		column.hide()

# Fold the carrier in first person only. Never resize the physics body,
# the dropped item, or the armour on another player's torso.
var folded=[]
func sync_hand_vests(h):
	var held=[]
	if is_instance_valid(h) and h.alive:
		for arm in [h.armR_manager,h.armL_manager]:
			if not is_instance_valid(arm) or not is_instance_valid(arm.attached_item):continue
			var mesh=arm.attached_item.get_node_or_null("CounselVest")
			if is_instance_valid(mesh):
				held.append(mesh)
				if mesh not in folded:mesh.scale=Vector3.ONE*.56
	for mesh in folded:
		if is_instance_valid(mesh) and mesh not in held:mesh.scale=Vector3.ONE
	folded=held

var help_line
func hand_help(h):
	if is_instance_valid(help_line):help_line.hide()
	if not is_instance_valid(h) or not field.able(h) or field.blocks() or field.mod.opened:return
	var lines=PackedStringArray()
	for arm in [h.armR_manager,h.armL_manager]:
		if not is_instance_valid(arm) or not is_instance_valid(arm.attached_item):continue
		var item=arm.attached_item
		if not str(item.name).begins_with("object_counsel_") or not "already_saved" in item:continue
		item.owner_id=field.mod.uid
		var action="primary_item_action" if arm==h.armR_manager else "alt_primary_item_action"
		var key=Gear.bind_key(action)
		match kind(item):
			"remote":
				if field.data.get("fpv",false):
					lines.append("[ %s ] - Запуск FPV"%key if field.mod.gm.current_phase==3 else "FPV после подготовки")
			"pack":
				if field.mod.gm.current_phase!=3:lines.append("Закурить можно после подготовки")
				elif not playback.has(h.id):lines.append("[ %s ] - Закурить · %d/3"%[key,item.bullets_left])
			"scope","silencer":lines.append("[ %s ] - Перетащите на оружие"%Gear.bind_key("show_inventory"))
			_:
				if field.mod.is_vest(item):lines.append("[ %s ] - В слот 1–4"%Gear.bind_key("show_inventory"))
				elif field.mod.papers.kind(item)!="":lines.append("[ %s ] - Открыть документ"%key)
	if field.data.team==4 and field.mod.local.get("team")==4 and field.can_shop(h) and not h.inventory.is_open:
		if InputMap.has_action("show_buy_menu") and not InputMap.action_get_events("show_buy_menu").is_empty():
			lines.append("[ %s ] - Бюро"%Gear.bind_key("show_buy_menu"))
	if lines.is_empty():return
	if not is_instance_valid(help_line) or not h.is_ancestor_of(help_line):
		var label=h.find_child("save_photo_label",true,false)
		if not label:return
		help_line=label.duplicate(0)
		help_line.name="item_action_hint"
		label.get_parent().add_child(help_line)
	help_line.text="\n".join(lines)
	help_line.show()

func launch_remote(arm,_other):
	if not field.live() or field.mod.gm.current_phase!=3 or not field.data.fpv:return
	if not is_instance_valid(arm) or not is_instance_valid(arm.human):return
	if arm.human.id==field.mod.uid and not field.blocks() and not arm.human.inventory.is_open:
		field.request("fly")

func light_pack(arm,_other):
	if not field.live() or not is_instance_valid(arm) or not is_instance_valid(arm.human):return
	if arm.human.id!=field.mod.uid or field.blocks() or arm.human.inventory.is_open:return
	if field.mod.gm.current_phase!=3 or playback.has(arm.human.id):return
	field.request("smoke_L" if arm==arm.human.armL_manager else "smoke_R")

func smoke(h,left)->bool:
	var arm=h.armL_manager if left else h.armR_manager
	var obj=arm.attached_item
	if kind(obj)!="pack" or not owned(h,obj) or smokers.has(h.id):return false
	var path=str(obj.get_path())
	if packs.get(path,0)<=0:return false
	packs[path]-=1
	serial+=1
	smokers[h.id]=[serial,Time.get_ticks_msec()+Smoke.DURATION,left]
	if packs[path]==0:
		packs.erase(path)
		consume(obj)
	return true

func lucky(id,now):
	return smokers.has(id) and smokers[id][1]>now

func expire(now):
	for id in smokers.keys():
		var h=field.human(id)
		if now>=smokers[id][1] or not field.able(h) or id not in field.mod.participants():
			smokers.erase(id)
			field.changed=true

# Send remaining duration. Host and peers have unrelated monotonic clocks.
func snapshot(now):
	var out={}
	for id in smokers:
		var drag=smokers[id]
		if drag[1]>now:out[id]=[drag[0],drag[1]-now,drag[2]]
	return out

func receive_smoke(packet,now):
	for id in playback.keys():
		if not packet.has(id) or playback[id][0]!=packet[id][0]:
			if effects.has(id):stop_effect(id)
			playback.erase(id)
	for id in packet:
		var drag=packet[id]
		var deadline=now+clampi(drag[1],0,Smoke.DURATION)
		if playback.has(id):
			deadline=mini(deadline,playback[id][1])
			if is_instance_valid(effects.get(id)):effects[id].deadline=deadline
		playback[id]=[drag[0],deadline,drag[2]]

func stop_effect(id):
	var n=effects[id]
	if is_instance_valid(n):n.finish()
	effects.erase(id)

func refresh():
	if not field.live():return
	show_watch(field.human(field.mod.uid))
	for path in field.data.packs:
		var item=field.get_node_or_null(path)
		if is_instance_valid(item) and kind(item)=="pack":
			var left=field.data.packs[path]
			if item.bullets_left!=left:item.bullets_left=left
			item.extra_description="Осталось %d из 3" % left
			Gear.Models.set_count(item,left)
	var now=Time.get_ticks_msec()
	for id in playback:
		var h=field.human(id)
		var drag=playback[id]
		if now>=drag[1] or not field.able(h) or not is_instance_valid(h.eyespoint):
			if effects.has(id):stop_effect(id)
			continue
		if is_instance_valid(effects.get(id)) and effects[id].get_parent()==h.eyespoint:continue
		if effects.has(id):stop_effect(id)
		var fx=Smoke.new()
		h.eyespoint.add_child(fx)
		fx.setup(h,drag[2],drag[1])
		effects[id]=fx

func dress(n):
	var k=kind(n)
	if k=="" or not n.is_inside_tree() or n.has_meta("counsel_dressed"):return
	n.set_meta("counsel_dressed",true)
	n.can_stow=true
	n.already_saved=true
	n.inventory_name=Gear.NAMES[k]
	n.description="В инвентаре перетащите на оружие. Снять нельзя."
	for mesh in n.find_children("*","MeshInstance3D",true,false):mesh.hide()
	if k=="remote":
		n.description="ЛКМ в правой руке, ПКМ в левой. Один вылет до 38 с. Выход — "+Gear.grab_key()
		preload("res://mods/Counsel/fpv_models.gd").controller(n)
		n.do_primary_action.connect(launch_remote)
	elif k=="pack":
		n.max_bullets=3
		n.bullets_left=3
		n.description="В руке используйте основное действие. Три перекура по 12 с. На автоматах чаще выпадает пара."
		n.do_primary_action.connect(light_pack)
	if k!="remote":Gear.model(n,k)

func item_texture(k):
	if not icons.has(k):
		var image=Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		if k=="remote":
			image.fill_rect(Rect2i(12,40,104,61),Color("20272a"))
			image.fill_rect(Rect2i(16,44,96,46),Color("4a5353"))
			image.fill_rect(Rect2i(47,54,34,26),Color("91af9b"))
			for x in [22,98]:
				image.fill_rect(Rect2i(x,10,6,32),Color("272b2c"))
				image.fill_rect(Rect2i(x-5,57,16,16),Color("14171a"))
		elif k=="pack":
			image.fill_rect(Rect2i(28,21,72,95),Color("2b2c2c"))
			image.fill_rect(Rect2i(32,25,64,87),Color("e6d9b3"))
			for x in [42,55,68]:
				image.fill_rect(Rect2i(x,11,10,25),Color("b97849"))
				image.fill_rect(Rect2i(x,21,10,15),Color("f3ead7"))
			image.fill_rect(Rect2i(32,38,64,27),Color("8a3c30"))
			image.fill_rect(Rect2i(45,80,38,6),Color("574138"))
		elif k=="silencer":
			image.fill_rect(Rect2i(8,46,110,36),Color("171c1c"))
			image.fill_rect(Rect2i(11,50,104,26),Color("454e50"))
			image.fill_rect(Rect2i(11,51,104,5),Color("9ea6a5"))
			for x in [17,23,29,93,99,105]:
				image.fill_rect(Rect2i(x,48,3,31),Color("272e32"))
		else:
			image.fill_rect(Rect2i(42,59,44,45),Color("414c45"))
			image.fill_rect(Rect2i(17,37,94,48),Color("161c1d"))
			image.fill_rect(Rect2i(22,44,84,22),Color("526159"))
			for x in [10,89]:
				image.fill_rect(Rect2i(x,28,29,66),Color("222627"))
				image.fill_rect(Rect2i(x+3,32,23,30),Color("82918b"))
			image.fill_rect(Rect2i(113,35,6,53),Color("7bc7c7"))
			image.fill_rect(Rect2i(53,24,22,16),Color("343a36"))
		image.generate_mipmaps()
		icons[k]=ImageTexture.create_from_image(image)
	return icons[k]
