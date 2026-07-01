extends StaticBody2D

signal repair_finished(piece_id: String)

@export var repair_duration: float = 10.0  # durée par défaut
@export var slot_id: int = 2               # slot logique = 2

const API_BASE := "https://garage-server-production-9c30.up.railway.app/api"

@onready var gauge_root: Control = $RepairGauge2
@onready var gauge: ProgressBar = $RepairGauge2
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

# Sprites de voitures
@onready var sprite_car1: Sprite2D = $car1
@onready var sprite_car2: Sprite2D = $car2
@onready var sprite_car3: Sprite2D = $car3
@onready var sprite_car4: Sprite2D = $car4

# Mapping marque -> nom du Sprite2D
const BRAND_TO_SPRITE := {
	"Toyota Camry": "car1",
	"BMW X5": "car2",
	"Peugeot 208": "car3",
	"Audi R7": "car4",
}

var http_slot_check: HTTPRequest          # pour vérifier /api/slotReparation/2
var http_rep_info: HTTPRequest            # pour récupérer la réparation et la marque

var repairing: bool = false
var repair_time: float = 0.0
var current_piece_id: String = ""
var current_repair_duration: float = 0.0
var base_pos: Vector2 = Vector2.ZERO

# polling
var slot_check_in_progress: bool = false
var poll_timer: Timer


func _ready() -> void:
	set_process(true)

	# HTTPRequest pour vérifier l'existence du slotReparation/{slot_id}
	http_slot_check = HTTPRequest.new()
	add_child(http_slot_check)
	http_slot_check.request_completed.connect(_on_slot_checked)

	# HTTPRequest pour charger la réparation et la marque
	http_rep_info = HTTPRequest.new()
	add_child(http_rep_info)
	http_rep_info.request_completed.connect(_on_rep_info_completed)

	_hide_all_car_sprites()

	# config jauge
	gauge.min_value = 0.0
	gauge.max_value = 100.0
	gauge.value = 0.0
	gauge.show_percentage = true
	gauge.pivot_offset = Vector2(0.0, gauge.size.y / 2.0)
	gauge.scale = Vector2(0.0, 1.0)
	gauge_root.hide()

	base_pos = gauge_root.position

	# Timer de polling pour mise à jour régulière du slot
	poll_timer = Timer.new()
	poll_timer.wait_time = 1.5        # intervalle de rafraîchissement
	poll_timer.one_shot = false
	poll_timer.autostart = true
	add_child(poll_timer)
	poll_timer.timeout.connect(_on_poll_timer_timeout)

	_verifier_existence_slot()

	print("[CAR2] ready, slot_id =", slot_id)


# =========================================================
# POLLING
# =========================================================

func _on_poll_timer_timeout() -> void:
	_verifier_existence_slot()


# =========================================================
# VÉRIFICATION : LE SLOT EXISTE-T-IL EN BASE ?
# =========================================================

func _verifier_existence_slot() -> void:
	if slot_check_in_progress:
		return

	slot_check_in_progress = true

	var url: String = "%s/slotReparation/%d" % [API_BASE, slot_id]
	var err: int = http_slot_check.request(url)
	if err != OK:
		print("[CAR2] erreur HTTP slot check =", err)
		slot_check_in_progress = false


func _on_slot_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	slot_check_in_progress = false

	if code != 200:
		print("[CAR2] slot", slot_id, "inexistant (code HTTP", code, ") -> hide")
		visible = false
		if collision_shape:
			collision_shape.disabled = true
		_hide_all_car_sprites()
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)

	if not (parsed is Dictionary):
		print("[CAR2] réponse slot", slot_id, "invalide -> hide :", text)
		visible = false
		if collision_shape:
			collision_shape.disabled = true
		_hide_all_car_sprites()
		return

	var data: Dictionary = parsed
	var id_rep_variant: Variant = data.get("idReparation", "")
	var id_rep: String = str(id_rep_variant)

	if id_rep == "" or id_rep == "null":
		print("[CAR2] slot", slot_id, "sans idReparation -> hide")
		visible = false
		if collision_shape:
			collision_shape.disabled = true
		_hide_all_car_sprites()
		return

	# Slot OK -> voiture active
	print("[CAR2] slot", slot_id, "OK avec idReparation", id_rep, "-> show")
	visible = true
	if collision_shape:
		collision_shape.disabled = false

	# charge la réparation pour connaître la marque et choisir le Sprite2D
	_charger_infos_reparation(id_rep)


# =========================================================
# RÉCUPÉRATION DE LA MARQUE POUR CHOISIR LE SPRITE
# =========================================================

func _charger_infos_reparation(id_rep: String) -> void:
	var url: String = "%s/reparations/%s" % [API_BASE, id_rep]
	var err: int = http_rep_info.request(url)
	if err != OK:
		print("[CAR2] erreur HTTP reparations request =", err)


func _on_rep_info_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		print("[CAR2] /reparations code", code, "-> pas de mise à jour sprite")
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)

	if not (parsed is Dictionary):
		print("[CAR2] réponse /reparations non Dictionary:", text)
		return

	var d: Dictionary = parsed

	var voiture_variant: Variant = d.get("voiture", {})
	var voiture_dict: Dictionary = {}
	if voiture_variant is Dictionary:
		voiture_dict = voiture_variant

	var marque_variant: Variant = voiture_dict.get("marque", "")
	var marque: String = str(marque_variant)

	if marque == "":
		print("[CAR2] aucune marque trouvée dans la réparation")
		return

	print("[CAR2] marque trouvée pour slot", slot_id, "=", marque)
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

	var node_name: String = ""
	if BRAND_TO_SPRITE.has(marque):
		node_name = BRAND_TO_SPRITE[marque]
	else:
		node_name = "car1"  # défaut

	var node: Node2D = get_node_or_null(node_name) as Node2D
	if node:
		node.visible = true
	else:
		print("[CAR2] Sprite pour", marque, "introuvable, vérifie BRAND_TO_SPRITE ou le nom du node")


# =========================================================
# LANCEMENT DE LA RÉPARATION
# =========================================================

func start_repair(duration: float, piece_id: String) -> void:
	if repairing:
		print("[CAR2] start_repair ignoré, déjà en réparation")
		return
	if collision_shape != null and collision_shape.disabled:
		print("[CAR2] start_repair ignoré, collision désactivée (slot vide)")
		return
	if not visible:
		print("[CAR2] start_repair ignoré, voiture cachée (slot vide)")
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

	print("[CAR2] start_repair pour piece_id =", current_piece_id, "durée =", current_repair_duration)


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
		print("[CAR2] jauge pleine, appel _finish_repair() pour", current_piece_id)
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
		print("[CAR2] emission signal repair_finished pour piece_id =", current_piece_id)
		repair_finished.emit(current_piece_id)
	else:
		print("[CAR2] current_piece_id vide, aucun signal émis")
