extends Control

@export var car: StaticBody2D    # voiture passée par le script PC

const API_BASE := "https://garage-server-production-9c30.up.railway.app/api"

# =========================
# HTTP
# =========================
var http_slot: HTTPRequest
var http_rep: HTTPRequest
var http_fin_list: HTTPRequest
var http_fin_insert: HTTPRequest

var http_slot_attente: HTTPRequest      # POST /api/slotAttente
var http_slot_delete: HTTPRequest       # DELETE /api/slotReparation/:id
var http_rep_statut: HTTPRequest        # PUT /api/reparations/:id pour changer le statut

# =========================
# ÉTAT
# =========================
var current_car: StaticBody2D = null
var current_reparation_id: String = ""
var current_piece_id: String = ""
var current_piece_type: String = ""
var current_piece_name: String = ""
var current_piece_duration: float = 0.0

var all_pieces: Array = []          # toutes les pièces de la réparation
var remaining_pieces: Array = []    # pièces NON encore réparées
var has_finished_for_current_repair: bool = false

var current_slot_id: int = -1       # id du slot de réparation (backend)

var request_token: int = 0
var slot_request_token: int = 0
var rep_request_token: int = 0
var fin_list_request_token: int = 0

# =========================
# UI
# =========================
@onready var label_piece: Label = $Panel/Panel/nompiece
@onready var btn_reparer: Button = $Panel/Panel/Button_reparer
@onready var btn_fin: Button = $Button_fin


func _ready() -> void:
	hide()

	# HTTP de base
	http_slot = HTTPRequest.new()
	add_child(http_slot)
	http_slot.request_completed.connect(_on_slot_request_completed)

	http_rep = HTTPRequest.new()
	add_child(http_rep)
	http_rep.request_completed.connect(_on_reparation_request_completed)

	http_fin_list = HTTPRequest.new()
	add_child(http_fin_list)
	http_fin_list.request_completed.connect(_on_fin_list_completed)

	http_fin_insert = HTTPRequest.new()
	add_child(http_fin_insert)
	http_fin_insert.request_completed.connect(_on_fin_insert_completed)

	# HTTP pour mise à jour du statut de réparation
	http_rep_statut = HTTPRequest.new()
	add_child(http_rep_statut)
	http_rep_statut.request_completed.connect(_on_reparation_statut_updated)

	# HTTP pour slot d’attente et suppression du slot de réparation
	http_slot_attente = HTTPRequest.new()
	add_child(http_slot_attente)
	http_slot_attente.request_completed.connect(_on_slot_attente_created)

	http_slot_delete = HTTPRequest.new()
	add_child(http_slot_delete)
	http_slot_delete.request_completed.connect(_on_slot_delete_completed)

	# Connexions des boutons
	if btn_reparer:
		btn_reparer.pressed.connect(_on_reparer_pressed)
	if btn_fin:
		btn_fin.pressed.connect(_on_fin_pressed)
		print("[MENU] Connexion bouton FINIR OK, node =", btn_fin)

	# Visibilité initiale
	if btn_fin:
		btn_fin.visible = false
	if btn_reparer:
		btn_reparer.visible = false


# =========================
# OUVERTURE / FERMETURE
# =========================

func open_for_car(c: StaticBody2D) -> void:
	current_car = c
	car = c

	request_token += 1

	current_reparation_id = ""
	current_piece_id = ""
	current_piece_type = ""
	current_piece_name = ""
	current_piece_duration = 0.0
	all_pieces.clear()
	remaining_pieces.clear()
	has_finished_for_current_repair = false
	current_slot_id = -1

	if label_piece:
		label_piece.text = "- Aucune pièce à réparer"

	if btn_fin:
		btn_fin.visible = false
	if btn_reparer:
		btn_reparer.visible = false

	if current_car != null and current_car.has_signal("repair_finished"):
		var cb: Callable = Callable(self, "_on_car_repair_finished")
		if not current_car.is_connected("repair_finished", cb):
			current_car.connect("repair_finished", cb)

	_charger_slot_depuis_backend()
	show()
	print("[MENU] open_for_car, slot_id =", current_car.get("slot_id"))


