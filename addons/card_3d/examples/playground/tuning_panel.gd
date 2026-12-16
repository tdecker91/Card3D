extends PanelContainer
## Folding groups of sliders, choices and switches, which remember where they started.
##
## Every setting has a name such as "zone.bounce". The game says what to do when one changes.

var _settings: Dictionary[String, Dictionary] = {}

@onready var _list: VBoxContainer = %Sections


## A group that folds away. Returns the box to put settings in.
func add_section(title: String, is_open: bool = false) -> VBoxContainer:
	var section := FoldableContainer.new()
	section.title = title
	section.folded = not is_open
	section.focus_mode = Control.FOCUS_NONE
	var box := VBoxContainer.new()
	section.add_child(box)
	_list.add_child(section)
	return box


## A slider with a box beside it for typing an exact number. [param limits] are the lowest and
## highest value and the step. Returns the whole row.
func add_slider(
	parent: Control, key: String, title: String, limits: Vector3, value: float, on_change: Callable
) -> Control:
	var number := SpinBox.new()
	number.custom_minimum_size.x = 84
	number.min_value = limits.x
	number.max_value = limits.y
	number.step = limits.z
	number.value = value
	number.get_line_edit().focus_mode = Control.FOCUS_CLICK
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false  # the wheel scrolls the panel
	number.share(slider)
	number.value_changed.connect(on_change)

	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.add_child(_make_line(title, number))
	row.add_child(slider)
	parent.add_child(row)
	_remember(key, func(): return number.value, func(new_value): number.value = new_value)
	return row


func add_choice(
	parent: Control,
	key: String,
	title: String,
	options: PackedStringArray,
	value: int,
	on_change: Callable
) -> OptionButton:
	var choice := OptionButton.new()
	choice.focus_mode = Control.FOCUS_NONE
	for option in options:
		choice.add_item(option)
	choice.select(value)
	choice.item_selected.connect(on_change)
	parent.add_child(_make_line(title, choice))
	_remember(
		key,
		func(): return choice.selected,
		func(new_value):
			choice.select(new_value)
			on_change.call(new_value)
	)
	return choice


func add_switch(
	parent: Control, key: String, title: String, value: bool, on_change: Callable
) -> void:
	var button := CheckButton.new()
	button.focus_mode = Control.FOCUS_NONE
	button.text = title
	button.button_pressed = value
	button.toggled.connect(on_change)
	parent.add_child(button)
	_remember(
		key,
		func(): return button.button_pressed,
		func(new_value): button.button_pressed = new_value
	)


## Buttons that each change several settings. [param presets] holds the settings under each title.
func add_presets(parent: Control, presets: Dictionary[String, Dictionary]) -> void:
	var row := HFlowContainer.new()
	for title in presets:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = title
		button.pressed.connect(apply.bind(presets[title]))
		row.add_child(button)
	parent.add_child(row)


func get_keys() -> Array[String]:
	return _settings.keys()


func get_value(key: String) -> Variant:
	return _settings[key].read.call()


func set_value(key: String, value: Variant) -> void:
	_settings[key].write.call(value)


func apply(values: Dictionary) -> void:
	for key: String in values:
		set_value(key, values[key])


func reset() -> void:
	for key in _settings:
		if get_value(key) != _settings[key].first:
			set_value(key, _settings[key].first)


## One line for each setting that is not what it was at the start.
func describe_changes() -> String:
	var lines: PackedStringArray = []
	for key in _settings:
		if get_value(key) != _settings[key].first:
			lines.append("%s = %s  # was %s" % [key, get_value(key), _settings[key].first])
	return "\n".join(lines)


func _remember(key: String, read: Callable, write: Callable) -> void:
	_settings[key] = {"read": read, "write": write, "first": read.call()}


func _make_line(title: String, control: Control) -> HBoxContainer:
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 14)
	var line := HBoxContainer.new()
	line.add_child(label)
	line.add_child(control)
	return line
