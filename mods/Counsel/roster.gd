extends RefCounted
## Use the same PackedScene, signals, layout and PlayerBadge as the other two buttons.
const BUTTON := "res://interface/gamemode/team_join_button.tscn"
var card
var current := []
var heading: Label

func fit_label(btn, title: String):
	var label: Label = btn.get_node("Panel/team_name_label")
	label.text = title
	if label.label_settings:
		label.label_settings = label.label_settings.duplicate()
		label.label_settings.font_size = 26
	else: label.add_theme_font_size_override("font_size",26)
	label.clip_text = true
	var joined: Label = btn.get_node("Panel/joined_team_label")
	joined.offset_left = 6
	joined.offset_right = -6
	joined.pivot_offset.x = 99
	joined.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func attach(mode, callback: Callable) -> bool:
	if is_instance_valid(card): return true
	if not "bandit_join_button" in mode or not is_instance_valid(mode.bandit_join_button): return false
	var row = mode.bandit_join_button.get_parent()
	if not row is HBoxContainer or not row.is_inside_tree(): return false
	var scene := load(BUTTON) as PackedScene
	if scene == null: return false
	card = scene.instantiate()
	card.name = "lawyer_join_button"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(callback)
	row.add_child(card)
	row.move_child(card,1)
	for b in row.get_children():
		if b is Button and b.has_node("Panel/team_name_label"):
			fit_label(b, "LAWYERS" if b==card else b.get_node("Panel/team_name_label").text)
	card.get_node("Panel/ColorRect2").color = Color("91672d")
	card.get_node("Panel/ColorRect").color = Color("503e28")
	# The stock background tints the whole texture. Draw the scales separately.
	card.get_node("Panel/ColorRect/background_texturerect").hide()
	var scales := TextureRect.new()
	scales.name = "Scales"
	scales.texture = emblem()
	scales.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scales.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scales.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.get_node("Panel").add_child(scales)
	scales.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	scales.offset_left = -85
	scales.offset_right = 85
	scales.offset_top = -40
	scales.offset_bottom = 130
	heading = Label.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.get_node("Panel").add_child(heading)
	heading.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	heading.offset_top = -55
	heading.offset_bottom = -13
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color",Color("ffdb88"))
	heading.add_theme_font_size_override("font_size",19)
	card.update_joined_team(false)
	return true

func refresh(ids: Array, uid: int, force := false):
	if not is_instance_valid(card): return
	if force or ids != current or heading.text == "":
		current = ids.duplicate()
		card.update_team_member_list(ids)
		heading.text = "%d OF 2" % ids.size()
		card.disabled = ids.size() >= 2 and uid not in ids
	if card.joined != (uid in ids): card.update_joined_team(uid in ids)

static func emblem() -> Texture2D:
	var im := Image.create_empty(500,512,false,Image.FORMAT_RGBA8)
	im.fill(Color.TRANSPARENT)
	var brass := Color("bd9756")
	for r in [Rect2i(244,145,12,228),Rect2i(150,183,200,9),Rect2i(206,376,88,9),Rect2i(229,358,42,18),Rect2i(236,156,28,12)]:
		im.fill_rect(r,brass)
	for x in [173,327]:
		for i in 94:
			for d in [-1,1]: im.fill_rect(Rect2i(x+d*int(i*0.54),191+i,3,1),brass)
		for i in 30: im.fill_rect(Rect2i(x-54+i,286+i,108-i*2,1),brass)
	return ImageTexture.create_from_image(im.get_region(Rect2i(112,140,276,250)))
