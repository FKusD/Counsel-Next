extends Node
const PropModels=preload("res://mods/Counsel/prop_models.gd")
## Counsel Next | Standard Procedures 1.0.8 / 1.0.9
const Field = preload("res://mods/Counsel/field.gd")
var field
const Host = preload("res://mods/Counsel/host.gd")
const Board = preload("res://mods/Counsel/board.gd")
const Mount = preload("res://mods/Counsel/mount.gd")
const TAG := "counsel_build"
const ITEMS := {"knife":"knife_A","baton":"baton","taser":"counsel_stun","bandage":"bandage","megaphone":"megaphone","radio":"voice"}
const LAWYER := 4
const MENU := 0
const SETUP := 2
const ACTIVE := 3
var mount := Mount.new()
var enabled := false
var net
var globals
var steam
var service := Host.new()
var lobby := 0
var leader := 0
var uid := 0
var gm
var local := {}
var last_sent := {}
var board := Board.new()
var papers=preload("res://mods/Counsel/papers.gd").new()
var contract
var old_mouse := Input.MOUSE_MODE_VISIBLE
var opened := false
var cooldown := 0
var timer := 0.0
var offline := false
var note: Label
var notice_until := 0
var signed_deal := false
var documents := {}
var hit_by := {}
var pocket := {}
const Roster = preload("res://mods/Counsel/roster.gd")
const Deck = preload("res://mods/Counsel/rounds.gd")
const Mission = preload("res://mods/Counsel/mission.gd")
var teams_ui = Roster.new()
var deck = Deck.new()
const Points = preload("res://mods/Counsel/starts.gd")
var points = Points.new()
var deliveries := {}
var job_base := ""
var pending := {}
var dossier

func _init():
	# Must run before Globals preloads the game scenes.
	if not OS.has_feature("editor") or ProjectSettings.get_setting("application/config/version","") in ["1.0.8","1.0.9"]:
		enabled = mount.apply_once()

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(board)
	board.layer = 105
	papers.mod=self
	note = _caption(69)
	if not enabled:
		notice(mount.reason if mount.reason else "Отключено в редакторе",15000)
		return
	steam = Engine.get_singleton("Steam") if Engine.has_singleton("Steam") else null
	field = Field.new()
	field.name = "Field"
	field.mod = self
	add_child(field)
	call_deferred("_register")
	print("[Counsel] ",Host.PROTOCOL," mounted")

func _caption(y: int) -> Label:
	var l := Board.label(board,"",16,Board.GOLD)
	l.add_theme_stylebox_override("normal",Board.style(Color(0.05,0.08,0.10,0.91),8))
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.offset_top = y
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.hide()
	return l

func notice(msg: String, ms := 4100):
	if not is_instance_valid(note): return
	note.text = msg
	note.reset_size()
	note.position.x = (get_viewport().get_visible_rect().size.x - note.size.x) / 2.0
	notice_until = Time.get_ticks_msec()+ms
	note.show()

func _register():
	net = get_node_or_null("/root/Network")
	globals = get_node_or_null("/root/Globals")
	if globals == null or net == null:
		return
	register_map(globals)
	if globals.object_list.has("pm"): globals.object_list["counsel_sleeve"] = globals.object_list["pm"]
	if globals.object_list.has("bubenka"): globals.object_list["counsel_maxim"] = globals.object_list["bubenka"]
	if globals.object_list.has("rpg"): globals.object_list["counsel_bazooka"] = globals.object_list["rpg"]
	if globals.object_list.has("photo"):
		for kind in ["vest","scope","silencer","pack","remote","contract"]:
			globals.object_list["counsel_"+kind] = globals.object_list["photo"]
		globals.object_list["counsel_file"] = globals.object_list["photo"]
		globals.object_list["counsel_evidence"] = globals.object_list["photo"]
	var stun := load("res://objects/items/weapons/weapon_stungun.tscn") as PackedScene
	if stun != null and stun.can_instantiate():
		globals.object_list["counsel_stun"] = stun
	if not get_tree().node_added.is_connected(on_node):
		get_tree().node_added.connect(on_node)

var vest_texture:ImageTexture

func _vest_icon()->ImageTexture:
	if is_instance_valid(vest_texture):return vest_texture
	var tex=Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
	tex.fill(Color.TRANSPARENT)
	for x in [31,73]:
		tex.fill_rect(Rect2i(x,11,24,48),Color("202a26"))
		tex.fill_rect(Rect2i(x+4,15,16,40),Color("84916c"))
		tex.fill_rect(Rect2i(x+1,25,22,8),Color("363c33"))
	tex.fill_rect(Rect2i(20,40,88,76),Color("202a26"))
	tex.fill_rect(Rect2i(24,44,80,68),Color("656f52"))
	tex.fill_rect(Rect2i(35,45,58,24),Color("444e3d"))
	tex.fill_rect(Rect2i(41,48,46,15),Color("c3bb94"))
	for x in [27,53,79]:
		tex.fill_rect(Rect2i(x,73,22,31),Color("323d32"))
		tex.fill_rect(Rect2i(x+2,74,18,26),Color("798366"))
		tex.fill_rect(Rect2i(x+2,74,18,9),Color("a4ab87"))
		tex.fill_rect(Rect2i(x+9,80,4,7),Color("414835"))
	tex.generate_mipmaps()
	vest_texture=ImageTexture.create_from_image(tex)
	return vest_texture

func _paint_icon(n):
	if not is_instance_valid(n) or not is_instance_valid(n.item_icon_sprite):return
	var preview="inventory_item" in n
	if preview and not is_instance_valid(n.inventory_item):return
	var item=n.inventory_item.item if preview else n.item
	if not is_instance_valid(item) or not str(item.name).begins_with("object_counsel_"):return
	var icon=n.inventory_item.item_icon_sprite.texture if preview else papers.icon(item)
	if icon:
		n.item_icon_sprite.texture=icon
		n.item_icon_shadow_sprite.texture=icon
	if not preview:
		n.item_name_label.text=item.inventory_name
		if icon and not n.has_meta("counsel_layout"):
			n.set_meta("counsel_layout",true)
			n.item_name_label.position.y-=30
			if field.extras.kind(item)=="remote":field.extras.quick_slot(n)

func on_node(n: Node):
	if field != null: field.decorate(n)
	if n is Area2D and "item_icon_sprite" in n and "item" in n:
		_paint_icon.call_deferred(n)
	elif n is Node2D and "item_icon_sprite" in n and "inventory_item" in n:
		var sprite=n.get_node_or_null("item_icon_sprite")
		if sprite:sprite.texture_changed.connect(_paint_icon.bind(n),CONNECT_DEFERRED)
	# Vanilla HelpMenu treats every foreign Photo as a gallery action.
	if str(n.name).begins_with("object_counsel_") and "owner_id" in n and "already_saved" in n:
		n.owner_id=uid
		n.already_saved=true
	var kind=papers.kind(n)
	if kind!="" and "inventory_name" in n and not n.has_meta("counsel_paper"):
		n.set_meta("counsel_paper",true)
		n.inventory_name=papers.TITLES[kind]
		n.description="Возьмите в руку и осмотрите, чтобы прочитать."
		n.can_stow=true
		n.mount_item.connect(papers.inspect.bind(n))
		n.do_primary_action.connect(papers.inspect.bind(n))
		_cover.call_deferred(n)

