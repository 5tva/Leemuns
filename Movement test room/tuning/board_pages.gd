class_name BoardPages
extends PanelContainer
## What is written on the board in the headset: the same settings as TuningPanel on a Mac, on
## pages with bigger letters and buttons, and one page with all the numbers to read out.

const INK := TuningPanel.INK
const PAPER := Color("f0e1c4")
const CHANGED := Color("a3401f")
const SIZE := Vector2i(1000, 740)
const HELP := "Point at something and pull the trigger."
## The movement settings that go on a page of their own.
const WALLS: Array[StringName] = [&"steepest_climb", &"wall_stick", &"wall_kick", &"wall_run"]

signal close_wanted

var tuning: Tuning

var _pages := {}
var _tabs := {}
var _hint: Label
var _undo: Button
var _steps_back: Array[String] = []
var _before := ""
## Each brings one part up to date.
var _updates: Array[Callable] = []


func _init(of: Tuning) -> void:
	tuning = of


func _ready() -> void:
	theme = _look()
	size = SIZE
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	add_child(page)

	var top := HBoxContainer.new()
	page.add_child(top)
	var middle := PanelContainer.new()
	middle.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(middle)

	_add_page(top, middle, "Movement", _dial_page(tuning.dials.filter(func(dial: Dial) -> bool: return dial.property not in WALLS)))
	_add_page(top, middle, "Walls", _dial_page(tuning.dials.filter(func(dial: Dial) -> bool: return dial.property in WALLS)))
	for ability in tuning.abilities:
		var own := _dial_page(tuning.ability_dials[ability])
		var switch := _switch(own, ability)
		own.move_child(switch, 0)
		_add_page(top, middle, Tuning.ability_title(ability), own)
	_add_page(top, middle, "My numbers", _number_page())
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	_undo = _button(top, "Undo", undo, "Takes back the last thing you changed.")
	_updates.append(func() -> void: _undo.disabled = _steps_back.is_empty())
	_button(top, "Close", close_wanted.emit, "Y on the left hand does this too.")

	_hint = _label(page, HELP, 23)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var sets := HBoxContainer.new()
	page.add_child(sets)
	for title: String in Tuning.SETS:
		var note := "Back to the original numbers." if Tuning.SETS[title].is_empty() else "Moves like %s." % title
		var button := _button(sets, title, tuning.use_set.bind(title), note)
		button.toggle_mode = true
		_updates.append(func() -> void: button.set_pressed_no_signal(tuning.current_set() == title))
	var favorite := _button(sets, Tuning.FAVORITE, tuning.use_favorite, "Back to the numbers you saved.")
	_updates.append(func() -> void: favorite.disabled = not tuning.has_favorite())
	_button(sets, "Save favorite", tuning.keep_favorite, "Remembers all the numbers as they are now.")
	for button: Button in sets.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	tuning.changed.connect(refresh)
	show_page("Movement")
	refresh()


func refresh() -> void:
	for update in _updates:
		update.call()


func show_page(title: String) -> void:
	for other: String in _pages:
		_pages[other].visible = other == title
		_tabs[other].set_pressed_no_signal(other == title)


## The trigger was pulled or let go. Whatever changes in between can be taken back in one go.
func pull(down: bool) -> void:
	if down:
		_before = tuning.snapshot()
	elif _before:
		if _before != tuning.snapshot():
			_steps_back.append(_before)
		_before = ""
		refresh()


func undo() -> void:
	_before = ""
	if _steps_back:
		tuning.restore(_steps_back.pop_back())


func _add_page(top: Control, middle: Control, title: String, page: Control) -> void:
	middle.add_child(page)
	_pages[title] = page
	_tabs[title] = _button(top, title, show_page.bind(title), HELP)
	_tabs[title].toggle_mode = true


func _dial_page(dials: Array) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	for dial: Dial in dials:
		_add_dial(page, dial)
	return page


func _add_dial(page: Control, dial: Dial) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	page.add_child(row)
	_label(row, dial.title, 26).custom_minimum_size.x = 235
	_button(row, "-", tuning.nudge.bind(dial, -1), dial.note).custom_minimum_size.x = 62
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	slider.min_value = dial.lowest
	slider.max_value = dial.highest
	slider.step = dial.step
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_FILL
	slider.value_changed.connect(func(to: float) -> void: tuning.set_dial(dial, to))
	_explain(slider, dial.note)
	row.add_child(slider)
	_button(row, "+", tuning.nudge.bind(dial, 1), dial.note).custom_minimum_size.x = 62
	var number := _label(row, "", 28)
	number.custom_minimum_size.x = 76
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var usual := _button(row, "Reset", func() -> void: tuning.set_dial(dial, dial.usual), "Back to the original, %s." % String.num(dial.usual, 2))
	_updates.append(func() -> void:
		slider.set_value_no_signal(dial.value())
		number.text = dial.text()
		number.add_theme_color_override("font_color", CHANGED if dial.is_changed() else INK)
		usual.disabled = not dial.is_changed())


