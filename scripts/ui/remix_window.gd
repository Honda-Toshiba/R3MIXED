extends CanvasLayer

signal remixed(head: Weapon, tail: Weapon, result: Weapon)
signal layout_refreshed

const Slot = preload("res://scripts/ui/remix_slot.gd")
const PartDetails = preload("res://scripts/ui/remix_part_details.gd")
const ITEM_CARD := preload("res://scenes/prefabs/item_card.tscn")
const CONFIRM_TEXTURE := preload("res://assets/textures/ui/tex_ui_hud_remix_confirm.png")
const FONT := preload("res://assets/fonts/font_denk_one.ttf")
const DESIGN_SIZE := Vector2(1920, 1080)
const CONFIRM_HOVER_COLOR := Color(1.2, 1.2, 1.2, 1.0)
const HEAD_SLOT := 3
const TAIL_SLOT := 4
const RESULT_SLOT := 5
const SLOT_RECTS := [Rect2(688, 786, 153, 153), Rect2(883.5, 786, 153, 153),
	Rect2(1078.5, 786, 153, 153), Rect2(419, 168, 213, 213),
	Rect2(1287, 168, 213, 213), Rect2(853, 343, 213, 213)]

@export var player: Player
@export_group("Open/close animation")
@export_range(0.0, 1.0, 0.01, "suffix:s") var open_time := 0.22
@export_range(0.0, 1.0, 0.01, "suffix:s") var close_time := 0.14
## How small the panel starts when it pops open from the middle (1 = no pop).
@export_range(0.5, 1.0, 0.01) var open_from_scale := 0.9
@onready var content: Control = $Content
@onready var backdrop: CanvasItem = $Backdrop

var is_open := false
## A level can reserve specific teaching weapons until its recipe is demonstrated.
var recipe_allowed: Callable
var working_slots: Array[Weapon] = []
var slots: Array[Control] = []
var head_details: ScrollContainer
var tail_details: ScrollContainer
var confirm_button: TextureButton
var status: Label
var _was_paused := false
var _mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _popup_card: ItemCard
var _popup: TextureRect
var _popup_weapon: Weapon
var _mouse_position := Vector2.ZERO
var _fit := 1.0
var _anim: Tween

func _ready() -> void:
	working_slots.resize(6)
	content.pivot_offset = DESIGN_SIZE * 0.5  # scale around the centre
	for index in range(SLOT_RECTS.size()):
		var slot := Slot.new()
		slot.name = "Slot" + str(index)
		slot.remix_window = self
		slot.slot_index = index
		slot.position = SLOT_RECTS[index].position
		slot.size = SLOT_RECTS[index].size
		content.add_child(slot)
		slots.append(slot)
	head_details = _part_details(Rect2(300, 398, 450, 345), "HeadDetails")
	tail_details = _part_details(Rect2(1169, 398, 450, 345), "TailDetails")
	confirm_button = TextureButton.new()
	confirm_button.name = "Confirm"
	confirm_button.position = Vector2(883.5, 627)
	confirm_button.size = Vector2(156, 45)
	confirm_button.ignore_texture_size = true
	confirm_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	confirm_button.focus_mode = Control.FOCUS_NONE
	var button_texture := AtlasTexture.new()
	button_texture.atlas = CONFIRM_TEXTURE
	button_texture.region = Rect2(1767, 1254, 312, 90)
	confirm_button.texture_normal = button_texture
	confirm_button.mouse_entered.connect(func(): confirm_button.self_modulate = CONFIRM_HOVER_COLOR)
	confirm_button.mouse_exited.connect(func(): confirm_button.self_modulate = Color.WHITE)
	confirm_button.pressed.connect(confirm_remix)
	content.add_child(confirm_button)
	status = _text(Rect2(765, 686, 390, 67), 18)
	_text(Rect2(650, 961, 620, 34), 16).text = "Drag weapons to move or swap slots.  Tab / Esc to close."
	_text(Rect2(400, 139, 250, 25), 18).text = "HEAD"
	_text(Rect2(1270, 139, 250, 25), 18).text = "TAIL"
	_popup_card = ITEM_CARD.instantiate()
	_popup_card.name = "HoverItemCard"
	add_child(_popup_card)
	_popup_card.hide()
	_popup_card.card_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_popup = TextureRect.new()
	_popup.name = "WeaponPopup"
	_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_popup.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_popup.z_index = 100
	_popup.texture = _popup_card.card_viewport.get_texture()
	add_child(_popup)
	_popup.hide()
	get_viewport().size_changed.connect(_fit_screen)
	_fit_screen()
	_refresh()
	hide()