func _cover(n):
	if not is_instance_valid(n) or not n.is_inside_tree() or not n.has_node("ViewportFrame"): return
	# A physical case file reuses the photo's pickup and inventory interactions.
	n.already_saved = true
	var cover := Image.create_empty(256,256,false,Image.FORMAT_RGB8)
	cover.fill(Color("992524") if str(n.name).begins_with("object_counsel_evidence_") else Color("243d38"))
	var brass := Color("efc371")
	for i in [8,13]:
		for edge in [i,253-i]:
			cover.fill_rect(Rect2i(i,edge,256-2*i,2),brass)
			cover.fill_rect(Rect2i(edge,i,2,256-2*i),brass)
	for r in [Rect2i(126,55,5,111),Rect2i(66,78,125,5),Rect2i(85,163,86,6),Rect2i(107,154,42,6),Rect2i(119,51,19,14),Rect2i(59,196,138,3),Rect2i(75,205,106,2)]:
		cover.fill_rect(r,brass)
	for cx in [76,180]:
		for i in 45:
			for dx in [-1,1]:
				cover.fill_rect(Rect2i(cx+dx*int(i*0.52),82+i,2,1),brass)
		for y in 14:
			cover.fill_rect(Rect2i(cx-27+y,126+y,54-2*y,1),brass)
	if papers.kind(n)=="contract":
		cover.fill(Color("e5d6b2"))
		cover.fill_rect(Rect2i(68,32,120,12),Color("292a25"))
		for y in range(68,164,14):cover.fill_rect(Rect2i(32,y,192,4),Color("70654d"))
		for x in [32,146]:cover.fill_rect(Rect2i(x,211,78,3),Color("363732"))
		cover.fill_rect(Rect2i(165,165,36,36),Color("93392c"))
	cover.generate_mipmaps()
	n.image = cover
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(cover)
	mat.roughness = 0.85
	n.get_node("ViewportFrame").set_surface_override_material(0,mat)
	PropModels.document(n,papers.kind(n))

func drop_accessory(icon,event)->bool:
	return field!=null and field.live() and field.extras.drop_accessory(icon,event)

func is_vest(item) -> bool:
	return is_instance_valid(item) and str(item.name).begins_with("object_counsel_vest_")

func input_mode() -> int:
	if field!=null and field.ride.local_kind()!="" and globals!=null and globals.app_focused:
		return Input.MOUSE_MODE_CAPTURED
	return Input.MOUSE_MODE_VISIBLE

func window_aim() -> bool:
	return field!=null and not opened and field.live() and field.ride.leaning()

func blocks_input() -> bool:
	return opened or (field != null and field.blocks()) or Time.get_ticks_msec() < cooldown

func hide_overlay():
	if opened:
		opened = false
		Input.mouse_mode = old_mouse
		cooldown = Time.get_ticks_msec()+200
	papers.close()

func _exit_tree():
	hide_overlay()

func _input(event: InputEvent):
	if not opened:return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		hide_overlay()
		get_viewport().set_input_as_handled()

func is_host() -> bool:
	return lobby != 0 and is_instance_valid(net) and net.is_host and uid == leader

func _reset(new_lobby := true):
	if field != null: field.reset()
	hide_overlay()
	service = Host.new()
	if new_lobby: deck = Deck.new()
	points = Points.new()
	deliveries.clear()
	teams_ui = Roster.new()
	pending.clear()
	dossier = null
	contract = null
	local = {}
	last_sent.clear()
	documents.clear()
	hit_by.clear()
	pocket.clear()
	papers.reset()
	gm = null

func _sync():
	if not is_instance_valid(net) or not is_instance_valid(globals):
		return
	var lid := int(net.lobby_id)
	var own := int(net.steam_id)
	var changed := lid != lobby or own != uid
	if lid == 0:
		if lobby != 0: _reset()
		lobby = 0
		return
	var host_id := int(net.get_host_member_id())
	if changed or leader != host_id:
		_reset()
		lobby = lid
		leader = host_id
		uid = own
		offline = bool(net.is_offline_lobby)
		if not offline and steam != null:
			steam.setLobbyMemberData(lobby,TAG,Host.PROTOCOL)
	if not is_instance_valid(gm) or gm != globals.gamemode:
		if gm != null or not service.roster.is_empty(): _reset(false)
		gm = globals.gamemode

func _process(delta: float):
	if note.visible and Time.get_ticks_msec() > notice_until: note.hide()
	if not enabled: return
	papers.hide_when_closed()
	timer -= delta
	if timer > 0.0: return
	timer = 0.18
	_sync()
	if not is_hostage():return
	if field!=null:papers.tick()
	if gm.current_phase==SETUP and not local.is_empty() and not local.get("info",{}).is_empty():
		_brief(local.epoch)
	var lobby_open: bool = gm.current_phase == MENU and not opened and is_modded()
	var embedded: bool = lobby_open and teams_ui.attach(gm,join_team)
	if embedded:
		teams_ui.refresh(gm.get_all_player_ids(LAWYER),uid)
	if not is_host() or service.roster.is_empty(): return
	if service.game.live:
		_check_delivery(Time.get_ticks_msec())
		_sync_books()
		_track()
	for id in service.roster:
		if not participants().has(id) or version(id) != Host.PROTOCOL:
			last_sent.erase(id)
		elif last_sent.get(id,-1) != service.game.revision:
			_send(id)

func is_hostage(mode = null) -> bool:
	var target = mode if mode != null else gm
	return is_instance_valid(target) and "hostage_value" in target and "duffel_value" in target

func is_modded() -> bool:
	if not lobby: return false
	if offline: return true
	if steam == null: return false
	if net.is_host: return net.lobby_key == "SP_modded"
	return steam.getLobbyData(lobby,"key") == "SP_modded"

func participants() -> Array:
	if net == null or not lobby: return []
	var ids: Array = net.lobby_verified_members.duplicate()
	if not ids.has(uid): ids.append(uid)
	return ids

func version(id: int) -> String:
	if id == uid: return Host.PROTOCOL
	if offline or steam == null: return ""
	return str(steam.getLobbyMemberData(lobby,id,TAG))

# Keep the original loadout so a round change can restore the stock control.
func remember_kit(mode,index,loadout,title,desc,color):
	if field!=null and index==3 and is_hostage(mode):
		field.listings.kits.stock=[weakref(mode),loadout.duplicate(true),title,desc,color]

func select_special(mode,index)->bool:
	if index!=3 or mode!=gm or field==null or not field.live():return false
	var key=field.data.get("fourth","")
	if key=="":return false
	field.listings.kits.order(field,key,field.data.token)
	return true

func reserved_kit(mode,id,index)->bool:
	if mode!=gm or field==null or not field.gear.token:return false
	if index<0 or index>3:return true
	if index!=3:return false
	return field.gear.fourth.get(mode.get_player_stat(id,"team"),"")!=""

