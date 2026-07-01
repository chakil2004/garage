class_name Player
extends CharacterBody2D

@export var speed: float = 130.0

# Menus (assigned in Inspector)
@export var pc_menu: Control

@onready var anim: AnimationPlayer = $AnimationPlayer

const Interact = preload("res://player/scripts/interact_type.gd")

var last_dir: Vector2 = Vector2.DOWN
var current_interact: int = Interact.InteractType.NONE
var current_car_menu: Control = null


func _physics_process(delta: float) -> void:
	var dir := Vector2.ZERO

	# --- Movement input ---
	if Input.is_action_pressed("droit"):
		dir.x += 1
	if Input.is_action_pressed("gauche"):
		dir.x -= 1
	if Input.is_action_pressed("bas"):
		dir.y += 1
	if Input.is_action_pressed("haut"):
		dir.y -= 1

	# --- Move ---
	if dir != Vector2.ZERO:
		dir = dir.normalized()
		velocity = dir * speed
		last_dir = dir
		_play_move_animation(dir)
	else:
		velocity = Vector2.ZERO
		_play_idle_animation()

	move_and_slide()

	# --- Interaction ---
	if Input.is_action_just_pressed("interact"):
		_handle_interaction()


func _handle_interaction() -> void:
	match current_interact:
		Interact.InteractType.PC:
			if pc_menu:
				pc_menu.show()

		Interact.InteractType.CAR:
			if current_car_menu:
				current_car_menu.show()


func _play_move_animation(dir: Vector2) -> void:
	if abs(dir.x) > abs(dir.y):
		anim.play("right" if dir.x > 0 else "left")
	else:
		anim.play("down" if dir.y > 0 else "up")


func _play_idle_animation() -> void:
	if abs(last_dir.x) > abs(last_dir.y):
		anim.play("idle")
	else:
		anim.play("idle_down")
