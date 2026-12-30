extends Control

signal take

# Only appearance and draw weight belong in the presentation layer.
const MODELS = [
	{"id":"electron","title":"Электрон-5","weight":30,"band":"353937","rim":"adb4ac"},
	{"id":"smena","title":"Смена","weight":25,"band":"965333","rim":"b7b4a6"},
	{"id":"neva","title":"Нева","weight":20,"band":"a7adaf","rim":"d1d6d6"},
	{"id":"diver","title":"Водолаз","weight":15,"band":"292f34","rim":"536069"},
	{"id":"director","title":"Директорские","weight":8,"band":"cba05c","rim":"f2cc81"},
	{"id":"nights","title":"Белые ночи","weight":2,"band":"342538","rim":"e4e8f4"}
]
static var images={}
static var faces={}
var model:int
var hot=false

static func pick(ticket:int)->int:
	assert(ticket>=0 and ticket<100)
	for i in MODELS.size():
		ticket-=MODELS[i].weight
		if ticket<0:return i
	return -1

static func texture(index:int,face_only:=false)->Texture2D:
	if not images.has(index):
		var path="res://mods/Counsel/watches/"+MODELS[index].id+".png"
		var pic=Image.new()
		if pic.load_png_from_buffer(FileAccess.get_file_as_bytes(path))!=OK:
			push_error("Нет изображения часов "+path)
			return null
		var crop=pic.get_region(Rect2i(28,88,224,224))
		crop.generate_mipmaps()
		pic.generate_mipmaps()
		images[index]=ImageTexture.create_from_image(pic)
		faces[index]=ImageTexture.create_from_image(crop)
	return faces[index] if face_only else images[index]

func _init(index:int):
	model=index

func _ready():
	name="CounselWatch"
	size=Vector2(150,165)
	mouse_filter=Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	tooltip_text="Забрать «%s»  ·  ЛКМ\nПосле кражи заложник пойдёт только на зов адвоката." % MODELS[model].title
	mouse_entered.connect(highlight.bind(true))
	mouse_exited.connect(highlight.bind(false))

func highlight(value):
	hot=value
	queue_redraw()

func _gui_input(event):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		take.emit()
		accept_event()

func _draw():
	var item=MODELS[model]
	var art=texture(model)
	var ink=Color("1b211e")
	var gold=Color("ffdd8c") if hot else Color("e9bf79")
	if art:
		draw_texture_rect(art,Rect2(33,0,84,120),false)
	draw_rect(Rect2(0,119,150,46),ink)
	draw_rect(Rect2(0,119,150,2),gold)
	draw_string(ThemeDB.fallback_font,Vector2(0,139),item.title,HORIZONTAL_ALIGNMENT_CENTER,150,15,Color("f0ebdc"))
	draw_string(ThemeDB.fallback_font,Vector2(0,158),"ЛКМ  ·  Забрать",HORIZONTAL_ALIGNMENT_CENTER,150,15,gold)