func join_team():
	if not is_hostage() or gm.current_phase != MENU or not is_modded(): return
	if gm.get_all_player_ids(4).size() >= 2: return
	if version(leader) != Host.PROTOCOL:
		notice("У хоста нет совместимой версии Counsel")
		return
	net.send(1,gm,"RPC_request_join_team",[LAWYER])

func allow_join(mode, id: int, side: int) -> bool:
	if side != LAWYER:
		if not is_hostage(mode): return true
		if side not in [0,1,2]: return false
		if is_hostage(mode) and mode.get_player_stat(id,"team") == LAWYER and mode.current_phase != MENU:
			return false
		return true
	_sync()
	return is_hostage(mode) and is_host() and is_modded() and mode.current_phase == MENU and mode.get_all_player_ids(LAWYER).size() < 2 and id in participants() and version(id) == Host.PROTOCOL

func can_start(mode) -> bool:
	if not is_hostage(mode) or mode.get_all_player_ids(LAWYER).is_empty(): return true
	_sync()
	if not is_host() or not is_modded():
		notice("У хоста должна быть включена метка Modded")
		return false
	for id in participants():
		if version(id) != Host.PROTOCOL:
			notice("Нужна та же версия Counsel у всех участников")
			return false
	if mode.get_all_player_ids(1).is_empty() or mode.get_all_player_ids(2).is_empty():
		notice("Нужны хотя бы один бандит и один полицейский")
		return false
	if "level" in mode and is_instance_valid(mode.level) and "level_reference" in mode.level:
		if not points.begin(mode.level,mode.get_all_player_ids(4).size()):
			notice("Нет свободных нейтральных точек. Проверьте карту и попробуйте ещё раз.")
			return false
		if not is_instance_valid(mode.level.hostage_spawnpoint) or not is_instance_valid(mode.level.duffel_spawnpoint):
			notice("Карта не содержит точки заложника или сумки")
			return false
		for k in ["counsel_file","counsel_evidence"]:
			if not globals.object_list.has(k) or not globals.object_list[k] is PackedScene or not globals.object_list[k].can_instantiate():
				notice("Справочник или досье не загрузились. Проверьте мод.")
				return false
	return true

func prepare_points(level):
	if enabled:
		points.create(level)
		if level.has_node("map/Bakery"):PropModels.bakery(level)

func spawn_pool(level) -> Array:
	return points.pool(level)

func _goal(mode, key: String) -> String:
	var titles := {
		"h_banditstandard":"Обмен по обычным правилам.",
		"h_policestandard":"Освобождение по обычным правилам.",
		"h_attack":"Штурм. Живой заложник даёт 4 000 ₽.",
		"h_defend":"Оборона. Не дайте увезти заложника.",
		"h_desperation":"Решающий раунд. Объект даёт 1 500 ₽. За гибель заложника вследствие действий одной стороны другая получает 4 000 ₽.",
		"h_heavypockets":"Цель — чужие кошельки.",
		"h_bringjustice":"Цель — аресты.",
		"h_keepthepeace":"Цель — мирная сделка.",
		"h_smoothoperations":"Цель — успешные переговоры.",
		"h_pressure":"Давление. Приоритет — сумка.",
		"h_nocompromises":"Без компромиссов. Приоритет — заложник."}
	var words := PackedStringArray([titles.get(key,key)])
	var s = mode.get_scenario(key)
	if s != null:
		var tags := {"wallet_mult":"Кошельки","arrest_mult":"Аресты","hostage_mult":"Заложник","duffel_mult":"Сумка","bandit_negotiation_mult":"Переговоры бандитов","police_negotiation_mult":"Переговоры полиции","bandit_kill_mult":"Бандиты","police_kill_mult":"Полицейские"}
		for k in tags:
			if k.ends_with("_kill_mult"): continue
			if k in s and not is_equal_approx(s.get(k),1.0): words.append(tags[k]+" ×"+str(s.get(k)))
	return "  ".join(words)

func on_begin(mode):
	_sync()
	if not is_host() or mode != gm: return
	if gm.has_meta("counsel_active"): gm.remove_meta("counsel_active")
	signed_deal = false
	deliveries.clear()
	dossier = null
	contract = null
	documents.clear()
	hit_by.clear()
	pocket.clear()
	var roster := {}
	var versions := {}
	for id in mode.get_all_player_ids():
		var side := int(mode.get_player_stat(id,"team"))
		if side in [1,2,4]:
			roster[id] = side
			versions[id] = version(id)
	if service.game.live:
		service.game.live = false
	if 1 not in roster.values() or 2 not in roster.values() or (4 not in roster.values() and pending.is_empty()):
		if field != null: field.begin(roster)
		_clear_views()
		return
	var bag: int = -1 if gm.police_scenario_id == "h_attack" else int(gm.duffel_value)
	var hint := "Сумма зафиксирована на старте. Перед обменом попросите пересчитать деньги."
	if bag < 0: hint = "В режиме штурма сумки нет. Попробуйте договориться о свободном выходе."
	elif gm.bandit_scenario_id == "h_pressure" or gm.police_scenario_id == "h_nocompromises":
		hint = "Одной из сторон может быть невыгоден бонус за сделку. Обсудите передачу объектов и гарантии отхода."
	var data := {"two_party":4 not in roster.values(),"bag":bag,"hostage":int(gm.hostage_value),"police_goal":_goal(mode,gm.police_scenario_id),
		"band_goal":_goal(mode,gm.bandit_scenario_id),"hint":hint}
	if not service.open(maxi(1,service.game.number+1),roster,data,versions):
		_clear_views()
		notice("Бюро не открылось. Проверьте состав и версии.")
		return
	if not pending.is_empty():
		var c = service.game
		var m = Mission.new()
		var labels := {}
		for id in roster: labels[id] = str(globals.get_displayname_by_id(id)).left(20)
		var constraint := "assault" if bag < 0 else ("double" if "double" in pending.values() else "normal")
		m.setup(pending,deck.task(constraint,c.protected.size()) if not c.protected.is_empty() else "",c,labels)
		c.mission = m
		if job_base != "":
			m.base_name = Mission.NAMES[job_base]
			c.facts.police_goal = data.police_goal+" "+c.facts.police_goal
			c.facts.band_goal = data.band_goal+" "+c.facts.band_goal
		_schedule(c,m)
		if pending[2] == "vip": gm.hostage_value = m.value
		pending = {}
	gm.set_meta("counsel_active",true)
	service.deliver = _deliver
	service.stock = []
	for key in ITEMS:
		if key == "radio" or globals.object_list.has(ITEMS[key]):
			service.stock.append(key)
	for id in service.game.books:
		service.game.books[id] = 0
	if field != null: field.begin(roster)
	_publish()

func _clear_views():
	service.roster.clear()
	service.game.teams.clear()
	_publish()
	_receive({})

