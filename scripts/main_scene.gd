extends Node2D

@onready var hexagon = $Hexagon

func _ready():
	var screen_size = get_viewport().get_visible_rect().size