func _part_details(rect: Rect2, node_name: String) -> ScrollContainer:
	var details := PartDetails.new()
	details.name = node_name
	details.position = rect.position
	details.size = rect.size
	content.add_child(details)
	return details

func _text(rect: Rect2, font_size: int) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(label)
	return label

func _fit_screen() -> void:
	var screen := get_viewport().get_visible_rect().size
	_fit = minf(screen.x / DESIGN_SIZE.x, screen.y / DESIGN_SIZE.y)
	content.scale = Vector2.ONE * _fit
	content.position = (screen - DESIGN_SIZE) * 0.5  # centred, since the pivot is the centre
	if _popup != null and _popup.visible:
		_position_popup()

func _process(_delta: float) -> void:
	if not is_open:
		return
	if get_viewport().gui_is_dragging():
		hide_weapon_popup()
		return
	var mouse := _mouse_position
	for index in range(slots.size()):
		if working_slots[index] != null and slots[index].get_global_rect().has_point(mouse):
			_show_weapon_popup(working_slots[index])
			return
	hide_weapon_popup()

func _show_weapon_popup(weapon: Weapon) -> void:
	if _popup_weapon != weapon or not _popup.visible:
		_popup_card.display_weapon(weapon)
		_popup_weapon = weapon
		_popup_card.card_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_popup.show()
	_position_popup()

func _position_popup() -> void:
	var screen := get_viewport().get_visible_rect().size
	var native_size := Vector2(_popup_card.card_viewport.size)
	var available := Vector2(minf(760.0, maxf(screen.x - 32.0, 1.0)), maxf(screen.y - 32.0, 1.0))
	var factor := minf(available.x / native_size.x, available.y / native_size.y)
	_popup.size = native_size * factor
	var mouse := _mouse_position
	var point := mouse + Vector2(24, 20)
	if point.x + _popup.size.x > screen.x - 16.0:
		point.x = mouse.x - _popup.size.x - 24.0
	if point.y + _popup.size.y > screen.y - 16.0:
		point.y = mouse.y - _popup.size.y - 20.0
	point.x = clampf(point.x, 16.0, maxf(16.0, screen.x - _popup.size.x - 16.0))
	point.y = clampf(point.y, 16.0, maxf(16.0, screen.y - _popup.size.y - 16.0))
	_popup.position = point

func hide_weapon_popup() -> void:
	_popup.hide()
	_popup_weapon = null
	_popup_card.card_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _input(event: InputEvent) -> void:
	if is_instance_valid(player) and player.is_dead:
		return
	if event is InputEventMouse:
		_mouse_position = event.position
	if event.is_echo():
		return
	if event.is_action_pressed("remix"):
		if is_open:
			close_window()
		else:
			open_window()
			if not is_open:
				return  # Blocked: leave Tab to whatever menu is open.
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		close_window()
		get_viewport().set_input_as_handled()

## True while another menu owns the screen: the game is paused, a scene
## transition is running, or something has locked the player's controls
## (NPC dialogue, the manhole quest menu).
func is_blocked_by_other_ui() -> bool:
	if get_tree().paused or SceneTransition.is_busy() or (is_instance_valid(player) and player.is_dead):
		return true
	var movement := player.player_movement if is_instance_valid(player) else null
	return movement != null and movement.controls_locked

func open_window() -> void:
	if is_open or not is_instance_valid(player) or player.inventory.weapons.size() != 3:
		return
	if is_blocked_by_other_ui():
		return
	for index in range(6):
		working_slots[index] = player.inventory.weapons[index] if index < 3 else null
	_was_paused = get_tree().paused
	_mouse_mode = Input.mouse_mode
	is_open = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_mouse_position = get_viewport().get_mouse_position()
	_refresh()
	_play_open()