# Slot 0 is the single red dossier. A positive slot is its owner's casebook.
# Never reissue a confirmed object just because somebody dropped or stole it.
func _schedule(c,m):
	var deadline := Time.get_ticks_msec()+1200
	for id in c.books:
		deliveries[id] = {"to":id,"tries":0,"due":deadline,"ref":null}
	if m.has("file") and c.protected.is_empty():
		var obj
		if is_instance_valid(gm.hostage) and is_instance_valid(gm.hostage.hips) and globals.object_list.has("counsel_evidence"):
			obj=globals.spawn_object("counsel_evidence",uid,gm.hostage.hips.global_position+Vector3.UP*.15)
		if is_instance_valid(obj):
			dossier=weakref(obj)
			m.waiting=false
		else:_replace_job("file","Не удалось выдать досье у заложника")
	elif m.has("file"):
		deliveries[0] = {"to":m.keeper,"tries":0,"due":deadline,"ref":null}
		m.waiting = true

func issue_file(mode, avatar):
	if mode != gm or not is_host() or not service.game.lawyer(avatar.id): return
	if service.game.mission == null and service.game.books.has(avatar.id) and not documents.has(avatar.id):
		var book = gm.equip_human(avatar,"counsel_file")
		if is_instance_valid(book): documents[avatar.id] = weakref(book)
		return
	for slot in [avatar.id,0]:
		if not deliveries.has(slot): continue
		var ticket: Dictionary = deliveries[slot]
		if ticket.to == avatar.id and ticket.tries==0:
			_dispatch(slot,ticket,avatar,Time.get_ticks_msec())

func _dispatch(slot: int, ticket: Dictionary, actor, now: int):
	ticket.tries += 1
	ticket.due = now + 1900
	if not is_instance_valid(actor) or not actor.alive: return
	var obj = gm.equip_human(actor,"counsel_evidence" if slot==0 else "counsel_file")
	if not is_instance_valid(obj): return
	ticket.ref = weakref(obj)
	if slot==0: dossier = ticket.ref
	else: documents[slot] = ticket.ref
	_confirm(slot,ticket,obj)

func on_document_detach(obj):
	# A valid handoff can finish between two host ticks, even before the inventory snapshot arrives.
	if deliveries.is_empty() or not _live(): return
	for slot in deliveries.keys():
		var ticket: Dictionary = deliveries[slot]
		if ticket.ref != null and ticket.ref.get_ref()==obj:
			_confirm(slot,ticket,obj,true)
			return

func _confirm(slot: int, ticket: Dictionary, obj, leaving := false) -> bool:
	if not is_instance_valid(obj) or obj.is_queued_for_deletion(): return false
	var holder := _holder(obj.anchor_master)
	if not holder or not service.roster.has(holder): return false
	# Inventory.RPC_update_stowed_items is replicated by the owner after RPC_attach.
	var in_hand: bool = "human" in obj.anchor_master
	if not in_hand and not leaving and "inventory" in obj.anchor_master:
		var inv = obj.anchor_master.inventory
		if not is_instance_valid(inv) or obj not in inv.get_all_items(): return false
	deliveries.erase(slot)
	if slot==0:
		var m = service.game.mission
		m.waiting = false
		m.keeper = ticket.to
		m.move_file(service.game,holder)
		service.game.revision+=1
	return true

func _check_delivery(now: int):
	if deliveries.is_empty() or not _live(): return
	var c = service.game
	var m = c.mission
	for slot in deliveries.keys():
		var ticket: Dictionary = deliveries[slot]
		var obj = ticket.ref.get_ref() if ticket.ref!=null else null
		if slot==0 and (m.destroyed or m.sold or not m.has("file")):
			deliveries.erase(slot)
			continue
		if _confirm(slot,ticket,obj): continue
		if now < ticket.due: continue
		# Once attached, never issue a second live copy. Allow extra time for the inventory RPC.
		var attached := is_instance_valid(obj) and _holder(obj.anchor_master)!=0
		if attached and now < int(ticket.due)+1800: continue
		ticket.ref = null
		if is_instance_valid(obj) and not obj.is_queued_for_deletion():
			if attached:
				net.send(0,obj,"RPC_detach")
				_retire(obj)
			else:
				globals.remove_object(obj)
		if slot==0: dossier = null
		else: documents.erase(slot)
		var dest: int = ticket.to
		if not c.active(dest) or dest not in participants():
			# Only an unconfirmed delivery can be redirected. A drop is a real world event.
			var eligible: Array = c.protected.keys().filter(func(player): return c.lawyer(player) and player in participants())
			if eligible.is_empty():
				deliveries.erase(slot)
				if slot == 0:
					m.waiting = false
					_replace_job("file","Получатель покинул раунд")
				continue
			dest = eligible.front()
			ticket.to = dest
			ticket.tries = 0
			if slot == 0: m.keeper = dest
			c.revision += 1
		if ticket.tries>=3:
			deliveries.erase(slot)
			if slot == 0:
				m.waiting = false
				_replace_job("file","Досье не выдано")
			else:
				m.backup[dest] = true
				c.move_book(slot,c.books[slot],dest)
				c.revision+=1
			continue
		_dispatch(slot,ticket,globals.get_human_by_id(dest),now)

func _replace_job(key: String, reason: String):
	var c = service.game
	var m = c.mission
	if not m.has(key): return
	for t in [1,2,4]:
		if m.picks[t] != key: continue
		var next_job: String = deck.reserve(t,["standby","rescue","peace"])
		m.picks[t] = next_job
		m.goals[t] = m.goal(c,next_job,m.names[m.target],m.names[m.officer],t)
		var line: String = Mission.NAMES[next_job]+" · "+m.goals[t]
		if t==4: c.facts.hint = line
		if t==1: c.facts.band_goal = line
		if t==2: c.facts.police_goal = line
		if job_base=="" and "scenario_list" in gm:
			if t==1: gm.bandit_scenario_id = "c_1_"+next_job
			if t==2: gm.police_scenario_id = "c_2_"+next_job
	m.changes.append(reason+". Задания обновлены.")
	c.revision += 1
	_publish()

func _holder(owner) -> int:
	if not is_instance_valid(owner): return 0
	if "human" in owner and is_instance_valid(owner.human): return int(owner.human.id)
	if "id" in owner and "armR_manager" in owner: return int(owner.id)
	return 0

func _sync_books():
	var c = service.game
	for key in documents:
		var obj = documents[key].get_ref()
		var id := _holder(obj.anchor_master) if is_instance_valid(obj) else 0
		if not c.active(id): id = 0
		if c.books[key] != id:
			service.on_book(c.number,key,c.books[key],id)

func on_hit(attacker: int, target: int):
	if not is_host() or not service.game.live or attacker == target: return
	var c = service.game
	if not c.active(attacker): return
	if c.lawyer(target):
		hit_by[str(target)+"/"+str(attacker)] = true
	if c.lawyer(attacker) and not hit_by.has(str(attacker)+"/"+str(target)):
		if c.waive(attacker): _publish()

func on_gun(anchor):
	if not is_host() or not service.game.live: return
	if service.on_firearm(service.game.number,_holder(anchor)): _publish()

