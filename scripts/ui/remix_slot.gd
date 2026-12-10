extends Control

const PREVIEW_SCENE := preload("res://scenes/ui/weapon_slot.tscn")
const FONT := preload("res://assets/fonts/font_denk_one.ttf")

var remix_window: Node
var slot_index: int
var weapon: Weapon
var _preview: Control
var _caption: Label
var _hovered := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_preview = PREVIEW_SCENE.instantiate()
	add_child(_preview)
	_preview.get_node("SlotTexture").hide()
	_preview.get_node("SlotNumber").hide()
	_preview.get_node("PreviewViewport").size = Vector2i(512, 512)
	_caption = Label.new()
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.add_theme_font_override("font", FONT)
	_caption.add_theme_font_size_override("font_size", 16)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_caption)
	resized.connect(_layout_preview)
	mouse_entered.connect(func(): _hovered = true; queue_redraw())
	mouse_exited.connect(func(): _hovered = false; queue_redraw())
	_layout_preview()
	set_weapon(weapon)

func _layout_preview() -> void:
	_preview.size = size
	var image: TextureRect = _preview.get_node("WeaponPreview")
	image.position = Vector2(8, 6)
	image.size = Vector2(maxf(size.x - 16, 1), maxf(size.y - 54, 1))
	_caption.position = Vector2(6, size.y - 48)
	_caption.size = Vector2(size.x - 12, 44)

func set_weapon(value: Weapon) -> void:
	weapon = value
	if not is_node_ready():
		return
	_preview.set_weapon(weapon)
	_caption.text = weapon.name if weapon != null else ["1", "2", "3", "HEAD", "TAIL", "RESULT"][slot_index]
	_caption.modulate = weapon.get_color().lightened(0.35) if weapon != null else Color(0.65, 0.7, 0.8)
	tooltip_text = "" if weapon != null else "Drop a weapon here"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if weapon != null else Control.CURSOR_ARROW
	queue_redraw()

func _draw() -> void:
	if _hovered:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-2), Color(1, 0.8, 0.2, 0.9), false, 3)

func _get_drag_data(_at_position: Vector2) -> Variant:
	if weapon == null or not remix_window.is_open:
		return null
	remix_window.hide_weapon_popup()
	# Godot positions the preview root at the cursor, so offset its child instead.
	var drag_root := Control.new()
	drag_root.name = "RemixDragPreview"
	drag_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ghost := TextureRect.new()
	ghost.name = "Icon"
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.texture = _preview.get_node("PreviewViewport").get_texture()
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ghost.size = Vector2(128, 128)
	ghost.position = -ghost.size * 0.5
	ghost.modulate.a = 0.85
	drag_root.add_child(ghost)
	set_drag_preview(drag_root)
	return {"window": remix_window, "slot": slot_index, "weapon": weapon}

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return remix_window.can_drop_weapon(data, slot_index)

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	remix_window.move_weapon(int(data.slot), slot_index)