func close_for_car(c: StaticBody2D) -> void:
	if current_car == c:
		request_token += 1
		hide()
		current_car = null


# =========================
# SLOT → ID RÉPARATION
# =========================

func _charger_slot_depuis_backend() -> void:
	if current_car == null:
		return

	current_slot_id = int(current_car.get("slot_id"))
	var url: String = "%s/slotReparation/%d" % [API_BASE, current_slot_id]

	slot_request_token = request_token
	var err: int = http_slot.request(url)
	if err != OK:
		print("[MENU] ERREUR http_slot.request =", err)
		_afficher_aucune_piece()
	else:
		print("[MENU] GET", url)


func _on_slot_request_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if slot_request_token != request_token:
		return

	print("[MENU] slotReparation code =", code)

	if code != 200:
		_afficher_aucune_piece()
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)

	if not (parsed is Dictionary):
		print("[MENU] JSON slot invalide:", text)
		_afficher_aucune_piece()
		return

	var data: Dictionary = parsed
	var id_rep: String = str(data.get("idReparation", ""))
	if id_rep == "" or id_rep == "null":
		print("[MENU] pas d'idReparation pour ce slot")
		_afficher_aucune_piece()
		return

	current_reparation_id = id_rep
	print("[MENU] idReparation =", current_reparation_id)

	_charger_reparation_et_fin(current_reparation_id)


# =========================
# RÉPARATION + LISTE DES FINS
# =========================

func _charger_reparation_et_fin(id_rep: String) -> void:
	var url: String = "%s/reparations/%s" % [API_BASE, id_rep]
	rep_request_token = request_token
	var err: int = http_rep.request(url)
	if err != OK:
		print("[MENU] ERREUR http_rep.request =", err)
		_afficher_aucune_piece()
	else:
		print("[MENU] GET", url)


func _on_reparation_request_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if rep_request_token != request_token:
		return

	print("[MENU] reparations code =", code)

	if code != 200:
		_afficher_aucune_piece()
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)

	var pieces: Array = []

	if parsed is Dictionary:
		var d: Dictionary = parsed
		if d.has("pieces") and d["pieces"] is Array:
			pieces = d["pieces"]
	elif parsed is Array:
		pieces = parsed

	all_pieces = pieces.duplicate()
	print("[MENU] all_pieces =", all_pieces)

	remaining_pieces = all_pieces.duplicate()
	has_finished_for_current_repair = false

	if current_reparation_id == "":
		_mettre_a_jour_piece_courante(remaining_pieces)
		return

	var url_fin: String = "%s/finReparationPieces" % API_BASE
	fin_list_request_token = request_token
	var err_fin: int = http_fin_list.request(url_fin)
	if err_fin != OK:
		print("[MENU] ERREUR http_fin_list.request =", err_fin)
		_mettre_a_jour_piece_courante(remaining_pieces)
	else:
		print("[MENU] GET", url_fin)


func _on_fin_list_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if fin_list_request_token != request_token:
		return

	print("[MENU] finReparationPieces code =", code)

	if code != 200:
		remaining_pieces = all_pieces.duplicate()
		has_finished_for_current_repair = false
		_mettre_a_jour_piece_courante(remaining_pieces)
		return

	var text: String = body.get_string_from_utf8()
	print("[MENU] finReparationPieces body =", text)

	var parsed: Variant = JSON.parse_string(text)

	var docs: Array = []

	if parsed is Array:
		docs = parsed
	elif parsed is Dictionary:
		var dict_parsed: Dictionary = parsed
		for v in dict_parsed.values():
			if v is Array:
				docs = v
				break

	var repaired_ids: Array[String] = []

	for e in docs:
		if e is Dictionary:
			var d: Dictionary = e

			var rep_val = d.get("reparation", {})
			var rep_id := ""
			if rep_val is Dictionary:
				rep_id = str(rep_val.get("_id", ""))
			else:
				rep_id = str(rep_val)

			if rep_id == current_reparation_id:
				var piece_val = d.get("piece", {})
				var pid := ""
				if piece_val is Dictionary:
					pid = str(piece_val.get("_id", ""))
				else:
					pid = str(piece_val)

				if pid != "":
					repaired_ids.append(pid)

	print("[MENU] repaired_ids pour reparation", current_reparation_id, "=", repaired_ids)

	remaining_pieces.clear()
	for p in all_pieces:
		if p is Dictionary:
			var dp: Dictionary = p
			var pid2: String = str(dp.get("_id", ""))
			if pid2 == "" or not repaired_ids.has(pid2):
				remaining_pieces.append(p)
		else:
			remaining_pieces.append(p)

	print("[MENU] remaining_pieces =", remaining_pieces)

	has_finished_for_current_repair = (not all_pieces.is_empty()) and remaining_pieces.is_empty()

	if remaining_pieces.is_empty():
		_afficher_aucune_piece()
	else:
		_mettre_a_jour_piece_courante(remaining_pieces)