# The Hostage hook skips the base kill handler for neutral lawyers to avoid
# vanilla team scoring. Restore only its delayed switch to the security cameras.
func _lawyer_camera(mode,actor,room,round_epoch,id):
	if not is_host() or lobby!=room or not is_instance_valid(mode) or gm!=mode:return
	if service.epoch!=round_epoch or mode.current_phase not in [ACTIVE,4,5]:return
	var human=actor.get_ref()
	if not is_instance_valid(human) or human.alive or human.team!=LAWYER:return
	if not is_instance_valid(human.player) or human.player.avatar!=human or human.player.id!=id:return
	if globals.get_human_by_id(id)!=human:return
	mode.make_player_spectator(id)

func on_kill(mode, human):
	if not is_host() or mode != gm:return
	if human.team==LAWYER and is_instance_valid(human.player) and not human.has_meta("counsel_spectating"):
		human.set_meta("counsel_spectating",true)
		get_tree().create_timer(3.0).timeout.connect(_lawyer_camera.bind(mode,weakref(human),lobby,service.epoch,human.player.id))
	if not service.game.live: return
	var killer := int(human.death_contributors.back()) if not human.death_contributors.is_empty() else 0
	var c = service.game
	if not c.active(human.id): return
	if c.mission != null:
		c.mission.killed(c,killer,human.id)
		c.mission.consents.erase(human.id)
	if c.lawyer(killer) and killer != human.id and not hit_by.has(str(killer)+"/"+str(human.id)):
		c.waive(killer)
	c.death(human.id,service.roster.get(killer,0) if killer != human.id else 0)
	_publish()

func cash_kept(id: int, count: int):
	if not is_host() or not service.game.live or count <= 0 or pocket.has(id): return
	if service.roster.get(id) == LAWYER:
		pocket[id] = 250 * count
		service.game.funds[id] += pocket[id]

func negotiated(mode):
	if is_host() and mode == gm and service.game.live: signed_deal = true

func on_tally(mode, police: int, band: int) -> Dictionary:
	if mode == gm and is_host():
		var r := service.finish(service.game.number,police,band,signed_deal)
		if not r.is_empty():
			if "profit_logger" in mode and is_instance_valid(mode.profit_logger):
				service.game.result.totals[1] = mode.profit_logger.get_total_bandit_profits() + r.net[1]
				service.game.result.totals[2] = mode.profit_logger.get_total_police_profits() + r.net[2]
			_publish()
			return r.net
	return {1:band,2:police}

func radio_enabled(id: int) -> bool:
	return id == uid and "radio" in local.get("items",[])

func _deliver(id: int, key: String) -> bool:
	if not is_host() or gm.current_phase not in [SETUP,ACTIVE] or not ITEMS.has(key): return false
	var human = globals.get_human_by_id(id)
	if not is_instance_valid(human) or human.team != LAWYER or not human.alive or human.is_arrested:
		return false
	if key == "radio": return true
	return is_instance_valid(globals.spawn_and_equip_object(ITEMS[key],id,str(human.get_path()),-1))

func _send(id: int):
	if not is_host() or version(id) != Host.PROTOCOL or not participants().has(id): return
	var data: Dictionary = service.snapshot(id)
	if not data.is_empty(): data["pocket"] = pocket.get(id,0)
	if id == uid: _receive(data)
	else: net.send(id,self,"RPC_counsel_view",[lobby,data])
	last_sent[id] = service.game.revision

func _publish():
	if not is_host(): return
	for id in participants():
		if service.roster.has(id) or last_sent.has(id):
			_send(id)
			if not service.roster.has(id): last_sent.erase(id)

func _receive(data: Dictionary):
	if data.is_empty():
		local = {}
		papers.reset()
		hide_overlay()
		return
	if data.get("protocol","") != Host.PROTOCOL: return
	if not local.is_empty() and (data.number < local.number or (data.epoch == local.epoch and data.revision < local.revision)): return
	var info: Dictionary = data.get("info",{})
	if local.get("epoch",0) != data.epoch:
		papers.reset()
		hide_overlay()
		if not info.is_empty():
			_brief.call_deferred(data.epoch)
	elif not info.is_empty() and info.get("changes",[]).size()>local.get("info",{}).get("changes",[]).size():
		notice(info.changes.back(),7500)
		_brief.call_deferred(data.epoch)
	elif not data.result.is_empty() and local.get("result",{}).is_empty():
		var summary := ""
		for side in data.fines:
			summary += ("Бандиты" if side == 1 else "Полиция")+("  −75%   " if data.counts[side] == 2 else "  −50%   ")+Board.rub(data.result.gross[side])+" → "+Board.rub(data.result.net[side])+"   "
		if not summary.is_empty(): notice(summary,9000)
		elif data.team == LAWYER: notice("Ваш гонорар   "+Board.rub(data.result.fee))
	elif local.get("protected",false) and not data.protected and data.active:
		notice("Неприкосновенность снята до конца раунда")
	elif local.get("offer",{}) != data.offer and not data.offer.is_empty():
		notice("Договор   "+Board.rub(data.offer.amount)+"    /    Подписи %d из 2" % data.offer.signed.size())
	elif data.counts != local.get("counts",{}):
		for t in data.counts:
			if data.counts[t] != local.get("counts",{}).get(t,0):
				notice(("SMOG" if t == 2 else "Zelenomash")+("  −75% за двух адвокатов" if data.counts[t] == 2 else "  −50% за адвоката"))
	elif data.team != LAWYER and not data.facts.is_empty() and local.get("facts",{}).is_empty():
		notice("Осмотрите справочник в руке")
	local = data
	if opened and (not data.active or not data.result.is_empty() or (papers.reading=="contract" and papers.version!=data.offer.get("version",0)) or (papers.reading=="file" and data.facts.is_empty())):hide_overlay()

func RPC_counsel_view(remote_id: int, room: int, data: Dictionary):
	_sync()
	if room == lobby and lobby != 0 and remote_id == leader and net.is_member_host(remote_id) and not net.is_host:
		_receive(data)

func _request(kind: String, value: Variant):
	if local.is_empty() or not is_hostage(): return
	var body := {"value":value}
	if is_host(): RPC_counsel_action(uid,lobby,local.epoch,kind,body)
	elif leader != 0 and version(leader) == Host.PROTOCOL:
		net.send(leader,self,"RPC_counsel_action",[lobby,local.epoch,kind,body])

func RPC_counsel_action(remote_id: int, room: int, token: int, kind: String, body: Dictionary):
	if not is_host() or room != lobby or not is_hostage() or remote_id not in participants() or version(remote_id) != Host.PROTOCOL: return
	if gm.current_phase not in [SETUP,ACTIVE] or not service.game.live: return
	_sync_books()
	if token != service.epoch or not service.game.active(remote_id): return
	var value=body.get("value")
	var ok=false
	if kind=="mission":ok=typeof(value)==TYPE_STRING and _interact(remote_id,value)
	elif kind in ["offer","sign"]:ok=typeof(value)==TYPE_INT and _paper_command(remote_id,kind,value)
	else:ok=service.command(remote_id,token,kind,value)
	if ok:
		_publish()
	elif remote_id == uid:
		notice("Действие недоступно")
	elif remote_id in service.roster:
		net.send(remote_id,self,"RPC_counsel_denied",[lobby])