func _switch(page: Control, ability: Node) -> Button:
	var title := Tuning.ability_title(ability)
	var button := _button(page, "", func() -> void: tuning.set_ability(ability, not ability.get(&"enabled")), "Turns %s on or off." % title.to_lower())
	button.toggle_mode = true
	_updates.append(func() -> void:
		var on: bool = ability.get(&"enabled")
		button.set_pressed_no_signal(on)
		button.text = "%s is %s" % [title, "ON" if on else "OFF"])
	return button


## Everything on one page, to read out or to take a picture of.
func _number_page() -> Control:
	var page := VBoxContainer.new()
	var list := GridContainer.new()
	list.columns = 2
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("h_separation", 60)
	list.add_theme_constant_override("v_separation", 10)
	page.add_child(list)
	for dial in tuning.all_dials():
		_add_line(list, dial.title, dial.text, dial.is_changed)
	for ability in tuning.abilities:
		_add_line(list, Tuning.ability_title(ability),
				func() -> String: return "ON" if ability.get(&"enabled") else "OFF",
				func() -> bool: return not ability.get(&"enabled"))
	_label(page, "The red ones are different from the original.", 23).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return page


func _add_line(list: Control, title: String, text: Callable, changed: Callable) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(row)
	var words := _label(row, title, 29)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var number := _label(row, "", 31)
	_updates.append(func() -> void:
		number.text = text.call()
		for label: Label in [words, number]:
			label.add_theme_color_override("font_color", CHANGED if changed.call() else INK))


func _label(on: Control, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	on.add_child(label)
	return label


func _button(on: Control, text: String, act: Callable, note: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		act.call()
		refresh())
	_explain(button, note)
	on.add_child(button)
	return button


func _explain(control: Control, note: String) -> void:
	control.mouse_entered.connect(func() -> void: _hint.text = note)
	control.mouse_exited.connect(func() -> void: _hint.text = HELP)


func _look() -> Theme:
	var look := Theme.new()
	look.default_font_size = 25
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		look.set_color(state, "Button", INK)
	look.set_color("font_disabled_color", "Button", Color(INK, 0.35))
	look.set_color("font_color", "Label", INK)
	look.set_stylebox("panel", "PanelContainer", _paint(PAPER, 24, 20))
	look.set_stylebox("normal", "Button", _paint(TuningPanel.WOOD, 14, 9))
	look.set_stylebox("hover", "Button", _paint(TuningPanel.WOOD.lightened(0.45), 14, 9))
	look.set_stylebox("pressed", "Button", _paint(TuningPanel.ON, 14, 9))
	look.set_stylebox("hover_pressed", "Button", _paint(TuningPanel.ON.lightened(0.3), 14, 9))
	look.set_stylebox("disabled", "Button", _paint(TuningPanel.WOOD.lerp(PAPER, 0.7), 14, 9))
	look.set_stylebox("slider", "HSlider", _paint(TuningPanel.WOOD.darkened(0.12), 0, 7))
	look.set_stylebox("grabber_area", "HSlider", _paint(TuningPanel.ON, 0, 7))
	look.set_stylebox("grabber_area_highlight", "HSlider", _paint(TuningPanel.ON, 0, 7))
	look.set_icon("grabber", "HSlider", _knob(INK.lightened(0.15)))
	look.set_icon("grabber_highlight", "HSlider", _knob(CHANGED))
	return look


static func _paint(color: Color, wide: int, high: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(14)
	box.content_margin_left = wide
	box.content_margin_right = wide
	box.content_margin_top = high
	box.content_margin_bottom = high
	return box


static func _knob(color: Color) -> ImageTexture:
	var across := 38
	var picture := Image.create_empty(across, across, false, Image.FORMAT_RGBA8)
	for y in across:
		for x in across:
			var from_edge := across / 2.0 - Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * across / 2.0)
			picture.set_pixel(x, y, Color(color, clampf(from_edge, 0.0, 1.0)))
	return ImageTexture.create_from_image(picture)
