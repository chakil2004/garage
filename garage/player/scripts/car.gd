extends StaticBody2D

signal repair_finished(piece_id: String)

@export var repair_duration: float = 10.0
@export var slot_id: int = 1

const API_BASE := "https://garage-server-production-9c30.up.railway.app/api"

@onready var gauge_root: Control = $RepairGauge2
@onready var gauge: ProgressBar = $RepairGauge2
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

@onready var sprite_car1: Sprite2D = $car1
@onready var sprite_car2: Sprite2D = $car2
@onready var sprite_car3: Sprite2D = $car3
@onready var sprite_car4: Sprite2D = $car4

const BRAND_TO_SPRITE := {
	"Toyota Camry": "car1",
	"BMW X5": "car2",
	"Peugeot 208": "car3",
	"Audi R7": "car4",
}

var http_slot_check: HTTPRequest
var http_rep_info: HTTPRequest

var repairing: bool = false
var repair_time: float = 0.0
var current_piece_id: String = ""
var current_repair_duration: float = 0.0
var base_pos: Vector2

var slot_check_in_progress: bool = false
var poll_timer: Timer


func _ready() -> void:
	set_process(true)

	http_slot_check = HTTPRequest.new()
	add_child(http_slot_check)
	http_slot_check.request_completed.connect(_on_slot_checked)

	http_rep_info = HTTPRequest.new()
	add_child(http_rep_info)
	http_rep_info.request_completed.connect(_on_rep_info_completed)

	_hide_all_car_sprites()

	gauge.min_value = 0.0
	gauge.max_value = 100.0
	gauge.value = 0.0
	gauge.show_percentage = true
	gauge.pivot_offset = Vector2(0.0, gauge.size.y / 2.0)
	gauge.scale = Vector2(0.0, 1.0)
	gauge_root.hide()

	base_pos = gauge_root.position

	poll_timer = Timer.new()
	poll_timer.wait_time = 1.5
	poll_timer.one_shot = false
	poll_timer.autostart = true
	add_child(poll_timer)
	poll_timer.timeout.connect(_verifier_existence_slot)

	_verifier_existence_slot()


# =========================================================
# POLLING
# =========================================================

func _verifier_existence_slot() -> void:
	if slot_check_in_progress:
		return
	slot_check_in_progress = true

	var url: String = "%s/slotReparation/%d" % [API_BASE, slot_id]
	var err: int = http_slot_check.request(url)
	if err != OK:
		slot_check_in_progress = false


func _on_slot_checked(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	slot_check_in_progress = false

	if code != 200:
		_disable_car()
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_disable_car()
		return

	var data: Dictionary = parsed
	var id_rep_variant: Variant = data.get("idReparation", "")
	var id_rep: String = str(id_rep_variant)

	if id_rep == "" or id_rep == "null":
		_disable_car()
		return

	visible = true
	if collision_shape:
		collision_shape.disabled = false

	_charger_infos_reparation(id_rep)


func _disable_car() -> void:
	visible = false
	if collision_shape:
		collision_shape.disabled = true
	_hide_all_car_sprites()


# =========================================================
# RÉCUPÉRATION DE LA MARQUE POUR CHOISIR LE SPRITE
# =========================================================

func _charger_infos_reparation(id_rep: String) -> void:
	var url: String = "%s/reparations/%s" % [API_BASE, id_rep]
	var err: int = http_rep_info.request(url)
	if err != OK:
		return


func _on_rep_info_completed(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return

	var d: Dictionary = parsed

	var voiture_variant: Variant = d.get("voiture", {})
	var voiture: Dictionary = {}
	if voiture_variant is Dictionary:
		voiture = voiture_variant

	var marque_variant: Variant = voiture.get("marque", "")
	var marque: String = str(marque_variant)

	if marque == "":
		return

	_set_car_sprite_for_marque(marque)


func _hide_all_car_sprites() -> void:
	if sprite_car1:
		sprite_car1.visible = false
	if sprite_car2:
		sprite_car2.visible = false
	if sprite_car3:
		sprite_car3.visible = false
	if sprite_car4:
		sprite_car4.visible = false


func _set_car_sprite_for_marque(marque: String) -> void:
	_hide_all_car_sprites()

	var node_name: String = BRAND_TO_SPRITE.get(marque, "car1")
	var node: Node2D = get_node_or_null(node_name) as Node2D
	if node:
		node.visible = true


# =========================================================
# LANCEMENT DE LA RÉPARATION
# =========================================================

func start_repair(duration: float, piece_id: String) -> void:
	if repairing:
		return
	if collision_shape != null and collision_shape.disabled:
		return
	if not visible:
		return

	current_piece_id = piece_id
	current_repair_duration = (duration if duration > 0.0 else repair_duration)
	repair_time = 0.0
	repairing = true

	gauge.value = 0.0
	gauge_root.position = base_pos
	gauge.modulate = Color("#D9772B")

	gauge_root.show()
	gauge.scale = Vector2(0.0, 1.0)

	var t: Tween = create_tween()
	t.tween_property(gauge, "scale:x", 1.1, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(gauge, "scale:x", 1.0, 0.10)


func _process(delta: float) -> void:
	if not repairing:
		return

	repair_time += delta

	var duration: float = current_repair_duration
	if duration <= 0.0:
		duration = 0.0001

	var progress: float = clampf(repair_time / duration, 0.0, 1.0)
	gauge.value = progress * 100.0

	var c_start: Color = Color("#D9772B")
	var c_end: Color = Color("#5CDB95")
	gauge.modulate = c_start.lerp(c_end, progress)

	if progress >= 1.0:
		_finish_repair()


func _finish_repair() -> void:
	repairing = false
	gauge_root.position = base_pos

	var t: Tween = create_tween()
	t.tween_property(gauge, "scale:x", 0.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(gauge, "modulate:a", 0.0, 0.25)
	t.tween_callback(Callable(self, "_on_gauge_hidden"))


func _on_gauge_hidden() -> void:
	gauge_root.hide()
	gauge.value = 0.0
	gauge.scale = Vector2(0.0, 1.0)
	gauge.modulate.a = 1.0

	if current_piece_id != "":
		repair_finished.emit(current_piece_id)
