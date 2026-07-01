class_name Player
extends CharacterBody2D


@export var pc_menu: Control
@export var speed: float = 130.0

@onready var anim: AnimationPlayer = $AnimationPlayer

var last_dir: Vector2 = Vector2.DOWN

func _physics_process(delta: float) -> void:
	var dir := Vector2.ZERO

	# --- Entrées clavier (WASD renommés) ---
	if Input.is_action_pressed("droit"):
		dir.x += 1
	if Input.is_action_pressed("gauche"):
		dir.x -= 1
	if Input.is_action_pressed("bas"):
		dir.y += 1
	if Input.is_action_pressed("haut"):
		dir.y -= 1

	# --- Normalisation + déplacement ---
	if dir != Vector2.ZERO:
		dir = dir.normalized()
		velocity = dir * speed
		last_dir = dir
		_play_move_animation(dir)
	else:
		velocity = Vector2.ZERO
		_play_idle_animation()

	move_and_slide()


func _play_move_animation(dir: Vector2) -> void:
	# On regarde si le déplacement est plus horizontal que vertical
	if abs(dir.x) > abs(dir.y):
		if dir.x > 0.0:
			anim.play("right")
		else:
			anim.play("left")
	else:
		if dir.y > 0.0:
			anim.play("down")
		else:
			anim.play("up")


func _play_idle_animation() -> void:
	# Idle en fonction de la dernière direction
	if abs(last_dir.x) > abs(last_dir.y):
		anim.play("idle")        # pour gauche/droite
	else:
		anim.play("idle_down")   # pour haut/bas (tu peux changer si tu veux)