func close_window() -> bool:
	if not is_open:
		return false
	var layout: Array[Weapon] = [working_slots[0], working_slots[1], working_slots[2]]
	# Return unconfirmed inputs and any unclaimed result without dropping a weapon.
	for index in [HEAD_SLOT, TAIL_SLOT, RESULT_SLOT]:
		var weapon := working_slots[index]
		if weapon == null:
			continue
		var empty := layout.find(null)
		if empty < 0:
			status.text = "Move the staged weapons into empty inventory slots first."
			return false
		layout[empty] = weapon
	if not player.apply_inventory_layout(layout):
		status.text = "Inventory could not be updated. Your weapons are still here."
		return false
	get_viewport().gui_cancel_drag()
	hide_weapon_popup()
	is_open = false
	_play_close()
	Input.mouse_mode = _mouse_mode
	get_tree().paused = _was_paused
	working_slots.fill(null)
	return true

## Pops the panel open from the middle while the backdrop fades in. If the
## window is still fading out, it carries on from where it is.
func _play_open() -> void:
	if _anim != null:
		_anim.kill()
	if not visible:
		content.scale = Vector2.ONE * _fit * open_from_scale
		content.modulate.a = 0.0
		backdrop.modulate.a = 0.0
	show()
	_anim = create_tween().set_parallel()
	_anim.tween_property(content, "scale", Vector2.ONE * _fit, open_time) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_anim.tween_property(content, "modulate:a", 1.0, open_time * 0.7) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_anim.tween_property(backdrop, "modulate:a", 1.0, open_time * 0.8) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## Shrinks the panel a little and fades everything out, then hides the window.
func _play_close() -> void:
	if _anim != null:
		_anim.kill()
	_anim = create_tween().set_parallel()
	var end_scale := Vector2.ONE * _fit * lerpf(open_from_scale, 1.0, 0.5)
	_anim.tween_property(content, "scale", end_scale, close_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_anim.tween_property(content, "modulate:a", 0.0, close_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_anim.tween_property(backdrop, "modulate:a", 0.0, close_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_anim.chain().tween_callback(hide)

func can_drop_weapon(data: Variant, target: int) -> bool:
	if not is_open or not data is Dictionary or data.get("window") != self:
		return false
	var source: int = data.get("slot", -1)
	return _can_move(source, target) and working_slots[source] == data.get("weapon")

func _can_move(source: int, target: int) -> bool:
	return is_open and source >= 0 and source < 6 and target >= 0 and target < RESULT_SLOT \
		and source != target and working_slots[source] != null

func move_weapon(source: int, target: int) -> bool:
	if not _can_move(source, target):
		return false
	var displaced := working_slots[target]
	working_slots[target] = working_slots[source]
	working_slots[source] = displaced
	_refresh()
	return true

func confirm_remix() -> bool:
	if not is_open or working_slots[RESULT_SLOT] != null:
		return false
	var head := working_slots[HEAD_SLOT]
	var tail := working_slots[TAIL_SLOT]
	if recipe_allowed.is_valid() and not recipe_allowed.call(head, tail):
		return false
	var weapon := Weapon.remix(head, tail)
	if weapon == null:
		return false
	working_slots[HEAD_SLOT] = null
	working_slots[TAIL_SLOT] = null
	working_slots[RESULT_SLOT] = weapon
	remixed.emit(head, tail, weapon)
	_refresh()
	return true

func _refresh() -> void:
	hide_weapon_popup()
	for index in range(slots.size()):
		slots[index].set_weapon(working_slots[index])
	var head_source := working_slots[HEAD_SLOT]
	var tail_source := working_slots[TAIL_SLOT]
	head_details.set_part(head_source.head if head_source != null else null, head_source.head_quality if head_source != null else 1.0)
	tail_details.set_part(tail_source.tail if tail_source != null else null, tail_source.tail_quality if tail_source != null else 1.0)
	confirm_button.visible = head_source != null and tail_source != null and working_slots[RESULT_SLOT] == null
	confirm_button.disabled = confirm_button.visible and recipe_allowed.is_valid() and not recipe_allowed.call(head_source, tail_source)
	confirm_button.self_modulate = CONFIRM_HOVER_COLOR if confirm_button.is_hovered() else Color.WHITE
	if working_slots[RESULT_SLOT] != null:
		status.text = "Drag the result to an inventory slot, or close to store it automatically."
	elif confirm_button.visible:
		status.text = "Confirm combines these parts and consumes both source weapons."
	else:
		status.text = "Drag a weapon into each top slot to select its head and tail."

	layout_refreshed.emit()

func _exit_tree() -> void:
	if is_open:
		get_tree().paused = _was_paused
		Input.mouse_mode = _mouse_mode
