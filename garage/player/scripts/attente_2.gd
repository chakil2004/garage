extends StaticBody2D

@export var slot_id: int = 2   # 1 = attente1, 2 = attente2, etc.

const API_BASE := "https://garage-server-production-9c30.up.railway.app/api"

@onready var collision_shape: CollisionShape2D = $CollisionShape2D

# Sprites de voitures d’attente
@onready var sprite_car1: Sprite2D = $car1
@onready var sprite_car2: Sprite2D = $car2
@onready var sprite_car3: Sprite2D = $car3
@onready var sprite_car4: Sprite2D = $car4

# marque -> nom du Sprite2D
const BRAND_TO_SPRITE := {
	"Toyota Camry": "car1",
	"BMW X5": "car2",
	"Peugeot 208": "car3",
	"Audi R7": "car4",
}

var http_check: HTTPRequest
var http_rep_info: HTTPRequest

var current_reparation_id: String = ""

# polling
var attente_check_in_progress: bool = false
var poll_timer: Timer


func _ready() -> void:
	http_check = HTTPRequest.new()
	add_child(http_check)
	http_check.request_completed.connect(_on_slot_attente_received)

	http_rep_info = HTTPRequest.new()
	add_child(http_rep_info)
	http_rep_info.request_completed.connect(_on_rep_info_completed)

	_hide_all_car_sprites()

	# Timer de polling pour actualiser automatiquement la présence de voiture en attente
	poll_timer = Timer.new()
	poll_timer.wait_time = 1.5      # toutes les 1.5 secondes
	poll_timer.one_shot = false
	poll_timer.autostart = true
	add_child(poll_timer)
	poll_timer.timeout.connect(_on_poll_timer_timeout)

	_verifier_slot_attente()


# ============================================================
#     POLLING
# ============================================================

func _on_poll_timer_timeout() -> void:
	_verifier_slot_attente()


# ============================================================
#     VÉRIFIER SI slotAttente CONTIENT CE slot_id
# ============================================================

func _verifier_slot_attente() -> void:
	if attente_check_in_progress:
		return

	attente_check_in_progress = true

	var url: String = "%s/slotAttente" % API_BASE
	var err: int = http_check.request(url)
	if err != OK:
		print("[ATTENTE] Erreur HTTP slotAttente check =", err)
		attente_check_in_progress = false


func _on_slot_attente_received(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	attente_check_in_progress = false

	if code != 200:
		print("[ATTENTE] HTTP", code, "→ slot", slot_id, "considéré vide → hide")
		current_reparation_id = ""
		_cacher()
		_hide_all_car_sprites()
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)

	if not (parsed is Array):
		print("[ATTENTE] Format inattendu pour slotAttente → hide :", text)
		current_reparation_id = ""
		_cacher()
		_hide_all_car_sprites()
		return

	var docs: Array = parsed
	var found: bool = false
	var rep_id: String = ""

	for d in docs:
		if d is Dictionary:
			var id_str: String = str(d.get("id", ""))
			var id_rep: String = str(d.get("idReparation", ""))

			if id_str == str(slot_id) and id_rep != "" and id_rep != "null":
				found = true
				rep_id = id_rep
				break

	if found:
		print("[ATTENTE] slotAttente", slot_id, "EXISTE pour reparation", rep_id, "→ show")
		current_reparation_id = rep_id
		_montrer()
		_charger_infos_reparation(rep_id)
	else:
		print("[ATTENTE] slotAttente", slot_id, "ABSENT → hide")
		current_reparation_id = ""
		_cacher()
		_hide_all_car_sprites()


# ============================================================
#      RÉCUPÉRER LA MARQUE POUR CHOISIR LE SPRITE
# ============================================================

func _charger_infos_reparation(id_rep: String) -> void:
	if id_rep == "":
		return
	var url: String = "%s/reparations/%s" % [API_BASE, id_rep]
	var err: int = http_rep_info.request(url)
	if err != OK:
		print("[ATTENTE] Erreur HTTP /reparations pour attente slot", slot_id, "=", err)


func _on_rep_info_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		print("[ATTENTE] /reparations code", code, "→ aucun sprite mis à jour pour attente slot", slot_id)
		_hide_all_car_sprites()
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)

	if not (parsed is Dictionary):
		print("[ATTENTE] Réponse /reparations non Dictionary pour attente slot", slot_id, ":", text)
		_hide_all_car_sprites()
		return

	var d: Dictionary = parsed
	var voiture_dict: Dictionary = d.get("voiture", {})
	var marque: String = str(voiture_dict.get("marque", ""))

	if marque == "":
		print("[ATTENTE] Aucune marque trouvée pour attente slot", slot_id)
		_hide_all_car_sprites()
		return

	print("[ATTENTE] Marque trouvée pour attente slot", slot_id, "=", marque)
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

	var node := get_node_or_null(node_name)
	if node and node is Sprite2D:
		node.visible = true
	else:
		print("[ATTENTE] Sprite pour", marque, "introuvable sur attente slot", slot_id)


# ============================================================
#         AFFICHER / CACHER LE SLOT D’ATTENTE
# ============================================================

func _cacher() -> void:
	visible = false
	if collision_shape:
		collision_shape.disabled = true


func _montrer() -> void:
	visible = true
	if collision_shape:
		collision_shape.disabled = false