# Only the host's current physical copy can carry a signature.
func _paper_command(id:int,kind:String,value:int)->bool:
	var h=globals.get_human_by_id(id)
	if not is_instance_valid(h) or h.id!=id or not Field.able(h) or h.team!=service.roster[id]:return false
	var prev=contract.get_ref() if contract!=null else null
	var game=service.game
	if kind=="sign":
		return papers.held(h,prev) and game.sign(id,value)
	if not game.lawyer(id) or id not in game.books.values() or value<1 or value>999999 or game.offer.get("signed",{}).size()==2:return false
	var copy=gm.equip_human(h,"counsel_contract")
	if not is_instance_valid(copy):return false
	if not game.propose(id,value):
		_retire(copy)
		return false
	contract=weakref(copy)
	if is_instance_valid(prev):
		net.send(0,prev,"RPC_detach",[])
		_retire(prev)
	return true

func RPC_counsel_denied(remote_id: int, room: int):
	if room != 0 and room == lobby and remote_id == leader and net.is_member_host(remote_id):
		notice("Действие недоступно. Проверьте этап раунда, дистанцию и предметы.")

func team_list(mode, data: Dictionary):
	if not is_hostage(mode): return
	_sync()
	if mode == gm and is_modded() and teams_ui.attach(mode,join_team):
		teams_ui.refresh(data.get(4,[]),uid)

func team_selected(mode, side: int):
	if mode == gm and is_instance_valid(teams_ui.card):
		teams_ui.card.update_joined_team(side==LAWYER)

func register_jobs(mode):
	# A private copy of each base scenario prevents changes to vanilla resources.
	if not "scenario_list" in mode or mode.scenario_list.has("c_1_free"): return
	for t in [1,2]:
		var base = mode.get_scenario("h_banditstandard" if t == 1 else "h_policestandard")
		for k in Deck.EXTRA + ["standby","rescue","peace"]:
			var job = base.duplicate()
			job.name = Mission.NAMES[k]
			job.desc_lines = [] as Array[String]
			job.color = Board.GOLD
			mode.scenario_list["c_%d_%s" % [t,k]] = job

func choose_round(mode):
	_sync()
	pending = {}
	job_base = ""
	if not is_host() or mode != gm or not is_modded(): return
	for participant in participants():
		if version(participant)!=Host.PROTOCOL:return
	var lawyers:bool=not mode.get_all_player_ids(4).is_empty()
	if mode.police_scenario_id in ["h_attack","h_desperation"]:
		var special := "assault" if mode.police_scenario_id == "h_attack" else "final"
		job_base = special
		# Preserve the forced base rules and layer different compatible objectives over them.
		for t in [1,2,4]:
			if t==4 and not lawyers:
				pending[t]="classic"
				continue
			var options := ["file","witness","free"] if lawyers else ["file","witness","rescue","standby"]
			if special=="final": options.append_array(["graft","marked","corridor"])
			pending[t] = deck.reserve(t,options)
		return
	pending = deck.roll(mode.get_all_player_ids(1).size(),mode.get_all_player_ids(2).size(),lawyers)
	register_jobs(mode)
	if pending[1] != "classic": mode.bandit_scenario_id = "c_1_"+pending[1]
	elif "bandit_scenario_cycle_sample" in mode:
		mode.bandit_scenario_id = deck.classic(1,mode.bandit_scenario_cycle_sample,mode.bandit_scenario_id)
	if pending[2] != "classic": mode.police_scenario_id = "c_2_"+pending[2]
	elif "police_scenario_cycle_sample" in mode:
		mode.police_scenario_id = deck.classic(2,mode.police_scenario_cycle_sample,mode.police_scenario_id)

func _brief(epoch: int):
	if not is_hostage() or local.get("epoch",-1)!=epoch or local.info.is_empty(): return
	if not "buy_menu" in gm or not is_instance_valid(gm.buy_menu): return
	var info: Dictionary = local.info
	if not info.custom and local.team != LAWYER: return
	var menu = gm.buy_menu
	if not menu.is_node_ready() or not "scenario_label" in menu:return
	if not is_instance_valid(menu.context_scenario_label):return
	var title=info.title.to_upper()
	menu.context_scenario_label.text = title
	menu.context_scenario_label.modulate = Board.GOLD
	if local.team == LAWYER:return
	if gm.current_phase!=SETUP:return
	var body=menu.briefing_description_vbox
	if not is_instance_valid(body):return
	var goal=info.goal
	# Special rounds retain their original rules along with the private objective.
	for line in info.get("notes",[]):
		if line.begins_with("Основные правила"):goal=line+"\n"+goal
	if menu.scenario_label.text==title and body.get_child_count()==1 and body.get_child(0).text==goal:return
	menu.scenario_label.text=title
	menu.scenario_label.modulate=Board.GOLD
	write_goal(body,goal)

static func write_goal(body,goal):
	Board.clear(body)
	var txt=Label.new()
	txt.label_settings=LabelSettings.new()
	txt.label_settings.font_size=24 if goal.length()<160 else 20
	txt.text=goal
	txt.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	txt.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	txt.custom_minimum_size=Vector2(24,24)
	txt.modulate=Board.GOLD
	body.add_child(txt)

func _live(mode = null) -> bool:
	return is_host() and service.game.live and service.game.mission != null and is_instance_valid(gm) and (mode == null or mode == gm)

func on_vehicle_hit(body,point):
	if field!=null and field.live() and is_host() and body is Node:field.ops.motor.hit(body,point)

func on_shot(id: int):
	if not _live() or not service.roster.has(id): return
	var c = service.game
	if field!=null:
		field.ops.cards.record(id,"shot")
		if field.ops.started:field.ops.events.shot(field,id,Time.get_ticks_msec())
	c.mission.shots = true
	if not c.mission.fired.has(c.teams[id]): c.revision += 1
	c.mission.fired[c.teams[id]] = true

func on_bag(bag,anchor):
	if _live() and gm.duffel_bag == bag:
		service.game.mission.touch_bag(service.game,_holder(anchor))

func on_follow(person, id: int):
	if _live() and person == gm.hostage and service.game.lawyer(id):
		service.game.mission.escort = true

func _near(a,b,metres: float) -> bool:
	return is_instance_valid(a) and is_instance_valid(b) and a.global_position.distance_squared_to(b.global_position) <= metres*metres

func _enough_players() -> bool:
	var available := {1:0,2:0}
	for id in participants():
		var team: int = service.roster.get(id,0)
		if team in [1,2] and service.game.active(id): available[team]+=1
	return mini(available[1],available[2])>=2

func start_action(mode):
	if not _live(mode): return
	var m = service.game.mission
	_check_delivery(Time.get_ticks_msec())
	if not m.has("double") or m.deployed: return
	# Swap existing participants after loadout distribution. No new player IDs.
	var gang = globals.get_human_by_id(m.captive)
	var cop = globals.get_human_by_id(m.officer)
	if not is_instance_valid(gang) or not is_instance_valid(cop) or not cop.alive or not gang.alive or not _enough_players() or m.captive not in participants() or m.officer not in participants():
		_replace_job("double","Не удалось сформировать пару пленных")
		return
	var p: Vector3 = cop.hips.global_position
	var q: Vector3 = gang.hips.global_position
	var r: Vector3 = cop.pivot.global_rotation
	var s: Vector3 = gang.pivot.global_rotation
	m.deployed = true
	net.send(0,cop,"RPC_teleport_to",[q,s])
	net.send(0,gang,"RPC_teleport_to",[p,r])
	for h in [cop,gang]:
		net.send(0,h,"RPC_arrest")
	service.game.revision += 1
	_track()