# =========================
# OUTIL : NOM D’UNE PIÈCE
# =========================

func _get_piece_name(p: Variant) -> String:
	if p is Dictionary:
		var d: Dictionary = p
		if d.has("nomPieces"):
			return str(d["nomPieces"])
		elif d.has("nomPiece"):
			return str(d["nomPiece"])
		elif d.has("nom"):
			return str(d["nom"])
		else:
			return "(pièce sans nom)"
	else:
		return str(p)


# =========================
# CHOIX DE LA PIÈCE COURANTE
# =========================

func _mettre_a_jour_piece_courante(pieces: Array) -> void:
	if pieces.is_empty():
		current_piece_id = ""
		current_piece_type = ""
		current_piece_name = ""
		current_piece_duration = 0.0
		_afficher_aucune_piece()
		return

	# 1) Affichage de TOUTES les pièces restantes
	if label_piece:
		var txt := ""
		for i in range(pieces.size()):
			var name := _get_piece_name(pieces[i])
			txt += "- " + name
			if i < pieces.size() - 1:
				txt += "\n"
		label_piece.text = txt

	# 2) Pièce courante = la première de la liste (pour la jauge)
	var p: Variant = pieces[0]

	if p is Dictionary:
		var d: Dictionary = p
		current_piece_id = str(d.get("_id", ""))
		current_piece_type = str(d.get("type", ""))
		current_piece_name = _get_piece_name(p)
	else:
		current_piece_id = ""
		current_piece_type = ""
		current_piece_name = _get_piece_name(p)

	current_piece_duration = _get_duration_for_type(current_piece_type)

	print("[MENU] pièce courante =", current_piece_name, "id =", current_piece_id, "durée =", current_piece_duration)

	# Il reste au moins une pièce → Réparer visible, Finir caché
	if btn_reparer:
		btn_reparer.visible = true
	if btn_fin:
		btn_fin.visible = false


# =========================
# TEXTE + BOUTON FINIR / RÉPARER
# =========================

func _afficher_aucune_piece() -> void:
	if label_piece:
		if has_finished_for_current_repair and current_reparation_id != "":
			label_piece.text = "- Cette voiture est déjà réparée"
			if btn_fin:
				btn_fin.visible = true
			if btn_reparer:
				btn_reparer.visible = false
		else:
			label_piece.text = "- Aucune pièce à réparer"
			if btn_fin:
				btn_fin.visible = false
			if btn_reparer:
				btn_reparer.visible = false


# =========================
# DURÉE PAR TYPE
# =========================

func _get_duration_for_type(t: String) -> float:
	var key: String = t.to_lower()
	match key:
		"frein", "plaquettes frein":
			return 8.0
		"moteur":
			return 20.0
		"pneu":
			return 6.0
		"vidange", "huile":
			return 5.0
		"diagnostic":
			return 3.0
		_:
			return 10.0


# =========================
# BOUTON "REPARER"
# =========================

func _on_reparer_pressed() -> void:
	if current_car == null:
		return
	if current_reparation_id == "" or current_piece_id == "":
		return
	if not current_car.has_method("start_repair"):
		return

	current_car.start_repair(current_piece_duration, current_piece_id)


# =========================
# FIN DE JAUGE → INSERTION finReparationPieces
# =========================

