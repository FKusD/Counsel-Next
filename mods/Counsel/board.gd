extends CanvasLayer
## Shared Russian casebook, for the game and the local test desk.
signal action(kind: String, value: Variant)
signal dismissed
const Case = preload("res://mods/Counsel/case.gd")
const Mission = preload("res://mods/Counsel/mission.gd")
const PAPER := Color("f4ecd8")
const INK := Color("242f36")
const MUTED := Color("586368")
const RED := Color("a23729")
const BLUE := Color("22578c")
const GREEN := Color("216653")
const GOLD := Color("eec375")
const WHITE := Color("f4f1e8")
const PANEL := Color("182a34")
const FIELD := Color("263c49")
var frame: PanelContainer
var content: VBoxContainer
var draft := 5000
var page := 0
var state := {}
var close_on_esc := false
var equipment: Callable

static func style(color: Color, margin := 0, radius := 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s

static func label(parent: Node, msg: String, size := 16, color := WHITE, wrap := false) -> Label:
	var l := Label.new()
	l.text = msg
	if color in [INK,MUTED,BLUE,GREEN,RED]: l.add_theme_constant_override("outline_size",0)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

static func row(parent: Node, gap := 8) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", gap)
	parent.add_child(r)
	return r

static func pile(parent: Node, gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	parent.add_child(v)
	return v

static func card(parent: Node, color := PANEL, padding := 18, gap := 8) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style(color, padding, 8))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	return pile(panel, gap)

static func button(parent: Node, msg: String, cb: Callable, enabled := true, highlighted := false) -> Button:
	var b := Button.new()
	b.text = msg
	if highlighted: b.add_theme_constant_override("outline_size",0)
	b.disabled = not enabled
	b.custom_minimum_size.y = 37
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", style(GOLD if highlighted else FIELD, 7))
	b.add_theme_stylebox_override("hover", style(Color("ffda94") if highlighted else Color("385668"), 7))
	b.add_theme_stylebox_override("disabled", style(Color("27343c"), 7))
	b.add_theme_stylebox_override("pressed", style(Color("477188"), 7))
	for k in ["font_color", "font_hover_color", "font_focus_color"]:
		b.add_theme_color_override(k, INK if highlighted else WHITE)
	b.add_theme_color_override("font_disabled_color", Color("91a0a6"))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

static func clear(parent: Node):
	for n in parent.get_children():
		parent.remove_child(n)
		n.queue_free()

static func rub(amount: int) -> String:
	var s := str(absi(amount))
	var k := s.length() - 3
	while k > 0:
		s = s.insert(k, " ")
		k -= 3
	return ("−" if amount < 0 else "") + s + " ₽"

func build(parent: Control, closable := false):
	close_on_esc = closable
	frame = PanelContainer.new()
	frame.add_theme_stylebox_override("panel", style(PAPER, 22, 8))
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	content = pile(scroll, 12)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func _switch(index: int):
	if index==2 and equipment.is_valid():
		equipment.call()
		return
	page = index
	render(state)

func render(s: Dictionary):
	state = s
	clear(content)
	if s.is_empty():
		label(content, "Нет открытого дела", 24, INK)
		return
	var header := row(content)
	label(header, "БЮРО   /   ДЕЛО № %03d" % s.number, 14, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if close_on_esc:
		button(header, "Закрыть   ×", func(): dismissed.emit()).size_flags_horizontal = Control.SIZE_SHRINK_END
	var counsel: bool = s.team == Case.COUNSEL
	label(content, {1:"Бандиты", 2:"Полиция", 4:"Адвокат"}[s.team], 32, INK)
	if not s.result.is_empty():
		_report(s)
		return
	var status := "Вы выбыли" if not s.active else "Открыты переговоры"
	if counsel and s.active:
		status = "Под защитой" if s.protected else "Неприкосновенность снята"
	label(content, status + ("     /     " + rub(s.funds) if counsel else ""), 17, GREEN if s.active and (not counsel or s.protected) else RED)
	for side in s.fines:
		label(content, "−%d%% к доходу команды «%s»" % [75 if s.counts[side] >= 2 else 50, "Полиция" if side == 2 else "Бандиты"], 15, RED)
	if not s.active:
		return
	var tabs := row(content)
	if page == 2 and not counsel:
		page = 1
	for i in range(3 if counsel else 2):
		button(tabs, ["Задания", "Договор", "Снаряжение"][i], _switch.bind(i), true, page == i)
	match page:
		0: _brief(s)
		1: _contract(s)
		2: _shop(s)

func _brief(s: Dictionary):
	var i: Dictionary = s.get("info",{})
	if not i.is_empty():
		var job := card(content,PANEL,14,7)
		label(job,i.title,20,GOLD,true)
		label(job,i.goal,17,WHITE,true)
		if i.has("secret"):
			label(job,"ПОРУЧЕНИЕ БЮРО   /   +"+rub(i.secret[1]),13,GOLD)
			label(job,i.secret[0],16,WHITE,true)
		for note in i.notes: label(job,note,15,Color("bddbd3"),true)
		if not i.ops.is_empty():
			label(content,"ДЕЙСТВИЯ ВО ВРЕМЯ РАУНДА",13,MUTED)
			for k in i.ops:
				var b := button(content,i.ops[k],action.emit.bind("mission",k),true,k!="burn")
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size.y = 42
	var f: Dictionary = s.facts
	if f.is_empty():
		label(content, "Чтобы прочитать сводку, возьмите справочник. Он один на раунд.", 18, INK, true)
		return
	var amounts := row(content)
	for key in ["hostage", "bag"]:
		var col := card(amounts, Color("e7dcc2"), 12, 4)
		label(col, "ЗАЛОЖНИК" if key == "hostage" else "СУМКА НА СТАРТЕ", 12, MUTED)
		label(col, rub(f[key]) if int(f[key]) >= 0 else ("Скрыто" if f[key] == -2 else "Нет сумки"), 22, INK)
	for key in ["police_goal", "band_goal"]:
		label(content, "ПОЛИЦИЯ" if key == "police_goal" else "БАНДИТЫ", 14, BLUE if key == "police_goal" else RED)
		label(content, str(f[key]), 18, INK, true)
	if f.has("hint") and (s.team != 4 or i.is_empty()):
		var note := card(content, Color("e7dcc2"), 12, 3)
		label(note, "ЗАМЕТКА ПОСРЕДНИКУ", 12, GREEN)
		label(note, str(f.hint), 16, INK, true)

func _contract(s: Dictionary):
	var o: Dictionary = s.offer
	if not o.is_empty():
		label(content, "Предложение   •   " + rub(o.amount), 23, INK)
		for side in [Case.POLICE, Case.BAND]:
			var yes: bool = o.signed.has(side)
			label(content, ("Полиция" if side == 2 else "Бандиты") + ("   /   подписано" if yes else "   /   ожидается подпись"), 17, GREEN if yes else MUTED)
		if s.team in Case.SIDES and not o.signed.has(s.team):
			button(content, "Подписать от своей команды", func(): action.emit("sign", o.version))
	else:
		label(content, "Сумма пока не предложена.", 18, INK)
	if s.team == 4 and not s.facts.is_empty() and o.get("signed", {}).size() < 2:
		var r := row(content)
		var box := SpinBox.new()
		box.min_value = 1
		box.max_value = 999999
		box.value = draft
		box.suffix = "₽"
		box.value_changed.connect(func(x): draft = int(x))
		r.add_child(box)
		button(r, "Предложить", func(): box.apply(); action.emit("offer", int(box.value)))
		if not o.is_empty():
			label(content, "Новое предложение сбросит подписи.", 15, RED, true)
	label(content, "Подписи не передают деньги. Гонорар за сделку начисляется только после фактического обмена.", 16, MUTED, true)

func _shop(s: Dictionary):
	for key in Case.SHOP:
		var item: Array = Case.SHOP[key]
		var owned: bool = key in s.items
		var line := row(content)
		label(line, item[0], 17, INK).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := button(line, "Выдано" if owned else rub(item[1]), action.emit.bind("buy", key), not owned and s.funds >= item[1] and key in s.get("stock", Case.SHOP))
		b.custom_minimum_size.x = 130
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
	label(content, "Покупки сохраняют защиту. Нападение первым или подбор огнестрельного оружия снимают её до конца раунда. Рация открывает передачу голоса своей команде.", 15, MUTED, true)

func _report(s: Dictionary):
	var r: Dictionary = s.result
	label(content, "Итог раунда", 23, INK)
	for side in [Case.POLICE, Case.BAND]:
		var group := card(content, Color("e7dcc2"), 12, 4)
		var fine: bool = side in s.fines
		label(group, ("ПОЛИЦИЯ" if side == 2 else "БАНДИТЫ") + (("   /   −75%" if s.counts[side]>=2 else "   /   −50%") if fine else ""), 14, RED if fine else MUTED)
		if r.has("jobs"):
			label(group,Mission.NAMES[r.jobs[side]]+"   /   премия до множителей "+rub(r.awards[side]),15,INK,true)
			if r.charges[side]: label(group,"Оплата бюро   −"+rub(r.charges[side]),15,RED)
			if side==2 and r.vip_lost: label(group,"Гибель VIP   /   выплата обнулена",15,RED)
		label(group, rub(r.gross[side]) + "   →   " + rub(r.net[side]), 23, INK)
		label(group, "Общий счёт   " + rub(r.totals[side]), 15, MUTED)
	label(content, "Гонорар каждого адвоката", 17, MUTED)
	label(content, rub(r.base) + " + " + rub(r.bonus) + " = " + rub(r.fee), 23, GREEN)
	if r.deal: label(content,"Обмен   +250 ₽",15,GREEN)
	if r.has("fees"):
		for k in r.fees: label(content,k+"   +"+rub(r.fees[k]),15,GREEN)
		if s.team == 4:
			var task: Array = Mission.Deck.TASKS[r.task]
			label(content,("Выполнено · " if "Поручение" in r.fees else "Не выполнено · ")+task[0],16,MUTED,true)
	if s.team == 4:
		if s.get("pocket",0) > 0:
			label(content, "Наличные в инвентаре   +" + rub(s.pocket), 16, GREEN)
		label(content, "На счету   " + rub(s.funds), 18, INK)
