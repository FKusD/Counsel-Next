extends RefCounted

const Watch=preload("res://mods/Counsel/watch.gd")
const PRICE = {"dummy":400,"lamp":200,"sedan":1200,"van":1200,"pack":100,"rpg":1500,"bazooka":1500,"fpv":1500,"vest":550,"scope":450,"silencer":350,"sleeve":700,"bun":50,"pie":100,"coffee":150}
const NAMES = {"dummy":"Муляж сумки","lamp":"Фонарик   ·   L","sedan":"ВАЗ-2106   ·   4 места","van":"Броневик SMOG   ·   6 мест","pack":"Сигареты · 3 шт.","rpg":"РПГ-26","bazooka":"Базука","remote":"Пульт FPV","fpv":"Оператор FPV","vest":"Бронежилет","scope":"Оптика","silencer":"Глушитель","sleeve":"Два ПМ в рукавах","bun":"Булочка","pie":"Пирожок","coffee":"Кофе"}
const KITS = ["rpg","bazooka","fpv"]
const RARE = ["dummy","sedan","van","rpg","bazooka","fpv"]
const GUNS = ["pm","tt","aks","akms","kiparis","aps","suchka","rpk","kedr","ppn","saiga","groza","pps"]
# Additional native rifle IDs. Do not extend silencer or mission eligibility.
const SCOPE_RIFLES=["aks_gl","devyatka","asa","bubenka"]

# Both the PM and the magazine are ordinary game objects owned by the shooter.
# Never put a magazine's worth of bullets into the single-round chamber.
static func load_pm(field,gun,id):
	if not is_instance_valid(gun) or not is_instance_valid(gun.magazine_point):return null
	if not field.mod.globals.object_list.has("magazine_pm"):return null
	var mag=field.mod.globals.spawn_object("magazine_pm",id,gun.magazine_point.global_position)
	if not is_instance_valid(mag):return null
	field.mod.net.send(0,mag,"RPC_attach",[gun.magazine_point.get_path(),gun.get_path()])
	return mag

var stock={}
var bought={}
var watch=0
var watch_type=-1
# The host picks a valuation once. It never goes into an inventory snapshot.
const VALUES={
	"electron":[100,150,200], "smena":[100,200,300], "neva":[200,350,500],
	"diver":[350,600,850], "director":[500,900,1300], "nights":[800,1150,1500]
}
var watch_price=0
var token=0
var drones={}
var sleeve={}
var attachments={}
var worn={}
# Kept for the whole round, including after the one team copy is sold.
var fourth={}

static func special(side,roll):
	if roll<8:return "rpg" if side==1 else "bazooka"
	if roll<20:return "fpv"
	return ""

func begin(roster:Dictionary,epoch:int,rng:RandomNumberGenerator,courtyard:=false):
	token=epoch
	watch=0
	watch_type=Watch.pick(rng.randi_range(0,99))
	var offers=VALUES[Watch.MODELS[watch_type].id]
	watch_price=offers[rng.randi_range(0,offers.size()-1)]
	stock.clear()
	bought.clear()
	drones.clear()
	sleeve.clear()
	attachments.clear()
	worn.clear()
	for side in [1,2]:
		stock[side]=["vest","scope","silencer","sleeve"]
		fourth[side]=special(side,rng.randi_range(0,99))
		if fourth[side]!="":stock[side].append(fourth[side])
		if side==2:stock[side].append("lamp")
		if courtyard or rng.randf()<.10:stock[side].append("sedan" if side==1 else "van")
	for id in roster: bought[id]=[]

func allowed(id:int,team:int,key:String,money:int,phase:int,in_shop:bool) -> bool:
	if not bought.has(id) or not PRICE.has(key) or key in bought[id] or money<PRICE[key]:return false
	if key in KITS and fourth.get(team,"")!=key:return false
	if key=="pack":return team in [1,2,4] and (phase==2 or (phase==3 and in_shop))
	if key in ["bun","pie","coffee"]:return phase==3 and in_shop and team in [1,2,4]
	if team not in [1,2] or not stock.has(team) or key not in stock[team]:return false
	return phase==2

func commit(id:int,team:int,key:String):
	bought[id].append(key)
	if key in RARE: stock[team].erase(key)
	if key=="sleeve":sleeve[id]=true

static func solid(parent,size:Vector3,pos:Vector3,color:String,kind="box"):
	var n=MeshInstance3D.new()
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color(color)
	mat.roughness=.8
	if kind=="tube":
		var tube=CylinderMesh.new()
		tube.radial_segments=12
		tube.top_radius=size.x*.5
		tube.bottom_radius=size.x*.5
		tube.height=size.y
		n.mesh=tube
	else:
		var shape=BoxMesh.new()
		shape.size=size
		n.mesh=shape
	n.material_override=mat
	n.position=pos
	parent.add_child(n)
	return n

