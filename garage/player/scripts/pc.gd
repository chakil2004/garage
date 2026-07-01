extends Area2D

# On cherche automatiquement un nœud nommé "PcMenu" dans toute la scène
@onready var car_menu: Control = get_tree().root.find_child("PcMenu", true, false)

var player_dans_zone: bool = false
const InteractType = preload("res://player/scripts/interact_type.gd")

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	print("car_menu trouvé :", car_menu)
	if car_menu:
		car_menu.hide()  # le menu n'est pas visible au lancement
	else:
		print("ERREUR : aucun nœud nommé 'PcMenu' trouvé dans la scène")


func _on_body_entered(body: Node) -> void:
	print("body_entered :", body.name)
	if body.name == "player":
		player_dans_zone = true
		print("player_dans_zone = true")


func _on_body_exited(body: Node) -> void:
	print("body_exited :", body.name)
	if body.name == "player":
		player_dans_zone = false
		print("player_dans_zone = false")
		if car_menu:
			car_menu.hide()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pc"):
		print("Action 'pc' détectée, player_dans_zone =", player_dans_zone)

	if player_dans_zone and Input.is_action_just_pressed("pc"):
		if car_menu:
			print("Toggle menu")
			car_menu.visible = not car_menu.visible
		else:
			print("ERREUR : car_menu est null dans _process")
