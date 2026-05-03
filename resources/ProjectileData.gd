extends Resource
class_name ProjectileData

@export var projectile_color: Color = Color.WHITE
@export var damage: int = 1
@export var speed_multiplier: float = 1.0
@export var projectile_type: String = "basic" # Add a type identifier
@export var movement_pattern: String = "straight" # "straight", "curve", "homing"
@export var curve_strength: float = 0.0 # radians per second to curve
@export var homing_strength: float = 0.0 # how fast it steers towards target
@export var is_powerup: bool = false
@export var powerup_type: String = "" # "shield", "slow_motion", "color_change"