const Models=preload("res://mods/Counsel/equipment_models.gd")

static func model(parent,key:String):
	return Models.add(parent,key)

# Only remote actors need the visible carrier. Attach to the torso bone,
# never to a collision object owned by a dropped item.
static func wear_model(h):
	if not is_instance_valid(h) or not "midsection" in h or not is_instance_valid(h.midsection):return
	var torso=h.midsection
	if not torso is Node3D or not torso.has_node("CollisionShape3D") or torso.has_node("CounselWorn"):return
	var carrier=model(torso,"worn")
	carrier.scale=Vector3(1.47,1.27,1.06)
	carrier.position.y=.054

static func remove_worn(h):
	if not is_instance_valid(h) or not "midsection" in h or not is_instance_valid(h.midsection):return
	if not h.midsection is Node3D:return
	var carrier=h.midsection.get_node_or_null("CounselWorn")
	if is_instance_valid(carrier):
		h.midsection.remove_child(carrier)
		carrier.queue_free()

static func install(gun,key:String):
	if gun.has_meta(key):return
	if key=="silencer":
		model(gun.muzzle_point,"silencer").position.y=.074
		gun.muzzle_flash_effect="muzzle_flash_pb"
		gun.muzzle_light.visible=false
	elif key=="scope":
		var base=Vector3(0,gun.muzzle_point.position.y*.38,gun.muzzle_point.position.z+.073)
		model(gun,"optic").position=base
		var p=Marker3D.new()
		gun.add_child(p)
		p.position=base-Vector3(0,.218,0)
		gun.zoom_point=p
		gun.zoom_fov=31.0
	gun.set_meta(key,true)

static func dress(n):
	if not is_instance_valid(n) or not n.is_inside_tree():return
	var k=str(n.name)
	if k.begins_with("object_counsel_maxim_"):
		if n.has_node("CounselMaxim"):return
		n.inventory_name="Максим"
		n.description="Из белого универсала. Штатное управление и короб «Бубёнки»."
		var body=n.get_node_or_null("weapon_bubenka/weapon_bubenka_rig/Skeleton3D/weapon_bubenka")
		if not is_instance_valid(body):return
		var replica=MeshInstance3D.new()
		replica.name="CounselMaxim"
		replica.mesh=load("res://mods/Counsel/yard/fleet.res").get_meta("maxim")
		replica.basis=Basis(Vector3.DOWN,Vector3.BACK,Vector3.LEFT)
		replica.position=Vector3(0,.54,0)
		n.add_child(replica)
		body.hide()
	elif k.begins_with("object_counsel_bazooka_"):
		n.inventory_name="Базука"
		n.description="SMOG • одноразовый гранатомёт"
		# Reuse the native one-shot launcher and controls, with a distinct housing.
		model(n.muzzle_point,"bazooka")
	elif k.begins_with("object_counsel_sleeve_"):
		n.inventory_name="ПМ из рукава"
		if n.has_node("CounselSleeve"):return
		n.bullets_left=1
		model(n,"sleeve")
	elif k.begins_with("object_counsel_vest_"):
		n.inventory_name="Бронежилет"
		n.can_stow=true
		n.description="Защищает торс в нижних слотах 1–4"
		n.already_saved=true
		if n.has_node("CounselVest"):return
		for mesh in n.find_children("*","MeshInstance3D",true,false):mesh.hide()
		model(n,"vest")

# Match the game's own focus ray, held-object priority, keybinds and outline.
const INTERACTION="res://objects/interaction_point.tscn"
static func interaction(parent,part,center,size,title,description,callback):
	if not ResourceLoader.exists(INTERACTION):return null
	var point=load(INTERACTION).instantiate()
	point.position=center
	point.interact_range=1.95
	point.title=title
	point.description=description
	point.enabled=false
	var collision=point.get_node("CollisionShape3D")
	collision.shape=BoxShape3D.new()
	collision.shape.size=size
	collision.disabled=false
	var mesh=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part.mesh.get_mesh_arrays())
	part.mesh=mesh
	point.display_mesh=part
	point.display_mesh_rotated=Vector3.ZERO
	point.interacted_with.connect(callback)
	parent.add_child(point)
	return point

static func grab_key()->String:
	return bind_key("grab")

static func bind_key(action)->String:
	if InputMap.has_action(action):
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				var code=e.physical_keycode if e.physical_keycode else e.keycode
				if code:return OS.get_keycode_string(code)
			if e is InputEventMouseButton:
				if e.button_index==MOUSE_BUTTON_LEFT:return "ЛКМ"
				if e.button_index==MOUSE_BUTTON_RIGHT:return "ПКМ"
				return e.as_text()
	return "Взаимодействие"
