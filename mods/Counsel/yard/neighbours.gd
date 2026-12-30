extends RefCounted
# Ambient dialogue is owned by the listener. Never consume the host's loot RNG.
const WORDS={
	"t0":"Толик · Гараж не продаётся. Люда уже объяснила.",
	"t1":"Толик · Видик рабочий. Только кассету не отдаёт.",
	"t2":"Толик · Мурзик? Он у меня тут на фуфайке спал.",
	"t3":"Толик · Лестницу вернёшь? Мне крышу крыть нечем.",
	"t4":"Из-за двери · Ты дверь прикрой. Я ж не весь Ленинград отапливаю.",
	"l0":"Из окна · Мурзик! Домой! Я тебе минтай купила!",
	"l1":"Из окна · Толя! Ты опять гараж продаёшь?",
	"l2":"Соседка · Кто на стенке написал, тот и красить будет!",
	"l3":"Из окна · Петрович, лестницу-то свою нашёл?",
	"l4":"Соседка · Молодые люди, вы потише! У меня ребёнок уснул!"
}
# Entry rectangle at hips height, voice origin, lines for that location.
const PLACES=[
	[AABB(Vector3(-21.64,.28,-13.83),Vector3(2.88,1.43,2.58)),Vector3(-20.49,1.59,-14.84),["t0","t1","t2","t3"]],
	[AABB(Vector3(-25.12,.28,9.62),Vector3(4.83,1.43,6.2)),Vector3(-24.13,5.03,12.2),["l2","l4"]],
	[AABB(Vector3(-34.29,3.71,8.59),Vector3(5.62,1.52,3.4)),Vector3(-30.51,5.01,11.89),["l4","t4","l2"]],
	[AABB(Vector3(-32.75,.28,-1.54),Vector3(5.03,1.43,7.48)),Vector3(-33.88,5.17,3.13),["l0","l3"]],
	[AABB(Vector3(-26.24,.28,-10.65),Vector3(7.47,1.43,4.17)),Vector3(-21.34,5.22,-17.99),["l0","l1"]],
	[AABB(Vector3(2.62,.28,8.32),Vector3(3.77,2.85,2.46)),Vector3(4.21,2.69,10.45),["t4","l4"]]
]
const GAP=52000
var rng=RandomNumberGenerator.new()
var seen={}
var attempted={}
var next_time=0
var current=-1
var entered=0
var sound
var until=0
var caption=""

func _init():
	rng.randomize()

func reset():
	if is_instance_valid(sound):
		sound.stop()
		sound.queue_free()
	sound=null
	caption=""
	until=0
	seen.clear()
	attempted.clear()
	next_time=0
	current=-1
	entered=0

func visit(p,now,quiet):
	var place=-1
	for i in PLACES.size():
		if PLACES[i][0].has_point(p):
			place=i
			break
	if place!=current:
		current=place
		entered=now
	if place<0 or attempted.has(place) or seen.size()>=3:return ""
	if now-entered<550 or not quiet or now<next_time:return ""
	attempted[place]=true
	if rng.randf()>=.36:return ""
	var choices=[]
	for k in PLACES[place][2]:
		if not seen.has(k):choices.append(k)
	if choices.is_empty():return ""
	var line=choices[rng.randi_range(0,choices.size()-1)]
	seen[line]=true
	next_time=now+GAP
	return line

static func clip(key):
	return AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes("res://mods/Counsel/yard/talk/"+key+".ogg"))

func tick(field,h,now):
	var mod=field.mod
	var level=mod.gm.level
	if not is_instance_valid(level) or not level.has_node("map/City/StreetLife"):return
	var ready=mod.gm.current_phase==3 and field.able(h) and not field.blocks() and not mod.opened and not field.ladder.moving
	if now<until and (not ready or mod.note.text!=caption):
		if is_instance_valid(sound):sound.stop()
		if mod.note.text==caption:mod.note.hide()
		until=0
	if not ready:
		current=-1
		return
	var key=visit(h.hips.global_position,now,not mod.note.visible)
	if key=="":return
	if not is_instance_valid(sound):
		sound=AudioStreamPlayer3D.new()
		sound.name="Neighbours"
		level.add_child(sound)
		sound.max_db=-10.
		sound.attenuation_filter_cutoff_hz=4600
	sound.stream=clip(key)
	sound.global_position=PLACES[current][1]
	sound.unit_size=2.4 if current==0 else 5.1
	sound.max_distance=8. if current==0 else 16.
	sound.volume_db=-9. if current==0 else -7.
	sound.play()
	caption=WORDS[key]
	var duration=ceili(sound.stream.get_length()*1000)+300
	until=now+duration
	mod.notice(caption,duration)
