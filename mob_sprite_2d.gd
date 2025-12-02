### скрипт mob_sprite_2d.gd ### управляет внешностью

extends Sprite2D

#перечисление типов мобов
enum MobType { ASTEROID_SLUG }

# Экспортируемые текстуры для четырёх направлений
@export var texture_up_right: Texture2D
@export var texture_down_right: Texture2D
@export var texture_down_left: Texture2D
@export var texture_up_left: Texture2D

@export var slug_texture_up_right: Texture2D
@export var slug_texture_down_right: Texture2D
@export var slug_texture_down_left: Texture2D
@export var slug_texture_up_left: Texture2D

@export var texture_dead: Texture2D
@export var slug_texture_dead: Texture2D

#ссылка на mob_scene для получения mob_type
@onready var mob = get_parent()

func _ready():
	# Устанавливаем начальную текстуру
	if mob and mob.mob_type == MobType.ASTEROID_SLUG:
		if slug_texture_down_right:
			texture = slug_texture_down_right
			visibility_layer = 2
		else:
			print("MobSprite: _ready: Текстура slug_texture_down_right не задана")
	else:
		if texture_down_right:
			texture = texture_down_right
		else:
			print("MobSprite: _ready: Текстура texture_down_right не задана")

# Функция для обновления направления и текстуры
func update_direction(direction: Vector2):
	if direction == Vector2.ZERO:
		return
	var new_frame: int
	if direction.x > 0.1 and abs(direction.y) < 0.1:  # Вправо
		new_frame = 1  # Вниз-вправо
	elif direction.x < -0.1 and abs(direction.y) < 0.1:  # Влево
		new_frame = 3  # Вниз-лево
	elif direction.y > 0.1 and direction.x > 0.1:  # Вниз+вправо
		new_frame = 1  # Вниз-вправо
	elif direction.y > 0.1 and direction.x < -0.1:  # Вниз+влево
		new_frame = 3  # Вниз-лево
	elif direction.y < -0.1 and direction.x > 0.1:  # Вверх+вправо
		new_frame = 0  # Вверх-вправо
	elif direction.y < -0.1 and direction.x < -0.1:  # Вверх+влево
		new_frame = 2  # Вверх-лево
	elif direction.y > 0.1:  # Только вниз
		new_frame = 1 if texture == texture_down_left or texture == slug_texture_down_left else 3
	elif direction.y < -0.1:  # Только вверх
		new_frame = 0 if texture == texture_up_left or texture == slug_texture_up_left else 2
	else:
		return
	
	if mob and mob.mob_type == MobType.ASTEROID_SLUG:
		match new_frame:
			0:
				if slug_texture_up_right:
					texture = slug_texture_up_right
			1:
				if slug_texture_down_right:
					texture = slug_texture_down_right
			2:
				if slug_texture_up_left:
					texture = slug_texture_up_left
			3:
				if slug_texture_down_left:
					texture = slug_texture_down_left
	else:
		match new_frame:
			0:
				if texture_up_right:
					texture = texture_up_right
			1:
				if texture_down_right:
					texture = texture_down_right
			2:
				if texture_up_left:
					texture = texture_up_left
			3:
				if texture_down_left:
					texture = texture_down_left




# Добавлено: Функция для смены спрайта в состоянии DEAD
func set_dead_sprite():
	if mob and mob.mob_type == MobType.ASTEROID_SLUG:
		if slug_texture_dead:
			texture = slug_texture_dead
		else:
			print("MobSprite: set_dead_sprite: Текстура slug_texture_dead не задана")
	else:
		if texture_dead:
			texture = texture_dead
		else:
			print("MobSprite: set_dead_sprite: Текстура texture_dead не задана")

###____________________КОНЕЦ СКРИПТА____________________###