func _secured() -> bool:
	if not is_instance_valid(gm.duffel_bag): return false
	var bag = gm.duffel_bag
	if service.roster.get(_holder(bag.anchor_master)) == 1: return true
	return gm.level.duffel_depot.get_overlapping_bodies().has(bag)

func hold_exit(mode) -> bool:
	if not _live(mode): return false
	var m = service.game.mission
	if not m.has("double") or not m.deployed or not gm.hostage.alive: return false
	if _returned_or_lost(m) and _secured(): return false
	m.rescued = true
	service.game.revision += 1
	return true

func _returned_or_lost(m) -> bool:
	for side in [1,2]:
		var id: int = m.captive if side == 1 else m.officer
		if not m.returned[side] and service.game.active(id) and id in participants(): return false
	return true

func saved_hostage(mode) -> bool:
	return _live(mode) and service.game.mission.rescued and gm.hostage.alive

func _track(allow_end := true):
	if not _live(): return
	var c = service.game
	var m = c.mission
	if is_instance_valid(gm.duffel_bag):
		var id := _holder(gm.duffel_bag.anchor_master)
		if m.bag_id != id or m.cash != gm.duffel_bag.cash:
			m.bag_id = id
			m.cash = gm.duffel_bag.cash
			m.touch_bag(c,id)
			c.revision += 1
	if dossier != null and not m.destroyed and not m.waiting:
		var obj = dossier.get_ref()
		var holder := _holder(obj.anchor_master) if is_instance_valid(obj) else 0
		m.move_file(c,holder if c.active(holder) else 0)
		if allow_end and not is_instance_valid(obj) and m.has("file") and not m.sold and not gm.game_ended:
			# Physical removal is different from a drop (the latter still has a live instance).
			dossier = null
			var able := []
			for lawyer in c.protected:
				if c.lawyer(lawyer) and lawyer in participants(): able.append(lawyer)
			if able.is_empty() or m.recovered:
				_replace_job("file","Физический предмет пропал")
			else:
				m.recovered = true
				m.waiting = true
				m.buyer = 0
				m.proof = false
				m.keeper = m.select_keeper(c,able)
				if m.picks[4]=="file":
					m.goals[4] = m.goal(c,"file",m.names[m.target],m.names[m.officer],4)
					c.facts.hint = m.goals[4]
				var now := Time.get_ticks_msec()
				deliveries[0] = {"to":m.keeper,"tries":0,"due":now,"ref":null}
				_dispatch(0,deliveries[0],globals.get_human_by_id(m.keeper),now)
				c.revision+=1
	if not m.deployed: return
	for t in [1,2]:
		var h = globals.get_human_by_id(m.captive if t==1 else m.officer)
		if not is_instance_valid(h) or not h.alive: continue
		var zone = gm.level.duffel_depot if t == 1 else gm.level.hostage_depot
		if m.held[t] != h.is_arrested:
			m.held[t] = h.is_arrested
			c.revision += 1
		if not h.is_arrested and not m.returned[t] and _near(h.hips,zone,5.0):
			m.returned[t] = true
			c.revision += 1
	if allow_end and not gm.game_ended and m.rescued and _returned_or_lost(m) and _secured():
		gm.end_game(gm.hostage.alive)

# Only the host checks distances, line of sight and which volunteers are present.
func _available_for_meeting(actor) -> bool:
	return is_instance_valid(actor) and actor.alive and not actor.is_arrested and not actor.is_stunned and actor.consciousness>.32

func _in_sight(actor, target, distance:float) -> bool:
	if not is_instance_valid(target) or not _near(actor.hips,target.hips,distance):return false
	if not is_instance_valid(actor.head) or not is_instance_valid(target.head):return false
	var ray=PhysicsRayQueryParameters3D.create(actor.head.global_position,target.head.global_position,1|16|64)
	var ignore:Array[RID]=[]
	for h in [actor,target]:
		if "bones" in h and is_instance_valid(h.bones):
			for bone in h.bones.get_children():
				if bone is CollisionObject3D:ignore.append(bone.get_rid())
	ray.exclude=ignore
	return actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _representatives(actor,m) -> Dictionary:
	var result={}
	var nearest={1:INF,2:INF}
	for id in m.volunteers:
		if not service.game.active(id) or id not in participants():continue
		var h=globals.get_human_by_id(id)
		var team=service.roster.get(id)
		if team not in [1,2] or not _available_for_meeting(h) or h.team!=team or not _in_sight(actor,h,3.0):continue
		var sq:float=actor.hips.global_position.distance_squared_to(h.hips.global_position)
		if sq<nearest[team]:
			nearest[team]=sq
			result[team]=id
	return result

func _interact(id: int, cmd: String) -> bool:
	if not _live() or gm.current_phase != ACTIVE or gm.game_ended: return false
	_track(false)
	var c = service.game
	var m = c.mission
	var actor = globals.get_human_by_id(id)
	if not is_instance_valid(actor) or not actor.alive or actor.is_arrested: return false
	var other := 0
	var present := {}
	var person
	if cmd in ["visit","summit","delegate"]:
		if not _available_for_meeting(actor) or id not in participants() or actor.team!=service.roster.get(id):return false
		if cmd=="visit":
			if not is_instance_valid(gm.hostage) or not gm.hostage.alive or not _in_sight(actor,gm.hostage,2.5):return false
		elif cmd=="summit":
			present=_representatives(actor,m)
	elif cmd == "arrest":
		var best := 3.01
		for candidate in m.consents:
			var h = globals.get_human_by_id(candidate)
			if not is_instance_valid(h) or not h.alive or h.is_arrested: continue
			if _near(actor.hips,h.hips,3.0):
				var distance: float = actor.hips.global_position.distance_to(h.hips.global_position)
				if distance < best:
					best = distance
					person = h
					other = candidate
		if other == 0: return false
	elif cmd in ["unlock1","unlock2"]:
		person = globals.get_human_by_id(m.captive if cmd=="unlock1" else m.officer)
		if not is_instance_valid(person) or not person.is_arrested or not person.alive or not _in_sight(actor,person,3.0): return false
	elif cmd in ["burn","approve"]:
		if dossier == null or not papers.held(actor,dossier.get_ref()): return false
	if not m.apply(c,id,cmd,Time.get_ticks_msec(),other,present): return false
	match cmd:
		"arrest": net.send(0,person,"RPC_arrest")
		"unlock1","unlock2": net.send(0,person,"RPC_unarrest")
		"burn":
			var obj = dossier.get_ref()
			net.send(0,obj,"RPC_detach")
			_retire(obj)
			dossier = null
	return true

func _retire(obj):
	# RPC_detach clears the inventory after a process frame on the owning peer.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_host() and is_instance_valid(obj) and obj.is_inside_tree() and obj != null:
		globals.remove_object(obj)

