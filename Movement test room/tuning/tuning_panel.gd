class_name TuningPanel
extends CanvasLayer
## The settings on a Mac or PC: Tab opens and closes them, and you can keep playing meanwhile.
## It builds itself from what Tuning knows, so new dials and abilities show up on their own.
## Also shows the keys and a few live numbers at the bottom; H hides those.

const INK := Color("33241a")
const PAPER := Color(0.94, 0.88, 0.77, 0.95)
const WOOD := Color(0.86, 0.75, 0.58)
const ON := Color(0.62, 0.76, 0.42)
const KEYS := "W A S D  run     Mouse  look     Space or click  push off     Shift  all out     C  hands off     E  tail
V  see yourself     Z  slow motion     Tab  settings     R  back to start     1-9 0 - =  stations     H  hide this"

@export var tuning: Tuning
@export var player: LemurBody
@export var stats: MoveStats

var _panel: PanelContainer
var _help: PanelContainer
var _numbers: Label
## Each brings one part of the panel up to date.
var _updates: Array[Callable] = []


func _ready() -> void:
	if VrControls.is_headset_on():
		set_process(false)
		queue_free()
		return
	_build()
	tuning.changed.connect(_refresh)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tune"):
		open(not _panel.visible)
	elif event.is_action_pressed("toggle_numbers"):
		_help.visible = not _help.visible


func open(on: bool) -> void:
	_panel.visible = on
	var pc: PcControls = player.get_node_or_null("PcControls")
	if pc:
		pc.pointer_free = on


func _process(_delta: float) -> void:
	_numbers.text = "%.1f m/s     last jump %.1f m     last leap %.1f m     last wall run %.1f m" % [stats.speed, stats.jump, stats.leap, stats.wall_run]


func _refresh() -> void:
	for update in _updates:
		update.call()


func _build() -> void:
	var look := Theme.new()
	look.default_font_size = 16
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		look.set_color(state, "Button", INK)
	look.set_color("font_disabled_color", "Button", Color(INK, 0.35))
	look.set_color("font_color", "Label", INK)
	look.set_stylebox("panel", "PanelContainer", _paint(PAPER, 14))
	look.set_stylebox("normal", "Button", _paint(WOOD, 7))
	look.set_stylebox("hover", "Button", _paint(WOOD.lightened(0.2), 7))
	look.set_stylebox("pressed", "Button", _paint(ON, 7))
	look.set_stylebox("hover_pressed", "Button", _paint(ON.lightened(0.2), 7))
	look.set_stylebox("disabled", "Button", _paint(WOOD.lerp(PAPER, 0.7), 7))

	_help = PanelContainer.new()
	_help.theme = look
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_help)
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 10)
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var lines := VBoxContainer.new()
	_help.add_child(lines)
	_numbers = _label(lines, "", 15)
	_label(lines, KEYS, 12)

	_panel = PanelContainer.new()
	_panel.theme = look
	_panel.visible = false
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -470
	_panel.offset_right = -10
	_panel.offset_top = 10
	_panel.offset_bottom = -10
	var page := VBoxContainer.new()
	_panel.add_child(page)
	_label(page, "Fine-tune the movement", 22)
	_label(page, "Tab closes this. Hold the right mouse button to look around.", 12)
	_add_sets(page)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for ability in tuning.abilities:
		_add_switch(list, ability)
	_label(list, "Movement", 18)
	for dial in tuning.dials:
		_add_dial(list, dial)
	for ability in tuning.abilities:
		if tuning.ability_dials[ability]:
			_label(list, Tuning.ability_title(ability), 18)
		for dial: Dial in tuning.ability_dials[ability]:
			_add_dial(list, dial)


func _add_sets(page: Control) -> void:
	var row := HBoxContainer.new()
	page.add_child(row)
	for title: String in Tuning.SETS:
		var button := _button(row, title, tuning.use_set.bind(title))
		button.toggle_mode = true
		_updates.append(func() -> void: button.set_pressed_no_signal(tuning.current_set() == title))
	var favorite := _button(row, Tuning.FAVORITE, tuning.use_favorite)
	_updates.append(func() -> void: favorite.disabled = not tuning.has_favorite())
	_button(row, "Save favorite", tuning.keep_favorite)


func _add_switch(list: Control, ability: Node) -> void:
	var button := _button(list, "", func() -> void: tuning.set_ability(ability, not ability.get(&"enabled")))
	button.toggle_mode = true
	button.add_theme_font_size_override("font_size", 19)
	_updates.append(func() -> void:
		var on: bool = ability.get(&"enabled")
		button.set_pressed_no_signal(on)
		button.text = "%s is %s" % [Tuning.ability_title(ability), "ON" if on else "OFF"])


func _add_dial(list: Control, dial: Dial) -> void:
	var row := HBoxContainer.new()
	list.add_child(row)
	_label(row, dial.title, 15).custom_minimum_size.x = 135
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	slider.min_value = dial.lowest
	slider.max_value = dial.highest
	slider.step = dial.step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Rolling over the list should scroll it, not change what is under the mouse.
	slider.scrollable = false
	slider.value_changed.connect(func(to: float) -> void: tuning.set_dial(dial, to))
	row.add_child(slider)
	var number := _label(row, "", 15)
	number.custom_minimum_size.x = 44
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var usual := _button(row, "Reset", func() -> void: tuning.set_dial(dial, dial.usual))
	usual.add_theme_font_size_override("font_size", 12)
	_label(list, dial.note, 12).modulate.a = 0.75
	_updates.append(func() -> void:
		slider.set_value_no_signal(dial.value())
		number.text = dial.text()
		usual.disabled = not dial.is_changed())


func _label(on: Control, text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	on.add_child(label)
	return label


## Never takes the keyboard, so the keys keep moving the lemur.
func _button(on: Control, text: String, act: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void:
		act.call()
		_refresh())
	on.add_child(button)
	return button


func _paint(color: Color, room: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(9)
	box.set_content_margin_all(room)
	return box