func _on_car_repair_finished(piece_id: String) -> void:
	if piece_id == "" or piece_id != current_piece_id:
		return
	if current_reparation_id == "":
		return

	var body_dict: Dictionary = {
		"reparation": current_reparation_id,
		"piece": current_piece_id,
		"dateFinReparation": Time.get_datetime_string_from_system()
	}
	var body_json: String = JSON.stringify(body_dict)
	var headers: PackedStringArray = ["Content-Type: application/json"]
	var url: String = "%s/finReparationPieces" % API_BASE

	var err: int = http_fin_insert.request(url, headers, HTTPClient.METHOD_POST, body_json)
	if err != OK:
		print("[MENU] ERREUR http_fin_insert.request =", err)
	else:
		print("[MENU] POST finReparationPieces =", body_json)


func _on_fin_insert_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var resp_text: String = body.get_string_from_utf8()
	print("[MENU] fin_insert code =", code, "body =", resp_text)

	if code != 200 && code != 201:
		return

	if current_reparation_id != "":
		_charger_reparation_et_fin(current_reparation_id)


# =========================
# BOUTON FIN : création slotAttente + MAJ STATUT + suppression slotReparation
# =========================

func _on_fin_pressed() -> void:
	print("[MENU] Bouton FINIR pressé")

	_creer_slot_attente_backend()


func _creer_slot_attente_backend() -> void:
	if current_reparation_id == "":
		print("[MENU] FINIR: pas de current_reparation_id pour slotAttente")
		return

	var url: String = "%s/slotAttente" % API_BASE
	var now: String = Time.get_datetime_string_from_system()
	var body_dict: Dictionary = {
		"idReparation": current_reparation_id,
		"startTime": now
	}
	var body_json: String = JSON.stringify(body_dict)
	var headers: PackedStringArray = ["Content-Type: application/json"]

	var err: int = http_slot_attente.request(url, headers, HTTPClient.METHOD_POST, body_json)
	if err != OK:
		print("[MENU] ERREUR http_slot_attente.request =", err)
	else:
		print("[MENU] POST slotAttente =", body_json)


func _on_slot_attente_created(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var text: String = body.get_string_from_utf8()
	print("[MENU] slotAttente POST code =", code, "body =", text)

	if code == 200 or code == 201:
		print("[MENU] FINIR: slotAttente créé, on met statut TERMINEE et on supprime le slotReparation")
		_mettre_statut_reparation_terminee()
		_supprimer_slot_reparation_backend()
		hide()
		print("[MENU] Finir terminé (menu fermé)")
	else:
		print("[MENU] FINIR: échec création slotAttente, annulation de la suppression du slotReparation")


# =========================
# MISE À JOUR STATUT RÉPARATION
# =========================

func _mettre_statut_reparation_terminee() -> void:
	if current_reparation_id == "":
		print("[MENU] FINIR: pas de current_reparation_id pour maj statut")
		return

	var url: String = "%s/reparations/%s" % [API_BASE, current_reparation_id]
	var body_dict: Dictionary = { "statut": "TERMINEE" }
	var body_json: String = JSON.stringify(body_dict)
	var headers: PackedStringArray = ["Content-Type: application/json"]

	var err: int = http_rep_statut.request(url, headers, HTTPClient.METHOD_PUT, body_json)
	if err != OK:
		print("[MENU] ERREUR http_rep_statut.request =", err)
	else:
		print("[MENU] PUT statut TERMINEE pour reparation", current_reparation_id)


func _on_reparation_statut_updated(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var text: String = body.get_string_from_utf8()
	print("[MENU] reparation statut PUT code =", code, "body =", text)


# =========================
# SUPPRESSION DU SLOT RÉPARATION
# =========================

func _supprimer_slot_reparation_backend() -> void:
	if current_slot_id < 0:
		print("[MENU] FINIR: current_slot_id invalide, rien à supprimer")
		return

	var url: String = "%s/slotReparation/%d" % [API_BASE, current_slot_id]
	var err: int = http_slot_delete.request(url, PackedStringArray(), HTTPClient.METHOD_DELETE)
	if err != OK:
		print("[MENU] ERREUR http_slot_delete.request =", err)
	else:
		print("[MENU] DELETE slotReparation id =", current_slot_id)


func _on_slot_delete_completed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var text: String = body.get_string_from_utf8()
	print("[MENU] slotReparation DELETE code =", code, "body =", text)
