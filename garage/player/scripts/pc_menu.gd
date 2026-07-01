extends Control

signal car_selected(car_id: String, car_name: String)

const API_BASE := "https://garage-server-production-9c30.up.railway.app/api"
const MAX_SLOTS := 3

# ADAPTÉ À TA STRUCTURE ACTUELLE
@onready var list_container: VBoxContainer = $TextureRect/VBoxContainer
@onready var template_panel: Panel = $TextureRect/VBoxContainer/Panel2
@onready var close_button: Button = $Button

var http_reparations: HTTPRequest      # pour /api/reparations
var http_assign: HTTPRequest           # pour /api/slotReparation/assign
var http_slots: HTTPRequest            # pour /api/slotReparation

# idReparation déjà dans un slot
var slot_reparation_ids := {}          # clé = "REP-001", valeur = true
var occupied_slots_count: int = 0      # nombre de slots utilisés


func _ready() -> void:
	hide()

	# DEBUG : vérifier que les nœuds sont bien trouvés
	print("[PcMenu] list_container =", list_container)
	print("[PcMenu] template_panel =", template_panel)
	print("[PcMenu] close_button  =", close_button)

	http_reparations = HTTPRequest.new()
	add_child(http_reparations)
	http_reparations.request_completed.connect(_on_request_reparations_completed)

	http_assign = HTTPRequest.new()
	add_child(http_assign)
	http_assign.request_completed.connect(_on_assign_completed)

	http_slots = HTTPRequest.new()
	add_child(http_slots)
	http_slots.request_completed.connect(_on_slots_completed)

	template_panel.visible = false
	close_button.pressed.connect(_on_close_pressed)

	charger_voitures()


func charger_voitures() -> void:
	_charger_slots()


# ============================
# 1) RÉCUPÉRER LES SLOTS
# ============================
func _charger_slots() -> void:
	var url := "%s/slotReparation" % API_BASE
	var err := http_slots.request(url)
	if err != OK:
		print("Erreur HTTPRequest /api/slotReparation :", err)


func _on_slots_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		print("Erreur HTTP backend ( /api/slotReparation ) :", code)
		_charger_reparations()
		return

	var text := body.get_string_from_utf8()
	var data = JSON.parse_string(text)
	if data == null:
		print("JSON invalide pour /api/slotReparation :", text)
		_charger_reparations()
		return

	if typeof(data) != TYPE_ARRAY:
		print("Format inattendu pour /api/slotReparation :", typeof(data))
		_charger_reparations()
		return

	slot_reparation_ids.clear()
	occupied_slots_count = 0

	for slot in data:
		if typeof(slot) != TYPE_DICTIONARY:
			continue
		var rep_id := str(slot.get("idReparation", ""))
		if rep_id != "":
			slot_reparation_ids[rep_id] = true
			occupied_slots_count += 1

	print("[PcMenu] slots occupés =", occupied_slots_count, "/", MAX_SLOTS)

	_charger_reparations()


# ============================
# 2) RÉCUPÉRER LES RÉPARATIONS
# ============================
func _charger_reparations() -> void:
	var url := "%s/reparations" % API_BASE
	var err := http_reparations.request(url)
	if err != OK:
		print("Erreur HTTPRequest /api/reparations :", err)


func _on_request_reparations_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200:
		print("Erreur HTTP backend ( /api/reparations ) :", code)
		return

	var text := body.get_string_from_utf8()
	var data = JSON.parse_string(text)
	if data == null:
		print("JSON invalide :", text)
		return

	# vider la liste (sauf le template)
	for child in list_container.get_children():
		if child != template_panel:
			child.queue_free()

	if typeof(data) != TYPE_ARRAY:
		print("Format inattendu pour /api/reparations :", typeof(data))
		return

	var index := 1

	for rep in data:
		if typeof(rep) != TYPE_DICTIONARY:
			continue

		var rep_dict := rep as Dictionary

		var rep_id := str(rep_dict.get("_id", ""))
		if rep_id == "":
			continue

		# déjà dans un slot
		if slot_reparation_ids.has(rep_id):
			continue

		# statut terminé
		var statut := str(rep_dict.get("statut", "")).to_upper()
		if statut == "TERMINEE":
			continue

		if not rep_dict.has("voiture"):
			continue

		var v = rep_dict["voiture"]
		if typeof(v) != TYPE_DICTIONARY:
			continue

		var voiture := v as Dictionary

		var car_data := {
			"voiture": voiture,
			"idReparation": rep_id
		}

		_creer_ligne(car_data, index)
		index += 1


# ============================
# 3) CRÉATION DES LIGNES UI
# ============================
func _creer_ligne(car_data: Dictionary, index: int) -> void:
	var voiture: Dictionary = car_data.get("voiture", {})
	var reparation_id := str(car_data.get("idReparation", ""))

	var car_id := str(voiture.get("_id", ""))
	var car_name := str(voiture.get("marque", "inconnu"))

	if reparation_id == "":
		print("Avertissement: idReparation manquant pour la voiture", car_id)
		return

	var ligne: Panel = template_panel.duplicate()
	ligne.visible = true

	var label: Label = ligne.get_node("Label")
	var button: Button = ligne.get_node("Button")

	label.text = str(index, " - ", car_name)

	button.pressed.connect(_on_line_pressed.bind(car_id, car_name, reparation_id))

	list_container.add_child(ligne)


# ============================
# 4) ENVOI AU BACKEND
# ============================
func _on_line_pressed(car_id: String, car_name: String, reparation_id: String) -> void:
	print("[PcMenu] Voiture choisie :", car_id, "-", car_name, "| idReparation:", reparation_id)

	if occupied_slots_count >= MAX_SLOTS:
		print("[PcMenu] Tous les", MAX_SLOTS, "slots sont déjà occupés, envoi annulé")
		return

	car_selected.emit(car_id, car_name)

	_assigner_reparation_dans_slot(reparation_id)

	hide()


func _assigner_reparation_dans_slot(reparation_id: String) -> void:
	var url := "%s/slotReparation/assign" % API_BASE

	var payload := {
		"idReparation": reparation_id
	}

	var headers := [
		"Content-Type: application/json"
	]

	var err := http_assign.request(
		url,
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)

	if err != OK:
		print("Erreur HTTP assignation slot :", err)


func _on_assign_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var text := body.get_string_from_utf8()
	print("[PcMenu] Réponse /api/slotReparation/assign :", code, text)


func _on_close_pressed() -> void:
	hide()
