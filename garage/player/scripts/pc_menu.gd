extends Control

signal car_selected(car_name: String)

@onready var ligne1: Panel = $VBoxContainer/Panel2
@onready var ligne2: Panel = $VBoxContainer/Panel
@onready var close_button: Button = $Button   # bouton X

func _ready() -> void:
	hide()  # menu caché au lancement

	if ligne1:
		var btn1 := ligne1.get_node_or_null("Button") as Button
		if btn1:
			btn1.pressed.connect(_on_line_pressed.bind(ligne1))
		else:
			print("Aucun Button dans Panel2")
	else:
		print("Panel2 introuvable (VBoxContainer/Panel2)")

	if ligne2:
		var btn2 := ligne2.get_node_or_null("Button") as Button
		if btn2:
			btn2.pressed.connect(_on_line_pressed.bind(ligne2))
		else:
			print("Aucun Button dans Panel")
	else:
		print("Panel introuvable (VBoxContainer/Panel)")

	if close_button:
		close_button.pressed.connect(_on_close_pressed)
	else:
		print("Bouton de fermeture (Button) introuvable")


func _on_line_pressed(ligne: Panel) -> void:
	var label := ligne.get_node_or_null("Label") as Label
	if not label:
		print("Label introuvable dans la ligne")
		return

	var car_name := label.text
	print("Voiture choisie :", car_name)
	car_selected.emit(car_name)
	hide()


func _on_close_pressed() -> void:
	hide()
