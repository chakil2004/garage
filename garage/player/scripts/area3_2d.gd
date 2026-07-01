extends Area2D

@onready var car_menu: Control = get_tree().root.find_child("CarMenu", true, false)
@onready var car_in_this_slot: StaticBody2D = get_parent()   # StaticBody2D de ce slot

var player_dans_zone: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	print("Area2D pour slot_id =", car_in_this_slot.get("slot_id"), "car_menu =", car_menu)


func _on_body_entered(body: Node) -> void:
	if body.name == "player":
		player_dans_zone = true
		print("Player dans la zone, slot_id =", car_in_this_slot.get("slot_id"))


func _on_body_exited(body: Node) -> void:
	if body.name == "player":
		player_dans_zone = false
		print("Player a quitté la zone, slot_id =", car_in_this_slot.get("slot_id"))
		if car_menu and car_menu.has_method("close_for_car"):
			car_menu.call("close_for_car", car_in_this_slot)


func _process(delta: float) -> void:
	if car_menu == null:
		return

	if Input.is_action_just_pressed("pc"):
		print("Action 'pc' détectée, player_dans_zone =", player_dans_zone, "slot_id =", car_in_this_slot.get("slot_id"))

		if not player_dans_zone:
			# hors de la zone → ne rien faire
			return

		if car_menu.visible:
			if car_menu.has_method("close_for_car"):
				print("Demande fermeture CarMenu pour slot_id =", car_in_this_slot.get("slot_id"))
				car_menu.call("close_for_car", car_in_this_slot)
		else:
			if car_menu.has_method("open_for_car"):
				print("Demande ouverture CarMenu pour slot_id =", car_in_this_slot.get("slot_id"))
				car_menu.call("open_for_car", car_in_this_slot)
