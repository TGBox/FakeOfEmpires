extends GridContainer

## Sliders for music and effects.


func _ready() -> void:
	for entry: Array in [["Musik", "Music"], ["Geräusche", "Effects"]]:
		var label: Label = Label.new()
		label.text = entry[0]
		add_child(label)
		var slider: HSlider = HSlider.new()
		slider.custom_minimum_size = Vector2(280.0, 24.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.focus_mode = Control.FOCUS_NONE
		slider.max_value = 1.0
		slider.step = 0.05
		slider.value = AudioManager.volume(entry[1])
		slider.value_changed.connect(func(value: float) -> void: AudioManager.set_volume(entry[1], value))
		add_child(slider)