func settle_goals(mode, bag: bool, rescue: bool, dead_b: int, dead_p: int):
	if not _live(mode): return
	_track(false)
	var c = service.game
	var m = c.mission
	if m.done: return
	var arrested := []
	for id in service.roster:
		var h = globals.get_human_by_id(id)
		if is_instance_valid(h) and h.alive and h.is_arrested: arrested.append(id)
	# Secret goals require physical custody rather than a victory by elimination.
	if field!=null:field.ops.finish(m,bag,rescue and mode.hostage.alive,arrested)
	m.settle(c,bag,rescue,mode.hostage.alive,arrested,dead_b,dead_p)
	for entry in m.logs:
		mode.profit_logger.add_profit(entry[0],entry[1],entry[2])

const YARD := "res://mods/Counsel/yard/dvor17.tscn"
var yard_ref
func register_map(data):
	for existing in data.level_references:
		if existing != null and existing.level_path == YARD:
			yard_ref = existing
			return
	var ref = data.level_references[1].duplicate()
	ref.level_path = YARD
	ref.name = "Двор № 17"
	ref.description = "Петербург, 1993. Печатников, 17. Два двора, жилконтора, бюро и лавки."
	ref.is_vip = false
	ref.is_arena = false
	ref.is_atkdef = true
	# The stock lobby draws textures at native size, even across adjacent rows.
	var thumb_size := Vector2i(ref.thumbnail.get_size()) if ref.thumbnail != null else Vector2i(64,64)
	ref.thumbnail = null
	var path := "res://mods/Counsel/yard/preview.jpg"
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			img.resize(thumb_size.x,thumb_size.y,Image.INTERPOLATE_LANCZOS)
			ref.thumbnail = ImageTexture.create_from_image(img)
	data.level_references.append(ref)
	yard_ref = ref

func yard_filter(mode):
	if yard_ref == null: return
	_sync()
	yard_ref.is_atkdef = globals != null and mode == globals.gamemode_references[1] and is_modded()

func yard_ready(level, mode) -> bool:
	if level == null or level != yard_ref: return true
	yard_filter(mode)
	if not yard_ref.is_atkdef or not is_host():
		notice("Двор № 17 доступен в Hostage • Modded")
		return false
	for id in participants():
		if version(id) != Host.PROTOCOL:
			notice("Для Двора № 17 у всех должен стоять Counsel Next")
			return false
	return true

func radio_for(id:int,original):
	if phone(id) and is_instance_valid(field.telephone):return field.telephone
	return original

func phone(id:int) -> bool:
	return field != null and field.live() and field.data.get("team",0)==1 and id==uid

func draw_sleeve() -> bool:
	return field != null and field.draw()

func hold_pin(pin, delta:float) -> bool:
	if field==null or not field.live(): return false
	var a=pin.node_a
	var b=pin.node_b
	if not ("human" in a and "human" in b) or b.human!=gm.hostage or not is_instance_valid(gm.hostage): return false
	var h=b.human
	var actor=a.human
	if not is_instance_valid(actor) or not actor.alive or actor.is_arrested or not h.alive or actor==h: return false
	pin.tension_line.hide()
	pin.tension_line.process_mode=Node.PROCESS_MODE_DISABLED
	var gap:Vector3=pin.global_pivot_b-pin.global_pivot_a
	if gap.length()>1.45:
		# Tear a stretched grip instead of leaving the player tethered at a distance.
		if pin.is_node_a_authority:
			var arm="L" if a==actor.hand_L else "R"
			net.send(0,pin,"RPC_set_nodes",["",""])
			net.send(0,actor,"RPC_update_grabbed_object",[arm,""])
		return true
	# Constrain the two local contact points, leaving the rest of the ragdoll free.
	if pin.is_node_a_authority:
		var dv:Vector3=(gap*15.0 + b.linear_velocity-a.linear_velocity).limit_length(4.0)
		a.linear_velocity+=dv*minf(1.0,delta*38.0)
	if pin.is_node_b_authority:
		var dv:Vector3=(-gap*13.0 + a.linear_velocity-b.linear_velocity).limit_length(3.6)
		b.linear_velocity+=dv*minf(1.0,delta*31.0)
		h.set_meta("hand_owner",actor.id)
		h.set_meta("hand_till",Time.get_ticks_msec()+100)
	return true

func allow_hostage_call(h, sender:int, path:String) -> bool:
	return field==null or field.accept_command(h,sender,path)

func coffee_active(h) -> bool:
	return field!=null and field.coffee.active(h,Time.get_ticks_msec()) and field.live() and gm.current_phase==3

func coffee_move(h, direction:Vector3) -> Vector3:
	if coffee_active(h) and not field.ride.running.has(h.id) and not h.is_arrested:
		direction.x*=Field.Coffee.MOVE
		direction.z*=Field.Coffee.MOVE
	elif field!=null and field.live() and gm.current_phase==3 and field.arcade.active(h,Time.get_ticks_msec()) and not field.ride.running.has(h.id) and not h.is_arrested:
		direction.x*=1.15
		direction.z*=1.15
	return direction

func coffee_stun(h, duration:float) -> float:
	return duration*Field.Coffee.STUN if coffee_active(h) else duration

func held_walk(h,delta:float) -> bool:
	if field==null or not field.live() or h!=gm.hostage: return false
	var now=Time.get_ticks_msec()
	var holder=globals.get_human_by_id(h.get_meta("hand_owner")) if h.has_meta("hand_till") else null
	if h.has_meta("hand_till") and (not is_instance_valid(holder) or not holder.alive or holder.is_arrested or now>h.get_meta("hand_till") or not field.gripping(holder)):
		holder=null
		h.remove_meta("hand_till")
		h.travel_points.clear()
		h.is_moving=false
		h.input_dir=Vector3.ZERO
	if field.ops.events.running and not is_instance_valid(holder) and not field.data.watch and field.awake_hostage():
		field.ops.events.walk(h,delta)
		return true
	# A real grab still applies forces in hold_pin. Walking requires a lawyer's
	# native follow gesture, never just a grab, and remains restricted all round.
	if field.data.watch:
		var escort=h.imprinted_human
		var called=field.able(escort) and escort.team==LAWYER
		if not called and escort!=null:field.clear_escort()
		if not called or not field.awake_hostage() or (is_instance_valid(holder) and holder!=escort):
			h.travel_points.clear()
			h.is_moving=false
			h.input_dir=Vector3.ZERO
			return true
	if not is_instance_valid(holder):return false
	var v:Vector3=holder.hips.global_position-h.hips.global_position
	v.y=0
	h.travel_points.clear()
	h.input_movement_state=1
	h.is_moving=v.length()>.82
	h.input_dir=Vector3.ZERO
	if h.is_moving:
		h.pivot.global_rotation.y=lerp_angle(h.pivot.global_rotation.y,atan2(v.x,v.z),minf(1.0,delta*8.0))
		h.input_dir=v.normalized().rotated(Vector3.UP,-h.pivot.global_rotation.y)
	if is_host(): on_follow(h,holder.id)
	return true
