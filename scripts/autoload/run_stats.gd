extends Node

signal results_ready(level_name: String, seconds: int, kills: int, dealt: int, taken: int, deaths: int)

const HUB := "res://scenes/game-scenes/Hub.tscn"
const LEVELS := {
	"res://scenes/game-scenes/Tutorial.tscn": "Tutorial",
	"res://scenes/game-scenes/sewers.tscn": "Sewers",
	"res://scenes/game-scenes/golden_oose.tscn": "Golden Oose",
}

var level_path := ""
var elapsed := 0.0
var kills := 0
var damage_dealt := 0
var damage_taken := 0
var deaths := 0
var _health := 0
var _player: Player
var _returning := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	set_process(false)
	get_tree().scene_changed.connect(_entered_scene)
	_entered_scene.call_deferred() # Also covers running the initial scene with F6.

func _entered_scene() -> void:
	var scene := get_tree().current_scene
	if not scene:
		return
	var path := scene.scene_file_path
	if not LEVELS.has(path):
		level_path = ""
		_player = null
		set_process(false)
		return
	if path != level_path:
		level_path = path
		elapsed = 0.0
		kills = 0
		damage_dealt = 0
		damage_taken = 0
		deaths = 0
	var actor := PlayerState.find_player()
	if actor and (not is_instance_valid(_player) or _player != actor):
		_player = actor
		# PlayerState has restored the incoming health before we start observing.
		_health = actor.health
		actor.health_changed.connect(_health_changed)
	set_process(true)

func _process(delta: float) -> void:
	if not _returning and not SceneTransition.is_busy() and _health > 0:
		elapsed += delta

func _health_changed(hp: int, _maximum: int) -> void:
	if not _returning and not SceneTransition.is_busy() and hp < _health:
		damage_taken += _health - hp
		if hp == 0:
			deaths += 1
	_health = hp

func record_strike(hp_removed: int, killed: bool) -> void:
	if level_path.is_empty() or _returning or SceneTransition.is_busy() or hp_removed <= 0:
		return
	damage_dealt += hp_removed
	if killed:
		kills += 1

func return_to_hub() -> void:
	if _returning or SceneTransition.is_busy():
		return
	_returning = true
	var completed := level_path
	await SceneTransition.change_scene(HUB)
	_returning = false
	var scene := get_tree().current_scene
	if LEVELS.has(completed) and scene and scene.scene_file_path == HUB:
		results_ready.emit(LEVELS[completed], floori(elapsed), kills, damage_dealt, damage_taken, deaths)
